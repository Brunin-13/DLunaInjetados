-- Habilita o Supabase Realtime nas tabelas sincronizadas.
--
-- Com isso, quando um aparelho salva uma alteração, os outros aparelhos que
-- estiverem com o aplicativo aberto recebem o aviso quase imediatamente e
-- sincronizam em seguida. O aplicativo também verifica a cada 30 segundos
-- como reserva, então o tempo real é opcional, mas deixa a atualização mais
-- rápida.
--
-- Execute este SQL no Editor SQL do Supabase.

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
        'observacoes'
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
