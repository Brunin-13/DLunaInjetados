-- Materiais ficam associados ao modelo; aquecimento fica associado à
-- combinação de injetora e modelo, nunca à numeração do calçado.
ALTER TABLE public.parametros
    ADD COLUMN IF NOT EXISTS aquecimento numeric;

CREATE TABLE IF NOT EXISTS public.materiais (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    modelo_id uuid NOT NULL,
    titulo text NOT NULL,
    densidade_g_cm3 numeric NOT NULL CHECK (densidade_g_cm3 > 0),
    volume_cm3 numeric NOT NULL CHECK (volume_cm3 > 0),
    peso_gramas numeric NOT NULL CHECK (peso_gramas > 0),
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT fk_materiais_modelo
        FOREIGN KEY (modelo_id) REFERENCES public.modelos_sapato(id)
);

CREATE INDEX IF NOT EXISTS idx_materiais_atualizado_em
    ON public.materiais(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_materiais_modelo_id
    ON public.materiais(modelo_id);
CREATE INDEX IF NOT EXISTS idx_materiais_deletado_em
    ON public.materiais(deletado_em);

CREATE TABLE IF NOT EXISTS public.aquecimentos_modelo (
    id text PRIMARY KEY,
    injetora_id uuid NOT NULL,
    modelo_id uuid NOT NULL,
    aquecimento numeric NOT NULL CHECK (aquecimento > 0),
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT uc_aquecimentos_modelo_injetora_modelo
        UNIQUE (injetora_id, modelo_id),
    CONSTRAINT fk_aquecimentos_modelo_injetora
        FOREIGN KEY (injetora_id) REFERENCES public.injetoras(id),
    CONSTRAINT fk_aquecimentos_modelo_modelo
        FOREIGN KEY (modelo_id) REFERENCES public.modelos_sapato(id)
);

CREATE INDEX IF NOT EXISTS idx_aquecimentos_modelo_atualizado_em
    ON public.aquecimentos_modelo(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_aquecimentos_modelo_injetora
    ON public.aquecimentos_modelo(injetora_id);

-- Migra o último aquecimento válido que existia por numeração.
INSERT INTO public.aquecimentos_modelo (
    id,
    injetora_id,
    modelo_id,
    aquecimento,
    criado_em,
    atualizado_em,
    deletado_em
)
SELECT
    latest.injetora_id::text || ':' || latest.modelo_id::text,
    latest.injetora_id,
    latest.modelo_id,
    latest.aquecimento,
    latest.criado_em,
    latest.atualizado_em,
    NULL
FROM (
    SELECT DISTINCT ON (p.injetora_id, c.modelo_id)
        p.injetora_id,
        c.modelo_id,
        p.aquecimento,
        p.criado_em,
        COALESCE(p.atualizado_em, p.criado_em) AS atualizado_em
    FROM public.parametros p
    JOIN public.calcados c ON c.id = p.calcado_id
    JOIN public.injetora_modelos im
      ON im.injetora_id = p.injetora_id
     AND im.modelo_id = c.modelo_id
     AND im.deletado_em IS NULL
    WHERE p.aquecimento IS NOT NULL
      AND p.aquecimento > 0
      AND p.deletado_em IS NULL
      AND c.deletado_em IS NULL
    ORDER BY
        p.injetora_id,
        c.modelo_id,
        COALESCE(p.atualizado_em, p.criado_em) DESC,
        p.id DESC
) latest
ON CONFLICT (injetora_id, modelo_id) DO NOTHING;

ALTER TABLE public.materiais ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.aquecimentos_modelo ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS anon_select_materiais ON public.materiais;
CREATE POLICY anon_select_materiais
    ON public.materiais FOR SELECT TO anon USING (true);
DROP POLICY IF EXISTS anon_insert_materiais ON public.materiais;
CREATE POLICY anon_insert_materiais
    ON public.materiais FOR INSERT TO anon WITH CHECK (true);
DROP POLICY IF EXISTS anon_update_materiais ON public.materiais;
CREATE POLICY anon_update_materiais
    ON public.materiais FOR UPDATE TO anon USING (true);
DROP POLICY IF EXISTS anon_delete_materiais ON public.materiais;
CREATE POLICY anon_delete_materiais
    ON public.materiais FOR DELETE TO anon USING (false);

DROP POLICY IF EXISTS anon_select_aquecimentos_modelo
    ON public.aquecimentos_modelo;
CREATE POLICY anon_select_aquecimentos_modelo
    ON public.aquecimentos_modelo FOR SELECT TO anon USING (true);
DROP POLICY IF EXISTS anon_insert_aquecimentos_modelo
    ON public.aquecimentos_modelo;
CREATE POLICY anon_insert_aquecimentos_modelo
    ON public.aquecimentos_modelo FOR INSERT TO anon WITH CHECK (true);
DROP POLICY IF EXISTS anon_update_aquecimentos_modelo
    ON public.aquecimentos_modelo;
CREATE POLICY anon_update_aquecimentos_modelo
    ON public.aquecimentos_modelo FOR UPDATE TO anon USING (true);
DROP POLICY IF EXISTS anon_delete_aquecimentos_modelo
    ON public.aquecimentos_modelo;
CREATE POLICY anon_delete_aquecimentos_modelo
    ON public.aquecimentos_modelo FOR DELETE TO anon USING (false);

GRANT SELECT, INSERT, UPDATE ON
    public.materiais,
    public.aquecimentos_modelo
TO anon;
