-- Schema do Supabase para o app Produção Calçados
-- Execute este SQL no Editor SQL do painel do Supabase.
--
-- O app identifica os operadores apenas pelo nome salvo no aparelho.
-- As policies anon permitem acesso a quem tiver a URL e a chave publicável.

-- ============================================================================
-- TABELA: injetoras
-- ============================================================================
CREATE TABLE IF NOT EXISTS injetoras (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nome TEXT NOT NULL,
    fabricante_modelo TEXT,
    observacoes TEXT,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_injetoras_atualizado_em ON injetoras(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_injetoras_deletado_em ON injetoras(deletado_em);

-- ============================================================================
-- TABELA: modelos_sapato
-- (coluna 'numeracoes' removida; virou a tabela calcados)
-- ============================================================================
CREATE TABLE IF NOT EXISTS modelos_sapato (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nome TEXT NOT NULL,
    codigo TEXT,
    cor TEXT,
    observacoes TEXT,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_modelos_sapato_atualizado_em ON modelos_sapato(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_modelos_sapato_deletado_em ON modelos_sapato(deletado_em);

-- ============================================================================
-- TABELA: calcados (numerações de um modelo, ex: 37, 38, 39)
-- ============================================================================
CREATE TABLE IF NOT EXISTS calcados (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    modelo_id uuid NOT NULL,
    numeracao TEXT NOT NULL,
    peso_gramas numeric,
    observacoes TEXT,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT fk_calcados_modelo FOREIGN KEY (modelo_id) REFERENCES modelos_sapato(id),
    CONSTRAINT uc_calcados_modelo_numeracao UNIQUE (modelo_id, numeracao)
);

CREATE INDEX IF NOT EXISTS idx_calcados_atualizado_em ON calcados(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_calcados_deletado_em ON calcados(deletado_em);
CREATE INDEX IF NOT EXISTS idx_calcados_modelo_id ON calcados(modelo_id);

-- ============================================================================
-- TABELA: injetora_modelos (vínculo injetora <-> modelo)
-- ============================================================================
CREATE TABLE IF NOT EXISTS injetora_modelos (
    injetora_id uuid NOT NULL,
    modelo_id uuid NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT pk_injetora_modelos PRIMARY KEY (injetora_id, modelo_id),
    CONSTRAINT fk_injetora_modelos_injetora FOREIGN KEY (injetora_id) REFERENCES injetoras(id),
    CONSTRAINT fk_injetora_modelos_modelo FOREIGN KEY (modelo_id) REFERENCES modelos_sapato(id)
);

CREATE INDEX IF NOT EXISTS idx_injetora_modelos_injetora ON injetora_modelos(injetora_id);
CREATE INDEX IF NOT EXISTS idx_injetora_modelos_modelo ON injetora_modelos(modelo_id);
CREATE INDEX IF NOT EXISTS idx_injetora_modelos_deletado_em ON injetora_modelos(deletado_em);
CREATE INDEX IF NOT EXISTS idx_injetora_modelos_atualizado_em ON injetora_modelos(atualizado_em);

-- ============================================================================
-- TABELA: parametros (valores por injetora + calçado)
-- Substitui a tabela dosagens.
-- ============================================================================
CREATE TABLE IF NOT EXISTS parametros (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    injetora_id uuid NOT NULL,
    calcado_id uuid NOT NULL,
    dosagem_gramas numeric,
    fluxo numeric,
    pressao numeric,
    tempo_ciclo_segundos integer,
    observacao TEXT,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT fk_parametros_injetora FOREIGN KEY (injetora_id) REFERENCES injetoras(id),
    CONSTRAINT fk_parametros_calcado FOREIGN KEY (calcado_id) REFERENCES calcados(id),
    CONSTRAINT uc_parametros_injetora_calcado UNIQUE (injetora_id, calcado_id)
);

CREATE INDEX IF NOT EXISTS idx_parametros_atualizado_em ON parametros(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_parametros_deletado_em ON parametros(deletado_em);
CREATE INDEX IF NOT EXISTS idx_parametros_injetora_id ON parametros(injetora_id);
CREATE INDEX IF NOT EXISTS idx_parametros_calcado_id ON parametros(calcado_id);

-- ============================================================================
-- TABELA: matriz_qualidade (classificação individual das peças produzidas)
-- ============================================================================
CREATE TABLE IF NOT EXISTS matriz_qualidade (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    injetora_id uuid NOT NULL,
    modelo_id uuid NOT NULL,
    calcado_id uuid NOT NULL,
    classificacao TEXT NOT NULL
        CHECK (classificacao IN ('Aprovada', 'Precisa de ajuste', 'Refugo')),
    descricao TEXT,
    nome_usuario TEXT NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT fk_matriz_injetora FOREIGN KEY (injetora_id) REFERENCES injetoras(id),
    CONSTRAINT fk_matriz_modelo FOREIGN KEY (modelo_id) REFERENCES modelos_sapato(id),
    CONSTRAINT fk_matriz_calcado FOREIGN KEY (calcado_id) REFERENCES calcados(id)
);

CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_atualizado_em
    ON matriz_qualidade(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_injetora
    ON matriz_qualidade(injetora_id);
CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_modelo
    ON matriz_qualidade(modelo_id);
CREATE INDEX IF NOT EXISTS idx_matriz_qualidade_calcado
    ON matriz_qualidade(calcado_id);

-- ============================================================================
-- TABELA: historico
-- (campo 'contexto' adicionado)
-- ============================================================================
CREATE TABLE IF NOT EXISTS historico (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tipo TEXT NOT NULL,
    tabela TEXT NOT NULL,
    registro_id TEXT NOT NULL,
    campo TEXT NOT NULL,
    valor_antigo TEXT,
    valor_novo TEXT,
    contexto TEXT,
    nome_usuario TEXT NOT NULL,
    data_hora bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_historico_atualizado_em ON historico(data_hora);
CREATE INDEX IF NOT EXISTS idx_historico_deletado_em ON historico(deletado_em);
CREATE INDEX IF NOT EXISTS idx_historico_contexto ON historico(contexto);

-- ============================================================================
-- TABELA: configuracao (chave-valor, usada para ultimo_sync etc.)
-- ============================================================================
CREATE TABLE IF NOT EXISTS configuracao (
    chave TEXT PRIMARY KEY,
    valor TEXT
);

-- ============================================================================
-- TABELA: conflitos (registros que divergiram entre local e nuvem)
-- ============================================================================
CREATE TABLE IF NOT EXISTS conflitos (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    tabela TEXT NOT NULL,
    registro_id TEXT NOT NULL,
    valor_local JSONB,
    valor_nuvem JSONB,
    criado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_conflitos_tabela_registro ON conflitos(tabela, registro_id);

-- ============================================================================
-- HABILITAR RLS EM TODAS AS TABELAS
-- ============================================================================
ALTER TABLE injetoras ENABLE ROW LEVEL SECURITY;
ALTER TABLE modelos_sapato ENABLE ROW LEVEL SECURITY;
ALTER TABLE calcados ENABLE ROW LEVEL SECURITY;
ALTER TABLE injetora_modelos ENABLE ROW LEVEL SECURITY;
ALTER TABLE parametros ENABLE ROW LEVEL SECURITY;
ALTER TABLE matriz_qualidade ENABLE ROW LEVEL SECURITY;
ALTER TABLE historico ENABLE ROW LEVEL SECURITY;
ALTER TABLE configuracao ENABLE ROW LEVEL SECURITY;
ALTER TABLE conflitos ENABLE ROW LEVEL SECURITY;

-- ============================================================================
-- POLICIES (acesso compartilhado sem login; adequado apenas para grupo confiável)
-- ============================================================================

-- injetoras
CREATE POLICY "anon_select_injetoras" ON injetoras FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_injetoras" ON injetoras FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_injetoras" ON injetoras FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_injetoras" ON injetoras FOR DELETE TO anon USING (false);

-- modelos_sapato
CREATE POLICY "anon_select_modelos_sapato" ON modelos_sapato FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_modelos_sapato" ON modelos_sapato FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_modelos_sapato" ON modelos_sapato FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_modelos_sapato" ON modelos_sapato FOR DELETE TO anon USING (false);

-- calcados
CREATE POLICY "anon_select_calcados" ON calcados FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_calcados" ON calcados FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_calcados" ON calcados FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_calcados" ON calcados FOR DELETE TO anon USING (false);

-- injetora_modelos
CREATE POLICY "anon_select_injetora_modelos" ON injetora_modelos FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_injetora_modelos" ON injetora_modelos FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_injetora_modelos" ON injetora_modelos FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_injetora_modelos" ON injetora_modelos FOR DELETE TO anon USING (false);

-- parametros
CREATE POLICY "anon_select_parametros" ON parametros FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_parametros" ON parametros FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_parametros" ON parametros FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_parametros" ON parametros FOR DELETE TO anon USING (false);

-- matriz_qualidade
CREATE POLICY "anon_select_matriz_qualidade" ON matriz_qualidade FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_matriz_qualidade" ON matriz_qualidade FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_matriz_qualidade" ON matriz_qualidade FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_matriz_qualidade" ON matriz_qualidade FOR DELETE TO anon USING (false);

-- historico
CREATE POLICY "anon_select_historico" ON historico FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_historico" ON historico FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_historico" ON historico FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_historico" ON historico FOR DELETE TO anon USING (false);

-- configuracao
CREATE POLICY "anon_select_configuracao" ON configuracao FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_configuracao" ON configuracao FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_configuracao" ON configuracao FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_configuracao" ON configuracao FOR DELETE TO anon USING (false);

-- conflitos
CREATE POLICY "anon_select_conflitos" ON conflitos FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_conflitos" ON conflitos FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_conflitos" ON conflitos FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_conflitos" ON conflitos FOR DELETE TO anon USING (false);

GRANT USAGE ON SCHEMA public TO anon;
GRANT SELECT, INSERT, UPDATE ON
    injetoras,
    modelos_sapato,
    calcados,
    injetora_modelos,
    parametros,
    matriz_qualidade,
    historico
TO anon;

-- ============================================================================
-- COMENTÁRIO FINAL
-- ============================================================================
-- Tabelas criadas com RLS; não há login obrigatório no aplicativo.