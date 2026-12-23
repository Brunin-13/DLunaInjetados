-- Endurecimento de dados (validação no banco) sem quebrar dados existentes.
-- Usa CHECK NOT VALID quando possível para não falhar em linhas antigas.
-- Pode rodar mais de uma vez.

DO $$
BEGIN
    -- injetora_modelos: valores numéricos não negativos quando preenchidos
    IF to_regclass('public.injetora_modelos') IS NOT NULL THEN
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'injetora_modelos_dosagem_nn') THEN
            ALTER TABLE public.injetora_modelos
                ADD CONSTRAINT injetora_modelos_dosagem_nn
                CHECK (dosagem_gramas IS NULL OR dosagem_gramas >= 0) NOT VALID;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'injetora_modelos_fluxo_nn') THEN
            ALTER TABLE public.injetora_modelos
                ADD CONSTRAINT injetora_modelos_fluxo_nn
                CHECK (fluxo IS NULL OR fluxo >= 0) NOT VALID;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'injetora_modelos_pressao_nn') THEN
            ALTER TABLE public.injetora_modelos
                ADD CONSTRAINT injetora_modelos_pressao_nn
                CHECK (pressao IS NULL OR pressao >= 0) NOT VALID;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'injetora_modelos_tempo_nn') THEN
            ALTER TABLE public.injetora_modelos
                ADD CONSTRAINT injetora_modelos_tempo_nn
                CHECK (tempo_ciclo_segundos IS NULL OR tempo_ciclo_segundos >= 0) NOT VALID;
        END IF;
    END IF;

    -- calcados: peso não negativo
    IF to_regclass('public.calcados') IS NOT NULL THEN
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'calcados_peso_nn') THEN
            ALTER TABLE public.calcados
                ADD CONSTRAINT calcados_peso_nn
                CHECK (peso_gramas IS NULL OR peso_gramas >= 0) NOT VALID;
        END IF;
    END IF;

    -- materiais: densidade/volume/peso não negativos
    IF to_regclass('public.materiais') IS NOT NULL THEN
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'materiais_densidade_nn') THEN
            ALTER TABLE public.materiais
                ADD CONSTRAINT materiais_densidade_nn
                CHECK (densidade IS NULL OR densidade >= 0) NOT VALID;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'materiais_volume_nn') THEN
            ALTER TABLE public.materiais
                ADD CONSTRAINT materiais_volume_nn
                CHECK (volume_cm3 IS NULL OR volume_cm3 >= 0) NOT VALID;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'materiais_peso_nn') THEN
            ALTER TABLE public.materiais
                ADD CONSTRAINT materiais_peso_nn
                CHECK (peso_gramas IS NULL OR peso_gramas >= 0) NOT VALID;
        END IF;
    END IF;

    -- observacoes: limites de tamanho para evitar payloads abusivos
    IF to_regclass('public.observacoes') IS NOT NULL THEN
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'observacoes_titulo_len') THEN
            ALTER TABLE public.observacoes
                ADD CONSTRAINT observacoes_titulo_len
                CHECK (length(coalesce(titulo, '')) <= 200) NOT VALID;
        END IF;
        IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'observacoes_texto_len') THEN
            ALTER TABLE public.observacoes
                ADD CONSTRAINT observacoes_texto_len
                CHECK (length(coalesce(texto, '')) <= 10000) NOT VALID;
        END IF;
    END IF;
END $$;
