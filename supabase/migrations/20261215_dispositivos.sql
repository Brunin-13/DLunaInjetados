-- Aparelhos autorizados e revogação por aparelho.
--
-- Cada instalação gera um id próprio e registra o nome/modelo. O aparelho só
-- abre a fábrica enquanto não tiver `revogado_em`. O administrador revoga pela
-- aba Usuários e aparelhos quando um celular é perdido, trocado ou emprestado.
--
-- A escrita é feita só pelas funções abaixo (SECURITY DEFINER); o cliente não
-- consegue marcar o próprio aparelho como liberado de novo.
--
-- Pode rodar mais de uma vez.

CREATE TABLE IF NOT EXISTS public.dispositivos (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    nome text,
    plataforma text,
    modelo text,
    criado_em timestamptz NOT NULL DEFAULT now(),
    visto_em timestamptz NOT NULL DEFAULT now(),
    revogado_em timestamptz,
    revogado_por uuid
);

CREATE INDEX IF NOT EXISTS idx_dispositivos_user_id
    ON public.dispositivos(user_id);
CREATE INDEX IF NOT EXISTS idx_dispositivos_visto_em
    ON public.dispositivos(visto_em DESC);

ALTER TABLE public.dispositivos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.dispositivos FROM anon, authenticated;
GRANT SELECT ON public.dispositivos TO authenticated;

DROP POLICY IF EXISTS dispositivos_select ON public.dispositivos;
CREATE POLICY dispositivos_select ON public.dispositivos
    FOR SELECT TO authenticated
    USING (user_id = auth.uid() OR public.eh_admin());

-- Registra ou atualiza o aparelho e diz se ele continua liberado.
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
        RAISE EXCEPTION 'Entre na fábrica antes de registrar o aparelho.'
            USING ERRCODE = '28000';
    END IF;

    INSERT INTO public.dispositivos (
        id, user_id, nome, plataforma, modelo, visto_em
    )
    VALUES (
        p_id, v_uid, left(p_nome, 120), left(p_plataforma, 40),
        left(p_modelo, 120), now()
    )
    ON CONFLICT (id) DO UPDATE
        SET nome = excluded.nome,
            plataforma = excluded.plataforma,
            modelo = excluded.modelo,
            visto_em = now()
        WHERE public.dispositivos.user_id = v_uid;

    SELECT revogado_em IS NULL INTO v_ativo
      FROM public.dispositivos
     WHERE id = p_id AND user_id = v_uid;

    RETURN coalesce(v_ativo, false);
END;
$$;

-- Consulta simples, usada quando o app só quer conferir o estado.
CREATE OR REPLACE FUNCTION public.dispositivo_ativo(p_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT coalesce((
        SELECT revogado_em IS NULL
          FROM public.dispositivos
         WHERE id = p_id AND user_id = auth.uid()
    ), false);
$$;

-- O administrador bloqueia um aparelho. Não apaga histórico nem dados.
CREATE OR REPLACE FUNCTION public.revogar_dispositivo(p_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF NOT public.eh_admin() THEN
        RAISE EXCEPTION 'Só o administrador pode revogar aparelhos.'
            USING ERRCODE = '42501';
    END IF;

    UPDATE public.dispositivos
       SET revogado_em = now(),
           revogado_por = auth.uid()
     WHERE id = p_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Aparelho não encontrado.' USING ERRCODE = '22023';
    END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.registrar_dispositivo(uuid, text, text, text)
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.dispositivo_ativo(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.revogar_dispositivo(uuid) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.registrar_dispositivo(uuid, text, text, text)
    FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.dispositivo_ativo(uuid) FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.revogar_dispositivo(uuid) FROM anon, public;

-- Conferência:
-- SELECT id, user_id, nome, modelo, visto_em, revogado_em
--   FROM public.dispositivos ORDER BY visto_em DESC;
