-- =============================================================================
-- Migration: Scale Indexes, pg_trgm RPC, user_app_state Sync & ai_api_keys Lockdown
-- Project: wyrgagwstoscxhstyzmf
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Lock down public.ai_api_keys (only service_role in gemini-proxy may read)
-- -----------------------------------------------------------------------------
ALTER TABLE public.ai_api_keys ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Active AI keys are viewable by everyone" ON public.ai_api_keys;

-- -----------------------------------------------------------------------------
-- 2. Indexed trigram search RPC for public_products (uses idx_public_products_trgm)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.search_public_products(
  search_query text,
  max_results integer DEFAULT 25
)
RETURNS SETOF public.public_products
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public, extensions
AS $$
  WITH q AS (
    SELECT
      lower(trim(coalesce(search_query, ''))) AS term,
      LEAST(GREATEST(coalesce(max_results, 25), 1), 50) AS lim
  )
  SELECT p.*
  FROM public.public_products p, q
  WHERE q.term <> ''
    AND coalesce(p.brand, '') NOT ILIKE 'AI %'
    AND coalesce(p.brand, '') <> 'Przepis'
    AND (
      (q.term ~ '^[0-9]+$' AND p.barcode = q.term)
      OR (lower(p.name) || ' ' || coalesce(lower(p.brand), '')) LIKE '%' || q.term || '%'
      OR (lower(p.name) || ' ' || coalesce(lower(p.brand), '')) % q.term
    )
  ORDER BY
    (CASE WHEN q.term ~ '^[0-9]+$' AND p.barcode = q.term THEN 0 ELSE 1 END),
    extensions.similarity(lower(p.name) || ' ' || coalesce(lower(p.brand), ''), q.term) DESC,
    length(p.name) ASC
  LIMIT (SELECT lim FROM q);
$$;

GRANT EXECUTE ON FUNCTION public.search_public_products(text, integer) TO anon, authenticated;

-- -----------------------------------------------------------------------------
-- 3. Performance & delta-sync indexes
-- -----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_public_recipes_trgm
  ON public.public_recipes
  USING gin ((lower(title) || ' ' || coalesce(lower(description), '')) extensions.gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_meal_entries_user_updated
  ON public.meal_entries (user_id, updated_at DESC);

CREATE INDEX IF NOT EXISTS idx_daily_water_logs_user_updated
  ON public.daily_water_logs (user_id, updated_at DESC);

CREATE INDEX IF NOT EXISTS idx_weight_entries_user_created
  ON public.weight_entries (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_body_measurements_user_created
  ON public.body_measurements_entries (user_id, created_at DESC);

-- -----------------------------------------------------------------------------
-- 4. User app state table (Chibi wallet/unlocks, meal presets, shopping list, plan)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_app_state (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  chibi_state jsonb,
  meal_presets jsonb,
  shopping_list jsonb,
  meal_plan jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_app_state ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own app state" ON public.user_app_state;
CREATE POLICY "Users can view their own app state"
  ON public.user_app_state FOR SELECT
  TO authenticated
  USING ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can insert their own app state" ON public.user_app_state;
CREATE POLICY "Users can insert their own app state"
  ON public.user_app_state FOR INSERT
  TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can update their own app state" ON public.user_app_state;
CREATE POLICY "Users can update their own app state"
  ON public.user_app_state FOR UPDATE
  TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS "Users can delete their own app state" ON public.user_app_state;
CREATE POLICY "Users can delete their own app state"
  ON public.user_app_state FOR DELETE
  TO authenticated
  USING ((SELECT auth.uid()) = user_id);

DROP TRIGGER IF EXISTS on_user_app_state_updated ON public.user_app_state;
CREATE TRIGGER on_user_app_state_updated
  BEFORE UPDATE ON public.user_app_state
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();
