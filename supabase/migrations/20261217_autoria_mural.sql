-- Autor do mural e da classificação vem do servidor, não do cliente.
--
-- `observacoes` e `matriz_qualidade` guardavam `nome_usuario` como texto livre
-- enviado pelo aplicativo. Dava para publicar um recado ou uma classificação
-- com o nome de outra pessoa, sem nenhuma prova de autoria.
--
-- Agora o nome é carimbado a partir de `perfis` no momento da criação e fica
-- imutável depois disso. A conta que criou continua em `criado_por`, gravada
-- pela migration 20261215_quem_criou_pode_excluir.
--
-- Pode rodar mais de uma vez.

CREATE OR REPLACE FUNCTION public.carimba_autor_mural()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
    v_nome text;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        -- Editar um recado não troca o autor.
        NEW.nome_usuario := OLD.nome_usuario;
        RETURN NEW;
    END IF;

    IF auth.uid() IS NOT NULL THEN
        SELECT nullif(btrim(p.nome), '') INTO v_nome
          FROM public.perfis p
         WHERE p.id = auth.uid();
        IF v_nome IS NOT NULL THEN
            NEW.nome_usuario := v_nome;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DO $$
DECLARE
    tabela text;
    tabelas text[] := ARRAY['observacoes', 'matriz_qualidade'];
BEGIN
    FOREACH tabela IN ARRAY tabelas LOOP
        IF to_regclass('public.' || tabela) IS NULL THEN
            CONTINUE;
        END IF;

        EXECUTE format(
            'DROP TRIGGER IF EXISTS carimba_autor_mural ON public.%I',
            tabela
        );
        EXECUTE format(
            'CREATE TRIGGER carimba_autor_mural '
            'BEFORE INSERT OR UPDATE ON public.%I '
            'FOR EACH ROW EXECUTE FUNCTION public.carimba_autor_mural()',
            tabela
        );
    END LOOP;
END $$;

-- Conferência: o nome deve bater com public.perfis, não com o enviado pelo app.
-- SELECT id, nome_usuario, criado_por FROM public.observacoes
--  ORDER BY atualizado_em DESC LIMIT 5;
