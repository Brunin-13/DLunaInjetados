-- Adiciona comentários aos recados do mural.
ALTER TABLE public.observacoes
    ADD COLUMN IF NOT EXISTS comentarios text NOT NULL DEFAULT '[]';
