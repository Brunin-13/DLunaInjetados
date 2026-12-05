-- Adiciona personalização aos recados do mural: fixar, concluir e cor.
ALTER TABLE public.observacoes
    ADD COLUMN IF NOT EXISTS fixado integer NOT NULL DEFAULT 0;
ALTER TABLE public.observacoes
    ADD COLUMN IF NOT EXISTS concluido integer NOT NULL DEFAULT 0;
ALTER TABLE public.observacoes
    ADD COLUMN IF NOT EXISTS cor text;
