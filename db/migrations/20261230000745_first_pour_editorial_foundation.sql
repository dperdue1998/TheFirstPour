-- The First Pour | proposed PostgreSQL/Supabase migration, staging first.
-- Do not expose fp_editorial through the Data API. No browser grants.
BEGIN;
CREATE SCHEMA fp_editorial;
REVOKE ALL ON SCHEMA fp_editorial FROM PUBLIC, anon, authenticated;

CREATE TABLE fp_editorial.source_registry (
  source_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  category text NOT NULL,
  homepage_url text CHECK (homepage_url IS NULL OR homepage_url LIKE 'https://%'),
  enabled boolean NOT NULL DEFAULT true,
  approved_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE fp_editorial.editions (
  edition_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  issue_date date NOT NULL UNIQUE,
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (slug = to_char(issue_date, 'YYYY-MM-DD'))
);
CREATE TABLE fp_editorial.revisions (
  revision_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  edition_id uuid NOT NULL REFERENCES fp_editorial.editions(edition_id),
  revision_no integer NOT NULL CHECK (revision_no > 0),
  content jsonb NOT NULL CHECK (jsonb_typeof(content) = 'object'
      AND content ?& ARRAY['schema_version','issue_date','timezone','title','intro','sections','closing']),
  created_by text NOT NULL CHECK (length(trim(created_by)) > 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  private_notes text,
  UNIQUE (edition_id, revision_no), UNIQUE (edition_id, revision_id)
);
CREATE FUNCTION fp_editorial.check_revision_date() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM fp_editorial.editions e WHERE e.edition_id = NEW.edition_id
 AND e.slug = NEW.content->>'issue_date') THEN
 RAISE EXCEPTION 'Revision issue date must match edition';
 END IF;
 RETURN NEW;
END;
$$;
CREATE TRIGGER revision_date_guard BEFORE INSERT ON fp_editorial.revisions
FOR EACH ROW EXECUTE FUNCTION fp_editorial.check_revision_date();

CREATE TABLE fp_editorial.revision_sources (
  revision_id uuid NOT NULL REFERENCES fp_editorial.revisions(revision_id),
  source_id bigint NOT NULL REFERENCES fp_editorial.source_registry(source_id),
  source_url text NOT NULL CHECK (source_url LIKE 'https://%'),
  accessed_at timestamptz NOT NULL,
  PRIMARY KEY (revision_id, source_id, source_url)
);
CREATE TABLE fp_editorial.founders (
  user_id uuid PRIMARY KEY,
  enabled boolean NOT NULL DEFAULT true
);
CREATE TABLE fp_editorial.approvals (
  edition_id uuid NOT NULL,
  revision_id uuid NOT NULL,
  approved_by uuid NOT NULL REFERENCES fp_editorial.founders(user_id),
  approved_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (edition_id, revision_id),
  FOREIGN KEY (edition_id, revision_id)
    REFERENCES fp_editorial.revisions(edition_id, revision_id)
);
CREATE TABLE fp_editorial.releases (
  release_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  edition_id uuid NOT NULL,
  revision_id uuid NOT NULL,
  release_no integer NOT NULL CHECK (release_no > 0),
  published_at timestamptz NOT NULL DEFAULT now(),
  published_by uuid NOT NULL REFERENCES fp_editorial.founders(user_id),
  correction_note text,
  UNIQUE (edition_id, release_no), UNIQUE (edition_id, revision_id),
  FOREIGN KEY (edition_id, revision_id)
    REFERENCES fp_editorial.approvals(edition_id, revision_id),
  CHECK (release_no = 1 OR length(trim(coalesce(correction_note,''))) > 0)
);
CREATE TABLE fp_editorial.job_runs (
  run_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  issue_date date NOT NULL,
  stage text NOT NULL CHECK (stage IN ('research','generate','validate','backup')),
  idempotency_key text NOT NULL UNIQUE,
  status text NOT NULL CHECK (status IN ('queued','running','succeeded','failed')),
  started_at timestamptz NOT NULL DEFAULT now(),
  finished_at timestamptz,
  error_summary text
);
CREATE INDEX releases_date_idx ON fp_editorial.releases(published_at DESC);
CREATE INDEX revisions_edition_idx ON fp_editorial.revisions(edition_id, revision_no DESC);
CREATE INDEX jobs_started_idx ON fp_editorial.job_runs(started_at);

-- Published material and approvals are append-only. Future retention job may
-- delete only unapproved/unreleased revisions, after policy approval.
CREATE FUNCTION fp_editorial.reject_mutation() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN RAISE EXCEPTION 'Immutable editorial record: create a new revision'; END;
$$;
CREATE TRIGGER no_approval_mutation BEFORE UPDATE OR DELETE ON fp_editorial.approvals
FOR EACH ROW EXECUTE FUNCTION fp_editorial.reject_mutation();
CREATE TRIGGER no_release_mutation BEFORE UPDATE OR DELETE ON fp_editorial.releases
FOR EACH ROW EXECUTE FUNCTION fp_editorial.reject_mutation();
CREATE TRIGGER no_revision_update BEFORE UPDATE ON fp_editorial.revisions
FOR EACH ROW EXECUTE FUNCTION fp_editorial.reject_mutation();
CREATE TRIGGER no_edition_update BEFORE UPDATE ON fp_editorial.editions
FOR EACH ROW EXECUTE FUNCTION fp_editorial.reject_mutation();
CREATE TRIGGER no_source_snapshot_update BEFORE UPDATE ON fp_editorial.revision_sources
FOR EACH ROW EXECUTE FUNCTION fp_editorial.reject_mutation();
CREATE FUNCTION fp_editorial.protect_released_sources() RETURNS trigger
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE rid uuid;
BEGIN
 IF TG_OP = 'INSERT' THEN rid := NEW.revision_id; ELSE rid := OLD.revision_id; END IF;
 PERFORM 1 FROM fp_editorial.editions e JOIN fp_editorial.revisions r USING (edition_id)
 WHERE r.revision_id = rid FOR UPDATE OF e;
 IF EXISTS (SELECT 1 FROM fp_editorial.approvals a WHERE a.revision_id = rid)
 THEN RAISE EXCEPTION 'Approved citation snapshots cannot be changed'; END IF;
 IF TG_OP = 'INSERT' THEN RETURN NEW; ELSE RETURN OLD; END IF;
END;
$$;
CREATE TRIGGER no_approved_source_change BEFORE INSERT OR DELETE ON fp_editorial.revision_sources
FOR EACH ROW EXECUTE FUNCTION fp_editorial.protect_released_sources();

-- Called by trusted backend only. Founder UUID comes from a verified session,
-- never from client request fields. Approval is against the exact revision.
CREATE FUNCTION fp_editorial.approve_revision(p_edition uuid, p_revision uuid, p_actor uuid)
RETURNS void LANGUAGE plpgsql SET search_path = pg_catalog AS $$
BEGIN
 IF NOT EXISTS (SELECT 1 FROM fp_editorial.founders WHERE user_id=p_actor AND enabled)
 THEN RAISE EXCEPTION 'Founder required'; END IF;
 PERFORM 1 FROM fp_editorial.editions WHERE edition_id=p_edition FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Edition not found'; END IF;
 INSERT INTO fp_editorial.approvals(edition_id,revision_id,approved_by)
 VALUES(p_edition,p_revision,p_actor) ON CONFLICT DO NOTHING;
END;
$$;
CREATE FUNCTION fp_editorial.publish_revision(p_edition uuid, p_revision uuid, p_actor uuid,
 p_correction text DEFAULT NULL) RETURNS uuid
LANGUAGE plpgsql SET search_path = pg_catalog AS $$
DECLARE n integer; existing uuid; result uuid; target_no integer; latest_no integer;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM fp_editorial.founders WHERE user_id=p_actor AND enabled)
 THEN RAISE EXCEPTION 'Founder required'; END IF;
 PERFORM 1 FROM fp_editorial.editions WHERE edition_id=p_edition FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Edition not found'; END IF;
 SELECT release_id INTO existing FROM fp_editorial.releases WHERE edition_id=p_edition AND revision_id=p_revision;
 IF FOUND THEN RETURN existing; END IF;
 IF NOT EXISTS (SELECT 1 FROM fp_editorial.approvals WHERE edition_id=p_edition AND revision_id=p_revision)
 THEN RAISE EXCEPTION 'Exact revision must be approved'; END IF;
 SELECT revision_no INTO target_no FROM fp_editorial.revisions WHERE edition_id=p_edition AND revision_id=p_revision;
 SELECT max(r.revision_no) INTO latest_no FROM fp_editorial.releases l
 JOIN fp_editorial.revisions r ON r.revision_id=l.revision_id WHERE l.edition_id=p_edition;
 IF latest_no IS NOT NULL AND target_no <= latest_no
 THEN RAISE EXCEPTION 'Create a new revision for corrections or restores'; END IF;
 SELECT coalesce(max(release_no),0)+1 INTO n FROM fp_editorial.releases WHERE edition_id=p_edition;
 INSERT INTO fp_editorial.releases(edition_id,revision_id,release_no,published_by,correction_note)
 VALUES(p_edition,p_revision,n,p_actor,p_correction) RETURNING release_id INTO result;
 RETURN result;
END;
$$;

-- Reader projection only; content JSON explicitly validated by backend before
-- revision creation. Never return private_notes, founders, job data or drafts.
CREATE VIEW fp_editorial.published_editions WITH (security_invoker = true) AS
SELECT DISTINCT ON (e.edition_id) e.edition_id, e.issue_date, e.slug,
 l.release_no, l.published_at, l.correction_note, r.content
FROM fp_editorial.editions e JOIN fp_editorial.releases l USING (edition_id)
JOIN fp_editorial.revisions r ON r.edition_id=l.edition_id AND r.revision_id=l.revision_id
ORDER BY e.edition_id,l.release_no DESC;

REVOKE ALL ON ALL TABLES IN SCHEMA fp_editorial FROM PUBLIC, anon, authenticated;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA fp_editorial FROM PUBLIC, anon, authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA fp_editorial FROM PUBLIC, anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA fp_editorial REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER TABLE fp_editorial.source_registry ENABLE ROW LEVEL SECURITY;
ALTER TABLE fp_editorial.editions ENABLE ROW LEVEL SECURITY;
ALTER TABLE fp_editorial.revisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE fp_editorial.revision_sources ENABLE ROW LEVEL SECURITY;
ALTER TABLE fp_editorial.founders ENABLE ROW LEVEL SECURITY;
ALTER TABLE fp_editorial.approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE fp_editorial.releases ENABLE ROW LEVEL SECURITY;
ALTER TABLE fp_editorial.job_runs ENABLE ROW LEVEL SECURITY;
-- Runtime roles/grants and policies are deliberately deferred to deployment. No live keys.
COMMIT;
