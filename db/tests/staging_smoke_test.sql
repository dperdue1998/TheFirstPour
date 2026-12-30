-- Run only in an isolated staging DB AFTER 001_editorial_staging.sql.
-- Synthetic data is rolled back. Use SQL editor/psql with stop-on-error.
BEGIN;
DO $test$
DECLARE
  founder uuid := gen_random_uuid(); outsider uuid := gen_random_uuid();
  a uuid; b uuid; a1 uuid; a2 uuid; b1 uuid; first_release uuid;
  next_release uuid; n integer; fixture jsonb;
BEGIN
  IF has_schema_privilege('anon','fp_editorial','USAGE')
    OR EXISTS (SELECT 1 FROM pg_tables WHERE schemaname='fp_editorial' AND has_table_privilege('authenticated',format('%I.%I',schemaname,tablename),'SELECT,INSERT,UPDATE,DELETE')) THEN
    RAISE EXCEPTION 'Unexpected browser access to private schema';
  END IF;
  INSERT INTO fp_editorial.founders(user_id) VALUES(founder);
  INSERT INTO fp_editorial.editions(issue_date,slug)
    VALUES('2099-12-30','2099-12-30') RETURNING edition_id INTO a;
  INSERT INTO fp_editorial.editions(issue_date,slug)
    VALUES('2099-12-31','2099-12-31') RETURNING edition_id INTO b;
  fixture := '{"schema_version":"1.0","issue_date":"2099-12-30","timezone":"America/New_York","title":"Synthetic SQL fixture","intro":"Not a real issue","sections":[],"closing":"Test only"}';
  INSERT INTO fp_editorial.revisions(edition_id,revision_no,content,created_by)
    VALUES(a,1,fixture,'staging-test') RETURNING revision_id INTO a1;
  INSERT INTO fp_editorial.revisions(edition_id,revision_no,content,created_by)
    VALUES(a,2,fixture || '{"title":"Synthetic correction"}','staging-test') RETURNING revision_id INTO a2;
  INSERT INTO fp_editorial.revisions(edition_id,revision_no,content,created_by)
    VALUES(b,1,fixture || '{"issue_date":"2099-12-31"}','staging-test') RETURNING revision_id INTO b1;
  IF EXISTS(SELECT 1 FROM fp_editorial.published_editions WHERE edition_id IN(a,b)) THEN
    RAISE EXCEPTION 'Draft leaked to reader projection';
  END IF;
  BEGIN
    PERFORM fp_editorial.approve_revision(a,a1,outsider);
    RAISE EXCEPTION 'FAIL: outsider approved';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Founder required' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM fp_editorial.publish_revision(a,a1,founder);
    RAISE EXCEPTION 'FAIL: published unapproved revision';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Exact revision must be approved' THEN RAISE; END IF;
  END;
  PERFORM fp_editorial.approve_revision(a,a1,founder);
  first_release := fp_editorial.publish_revision(a,a1,founder);
  IF fp_editorial.publish_revision(a,a1,founder) IS DISTINCT FROM first_release THEN
    RAISE EXCEPTION 'Publication retry not idempotent';
  END IF;
  BEGIN
    PERFORM fp_editorial.publish_revision(a,a2,founder,'Test correction');
    RAISE EXCEPTION 'FAIL: approval transferred to a new revision';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Exact revision must be approved' THEN RAISE; END IF;
  END;
  PERFORM fp_editorial.approve_revision(a,a2,founder);
  next_release := fp_editorial.publish_revision(a,a2,founder,'Test correction');
  IF next_release=first_release THEN RAISE EXCEPTION 'Correction did not create a new release'; END IF;
  PERFORM fp_editorial.approve_revision(b,b1,founder);
  PERFORM fp_editorial.publish_revision(b,b1,founder);
  SELECT count(*) INTO n FROM fp_editorial.published_editions WHERE edition_id IN(a,b);
  IF n<>2 THEN RAISE EXCEPTION 'Prior issue missing after subsequent publication'; END IF;
  IF NOT EXISTS(SELECT 1 FROM fp_editorial.published_editions WHERE edition_id=a AND release_no=2)
    OR NOT EXISTS(SELECT 1 FROM fp_editorial.releases WHERE release_id=first_release)
    THEN RAISE EXCEPTION 'Correction history not preserved'; END IF;
  BEGIN
    DELETE FROM fp_editorial.releases WHERE release_id=first_release;
    RAISE EXCEPTION 'FAIL: released item deleted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Immutable editorial record: create a new revision' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'PASS: private schema, draft isolation, founder check, exact approval, idempotency, correction, retention, immutable release';
END;
$test$;
ROLLBACK;
