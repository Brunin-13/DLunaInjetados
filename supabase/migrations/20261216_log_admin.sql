-- Registro de ações administrativas.
--
-- Hoje, quando um administrador troca um papel, remove um membro ou revoga um
-- aparelho, nada fica registrado. Em uma disputa ou em uma fiscalização de
-- LGPD não há como provar quem fez o quê.
--
-- Esta migration cria `log_admin` e grava a trilha no próprio banco, por
-- gatilho — o aplicativo não consegue inserir, alterar nem apagar linhas.
-- Só o administrador lê.
--
-- Pode rodar mais de uma vez.

CREATE TABLE IF NOT EXISTS public.log_admin (
    id bigserial PRIMARY KEY,
    quando timestamptz NOT NULL DEFAULT now(),
    autor uuid,
    acao text NOT NULL,
    alvo uuid,
    detalhe text
);

CREATE INDEX IF NOT EXISTS idx_log_admin_quando
    ON public.log_admin(quando DESC);
CREATE INDEX IF NOT EXISTS idx_log_admin_alvo
    ON public.log_admin(alvo);

ALTER TABLE public.log_admin ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.log_admin FROM anon, authenticated;
GRANT SELECT ON public.log_admin TO authenticated;

DROP POLICY IF EXISTS log_admin_select ON public.log_admin;
CREATE POLICY log_admin_select ON public.log_admin
    FOR SELECT TO authenticated USING (public.eh_admin());

-- ---------------------------------------------------------------------------
-- Gatilho de auditoria
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.registrar_log_admin()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_autor uuid := auth.uid();
BEGIN
    IF TG_TABLE_NAME = 'membros' THEN
        IF TG_OP = 'UPDATE' AND NEW.papel IS DISTINCT FROM OLD.papel THEN
            INSERT INTO public.log_admin (autor, acao, alvo, detalhe)
            VALUES (
                v_autor,
                'papel_alterado',
                NEW.user_id,
                coalesce(OLD.papel, '?') || ' -> ' || coalesce(NEW.papel, '?')
            );
        ELSIF TG_OP = 'DELETE' THEN
            INSERT INTO public.log_admin (autor, acao, alvo, detalhe)
            VALUES (
                v_autor,
                'membro_removido',
                OLD.user_id,
                'papel ' || coalesce(OLD.papel, '?')
            );
        END IF;
    ELSIF TG_TABLE_NAME = 'dispositivos' THEN
        IF TG_OP = 'UPDATE'
           AND NEW.revogado_em IS NOT NULL
           AND OLD.revogado_em IS NULL THEN
            INSERT INTO public.log_admin (autor, acao, alvo, detalhe)
            VALUES (
                v_autor,
                'aparelho_revogado',
                NEW.user_id,
                coalesce(nullif(btrim(NEW.nome), ''), 'aparelho')
                    || ' (' || NEW.id::text || ')'
            );
        ELSIF TG_OP = 'UPDATE'
              AND NEW.revogado_em IS NULL
              AND OLD.revogado_em IS NOT NULL THEN
            INSERT INTO public.log_admin (autor, acao, alvo, detalhe)
            VALUES (
                v_autor,
                'aparelho_autorizado',
                NEW.user_id,
                coalesce(nullif(btrim(NEW.nome), ''), 'aparelho')
                    || ' (' || NEW.id::text || ')'
            );
        END IF;
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS log_admin_membros ON public.membros;
CREATE TRIGGER log_admin_membros
    AFTER UPDATE OR DELETE ON public.membros
    FOR EACH ROW EXECUTE FUNCTION public.registrar_log_admin();

DROP TRIGGER IF EXISTS log_admin_dispositivos ON public.dispositivos;
CREATE TRIGGER log_admin_dispositivos
    AFTER UPDATE ON public.dispositivos
    FOR EACH ROW EXECUTE FUNCTION public.registrar_log_admin();

-- A função do gatilho não precisa ser chamada por ninguém de fora.
REVOKE EXECUTE ON FUNCTION public.registrar_log_admin()
    FROM anon, authenticated, public;

-- Conferência:
-- SELECT quando, acao, alvo, detalhe FROM public.log_admin
--  ORDER BY quando DESC LIMIT 20;
