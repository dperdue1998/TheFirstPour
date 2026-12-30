BEGIN;
SET LOCAL ROLE authenticated;
DO $test$
BEGIN
  BEGIN
    PERFORM public.fp_founder_overview();
    RAISE EXCEPTION 'FAIL: unauthenticated founder call succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'Founder authorization required' THEN RAISE; END IF;
  END;
END;
$test$;
ROLLBACK;
