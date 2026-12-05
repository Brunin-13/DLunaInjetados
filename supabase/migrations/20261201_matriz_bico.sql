ALTER TABLE public.matriz_qualidade
    ADD COLUMN IF NOT EXISTS bico numeric
    CHECK (bico IS NULL OR bico > 0);
