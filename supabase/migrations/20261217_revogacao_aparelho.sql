-- Revogação de aparelho que vale na API, não só na tela.
--
-- Até aqui `revogar_dispositivo` apenas gravava `revogado_em`. O aplicativo
-- respeitava, mas o token já emitido continuava aceito: quem tivesse o celular
-- perdido podia chamar a API direto e ler/gravar a fábrica até o token expirar.
--
-- Agora o vínculo é feito pela sessão do Supabase:
--   1. `dispositivos` guarda o `session_id` do login que registrou o aparelho;
--   2. `tem_acesso()` — usada por todas as policies — nega quando a sessão
--      atual pertence a um aparelho revogado;
--   3. a revogação também apaga a sessão em `auth.sessions` (melhor esforço),
--      para o aplicativo cair no login em vez de ficar tentando sincronizar.
--
-- Assim o bloqueio vale mesmo com o JWT ainda válido, sem depender de Custom
-- Access Token Hook nem de mudar o formato do token.
--
-- Rode depois da 20261215_dispositivos.sql e da 20261214_trava_acesso_fabrica.sql.
-- Pode rodar mais de uma vez.

ALTER TABLE public.dispositivos
    ADD COLUMN IF NOT EXISTS session_id uuid;

CREATE INDEX IF NOT EXISTS idx_dispositivos_session
    ON public.dispositivos(session_id);

-- ---------------------------------------------------------------------------
-- 1. Acesso: membro E sessão não revogada
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tem_acesso()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.membros WHERE user_id = auth.uid()
    )
    AND NOT EXISTS (
        SELECT 1
          FROM public.dispositivos d
         WHERE d.user_id = auth.uid()
           AND d.revogado_em IS NOT NULL
           AND d.session_id::text = nullif(auth.jwt() ->> 'session_id', '')
    );
$$;

-- ---------------------------------------------------------------------------
-- 2. Registro do aparelho passa a guardar a sessão
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.registrar_dispositivo(
    p_id uuid,
    p_nome text DEFAULT NULL,
    p_plataforma text DEFAULT NULL,
    p_modelo text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_sessao uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
    v_ativo boolean;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Faça login antes de registrar o aparelho.'
            USING ERRCODE = '28000';
    END IF;

    IF p_id IS NULL THEN
        RAISE EXCEPTION 'Aparelho inválido.' USING ERRCODE = '22023';
    END IF;

    IF NOT public.tem_acesso() THEN
        RAISE EXCEPTION 'Este aparelho está bloqueado. Fale com o administrador.'
            USING ERRCODE = '28000';
    END IF;

    INSERT INTO public.dispositivos (
        id, user_id, nome, plataforma, modelo, visto_em, session_id
    )
    VALUES (
        p_id, v_uid, left(p_nome, 120), left(p_plataforma, 40),
        left(p_modelo, 120), now(), v_sessao
    )
    ON CONFLICT (id) DO UPDATE
        SET nome = excluded.nome,
            plataforma = excluded.plataforma,
            modelo = excluded.modelo,
            visto_em = now(),
            session_id = coalesce(excluded.session_id, public.dispositivos.session_id)
        WHERE public.dispositivos.user_id = v_uid;

    SELECT revogado_em IS NULL INTO v_ativo
      FROM public.dispositivos
     WHERE id = p_id AND user_id = v_uid;

    RETURN coalesce(v_ativo, false);
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Revogação encerra a sessão do aparelho
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.revogar_dispositivo(p_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_dono uuid;
    v_sessao uuid;
    v_sessao_atual text := nullif(auth.jwt() ->> 'session_id', '');
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Só o administrador pode revogar aparelhos.'
            USING ERRCODE = '42501';
    END IF;
    IF NOT public.tem_acesso() THEN
        RAISE EXCEPTION 'Este aparelho não tem acesso à fábrica.'
            USING ERRCODE = '42501';
    END IF;

    SELECT user_id, session_id
      INTO v_dono, v_sessao
      FROM public.dispositivos
     WHERE id = p_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Aparelho não encontrado.' USING ERRCODE = '22023';
    END IF;

    -- Revogar o próprio aparelho derrubaria o administrador no meio da ação.
    IF v_sessao IS NOT NULL AND v_sessao::text = v_sessao_atual THEN
        RAISE EXCEPTION
            'Você não pode revogar o aparelho que está usando agora.'
            USING ERRCODE = '22023';
    END IF;

    -- Aparelho antigo, registrado antes de guardarmos a sessão: sem saber qual
    -- sessão é dele, a revogação encerra todas as sessões da conta. Bloqueia
    -- quando a conta é a do próprio administrador, para ele não se derrubar.
    IF v_sessao IS NULL AND v_dono = auth.uid() THEN
        RAISE EXCEPTION
            'Este aparelho é da sua conta e não guarda a sessão atual. Saia '
            'dele ou peça a outro administrador para revogar.'
            USING ERRCODE = '22023';
    END IF;

    UPDATE public.dispositivos
       SET revogado_em = now(),
           revogado_por = auth.uid()
     WHERE id = p_id;

    -- Melhor esforço: encerra a sessão para o app cair no login. Se o papel
    -- dono da função não tiver acesso a `auth.sessions`, o bloqueio continua
    -- valendo pela checagem em `tem_acesso()`.
    BEGIN
        IF v_sessao IS NOT NULL THEN
            DELETE FROM auth.sessions WHERE id = v_sessao;
        ELSE
            -- Aparelho registrado antes desta migration: sem saber qual sessão
            -- é dele, encerra as sessões daquela conta. É o preço de garantir o
            -- bloqueio; a pessoa entra de novo nos aparelhos dela.
            DELETE FROM auth.sessions WHERE user_id = v_dono;
        END IF;
    EXCEPTION
        WHEN others THEN
            RAISE WARNING
                'Sessão do aparelho não encerrada (%). O acesso continua '
                'bloqueado por tem_acesso().', SQLERRM;
    END;
END;
$$;

-- Desfaz uma revogação feita por engano. A sessão antiga já foi encerrada,
-- então o aparelho precisa entrar de novo na conta depois disso.
CREATE OR REPLACE FUNCTION public.autorizar_dispositivo(p_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Só o administrador pode autorizar aparelhos.'
            USING ERRCODE = '42501';
    END IF;
    IF NOT public.tem_acesso() THEN
        RAISE EXCEPTION 'Este aparelho não tem acesso à fábrica.'
            USING ERRCODE = '42501';
    END IF;

    UPDATE public.dispositivos
       SET revogado_em = NULL,
           revogado_por = NULL,
           session_id = NULL
     WHERE id = p_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Aparelho não encontrado.' USING ERRCODE = '22023';
    END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.tem_acesso() TO authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_dispositivo(uuid, text, text, text)
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.revogar_dispositivo(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.autorizar_dispositivo(uuid) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.registrar_dispositivo(uuid, text, text, text)
    FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.revogar_dispositivo(uuid) FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.autorizar_dispositivo(uuid) FROM anon, public;

-- Conferência:
--   SELECT id, user_id, nome, session_id, revogado_em
--     FROM public.dispositivos ORDER BY visto_em DESC;
--
--   Com o token de um aparelho revogado, qualquer consulta deve responder
--   "permission denied", porque `tem_acesso()` passa a ser falso.
--
--   Revogar o próprio aparelho deve falhar com a mensagem da função.
