-- Histórico append-only: ninguém edita nem apaga o que já foi registrado.
--
-- O histórico é a prova de quem mudou o quê. Até aqui a policy era `FOR ALL`,
-- então qualquer membro podia chamar a API direto e reescrever o valor novo,
-- apagar uma alteração inconveniente ou inserir um registro com o nome de um
-- colega. A regra "só quem criou exclui" não vale para auditoria: auditoria
-- não se exclui.
--
-- O que esta migration faz:
--   1. revoga UPDATE, DELETE e TRUNCATE do aplicativo;
--   2. troca a policy única por duas: leitura e inserção;
--   3. carimba no servidor o autor (`usuario_id`) e o nome de exibição
--      (`nome_usuario`), ignorando o que o cliente mandou;
--   4. força `deletado_em` vazio na inserção, para não "esconder" um registro
--      já no nascimento.
--
-- A rotina de retenção continua apagando histórico antigo porque roda como
-- dona do banco (SECURITY DEFINER), não como o aplicativo.
--
-- Rode depois da 20261208, 20261215_presenca_usuarios e
-- 20261215_quem_criou_pode_excluir. Pode rodar mais de uma vez.
--
-- Importante: a 20261214_trava_acesso_fabrica.sql também foi ajustada para
-- tratar o histórico como append-only. Se você rodar uma versão antiga dela,
-- esta migration precisa ser executada de novo.

REVOKE UPDATE, DELETE, TRUNCATE ON public.historico FROM anon, authenticated;

-- Remove qualquer policy antiga (inclusive a `FOR ALL` criada pela trava).
DO $$
DECLARE
    politica record;
BEGIN
    FOR politica IN
        SELECT policyname
          FROM pg_policies
         WHERE schemaname = 'public' AND tablename = 'historico'
    LOOP
        EXECUTE format('DROP POLICY %I ON public.historico', politica.policyname);
    END LOOP;
END $$;

DROP POLICY IF EXISTS historico_select ON public.historico;
CREATE POLICY historico_select ON public.historico
    FOR SELECT TO authenticated
    USING (public.tem_acesso());

DROP POLICY IF EXISTS historico_insert ON public.historico;
CREATE POLICY historico_insert ON public.historico
    FOR INSERT TO authenticated
    WITH CHECK (public.tem_acesso());

-- Autor e nome vêm do servidor, não do aplicativo.
CREATE OR REPLACE FUNCTION public.carimba_autor_historico()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
    v_nome text;
BEGIN
    IF auth.uid() IS NOT NULL THEN
        NEW.usuario_id := auth.uid();
        SELECT nullif(btrim(p.nome), '') INTO v_nome
          FROM public.perfis p
         WHERE p.id = auth.uid();
        IF v_nome IS NOT NULL THEN
            NEW.nome_usuario := v_nome;
        END IF;
    END IF;

    -- Histórico não usa exclusão lógica. Se o cliente mandar preenchido,
    -- o registro continua visível.
    NEW.deletado_em := NULL;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS historico_autor ON public.historico;
CREATE TRIGGER historico_autor
    BEFORE INSERT ON public.historico
    FOR EACH ROW EXECUTE FUNCTION public.carimba_autor_historico();

-- Conferência:
--   Deve falhar com "permission denied" para UPDATE e DELETE:
--   UPDATE public.historico SET valor_novo = 'x' WHERE id = '<id>';
--   DELETE FROM public.historico WHERE id = '<id>';
--
--   O nome gravado deve ser o do perfil, não o enviado pelo cliente:
--   SELECT usuario_id, nome_usuario, campo, valor_novo
--     FROM public.historico ORDER BY data_hora DESC LIMIT 10;
