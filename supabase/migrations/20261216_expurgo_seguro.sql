-- Expurgo seguro: limpeza dos excluídos e retenção do histórico.
--
-- Esta migration resolve três problemas da rotina antiga:
--   1. o botão "Limpar registros excluídos" apagava em lote direto do
--      aplicativo e abortava inteiro quando encontrava um registro criado por
--      outra conta (o gatilho de autoria barrava o DELETE);
--   2. o expurgo agendado parava na primeira tabela com problema de chave
--      estrangeira, deixando o banco crescer sem ninguém saber;
--   3. o histórico ficava guardado por 5 anos, prazo difícil de justificar
--      para texto livre de mural e ficha técnica.
--
-- O que muda:
--   * `limpar_exclusoes_confirmadas()`: só administrador, apaga na nuvem o que
--     já está excluído, de qualquer autor, e devolve quantos registros saíram;
--   * `expurgar_dados_antigos()`: continua sendo a rotina do cron, agora com
--     tratamento de erro por tabela, contagem e log em `expurgo_log`;
--   * retenção do histórico passa a ser de 24 meses (730 dias);
--   * toda execução deixa rastro em `public.expurgo_log`.
--
-- Por que o gatilho de autoria não bloqueia a rotina: as funções abaixo são
-- SECURITY DEFINER (rodam como dono do banco) e limpam a identidade da
-- requisição antes de apagar (`request.jwt.claims` local à transação). Assim o
-- gatilho enxerga "sem sessão", que já é o caso previsto para manutenção. Um
-- cliente não consegue limpar as claims por conta própria: nenhuma função
-- exposta ao aplicativo permite mexer nesse ajuste.
--
-- Rode depois da 20261208, 20261214, 20261215_dispositivos e
-- 20261215_quem_criou_pode_excluir. Pode rodar mais de uma vez.
--
-- Atenção: se você rodar a 20261215_retencao_dados.sql de novo depois desta,
-- ela volta o histórico para 5 anos. Nesse caso, rode esta migration em
-- seguida para restaurar o prazo de 24 meses.

-- ---------------------------------------------------------------------------
-- 1. Trilha de execução do expurgo
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.expurgo_log (
    id bigserial PRIMARY KEY,
    executado_em timestamptz NOT NULL DEFAULT now(),
    origem text NOT NULL,
    autor uuid,
    tabela text NOT NULL,
    removidos integer NOT NULL DEFAULT 0,
    erro text
);

CREATE INDEX IF NOT EXISTS idx_expurgo_log_data
    ON public.expurgo_log(executado_em DESC);

ALTER TABLE public.expurgo_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.expurgo_log FROM anon, authenticated;
GRANT SELECT ON public.expurgo_log TO authenticated;

DROP POLICY IF EXISTS expurgo_log_admin_select ON public.expurgo_log;
CREATE POLICY expurgo_log_admin_select ON public.expurgo_log
    FOR SELECT TO authenticated USING (public.eh_admin());

-- ---------------------------------------------------------------------------
-- 2. Apaga uma tabela, registra o resultado e nunca derruba o resto
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.expurgar_tabela(
    p_tabela text,
    p_antes bigint,
    p_origem text,
    p_autor uuid
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_qtd integer := 0;
BEGIN
    IF to_regclass('public.' || p_tabela) IS NULL THEN
        RETURN 0;
    END IF;

    BEGIN
        EXECUTE format(
            'DELETE FROM public.%I '
            'WHERE deletado_em IS NOT NULL AND deletado_em < $1',
            p_tabela
        ) USING p_antes;
        GET DIAGNOSTICS v_qtd = ROW_COUNT;
    EXCEPTION WHEN others THEN
        -- Chave estrangeira, permissão ou qualquer outro problema: a tabela
        -- fica como está e o erro vai para o log em vez de sumir no console.
        INSERT INTO public.expurgo_log (origem, autor, tabela, removidos, erro)
        VALUES (p_origem, p_autor, p_tabela, 0, SQLERRM);
        RAISE WARNING 'Expurgo de % falhou: %', p_tabela, SQLERRM;
        RETURN 0;
    END;

    IF v_qtd > 0 THEN
        INSERT INTO public.expurgo_log (origem, autor, tabela, removidos)
        VALUES (p_origem, p_autor, p_tabela, v_qtd);
    END IF;

    RETURN v_qtd;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Rotina comum: recebe os limites e apaga filhas antes das mães
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.executar_expurgo(
    p_excluidos_antes bigint,
    p_historico_antes bigint,
    p_origem text DEFAULT 'manual',
    p_autor uuid DEFAULT NULL
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_total integer := 0;
    v_qtd integer := 0;
    v_tabela text;
    v_tabelas text[] := ARRAY[
        'parametros',
        'matriz_qualidade',
        'calcados',
        'matrizes',
        'materiais',
        'aquecimentos_modelo',
        'configuracoes_injecao',
        'injetora_modelos',
        'observacoes',
        'subcategorias_material',
        'categorias_material',
        'materias_disponiveis',
        'configuracao_geral',
        'modelos_sapato',
        'injetoras'
    ];
BEGIN
    -- Sem identidade: permite apagar registros de qualquer autor. O ajuste é
    -- local à transação e não sobrevive ao fim da chamada. As duas chaves são
    -- limpas porque versões diferentes do Supabase leem uma ou outra.
    PERFORM set_config('request.jwt.claims', '{}', true);
    PERFORM set_config('request.jwt.claim.sub', '', true);

    -- Histórico acima do prazo de guarda. Só roda quando o limite é positivo:
    -- a limpeza manual do aplicativo não mexe no histórico.
    IF p_historico_antes IS NOT NULL AND p_historico_antes > 0 THEN
        BEGIN
            DELETE FROM public.historico
             WHERE data_hora < p_historico_antes;
            GET DIAGNOSTICS v_qtd = ROW_COUNT;
        EXCEPTION WHEN others THEN
            INSERT INTO public.expurgo_log (
                origem, autor, tabela, removidos, erro
            )
            VALUES (p_origem, p_autor, 'historico', 0, SQLERRM);
            v_qtd := 0;
        END;

        IF v_qtd > 0 THEN
            INSERT INTO public.expurgo_log (
                origem, autor, tabela, removidos
            )
            VALUES (p_origem, p_autor, 'historico', v_qtd);
        END IF;
        v_total := v_total + v_qtd;
    END IF;

    FOREACH v_tabela IN ARRAY v_tabelas LOOP
        v_total := v_total + public.expurgar_tabela(
            v_tabela, p_excluidos_antes, p_origem, p_autor
        );
    END LOOP;

    v_total := v_total + public.expurgar_tabela(
        'conflitos', p_excluidos_antes, p_origem, p_autor
    );

    RETURN v_total;
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. Botão "Limpar registros excluídos" do aplicativo
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.limpar_exclusoes_confirmadas()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_agora bigint := (extract(epoch FROM now()) * 1000)::bigint;
BEGIN
    IF v_uid IS NULL OR NOT public.tem_acesso() THEN
        RAISE EXCEPTION 'Entre na fábrica antes de limpar registros.'
            USING ERRCODE = '28000';
    END IF;

    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION
            'Só o administrador pode apagar registros definitivamente.'
            USING ERRCODE = '42501';
    END IF;

    RETURN public.executar_expurgo(v_agora + 1, 0, 'app', v_uid);
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Retenção agendada
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.expurgar_dados_antigos()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_agora bigint := (extract(epoch FROM now()) * 1000)::bigint;
    -- 24 meses. Se a fábrica precisar de outro prazo, mude só esta linha.
    v_historico bigint := v_agora - (730::bigint * 24 * 60 * 60 * 1000);
    v_excluidos bigint := v_agora - (30::bigint * 24 * 60 * 60 * 1000);
BEGIN
    PERFORM public.executar_expurgo(
        v_excluidos, v_historico, 'agendado', NULL
    );
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. Permissões: só o aplicativo chama a limpeza; as rotinas internas ficam
--    fechadas para não virarem atalho de exclusão em massa.
-- ---------------------------------------------------------------------------
REVOKE EXECUTE ON FUNCTION public.expurgar_tabela(text, bigint, text, uuid)
    FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.executar_expurgo(bigint, bigint, text, uuid)
    FROM anon, authenticated, public;
REVOKE EXECUTE ON FUNCTION public.expurgar_dados_antigos()
    FROM anon, authenticated, public;

REVOKE EXECUTE ON FUNCTION public.limpar_exclusoes_confirmadas()
    FROM anon, public;
GRANT EXECUTE ON FUNCTION public.limpar_exclusoes_confirmadas()
    TO authenticated;

-- Agendamento: a 20261215_retencao_dados.sql já criou o job `dluna_expurgo`.
-- Se o pg_cron não estiver habilitado, rode de vez em quando:
--   SELECT public.expurgar_dados_antigos();

-- Conferência:
-- SELECT tabela, removidos, erro, executado_em
--   FROM public.expurgo_log ORDER BY executado_em DESC LIMIT 20;
-- SELECT count(*) FROM public.historico
--  WHERE data_hora < (extract(epoch FROM now()) * 1000 - 730::bigint * 86400000);
