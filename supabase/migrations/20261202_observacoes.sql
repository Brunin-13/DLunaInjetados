-- Mural de observações da equipe.
-- Cada recado recebe uma tag (Geral, Produção, Qualidade, Manutenção,
-- Segurança, Ideia ou Urgente) para facilitar a organização.
CREATE TABLE IF NOT EXISTS public.observacoes (
    id text PRIMARY KEY,
    texto text NOT NULL,
    tag text NOT NULL,
    nome_usuario text NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_observacoes_atualizado_em
    ON public.observacoes(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_observacoes_tag
    ON public.observacoes(tag);

ALTER TABLE public.observacoes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS anon_select_observacoes ON public.observacoes;
CREATE POLICY anon_select_observacoes
    ON public.observacoes FOR SELECT TO anon USING (true);
DROP POLICY IF EXISTS anon_insert_observacoes ON public.observacoes;
CREATE POLICY anon_insert_observacoes
    ON public.observacoes FOR INSERT TO anon WITH CHECK (true);
DROP POLICY IF EXISTS anon_update_observacoes ON public.observacoes;
CREATE POLICY anon_update_observacoes
    ON public.observacoes FOR UPDATE TO anon USING (true);
DROP POLICY IF EXISTS anon_delete_observacoes ON public.observacoes;
CREATE POLICY anon_delete_observacoes
    ON public.observacoes FOR DELETE TO anon USING (false);

GRANT SELECT, INSERT, UPDATE ON public.observacoes TO anon;
