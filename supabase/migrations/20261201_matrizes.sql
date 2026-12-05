-- Matrizes ficam associadas ao modelo e guardam apenas o bico em milímetros.
CREATE TABLE IF NOT EXISTS public.matrizes (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    modelo_id uuid NOT NULL,
    nome text NOT NULL,
    bico_mm numeric NOT NULL CHECK (bico_mm > 0),
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT fk_matrizes_modelo
        FOREIGN KEY (modelo_id) REFERENCES public.modelos_sapato(id)
);

CREATE INDEX IF NOT EXISTS idx_matrizes_atualizado_em
    ON public.matrizes(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_matrizes_modelo_id
    ON public.matrizes(modelo_id);
CREATE INDEX IF NOT EXISTS idx_matrizes_deletado_em
    ON public.matrizes(deletado_em);

ALTER TABLE public.matrizes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS anon_select_matrizes ON public.matrizes;
CREATE POLICY anon_select_matrizes
    ON public.matrizes FOR SELECT TO anon USING (true);
DROP POLICY IF EXISTS anon_insert_matrizes ON public.matrizes;
CREATE POLICY anon_insert_matrizes
    ON public.matrizes FOR INSERT TO anon WITH CHECK (true);
DROP POLICY IF EXISTS anon_update_matrizes ON public.matrizes;
CREATE POLICY anon_update_matrizes
    ON public.matrizes FOR UPDATE TO anon USING (true);
DROP POLICY IF EXISTS anon_delete_matrizes ON public.matrizes;
CREATE POLICY anon_delete_matrizes
    ON public.matrizes FOR DELETE TO anon USING (false);

GRANT SELECT, INSERT, UPDATE ON public.matrizes TO anon;
