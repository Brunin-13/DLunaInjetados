-- Retenção no servidor: histórico por 5 anos e exclusões confirmadas por 30
-- dias. É a rotina que impede o banco de crescer para sempre, sem apagar o que
-- ainda está em uso.
--
-- A função pode ser chamada manualmente:
--   SELECT public.expurgar_dados_antigos();
--
-- Se o projeto tiver pg_cron habilitado, o bloco no fim agenda a execução
-- diária às 03:20 (horário do servidor). Sem pg_cron, rode o comando acima
-- periodicamente ou configure o agendador no painel do Supabase.

CREATE OR REPLACE FUNCTION public.expurgar_dados_antigos()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    -- Os carimbos do app são bigint em milissegundos.
    v_agora bigint := (extract(epoch FROM now()) * 1000)::bigint;
    v_historico bigint := v_agora - (5::bigint * 365 * 24 * 60 * 60 * 1000);
    v_excluidos bigint := v_agora - (30::bigint * 24 * 60 * 60 * 1000);
    tabela text;
    tabelas text[] := ARRAY[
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
    -- Histórico acima do prazo legal/operacional de guarda.
    DELETE FROM public.historico WHERE data_hora < v_historico;

    -- Registros com exclusão confirmada (soft delete) há mais de 30 dias.
    FOREACH tabela IN ARRAY tabelas LOOP
        IF to_regclass('public.' || tabela) IS NOT NULL THEN
            EXECUTE format(
                'DELETE FROM public.%I '
                'WHERE deletado_em IS NOT NULL AND deletado_em < $1',
                tabela
            ) USING v_excluidos;
        END IF;
    END LOOP;

    DELETE FROM public.conflitos
     WHERE deletado_em IS NOT NULL AND deletado_em < v_excluidos;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.expurgar_dados_antigos()
    FROM anon, authenticated, public;

-- Agendamento opcional. Se pg_cron não estiver instalado, apenas avisa.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
        IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'dluna_expurgo') THEN
            PERFORM cron.unschedule('dluna_expurgo');
        END IF;
        PERFORM cron.schedule(
            'dluna_expurgo',
            '20 3 * * *',
            'SELECT public.expurgar_dados_antigos()'
        );
    ELSE
        RAISE NOTICE
            'pg_cron não instalado. Rode public.expurgar_dados_antigos() '
            'manualmente ou pelo agendador do Supabase.';
    END IF;
EXCEPTION
    WHEN undefined_table OR undefined_function OR insufficient_privilege THEN
        RAISE NOTICE
            'Não foi possível agendar a retenção; execute a função '
            'public.expurgar_dados_antigos() periodicamente.';
END $$;

-- Conferência:
-- SELECT count(*) FROM public.historico;
-- SELECT jobname, schedule, active FROM cron.job WHERE jobname = 'dluna_expurgo';
