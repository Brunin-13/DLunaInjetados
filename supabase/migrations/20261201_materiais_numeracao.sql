-- Numeração opcional no cadastro de materiais.
ALTER TABLE public.materiais
    ADD COLUMN IF NOT EXISTS numeracao text;
