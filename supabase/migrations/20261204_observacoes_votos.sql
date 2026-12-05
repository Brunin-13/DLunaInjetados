-- Adiciona votação 👍 / 👎 às anotações (tabela observacoes).
ALTER TABLE public.observacoes
  ADD COLUMN IF NOT EXISTS votos_positivos integer NOT NULL DEFAULT 0;

ALTER TABLE public.observacoes
  ADD COLUMN IF NOT EXISTS votos_negativos integer NOT NULL DEFAULT 0;
