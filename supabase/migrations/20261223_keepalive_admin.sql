-- Keepalive manual do admin + tabela de pings inúteis (atividade no banco).
--
-- O Supabase (plano Free) pode pausar projetos sem atividade. O workflow
-- automático já faz ping diário, mas o admin pode forçar uma atividade pelo
-- app. O registro não guarda dado sensível: só data/hora e quem clicou.
--
-- Pode rodar mais de uma vez.

CREATE TABLE IF NOT EXISTS public.keepalive_admin (
    id bigserial PRIMARY KEY,
    criado_em timestamptz NOT NULL DEFAULT now(),
    usuario_id uuid DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE SET NULL,
    origem text NOT NULL DEFAULT 'app_admin',
    nota text
);

CREATE INDEX IF NOT EXISTS idx_keepalive_admin_criado_em
    ON public.keepalive_admin(criado_em DESC);

ALTER TABLE public.keepalive_admin ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.keepalive_admin FROM anon, authenticated;
GRANT SELECT, INSERT ON public.keepalive_admin TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.keepalive_admin_id_seq TO authenticated;

DROP POLICY IF EXISTS keepalive_admin_select ON public.keepalive_admin;
CREATE POLICY keepalive_admin_select ON public.keepalive_admin
    FOR SELECT TO authenticated USING (public.eh_admin());

DROP POLICY IF EXISTS keepalive_admin_insert ON public.keepalive_admin;
CREATE POLICY keepalive_admin_insert ON public.keepalive_admin
    FOR INSERT TO authenticated
    WITH CHECK (public.eh_admin() AND (usuario_id IS NULL OR usuario_id = auth.uid()));

-- Registra um ping e devolve o status atual.
CREATE OR REPLACE FUNCTION public.registrar_keepalive_admin(p_nota text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_id bigint;
    v_agora timestamptz := now();
    v_ultimo timestamptz;
    v_total bigint;
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Somente administrador pode registrar keepalive.'
            USING ERRCODE = '42501';
    END IF;

    INSERT INTO public.keepalive_admin (usuario_id, origem, nota)
    VALUES (auth.uid(), 'app_admin', left(coalesce(p_nota, ''), 120))
    RETURNING id INTO v_id;

    SELECT max(criado_em), count(*) INTO v_ultimo, v_total
    FROM public.keepalive_admin;

    RETURN jsonb_build_object(
        'ok', true,
        'id', v_id,
        'criado_em', v_agora,
        'ultimo_ping', v_ultimo,
        'total', v_total
    );
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_keepalive_admin(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.registrar_keepalive_admin(text) TO authenticated;

-- Status para o painel admin (não insere nada).
CREATE OR REPLACE FUNCTION public.status_keepalive_admin()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_ultimo timestamptz;
    v_total bigint;
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Somente administrador pode ver o status do keepalive.'
            USING ERRCODE = '42501';
    END IF;

    SELECT max(criado_em), count(*) INTO v_ultimo, v_total
    FROM public.keepalive_admin;

    RETURN jsonb_build_object(
        'ok', true,
        'agora', now(),
        'ultimo_ping', v_ultimo,
        'total', v_total
    );
END;
$$;

REVOKE ALL ON FUNCTION public.status_keepalive_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.status_keepalive_admin() TO authenticated;

-- Limpeza opcional: mantém os 200 pings mais recentes.
CREATE OR REPLACE FUNCTION public.limpar_keepalive_admin()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_removidos integer := 0;
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Somente administrador pode limpar keepalive.'
            USING ERRCODE = '42501';
    END IF;

    WITH antigos AS (
        SELECT id FROM public.keepalive_admin
        ORDER BY criado_em DESC
        OFFSET 200
    )
    DELETE FROM public.keepalive_admin k
    USING antigos a
    WHERE k.id = a.id;

    GET DIAGNOSTICS v_removidos = ROW_COUNT;
    RETURN v_removidos;
END;
$$;

REVOKE ALL ON FUNCTION public.limpar_keepalive_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.limpar_keepalive_admin() TO authenticated;

-- Conferência:
-- SELECT * FROM public.keepalive_admin ORDER BY criado_em DESC LIMIT 20;
-- SELECT public.status_keepalive_admin();
