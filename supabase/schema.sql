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