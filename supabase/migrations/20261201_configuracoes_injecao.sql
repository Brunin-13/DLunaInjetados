CREATE TABLE IF NOT EXISTS public.configuracoes_injecao (
    id TEXT PRIMARY KEY,
    injetora_id uuid NOT NULL REFERENCES public.injetoras(id),
    modelo_id uuid NOT NULL REFERENCES public.modelos_sapato(id),
    resfriamento numeric CHECK (resfriamento IS NULL OR resfriamento > 0),
    temperatura_bico numeric CHECK (temperatura_bico IS NULL OR temperatura_bico > 0),
    zona_1 numeric CHECK (zona_1 IS NULL OR zona_1 > 0),
    zona_2 numeric CHECK (zona_2 IS NULL OR zona_2 > 0),
    zona_3 numeric CHECK (zona_3 IS NULL OR zona_3 > 0),
    fluxo numeric CHECK (fluxo IS NULL OR fluxo > 0),
    pressao numeric CHECK (pressao IS NULL OR pressao > 0),
    dosagem_gramas numeric CHECK (dosagem_gramas IS NULL OR dosagem_gramas > 0),
    peso_gramas numeric CHECK (peso_gramas IS NULL OR peso_gramas > 0),
    descricao TEXT,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT uc_configuracoes_injecao_injetora_modelo
        UNIQUE (injetora_id, modelo_id)
);

CREATE INDEX IF NOT EXISTS idx_configuracoes_injecao_atualizado_em
    ON public.configuracoes_injecao(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_configuracoes_injecao_injetora
    ON public.configuracoes_injecao(injetora_id);

ALTER TABLE public.configuracoes_injecao ENABLE ROW LEVEL SECURITY;

CREATE POLICY "anon_select_configuracoes_injecao"
    ON public.configuracoes_injecao FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_configuracoes_injecao"
    ON public.configuracoes_injecao FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_configuracoes_injecao"
    ON public.configuracoes_injecao FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_configuracoes_injecao"
    ON public.configuracoes_injecao FOR DELETE TO anon USING (false);

GRANT SELECT, INSERT, UPDATE ON public.configuracoes_injecao TO anon;
