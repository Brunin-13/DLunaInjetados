CREATE TABLE IF NOT EXISTS public.matriz_qualidade (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    injetora_id uuid NOT NULL REFERENCES public.injetoras(id),
    modelo_id uuid NOT NULL REFERENCES public.modelos_sapato(id),
    calcado_id uuid NOT NULL REFERENCES public.calcados(id),
    classificacao text NOT NULL
        CHECK (classificacao IN ('Aprovada', 'Precisa de ajuste', 'Refugo')),
    descricao text,
    nome_usuario text NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_atualizado_em
    ON public.matriz_qualidade(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_injetora
    ON public.matriz_qualidade(injetora_id);
CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_modelo
    ON public.matriz_qualidade(modelo_id);
CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_calcado
    ON public.matriz_qualidade(calcado_id);

ALTER TABLE public.matriz_qualidade ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS anon_select_matriz_qualidade ON public.matriz_qualidade;
DROP POLICY IF EXISTS authenticated_select_matriz_qualidade ON public.matriz_qualidade;
CREATE POLICY authenticated_select_matriz_qualidade
    ON public.matriz_qualidade FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS anon_insert_matriz_qualidade ON public.matriz_qualidade;
DROP POLICY IF EXISTS authenticated_insert_matriz_qualidade ON public.matriz_qualidade;
CREATE POLICY authenticated_insert_matriz_qualidade
    ON public.matriz_qualidade FOR INSERT TO authenticated WITH CHECK (true);

DROP POLICY IF EXISTS anon_update_matriz_qualidade ON public.matriz_qualidade;
DROP POLICY IF EXISTS authenticated_update_matriz_qualidade ON public.matriz_qualidade;
CREATE POLICY authenticated_update_matriz_qualidade
    ON public.matriz_qualidade FOR UPDATE TO authenticated
    USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS anon_delete_matriz_qualidade ON public.matriz_qualidade;
DROP POLICY IF EXISTS authenticated_delete_matriz_qualidade ON public.matriz_qualidade;
CREATE POLICY authenticated_delete_matriz_qualidade
    ON public.matriz_qualidade FOR DELETE TO authenticated USING (false);

GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE ON public.matriz_qualidade TO authenticated;
