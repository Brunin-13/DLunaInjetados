-- Papéis da fábrica: administrador e operador.
--
-- Operador adiciona e edita os dados do dia a dia. Administrador também
-- gerencia membros, papéis, aparelhos e vê a área de administração.
-- A regra é aplicada no banco por RPC; esconder o botão no app não basta.
--
-- Pode rodar mais de uma vez.

ALTER TABLE public.membros ADD COLUMN IF NOT EXISTS papel text;
UPDATE public.membros SET papel = 'operador' WHERE papel IS NULL;
ALTER TABLE public.membros ALTER COLUMN papel SET DEFAULT 'operador';
ALTER TABLE public.membros ALTER COLUMN papel SET NOT NULL;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conrelid = 'public.membros'::regclass
          AND conname = 'membros_papel_check'
    ) THEN
        ALTER TABLE public.membros
            ADD CONSTRAINT membros_papel_check
            CHECK (papel IN ('admin', 'operador'));
    END IF;
END $$;

-- Quem já era membro antes da migration não pode ficar sem administrador.
-- O membro mais antigo assume; os demais ficam como operador.
UPDATE public.membros
   SET papel = 'admin'
 WHERE user_id = (
     SELECT user_id FROM public.membros
      ORDER BY criado_em, user_id
      LIMIT 1
 )
   AND NOT EXISTS (
       SELECT 1 FROM public.membros WHERE papel = 'admin'
   );

CREATE OR REPLACE FUNCTION public.eh_admin()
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

GRANT EXECUTE ON FUNCTION public.eh_admin() TO authenticated;
REVOKE EXECUTE ON FUNCTION public.eh_admin() FROM anon, public;

-- O membro vê a própria linha; o administrador vê a equipe inteira.
DROP POLICY IF EXISTS membros_proprio_select ON public.membros;
CREATE POLICY membros_proprio_select ON public.membros
    FOR SELECT TO authenticated USING (user_id = auth.uid());

DROP POLICY IF EXISTS membros_admin_select ON public.membros;
CREATE POLICY membros_admin_select ON public.membros
    FOR SELECT TO authenticated USING (public.eh_admin());

-- Promove ou rebaixa um membro.
CREATE OR REPLACE FUNCTION public.definir_papel(p_user uuid, p_papel text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_admin integer;
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Só o administrador pode alterar papéis.'
            USING ERRCODE = '42501';
    END IF;

    IF p_papel NOT IN ('admin', 'operador') THEN
        RAISE EXCEPTION 'Papel inválido: %', p_papel
            USING ERRCODE = '22023';
    END IF;

    SELECT count(*) INTO v_admin
      FROM public.membros
     WHERE papel = 'admin';

    IF p_papel = 'operador'
       AND v_admin <= 1
       AND EXISTS (
           SELECT 1 FROM public.membros
            WHERE user_id = p_user AND papel = 'admin'
       ) THEN
        RAISE EXCEPTION
            'A fábrica precisa de pelo menos um administrador.'
            USING ERRCODE = '22023';
    END IF;

    UPDATE public.membros SET papel = p_papel WHERE user_id = p_user;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Membro não encontrado.' USING ERRCODE = '22023';
    END IF;
END;
$$;

-- Remove o acesso de uma conta, sem apagar os registros que ela criou.
CREATE OR REPLACE FUNCTION public.remover_membro(p_user uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_papel text;
    v_admin integer;
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Só o administrador pode remover membros.'
            USING ERRCODE = '42501';
    END IF;

    IF p_user = auth.uid() THEN
        RAISE EXCEPTION
            'Peça a outro administrador para remover o seu acesso.'
            USING ERRCODE = '22023';
    END IF;

    SELECT papel INTO v_papel FROM public.membros WHERE user_id = p_user;
    IF v_papel IS NULL THEN
        RETURN;
    END IF;

    IF v_papel = 'admin' THEN
        SELECT count(*) INTO v_admin FROM public.membros WHERE papel = 'admin';
        IF v_admin <= 1 THEN
            RAISE EXCEPTION
                'A fábrica precisa de pelo menos um administrador.'
                USING ERRCODE = '22023';
        END IF;
    END IF;

    DELETE FROM public.membros WHERE user_id = p_user;

    IF to_regclass('public.dispositivos') IS NOT NULL THEN
        EXECUTE 'DELETE FROM public.dispositivos WHERE user_id = $1'
            USING p_user;
    END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.definir_papel(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.remover_membro(uuid) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.definir_papel(uuid, text) FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.remover_membro(uuid) FROM anon, public;

-- Conferência:
-- SELECT user_id, papel, criado_em FROM public.membros ORDER BY criado_em;
