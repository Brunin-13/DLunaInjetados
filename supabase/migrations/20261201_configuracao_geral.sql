CREATE TABLE IF NOT EXISTS public.configuracao_geral (
    id TEXT PRIMARY KEY,
    itens_json TEXT NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_configuracao_geral_atualizado_em
    ON public.configuracao_geral(atualizado_em);

ALTER TABLE public.configuracao_geral ENABLE ROW LEVEL SECURITY;

CREATE POLICY "anon_select_configuracao_geral"
    ON public.configuracao_geral FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_configuracao_geral"
    ON public.configuracao_geral FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_configuracao_geral"
    ON public.configuracao_geral FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_configuracao_geral"
    ON public.configuracao_geral FOR DELETE TO anon USING (false);

GRANT SELECT, INSERT, UPDATE ON public.configuracao_geral TO anon;
