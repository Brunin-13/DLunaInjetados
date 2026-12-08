-- ============================================================
-- DLuna Calcados - instalacao completa do banco (Supabase)
-- Cole TODO este arquivo no SQL Editor do projeto novo.
-- Pode rodar mais de uma vez: nao apaga dados.
-- ============================================================

-- ============================================================
-- supabase/schema.sql
-- ============================================================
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
    pares_por_hora TEXT,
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
-- TABELA: materiais (composição por modelo de calçado)
-- ============================================================================
CREATE TABLE IF NOT EXISTS materiais (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    modelo_id uuid NOT NULL,
    titulo TEXT NOT NULL,
    numeracao TEXT,
    densidade_g_cm3 numeric NOT NULL CHECK (densidade_g_cm3 > 0),
    volume_cm3 numeric NOT NULL CHECK (volume_cm3 > 0),
    peso_gramas numeric NOT NULL CHECK (peso_gramas > 0),
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT fk_materiais_modelo FOREIGN KEY (modelo_id) REFERENCES modelos_sapato(id)
);

CREATE INDEX IF NOT EXISTS idx_materiais_atualizado_em ON materiais(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_materiais_modelo_id ON materiais(modelo_id);
CREATE INDEX IF NOT EXISTS idx_materiais_deletado_em ON materiais(deletado_em);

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
-- TABELA: aquecimentos_modelo (temperatura por injetora + modelo, sem numeração)
-- ============================================================================
CREATE TABLE IF NOT EXISTS aquecimentos_modelo (
    id TEXT PRIMARY KEY,
    injetora_id uuid NOT NULL,
    modelo_id uuid NOT NULL,
    aquecimento numeric NOT NULL CHECK (aquecimento > 0),
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT uc_aquecimentos_modelo_injetora_modelo
        UNIQUE (injetora_id, modelo_id),
    CONSTRAINT fk_aquecimentos_modelo_injetora
        FOREIGN KEY (injetora_id) REFERENCES injetoras(id),
    CONSTRAINT fk_aquecimentos_modelo_modelo
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato(id)
);

CREATE INDEX IF NOT EXISTS idx_aquecimentos_modelo_atualizado_em
    ON aquecimentos_modelo(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_aquecimentos_modelo_injetora
    ON aquecimentos_modelo(injetora_id);

-- ============================================================================
-- TABELA: configuracoes_injecao (parâmetros por injetora + modelo)
-- ============================================================================
CREATE TABLE IF NOT EXISTS configuracoes_injecao (
    id TEXT PRIMARY KEY,
    injetora_id uuid NOT NULL,
    modelo_id uuid NOT NULL,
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
        UNIQUE (injetora_id, modelo_id),
    CONSTRAINT fk_configuracoes_injecao_injetora
        FOREIGN KEY (injetora_id) REFERENCES injetoras(id),
    CONSTRAINT fk_configuracoes_injecao_modelo
        FOREIGN KEY (modelo_id) REFERENCES modelos_sapato(id)
);

CREATE INDEX IF NOT EXISTS idx_configuracoes_injecao_atualizado_em
    ON configuracoes_injecao(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_configuracoes_injecao_injetora
    ON configuracoes_injecao(injetora_id);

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
    bico numeric CHECK (bico IS NULL OR bico > 0),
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
-- TABELA: matrizes (moldes de um modelo; cada um guarda o bico em mm)
-- ============================================================================
CREATE TABLE IF NOT EXISTS matrizes (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    modelo_id uuid NOT NULL,
    nome TEXT NOT NULL,
    bico_mm numeric NOT NULL CHECK (bico_mm > 0),
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    CONSTRAINT fk_matrizes_modelo FOREIGN KEY (modelo_id) REFERENCES modelos_sapato(id)
);

CREATE INDEX IF NOT EXISTS idx_matrizes_atualizado_em ON matrizes(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_matrizes_modelo_id ON matrizes(modelo_id);
CREATE INDEX IF NOT EXISTS idx_matrizes_deletado_em ON matrizes(deletado_em);

-- ============================================================================
-- TABELA: observacoes (mural de recados da equipe)
-- ============================================================================
CREATE TABLE IF NOT EXISTS observacoes (
    id text PRIMARY KEY,
    texto text NOT NULL,
    tag text NOT NULL,
    nome_usuario text NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint,
    fixado integer NOT NULL DEFAULT 0,
    concluido integer NOT NULL DEFAULT 0,
    cor text,
    votos_positivos integer NOT NULL DEFAULT 0,
    votos_negativos integer NOT NULL DEFAULT 0,
    votos_usuarios text NOT NULL DEFAULT '{}',
    comentarios text NOT NULL DEFAULT '[]'
);

CREATE INDEX IF NOT EXISTS idx_observacoes_atualizado_em
    ON observacoes(atualizado_em);
CREATE INDEX IF NOT EXISTS idx_observacoes_tag ON observacoes(tag);

-- Recalcula os contadores a partir do mapa de votos por usuário.
CREATE OR REPLACE FUNCTION recalcular_votos_observacao()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    positivos integer := 0;
    negativos integer := 0;
BEGIN
    BEGIN
        SELECT
            COUNT(*) FILTER (WHERE v.valor = 1),
            COUNT(*) FILTER (WHERE v.valor = -1)
        INTO positivos, negativos
        FROM (
            SELECT (value)::int AS valor
            FROM jsonb_each_text(
                COALESCE(NULLIF(NEW.votos_usuarios, ''), '{}')::jsonb
            )
        ) AS v;
    EXCEPTION WHEN others THEN
        positivos := 0;
        negativos := 0;
    END;

    NEW.votos_positivos := positivos;
    NEW.votos_negativos := negativos;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_recalcular_votos_observacao ON observacoes;
CREATE TRIGGER trg_recalcular_votos_observacao
BEFORE INSERT OR UPDATE OF votos_usuarios ON observacoes
FOR EACH ROW
EXECUTE FUNCTION recalcular_votos_observacao();

-- ============================================================================
-- TABELAS: categorias_material / subcategorias_material / materias_disponiveis
-- Categorias agrupam matérias com o percentual de cada uma na composição.
-- ============================================================================
CREATE TABLE IF NOT EXISTS categorias_material (
    id text PRIMARY KEY,
    nome text NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_categorias_material_atualizado_em
    ON categorias_material(atualizado_em);

CREATE TABLE IF NOT EXISTS subcategorias_material (
    id text PRIMARY KEY,
    categoria_id text NOT NULL REFERENCES categorias_material(id),
    nome text NOT NULL,
    percentual double precision,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_subcategorias_material_categoria
    ON subcategorias_material(categoria_id);
CREATE INDEX IF NOT EXISTS idx_subcategorias_material_atualizado_em
    ON subcategorias_material(atualizado_em);

CREATE TABLE IF NOT EXISTS materias_disponiveis (
    id text PRIMARY KEY,
    nome text NOT NULL,
    observacao text,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_materias_disponiveis_atualizado_em
    ON materias_disponiveis(atualizado_em);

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
-- TABELA: configuracao_geral (ficha única de parâmetros personalizados)
-- ============================================================================
CREATE TABLE IF NOT EXISTS configuracao_geral (
    id TEXT PRIMARY KEY,
    itens_json TEXT NOT NULL,
    criado_em bigint NOT NULL,
    atualizado_em bigint NOT NULL,
    deletado_em bigint
);

CREATE INDEX IF NOT EXISTS idx_configuracao_geral_atualizado_em
    ON configuracao_geral(atualizado_em);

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
ALTER TABLE materiais ENABLE ROW LEVEL SECURITY;
ALTER TABLE calcados ENABLE ROW LEVEL SECURITY;
ALTER TABLE injetora_modelos ENABLE ROW LEVEL SECURITY;
ALTER TABLE aquecimentos_modelo ENABLE ROW LEVEL SECURITY;
ALTER TABLE configuracoes_injecao ENABLE ROW LEVEL SECURITY;
ALTER TABLE parametros ENABLE ROW LEVEL SECURITY;
ALTER TABLE matriz_qualidade ENABLE ROW LEVEL SECURITY;
ALTER TABLE matrizes ENABLE ROW LEVEL SECURITY;
ALTER TABLE observacoes ENABLE ROW LEVEL SECURITY;
ALTER TABLE categorias_material ENABLE ROW LEVEL SECURITY;
ALTER TABLE subcategorias_material ENABLE ROW LEVEL SECURITY;
ALTER TABLE materias_disponiveis ENABLE ROW LEVEL SECURITY;
ALTER TABLE historico ENABLE ROW LEVEL SECURITY;
ALTER TABLE configuracao ENABLE ROW LEVEL SECURITY;
ALTER TABLE configuracao_geral ENABLE ROW LEVEL SECURITY;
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

-- materiais
CREATE POLICY "anon_select_materiais" ON materiais FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_materiais" ON materiais FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_materiais" ON materiais FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_materiais" ON materiais FOR DELETE TO anon USING (false);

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

-- aquecimentos_modelo
CREATE POLICY "anon_select_aquecimentos_modelo" ON aquecimentos_modelo FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_aquecimentos_modelo" ON aquecimentos_modelo FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_aquecimentos_modelo" ON aquecimentos_modelo FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_aquecimentos_modelo" ON aquecimentos_modelo FOR DELETE TO anon USING (false);

-- configuracoes_injecao
CREATE POLICY "anon_select_configuracoes_injecao" ON configuracoes_injecao FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_configuracoes_injecao" ON configuracoes_injecao FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_configuracoes_injecao" ON configuracoes_injecao FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_configuracoes_injecao" ON configuracoes_injecao FOR DELETE TO anon USING (false);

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

-- matrizes
CREATE POLICY "anon_select_matrizes" ON matrizes FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_matrizes" ON matrizes FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_matrizes" ON matrizes FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_matrizes" ON matrizes FOR DELETE TO anon USING (false);

-- observacoes
CREATE POLICY "anon_select_observacoes" ON observacoes FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_observacoes" ON observacoes FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_observacoes" ON observacoes FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_observacoes" ON observacoes FOR DELETE TO anon USING (false);

-- categorias_material
CREATE POLICY "anon_select_categorias_material" ON categorias_material FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_categorias_material" ON categorias_material FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_categorias_material" ON categorias_material FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_categorias_material" ON categorias_material FOR DELETE TO anon USING (false);

-- subcategorias_material
CREATE POLICY "anon_select_subcategorias_material" ON subcategorias_material FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_subcategorias_material" ON subcategorias_material FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_subcategorias_material" ON subcategorias_material FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_subcategorias_material" ON subcategorias_material FOR DELETE TO anon USING (false);

-- materias_disponiveis
CREATE POLICY "anon_select_materias_disponiveis" ON materias_disponiveis FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_materias_disponiveis" ON materias_disponiveis FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_materias_disponiveis" ON materias_disponiveis FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_materias_disponiveis" ON materias_disponiveis FOR DELETE TO anon USING (false);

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

-- configuracao_geral
CREATE POLICY "anon_select_configuracao_geral" ON configuracao_geral FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_configuracao_geral" ON configuracao_geral FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_configuracao_geral" ON configuracao_geral FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_configuracao_geral" ON configuracao_geral FOR DELETE TO anon USING (false);

-- conflitos
CREATE POLICY "anon_select_conflitos" ON conflitos FOR SELECT TO anon USING (true);
CREATE POLICY "anon_insert_conflitos" ON conflitos FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "anon_update_conflitos" ON conflitos FOR UPDATE TO anon USING (true);
CREATE POLICY "anon_delete_conflitos" ON conflitos FOR DELETE TO anon USING (false);

GRANT USAGE ON SCHEMA public TO anon;
GRANT SELECT, INSERT, UPDATE ON
    injetoras,
    modelos_sapato,
    materiais,
    calcados,
    injetora_modelos,
    aquecimentos_modelo,
    configuracoes_injecao,
    parametros,
    matriz_qualidade,
    matrizes,
    observacoes,
    categorias_material,
    subcategorias_material,
    materias_disponiveis,
    historico,
    configuracao_geral
TO anon;

-- ============================================================================
-- TEMPO REAL
-- ============================================================================
-- Permite que os outros aparelhos recebam as alterações quase na hora.
-- Se o projeto já existia, execute também
-- supabase/migrations/20261203_sync_tempo_real.sql.
DO $$
DECLARE
    tabela text;
    tabelas text[] := ARRAY[
        'injetoras',
        'modelos_sapato',
        'calcados',
        'injetora_modelos',
        'parametros',
        'materiais',
        'aquecimentos_modelo',
        'configuracoes_injecao',
        'configuracao_geral',
        'matriz_qualidade',
        'matrizes',
        'observacoes',
        'categorias_material',
        'subcategorias_material',
        'materias_disponiveis'
    ];
BEGIN
    FOREACH tabela IN ARRAY tabelas LOOP
        EXECUTE format(
            'ALTER TABLE public.%I REPLICA IDENTITY FULL',
            tabela
        );
        IF NOT EXISTS (
            SELECT 1
            FROM pg_publication_tables
            WHERE pubname = 'supabase_realtime'
              AND schemaname = 'public'
              AND tablename = tabela
        ) THEN
            EXECUTE format(
                'ALTER PUBLICATION supabase_realtime ADD TABLE public.%I',
                tabela
            );
        END IF;
    END LOOP;
END $$;

-- ============================================================================
-- COMENTÁRIO FINAL
-- ============================================================================
-- Tabelas criadas com RLS; não há login obrigatório no aplicativo.

-- ============================================================================
-- EXCLUSÃO DEFINITIVA (ver migration 20261203_exclusao_definitiva.sql)
-- ============================================================================
-- O app envia o aviso de exclusão (deletado_em) para os outros aparelhos e,
-- depois do prazo de segurança, apaga o registro de vez. Para isso o papel
-- `anon` precisa de DELETE nestas tabelas.
GRANT DELETE ON
    public.injetoras,
    public.modelos_sapato,
    public.materiais,
    public.calcados,
    public.injetora_modelos,
    public.aquecimentos_modelo,
    public.configuracoes_injecao,
    public.parametros,
    public.matriz_qualidade,
    public.matrizes,
    public.observacoes,
    public.categorias_material,
    public.subcategorias_material,
    public.materias_disponiveis,
    public.configuracao_geral
TO anon;

DROP POLICY IF EXISTS "anon_delete_injetoras" ON public.injetoras;
CREATE POLICY "anon_delete_injetoras"
    ON public.injetoras FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_modelos_sapato" ON public.modelos_sapato;
CREATE POLICY "anon_delete_modelos_sapato"
    ON public.modelos_sapato FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_materiais" ON public.materiais;
CREATE POLICY "anon_delete_materiais"
    ON public.materiais FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_calcados" ON public.calcados;
CREATE POLICY "anon_delete_calcados"
    ON public.calcados FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_injetora_modelos" ON public.injetora_modelos;
CREATE POLICY "anon_delete_injetora_modelos"
    ON public.injetora_modelos FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_aquecimentos_modelo" ON public.aquecimentos_modelo;
CREATE POLICY "anon_delete_aquecimentos_modelo"
    ON public.aquecimentos_modelo FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_configuracoes_injecao" ON public.configuracoes_injecao;
CREATE POLICY "anon_delete_configuracoes_injecao"
    ON public.configuracoes_injecao FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_parametros" ON public.parametros;
CREATE POLICY "anon_delete_parametros"
    ON public.parametros FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_matriz_qualidade" ON public.matriz_qualidade;
CREATE POLICY "anon_delete_matriz_qualidade"
    ON public.matriz_qualidade FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_matrizes" ON public.matrizes;
CREATE POLICY "anon_delete_matrizes"
    ON public.matrizes FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_observacoes" ON public.observacoes;
CREATE POLICY "anon_delete_observacoes"
    ON public.observacoes FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_categorias_material" ON public.categorias_material;
CREATE POLICY "anon_delete_categorias_material"
    ON public.categorias_material FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_subcategorias_material" ON public.subcategorias_material;
CREATE POLICY "anon_delete_subcategorias_material"
    ON public.subcategorias_material FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_materias_disponiveis" ON public.materias_disponiveis;
CREATE POLICY "anon_delete_materias_disponiveis"
    ON public.materias_disponiveis FOR DELETE TO anon USING (true);
DROP POLICY IF EXISTS "anon_delete_configuracao_geral" ON public.configuracao_geral;
CREATE POLICY "anon_delete_configuracao_geral"
    ON public.configuracao_geral FOR DELETE TO anon USING (true);

-- ============================================================
-- supabase/migrations/20261207_perfis_nomes.sql
-- ============================================================
-- Perfis: nome de exibição de cada conta.
--
-- O app usa o nome daqui para carimbar anotações, votos e registros. O e-mail
-- do login continua sendo o identificador da conta, mas o nome mostrado é o
-- campo `nome` desta tabela.
--
-- Para trocar um nome, use o SQL Editor:
--   SELECT p.id, u.email, p.nome
--     FROM public.perfis p
--     JOIN auth.users u ON u.id = p.id
--    ORDER BY p.nome;
--
--   UPDATE public.perfis SET nome = 'Bruno' WHERE id = '<id-do-usuario>';

CREATE TABLE IF NOT EXISTS public.perfis (
    id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    nome text NOT NULL DEFAULT '',
    criado_em timestamptz NOT NULL DEFAULT now(),
    atualizado_em timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.perfis ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE ON public.perfis TO authenticated;

DROP POLICY IF EXISTS perfis_select ON public.perfis;
CREATE POLICY perfis_select ON public.perfis
    FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS perfis_insert ON public.perfis;
CREATE POLICY perfis_insert ON public.perfis
    FOR INSERT TO authenticated WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS perfis_update ON public.perfis;
CREATE POLICY perfis_update ON public.perfis
    FOR UPDATE TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

-- Mantém a data de atualização em dia, inclusive nas edições feitas por SQL.
CREATE OR REPLACE FUNCTION public.atualizar_perfil_timestamp()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.atualizado_em := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_atualizar_perfil_timestamp ON public.perfis;
CREATE TRIGGER trg_atualizar_perfil_timestamp
BEFORE UPDATE ON public.perfis
FOR EACH ROW
EXECUTE FUNCTION public.atualizar_perfil_timestamp();

-- Cria o perfil assim que uma conta é registrada. Usa o nome enviado no
-- cadastro (`raw_user_meta_data.nome`); se não vier, cai no prefixo do e-mail,
-- que o administrador pode corrigir depois na tabela.
CREATE OR REPLACE FUNCTION public.criar_perfil_para_novo_usuario()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.perfis (id, nome)
    VALUES (
        NEW.id,
        COALESCE(
            NULLIF(trim(NEW.raw_user_meta_data ->> 'nome'), ''),
            split_part(COALESCE(NEW.email, ''), '@', 1)
        )
    )
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_criar_perfil_novo_usuario ON auth.users;
CREATE TRIGGER trg_criar_perfil_novo_usuario
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.criar_perfil_para_novo_usuario();

-- Contas que já existiam ganham um perfil com o prefixo do e-mail.
INSERT INTO public.perfis (id, nome)
SELECT u.id, split_part(COALESCE(u.email, ''), '@', 1)
  FROM auth.users u
ON CONFLICT (id) DO NOTHING;


-- ============================================================
-- supabase/migrations/20261208_fabrica_acesso.sql
-- ============================================================
-- Fabrica com codigo de acesso (ID da fabrica) + RLS por membro.
--
-- Modelo: UM banco Supabase = UMA fabrica.
--   * Toda pessoa com conta e com o codigo da fabrica vira "membro".
--   * Ninguem sem ser membro le ou grava dados, nem usando a chave publica
--     direto na API. A trava fica no banco, nao no aplicativo.
--
-- Como usar:
--   1. Rode esta migration no SQL Editor do projeto.
--   2. Veja o codigo gerado:
--        SELECT nome, codigo FROM public.fabricas;
--   3. Para escolher um codigo seu (ex.: Dluna242006$):
--        UPDATE public.fabricas SET codigo = 'Dluna242006$';
--
-- Pode rodar mais de uma vez sem perder dados.

-- ---------------------------------------------------------------------------
-- 1. Tabelas de fabrica e de membros
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.fabricas (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    nome text NOT NULL DEFAULT 'Minha fábrica',
    codigo text NOT NULL UNIQUE,
    criado_em timestamptz NOT NULL DEFAULT now(),
    atualizado_em timestamptz
);

-- Uma fabrica por banco: o indice unico em (true) impede uma segunda linha.
CREATE UNIQUE INDEX IF NOT EXISTS fabricas_uma_por_banco
    ON public.fabricas ((true));

CREATE TABLE IF NOT EXISTS public.membros (
    user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    fabrica_id uuid NOT NULL REFERENCES public.fabricas(id) ON DELETE CASCADE,
    papel text NOT NULL DEFAULT 'operador'
        CHECK (papel IN ('admin', 'operador')),
    criado_em timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS membros_fabrica_idx ON public.membros (fabrica_id);

-- Codigo aleatorio de 12 caracteres, sem letras/numeros faceis de confundir.
CREATE OR REPLACE FUNCTION public.gerar_codigo_fabrica()
RETURNS text
LANGUAGE sql
VOLATILE
AS $$
    SELECT string_agg(
        substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
               (floor(random() * 32) + 1)::int, 1),
        ''
    )
    FROM generate_series(1, 12);
$$;

-- Cria a fabrica do banco atual se ainda nao existir.
INSERT INTO public.fabricas (nome, codigo)
SELECT 'Fábrica principal', public.gerar_codigo_fabrica()
WHERE NOT EXISTS (SELECT 1 FROM public.fabricas);

-- Contas que ja existiam passam a ser membros (a mais antiga vira admin),
-- para o aplicativo continuar funcionando depois desta migration.
INSERT INTO public.membros (user_id, fabrica_id, papel)
SELECT
    u.id,
    (SELECT id FROM public.fabricas ORDER BY criado_em LIMIT 1),
    CASE WHEN row_number() OVER (ORDER BY u.created_at) = 1
         THEN 'admin' ELSE 'operador' END
FROM auth.users u
ON CONFLICT (user_id) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 2. Funcoes de acesso
-- ---------------------------------------------------------------------------

-- Versao do schema: o aplicativo usa para conferir se o SQL foi aplicado.
CREATE OR REPLACE FUNCTION public.versao_fabrica()
RETURNS text
LANGUAGE sql
STABLE
AS $$ SELECT '20261208'::text $$;

-- O usuario logado e membro da fabrica?
CREATE OR REPLACE FUNCTION public.tem_acesso()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.membros WHERE user_id = auth.uid()
    );
$$;

CREATE OR REPLACE FUNCTION public.sou_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.membros
        WHERE user_id = auth.uid() AND papel = 'admin'
    );
$$;

-- Entra na fabrica com o codigo (ID). A primeira pessoa vira admin.
CREATE OR REPLACE FUNCTION public.entrar_fabrica(p_codigo text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_fabrica public.fabricas;
    v_uid uuid := auth.uid();
    v_papel text;
    v_ja_tem_membro boolean;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Faça login antes de entrar na fábrica.'
            USING ERRCODE = '28000';
    END IF;

    IF p_codigo IS NULL OR btrim(p_codigo) = '' THEN
        RAISE EXCEPTION 'Informe o ID da fábrica.' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO v_fabrica
    FROM public.fabricas
    WHERE upper(codigo) = upper(btrim(p_codigo))
    LIMIT 1;

    IF v_fabrica.id IS NULL THEN
        RAISE EXCEPTION 'ID da fábrica inválido.' USING ERRCODE = '28P01';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.membros WHERE fabrica_id = v_fabrica.id
    ) INTO v_ja_tem_membro;

    v_papel := CASE WHEN v_ja_tem_membro THEN 'operador' ELSE 'admin' END;

    INSERT INTO public.membros (user_id, fabrica_id, papel)
    VALUES (v_uid, v_fabrica.id, v_papel)
    ON CONFLICT (user_id) DO UPDATE
        SET fabrica_id = excluded.fabrica_id
    RETURNING papel INTO v_papel;

    RETURN jsonb_build_object(
        'fabrica_id', v_fabrica.id,
        'nome', v_fabrica.nome,
        'papel', v_papel
    );
END;
$$;

-- Sai da fabrica neste aparelho/conta.
CREATE OR REPLACE FUNCTION public.sair_fabrica()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN;
    END IF;
    DELETE FROM public.membros WHERE user_id = auth.uid();
END;
$$;

-- Dados da fabrica do usuario logado (nome + papel). Nao expoe o codigo.
CREATE OR REPLACE FUNCTION public.minha_fabrica()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT jsonb_build_object(
        'nome', f.nome,
        'papel', m.papel
    )
    FROM public.membros m
    JOIN public.fabricas f ON f.id = m.fabrica_id
    WHERE m.user_id = auth.uid();
$$;

GRANT EXECUTE ON FUNCTION public.versao_fabrica() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.entrar_fabrica(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sair_fabrica() TO authenticated;
GRANT EXECUTE ON FUNCTION public.minha_fabrica() TO authenticated;
GRANT EXECUTE ON FUNCTION public.tem_acesso() TO authenticated;
GRANT EXECUTE ON FUNCTION public.sou_admin() TO authenticated;

REVOKE EXECUTE ON FUNCTION public.entrar_fabrica(text) FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.sair_fabrica() FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.minha_fabrica() FROM anon, public;

-- ---------------------------------------------------------------------------
-- 3. RLS das tabelas de dados: so membros da fabrica
-- ---------------------------------------------------------------------------

DO $$
DECLARE
    tabela text;
    politica record;
    tabelas text[] := ARRAY[
        'injetoras',
        'modelos_sapato',
        'materiais',
        'calcados',
        'injetora_modelos',
        'aquecimentos_modelo',
        'configuracoes_injecao',
        'parametros',
        'matriz_qualidade',
        'matrizes',
        'observacoes',
        'categorias_material',
        'subcategorias_material',
        'materias_disponiveis',
        'historico',
        'configuracao',
        'configuracao_geral',
        'conflitos'
    ];
BEGIN
    FOREACH tabela IN ARRAY tabelas LOOP
        IF to_regclass('public.' || tabela) IS NULL THEN
            CONTINUE;
        END IF;

        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tabela);

        -- Tira o acesso anonimo (chave publica sem login).
        EXECUTE format('REVOKE ALL ON public.%I FROM anon', tabela);
        EXECUTE format(
            'GRANT SELECT, INSERT, UPDATE, DELETE ON public.%I TO authenticated',
            tabela
        );

        -- Remove TODAS as policies antigas: como sao permissivas, uma
        -- `USING (true)` esquecida anularia a trava nova.
        FOR politica IN
            SELECT policyname
            FROM pg_policies
            WHERE schemaname = 'public' AND tablename = tabela
        LOOP
            EXECUTE format(
                'DROP POLICY %I ON public.%I', politica.policyname, tabela
            );
        END LOOP;

        EXECUTE format(
            'CREATE POLICY %I ON public.%I FOR ALL TO authenticated '
            'USING (public.tem_acesso()) WITH CHECK (public.tem_acesso())',
            'acesso_fabrica_' || tabela, tabela
        );
    END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- 4. RLS das tabelas de controle
-- ---------------------------------------------------------------------------

ALTER TABLE public.fabricas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membros ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.fabricas FROM anon;
REVOKE ALL ON public.membros FROM anon;

-- Membro ve a propria fabrica; ninguem escreve direto (so pelas funcoes).
GRANT SELECT ON public.fabricas TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.fabricas FROM authenticated;

-- Cada pessoa ve so a propria linha de membro.
GRANT SELECT ON public.membros TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.membros FROM authenticated;

DROP POLICY IF EXISTS fabricas_membros_select ON public.fabricas;
CREATE POLICY fabricas_membros_select ON public.fabricas
    FOR SELECT TO authenticated USING (public.tem_acesso());

DROP POLICY IF EXISTS membros_proprio_select ON public.membros;
CREATE POLICY membros_proprio_select ON public.membros
    FOR SELECT TO authenticated USING (user_id = auth.uid());

-- Perfis: cada um le/escreve o proprio nome; membros leem os nomes da equipe.
ALTER TABLE public.perfis ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.perfis FROM anon;
GRANT SELECT, INSERT, UPDATE ON public.perfis TO authenticated;

DROP POLICY IF EXISTS perfis_select ON public.perfis;
CREATE POLICY perfis_select ON public.perfis
    FOR SELECT TO authenticated
    USING (id = auth.uid() OR public.tem_acesso());

DROP POLICY IF EXISTS perfis_insert ON public.perfis;
CREATE POLICY perfis_insert ON public.perfis
    FOR INSERT TO authenticated WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS perfis_update ON public.perfis;
CREATE POLICY perfis_update ON public.perfis
    FOR UPDATE TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

-- ---------------------------------------------------------------------------
-- 5. Conferencia rapida (deve mostrar o codigo da fabrica)
-- ---------------------------------------------------------------------------
-- SELECT nome, codigo FROM public.fabricas;


