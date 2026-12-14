-- Limite de 5 tentativas para acertar o código da fábrica.
--
-- Antes, qualquer pessoa com uma conta podia testar códigos sem limite. Agora
-- o servidor conta as falhas por conta: na quinta, bloqueia por 15 minutos.
-- O bloqueio fica no banco (não no aplicativo), então vale para chamadas
-- diretas à API também.
--
-- Pode rodar mais de uma vez; a tabela e a função são recriadas.

-- A coluna de papel também é garantida aqui para esta função poder rodar
-- mesmo se a migration de papéis ainda não tiver sido executada.
ALTER TABLE public.membros ADD COLUMN IF NOT EXISTS papel text;
UPDATE public.membros SET papel = 'operador' WHERE papel IS NULL;
ALTER TABLE public.membros ALTER COLUMN papel SET DEFAULT 'operador';

CREATE TABLE IF NOT EXISTS public.tentativas_fabrica (
    user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    falhas integer NOT NULL DEFAULT 0,
    bloqueado_ate timestamptz,
    atualizado_em timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.tentativas_fabrica ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.tentativas_fabrica FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.entrar_fabrica(p_codigo text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_confere boolean;
    v_falhas integer;
    v_bloqueado timestamptz;
    v_minutos integer;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Faça login antes de digitar o código.'
            USING ERRCODE = '28000';
    END IF;

    IF p_codigo IS NULL OR btrim(p_codigo) = '' THEN
        RAISE EXCEPTION 'Informe o código da fábrica.' USING ERRCODE = '22023';
    END IF;

    SELECT bloqueado_ate INTO v_bloqueado
      FROM public.tentativas_fabrica
     WHERE user_id = v_uid;

    IF v_bloqueado IS NOT NULL AND v_bloqueado > now() THEN
        v_minutos := greatest(
            1,
            ceil(extract(epoch FROM (v_bloqueado - now())) / 60)::integer
        );
        RAISE EXCEPTION
            'Muitas tentativas. Tente de novo em % minuto(s).', v_minutos
            USING ERRCODE = '42901';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM public.acesso_fabrica
        WHERE upper(codigo) = upper(btrim(p_codigo))
    ) INTO v_confere;

    IF NOT v_confere THEN
        INSERT INTO public.tentativas_fabrica (user_id, falhas, atualizado_em)
        VALUES (v_uid, 1, now())
        ON CONFLICT (user_id) DO UPDATE
            SET falhas = CASE
                    WHEN tentativas_fabrica.bloqueado_ate IS NOT NULL
                     AND tentativas_fabrica.bloqueado_ate <= now()
                    THEN 1
                    ELSE tentativas_fabrica.falhas + 1
                END,
                bloqueado_ate = NULL,
                atualizado_em = now()
        RETURNING falhas INTO v_falhas;

        IF v_falhas >= 5 THEN
            UPDATE public.tentativas_fabrica
               SET falhas = 0,
                   bloqueado_ate = now() + interval '15 minutes',
                   atualizado_em = now()
             WHERE user_id = v_uid;
            RAISE EXCEPTION
                'Muitas tentativas. Tente de novo em 15 minutos.'
                USING ERRCODE = '42901';
        END IF;

        RAISE EXCEPTION 'Código da fábrica inválido.' USING ERRCODE = '28P01';
    END IF;

    DELETE FROM public.tentativas_fabrica WHERE user_id = v_uid;

    -- Primeiro membro vira administrador; os seguintes entram como operador.
    INSERT INTO public.membros (user_id, papel)
    VALUES (
        v_uid,
        CASE
            WHEN EXISTS (SELECT 1 FROM public.membros WHERE papel = 'admin')
            THEN 'operador'
            ELSE 'admin'
        END
    )
    ON CONFLICT (user_id) DO NOTHING;

    RETURN true;
END;
$$;

GRANT EXECUTE ON FUNCTION public.entrar_fabrica(text) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.entrar_fabrica(text) FROM anon, public;

-- Conferência:
-- SELECT user_id, falhas, bloqueado_ate FROM public.tentativas_fabrica;
