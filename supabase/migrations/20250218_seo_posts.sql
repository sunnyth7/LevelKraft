-- supabase/migrations/20250218_seo_posts.sql
-- Run in Supabase SQL editor to enable Week 2 autopublish

-- ─── seo_posts table ───────────────────────────────────────────────────────────
-- Stores AI-generated blog posts published via n8n autopublish webhook

CREATE TABLE IF NOT EXISTS public.seo_posts (
  id            UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  slug          TEXT UNIQUE NOT NULL,
  title         TEXT NOT NULL,
  meta_description TEXT NOT NULL,
  content_mdx   TEXT NOT NULL,
  level         TEXT CHECK (level IN ('A1', 'A2', 'B1', 'B2', 'C1', 'C2')),
  tags          TEXT[] DEFAULT '{}',
  status        TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'published', 'archived')),
  word_count    INTEGER GENERATED ALWAYS AS (
    array_length(string_to_array(trim(content_mdx), ' '), 1)
  ) STORED,
  published_at  TIMESTAMPTZ,
  created_at    TIMESTAMPTZ DEFAULT now(),
  updated_at    TIMESTAMPTZ DEFAULT now()
);

-- ─── seo_keywords table ────────────────────────────────────────────────────────
-- Stores keyword queue for n8n to consume

CREATE TABLE IF NOT EXISTS public.seo_keywords (
  id          UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  keyword     TEXT UNIQUE NOT NULL,
  level       TEXT CHECK (level IN ('A1', 'A2', 'B1', 'B2', 'C1', 'C2')),
  intent      TEXT,                           -- e.g. 'exam_prep', 'vocabulary', 'grammar'
  language    TEXT DEFAULT 'de' CHECK (language IN ('de', 'en')),
  status      TEXT NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'in_progress', 'published', 'skipped')),
  post_slug   TEXT REFERENCES public.seo_posts(slug) ON DELETE SET NULL,
  created_at  TIMESTAMPTZ DEFAULT now()
);

-- ─── Indexes ───────────────────────────────────────────────────────────────────

CREATE INDEX IF NOT EXISTS idx_seo_posts_status        ON public.seo_posts(status);
CREATE INDEX IF NOT EXISTS idx_seo_posts_published_at  ON public.seo_posts(published_at DESC);
CREATE INDEX IF NOT EXISTS idx_seo_posts_level         ON public.seo_posts(level);
CREATE INDEX IF NOT EXISTS idx_seo_keywords_status     ON public.seo_keywords(status);

-- ─── Auto-update updated_at ────────────────────────────────────────────────────

CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_seo_posts_updated_at
  BEFORE UPDATE ON public.seo_posts
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ─── RLS (Row Level Security) ──────────────────────────────────────────────────
-- Public can read published posts; only service role can write

ALTER TABLE public.seo_posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.seo_keywords ENABLE ROW LEVEL SECURITY;

-- Allow public to read published posts
CREATE POLICY "Public can read published seo_posts"
  ON public.seo_posts
  FOR SELECT
  TO public
  USING (status = 'published');

-- Service role (used by n8n webhook) can do everything
-- No explicit policy needed — service role bypasses RLS by default

-- ─── Sample data: initial keyword queue ────────────────────────────────────────

INSERT INTO public.seo_keywords (keyword, level, intent, language) VALUES
  ('telc b1 schreiben muster', 'B1', 'exam_prep', 'de'),
  ('telc b1 grammatik übungen', 'B1', 'exam_prep', 'de'),
  ('telc a2 sprechen tipps', 'A2', 'exam_prep', 'de'),
  ('telc b2 leseverstehen strategie', 'B2', 'exam_prep', 'de'),
  ('telc a1 wortschatz liste', 'A1', 'vocabulary', 'de'),
  ('telc b1 hörverstehen tipps', 'B1', 'exam_prep', 'de'),
  ('telc prüfung kosten deutschland', NULL, 'informational', 'de'),
  ('telc b2 aufsatz schreiben', 'B2', 'exam_prep', 'de'),
  ('deutsch b1 prüfung bestehen', 'B1', 'exam_prep', 'de'),
  ('telc b1 test online kostenlos', 'B1', 'exam_prep', 'de')
ON CONFLICT (keyword) DO NOTHING;
