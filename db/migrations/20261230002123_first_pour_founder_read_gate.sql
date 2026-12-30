BEGIN;
CREATE FUNCTION fp_editorial.founder_overview() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = pg_catalog AS $$
DECLARE actor uuid := auth.uid(); session_ref text := auth.jwt()->>'session_id';
BEGIN
 IF actor IS NULL OR session_ref IS NULL OR NOT EXISTS (
   SELECT 1 FROM fp_editorial.founders f
   JOIN auth.users u ON u.id=f.user_id
   JOIN auth.sessions s ON s.user_id=u.id
   WHERE f.user_id=actor AND f.enabled AND u.email_confirmed_at IS NOT NULL
     AND s.id::text=session_ref
 ) THEN RAISE EXCEPTION 'Founder authorization required' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object(
   'edition_count',(SELECT count(*) FROM fp_editorial.editions),
   'revision_count',(SELECT count(*) FROM fp_editorial.revisions),
   'release_count',(SELECT count(*) FROM fp_editorial.releases),
   'source_count',(SELECT count(*) FROM fp_editorial.source_registry),
   'enabled_source_count',(SELECT count(*) FROM fp_editorial.source_registry WHERE enabled),
   'mode','staging_read_only'
 );
END;
$$;
REVOKE ALL ON FUNCTION fp_editorial.founder_overview() FROM PUBLIC, anon, authenticated, service_role;
CREATE FUNCTION public.fp_founder_overview() RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = pg_catalog AS $$
 SELECT fp_editorial.founder_overview();
$$;
REVOKE ALL ON FUNCTION public.fp_founder_overview() FROM PUBLIC, anon, authenticated, service_role;
-- Authenticated sessions can invoke ONLY the narrow read endpoint; RLS and
-- the lack of table grants continue to block direct editorial data access.
GRANT USAGE ON SCHEMA fp_editorial TO authenticated;
GRANT EXECUTE ON FUNCTION fp_editorial.founder_overview() TO authenticated;
GRANT EXECUTE ON FUNCTION public.fp_founder_overview() TO authenticated;
COMMIT;
