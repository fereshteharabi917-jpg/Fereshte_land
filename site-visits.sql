-- Fereshte Land: total public site visits
CREATE TABLE IF NOT EXISTS public.site_visit_stats (
  id boolean PRIMARY KEY DEFAULT true CHECK (id = true),
  total_visits bigint NOT NULL DEFAULT 0
);

INSERT INTO public.site_visit_stats (id, total_visits)
VALUES (true, 0)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.site_visit_stats ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.site_visit_stats FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.increment_site_visit()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_total bigint;
BEGIN
  UPDATE public.site_visit_stats
  SET total_visits = total_visits + 1
  WHERE id = true
  RETURNING total_visits INTO v_total;

  IF v_total IS NULL THEN
    INSERT INTO public.site_visit_stats (id, total_visits)
    VALUES (true, 1)
    ON CONFLICT (id) DO UPDATE
      SET total_visits = public.site_visit_stats.total_visits + 1
    RETURNING total_visits INTO v_total;
  END IF;

  RETURN v_total;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_site_visit_count()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_total bigint;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'دسترسی غیرمجاز';
  END IF;

  SELECT total_visits INTO v_total
  FROM public.site_visit_stats
  WHERE id = true;

  RETURN COALESCE(v_total, 0);
END;
$$;

REVOKE ALL ON FUNCTION public.increment_site_visit() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.increment_site_visit() TO anon, authenticated;

REVOKE ALL ON FUNCTION public.get_site_visit_count() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_site_visit_count() TO authenticated;
