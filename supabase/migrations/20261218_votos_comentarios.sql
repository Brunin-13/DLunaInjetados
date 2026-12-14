-- Votos e comentários do mural com autor de verdade.
--
-- Antes, `observacoes.votos_usuarios` e `observacoes.comentarios` eram JSON
-- texto enviados pelo cliente. Qualquer membro podia dar voto ou escrever um
-- comentário em nome de outra pessoa — bastava chamar a API direto com o mapa
-- ou o array adulterado. O aplicativo nunca teria como provar quem foi.
--
-- Agora o servidor guarda cada voto e cada comentário em tabela própria, com
-- autor carimbado por `auth.uid()`. O JSON em `observacoes` continua existindo,
-- mas só como cópia de leitura montada pelo banco: qualquer gravação recalcula
-- os quatro campos a partir das tabelas, então enviar o JSON adulterado não
-- muda nada. O sync e o uso offline seguem iguais.
--
-- Rode depois de 20261217_mural_limites.sql. Pode rodar mais de uma vez.

-- ---------------------------------------------------------------------------
-- 1. Tabelas
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.observacao_votos (
    observacao_id text NOT NULL
        REFERENCES public.observacoes(id) ON DELETE CASCADE,
    user_id uuid NOT NULL
        REFERENCES auth.users(id) ON DELETE CASCADE,
    voto smallint NOT NULL CHECK (voto IN (-1, 1)),
    criado_em timestamptz NOT NULL DEFAULT now(),
    atualizado_em timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (observacao_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_observacao_votos_user
    ON public.observacao_votos(user_id);

-- `user_id` nulo = comentário antigo, gravado antes desta migration. Continua
-- visível e só o administrador remove (não há como provar o autor).
CREATE TABLE IF NOT EXISTS public.observacao_comentarios (
    observacao_id text NOT NULL
        REFERENCES public.observacoes(id) ON DELETE CASCADE,
    id text NOT NULL,
    user_id uuid
        REFERENCES auth.users(id) ON DELETE CASCADE,
    nome_usuario text NOT NULL DEFAULT '',
    texto text NOT NULL
        CHECK (char_length(btrim(texto)) BETWEEN 1 AND 1000),
    criado_em bigint NOT NULL,
    PRIMARY KEY (observacao_id, id)
);

CREATE INDEX IF NOT EXISTS idx_observacao_comentarios_obs
    ON public.observacao_comentarios(observacao_id, criado_em);

-- ---------------------------------------------------------------------------
-- 2. RLS: cada um escreve só o que é seu
-- ---------------------------------------------------------------------------
ALTER TABLE public.observacao_votos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.observacao_comentarios ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.observacao_votos FROM anon;
REVOKE ALL ON public.observacao_comentarios FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.observacao_votos
    TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.observacao_comentarios
    TO authenticated;

DROP POLICY IF EXISTS observacao_votos_select ON public.observacao_votos;
CREATE POLICY observacao_votos_select ON public.observacao_votos
    FOR SELECT TO authenticated USING (public.tem_acesso());

DROP POLICY IF EXISTS observacao_votos_insert ON public.observacao_votos;
CREATE POLICY observacao_votos_insert ON public.observacao_votos
    FOR INSERT TO authenticated
    WITH CHECK (public.tem_acesso() AND user_id = auth.uid());

DROP POLICY IF EXISTS observacao_votos_update ON public.observacao_votos;
CREATE POLICY observacao_votos_update ON public.observacao_votos
    FOR UPDATE TO authenticated
    USING (user_id = auth.uid())
    WITH CHECK (public.tem_acesso() AND user_id = auth.uid());

DROP POLICY IF EXISTS observacao_votos_delete ON public.observacao_votos;
CREATE POLICY observacao_votos_delete ON public.observacao_votos
    FOR DELETE TO authenticated USING (user_id = auth.uid());

DROP POLICY IF EXISTS observacao_comentarios_select
    ON public.observacao_comentarios;
CREATE POLICY observacao_comentarios_select
    ON public.observacao_comentarios
    FOR SELECT TO authenticated USING (public.tem_acesso());

DROP POLICY IF EXISTS observacao_comentarios_insert
    ON public.observacao_comentarios;
CREATE POLICY observacao_comentarios_insert
    ON public.observacao_comentarios
    FOR INSERT TO authenticated
    WITH CHECK (public.tem_acesso());

DROP POLICY IF EXISTS observacao_comentarios_update
    ON public.observacao_comentarios;
CREATE POLICY observacao_comentarios_update
    ON public.observacao_comentarios
    FOR UPDATE TO authenticated
    USING (user_id = auth.uid())
    WITH CHECK (public.tem_acesso() AND user_id = auth.uid());

DROP POLICY IF EXISTS observacao_comentarios_delete
    ON public.observacao_comentarios;
CREATE POLICY observacao_comentarios_delete
    ON public.observacao_comentarios
    FOR DELETE TO authenticated
    USING (user_id = auth.uid() OR public.eh_admin());

-- ---------------------------------------------------------------------------
-- 3. Autor carimbado pelo servidor
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.carimba_autor_comentario()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_nome text;
BEGIN
    IF TG_OP = 'UPDATE' THEN
        -- Editar o texto não troca o autor.
        NEW.user_id := OLD.user_id;
        NEW.nome_usuario := OLD.nome_usuario;
        NEW.observacao_id := OLD.observacao_id;
        NEW.id := OLD.id;
        NEW.criado_em := OLD.criado_em;
        RETURN NEW;
    END IF;

    NEW.user_id := auth.uid();
    SELECT nullif(btrim(p.nome), '') INTO v_nome
      FROM public.perfis p
     WHERE p.id = auth.uid();
    NEW.nome_usuario := coalesce(v_nome, 'Equipe');

    IF NEW.criado_em IS NULL OR NEW.criado_em <= 0 THEN
        NEW.criado_em := (extract(epoch FROM now()) * 1000)::bigint;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS carimba_autor_comentario
    ON public.observacao_comentarios;
CREATE TRIGGER carimba_autor_comentario
    BEFORE INSERT OR UPDATE ON public.observacao_comentarios
    FOR EACH ROW EXECUTE FUNCTION public.carimba_autor_comentario();

-- Voto não muda de dono nem de anotação.
CREATE OR REPLACE FUNCTION public.carimba_autor_voto()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        NEW.user_id := OLD.user_id;
        NEW.observacao_id := OLD.observacao_id;
        NEW.criado_em := OLD.criado_em;
    ELSE
        NEW.user_id := auth.uid();
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS carimba_autor_voto ON public.observacao_votos;
CREATE TRIGGER carimba_autor_voto
    BEFORE INSERT OR UPDATE ON public.observacao_votos
    FOR EACH ROW EXECUTE FUNCTION public.carimba_autor_voto();

-- ---------------------------------------------------------------------------
-- 4. Cópia de leitura em `observacoes` (o JSON que o sync já conhece)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.projetar_mural(p_observacao_id text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_votos text;
    v_comentarios text;
    v_positivos integer;
    v_negativos integer;
BEGIN
    SELECT coalesce(jsonb_object_agg(user_id::text, voto), '{}'::jsonb)::text
      INTO v_votos
      FROM public.observacao_votos
     WHERE observacao_id = p_observacao_id;

    SELECT
        count(*) FILTER (WHERE voto = 1),
        count(*) FILTER (WHERE voto = -1)
      INTO v_positivos, v_negativos
      FROM public.observacao_votos
     WHERE observacao_id = p_observacao_id;

    SELECT coalesce(
               jsonb_agg(
                   jsonb_build_object(
                       'id', id,
                       'texto', texto,
                       'nome_usuario', nome_usuario,
                       'usuario_id', coalesce(user_id::text, ''),
                       'criado_em', criado_em
                   )
                   ORDER BY criado_em, id
               ),
               '[]'::jsonb
           )::text
      INTO v_comentarios
      FROM public.observacao_comentarios
     WHERE observacao_id = p_observacao_id;

    UPDATE public.observacoes
       SET votos_usuarios = v_votos,
           votos_positivos = v_positivos,
           votos_negativos = v_negativos,
           comentarios = v_comentarios,
           atualizado_em = (extract(epoch FROM now()) * 1000)::bigint
     WHERE id = p_observacao_id
       AND (
           votos_usuarios IS DISTINCT FROM v_votos
           OR votos_positivos IS DISTINCT FROM v_positivos
           OR votos_negativos IS DISTINCT FROM v_negativos
           OR comentarios IS DISTINCT FROM v_comentarios
       );
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_projetar_mural()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        PERFORM public.projetar_mural(OLD.observacao_id);
        RETURN NULL;
    END IF;
    PERFORM public.projetar_mural(NEW.observacao_id);
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS projeta_votos_mural ON public.observacao_votos;
CREATE TRIGGER projeta_votos_mural
    AFTER INSERT OR UPDATE OR DELETE ON public.observacao_votos
    FOR EACH ROW EXECUTE FUNCTION public.trg_projetar_mural();

DROP TRIGGER IF EXISTS projeta_comentarios_mural
    ON public.observacao_comentarios;
CREATE TRIGGER projeta_comentarios_mural
    AFTER INSERT OR UPDATE OR DELETE ON public.observacao_comentarios
    FOR EACH ROW EXECUTE FUNCTION public.trg_projetar_mural();

-- ---------------------------------------------------------------------------
-- 5. Ações do aplicativo (RPC)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.votar_observacao(
    p_id text,
    p_voto integer
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Faça login para votar.' USING ERRCODE = '28000';
    END IF;
    IF NOT public.tem_acesso() THEN
        RAISE EXCEPTION 'Este aparelho não tem acesso à fábrica.'
            USING ERRCODE = '42501';
    END IF;
    IF p_voto NOT IN (-1, 0, 1) THEN
        RAISE EXCEPTION 'Voto inválido.' USING ERRCODE = '22023';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM public.observacoes
         WHERE id = p_id AND deletado_em IS NULL
    ) THEN
        RAISE EXCEPTION 'A anotação não existe mais.' USING ERRCODE = '22023';
    END IF;

    IF p_voto = 0 THEN
        DELETE FROM public.observacao_votos
         WHERE observacao_id = p_id AND user_id = v_uid;
        RETURN 0;
    END IF;

    INSERT INTO public.observacao_votos (observacao_id, user_id, voto)
    VALUES (p_id, v_uid, p_voto)
    ON CONFLICT (observacao_id, user_id) DO UPDATE
        SET voto = excluded.voto,
            atualizado_em = now();

    RETURN p_voto;
END;
$$;

CREATE OR REPLACE FUNCTION public.comentar_observacao(
    p_id text,
    p_comentario_id text,
    p_texto text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid uuid := auth.uid();
    v_texto text := btrim(coalesce(p_texto, ''));
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Faça login para comentar.' USING ERRCODE = '28000';
    END IF;
    IF NOT public.tem_acesso() THEN
        RAISE EXCEPTION 'Este aparelho não tem acesso à fábrica.'
            USING ERRCODE = '42501';
    END IF;
    IF char_length(v_texto) < 1 OR char_length(v_texto) > 1000 THEN
        RAISE EXCEPTION 'O comentário precisa ter de 1 a 1.000 caracteres.'
            USING ERRCODE = '22023';
    END IF;
    IF p_comentario_id IS NULL OR btrim(p_comentario_id) = '' THEN
        RAISE EXCEPTION 'Comentário sem identificação.' USING ERRCODE = '22023';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM public.observacoes
         WHERE id = p_id AND deletado_em IS NULL
    ) THEN
        RAISE EXCEPTION 'A anotação não existe mais.' USING ERRCODE = '22023';
    END IF;

    INSERT INTO public.observacao_comentarios (
        observacao_id, id, user_id, nome_usuario, texto, criado_em
    )
    VALUES (
        p_id, left(p_comentario_id, 80), v_uid, 'Equipe', v_texto,
        (extract(epoch FROM now()) * 1000)::bigint
    )
    ON CONFLICT (observacao_id, id) DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION public.excluir_comentario(
    p_id text,
    p_comentario_id text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Faça login para excluir.' USING ERRCODE = '28000';
    END IF;
    IF NOT public.tem_acesso() THEN
        RAISE EXCEPTION 'Este aparelho não tem acesso à fábrica.'
            USING ERRCODE = '42501';
    END IF;

    DELETE FROM public.observacao_comentarios
     WHERE observacao_id = p_id
       AND id = p_comentario_id
       AND (user_id = auth.uid() OR public.eh_admin());

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Você só pode excluir os seus comentários.'
            USING ERRCODE = '42501';
    END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION public.votar_observacao(text, integer)
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.comentar_observacao(text, text, text)
    TO authenticated;
GRANT EXECUTE ON FUNCTION public.excluir_comentario(text, text)
    TO authenticated;
REVOKE EXECUTE ON FUNCTION public.votar_observacao(text, integer)
    FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.comentar_observacao(text, text, text)
    FROM anon, public;
REVOKE EXECUTE ON FUNCTION public.excluir_comentario(text, text)
    FROM anon, public;

-- ---------------------------------------------------------------------------
-- 6. O JSON de votos/comentários é somente leitura na prática
-- ---------------------------------------------------------------------------
-- Qualquer INSERT/UPDATE em `observacoes` tem os quatro campos recalculados a
-- partir das tabelas. Assim um cliente antigo (que ainda manda o JSON junto no
-- upsert) continua sincronizando texto, fixação e cor, mas não consegue mais
-- gravar voto ou comentário em nome de ninguém: o valor enviado é descartado.
CREATE OR REPLACE FUNCTION public.congela_json_mural()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_votos text;
    v_positivos integer;
    v_negativos integer;
    v_comentarios text;
BEGIN
    SELECT coalesce(jsonb_object_agg(user_id::text, voto), '{}'::jsonb)::text,
           count(*) FILTER (WHERE voto = 1),
           count(*) FILTER (WHERE voto = -1)
      INTO v_votos, v_positivos, v_negativos
      FROM public.observacao_votos
     WHERE observacao_id = NEW.id;

    NEW.votos_usuarios := v_votos;
    NEW.votos_positivos := v_positivos;
    NEW.votos_negativos := v_negativos;

    SELECT coalesce(
               jsonb_agg(
                   jsonb_build_object(
                       'id', id,
                       'texto', texto,
                       'nome_usuario', nome_usuario,
                       'usuario_id', coalesce(user_id::text, ''),
                       'criado_em', criado_em
                   )
                   ORDER BY criado_em, id
               ),
               '[]'::jsonb
           )::text
      INTO v_comentarios
      FROM public.observacao_comentarios
     WHERE observacao_id = NEW.id;

    NEW.comentarios := v_comentarios;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS congela_json_mural ON public.observacoes;
CREATE TRIGGER congela_json_mural
    BEFORE INSERT OR UPDATE ON public.observacoes
    FOR EACH ROW EXECUTE FUNCTION public.congela_json_mural();

-- ---------------------------------------------------------------------------
-- 7. Trazer o que já existia no JSON para as tabelas
-- ---------------------------------------------------------------------------
-- Votos: só entram chaves que são UUID de uma conta real. Votos antigos
-- gravados com nome de exibição ficam de fora (não há como provar o dono).
DO $$
DECLARE
    r record;
    par record;
BEGIN
    FOR r IN SELECT id, votos_usuarios FROM public.observacoes LOOP
        BEGIN
            FOR par IN
                SELECT key, value
                  FROM jsonb_each_text(
                      coalesce(nullif(r.votos_usuarios, ''), '{}')::jsonb
                  )
            LOOP
                IF par.key ~*
                       '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                   AND par.value IN ('1', '-1')
                   AND EXISTS (
                       SELECT 1 FROM auth.users u WHERE u.id = par.key::uuid
                   )
                THEN
                    INSERT INTO public.observacao_votos (
                        observacao_id, user_id, voto
                    )
                    VALUES (r.id, par.key::uuid, par.value::int)
                    ON CONFLICT (observacao_id, user_id) DO NOTHING;
                END IF;
            END LOOP;
        EXCEPTION WHEN others THEN
            RAISE WARNING 'Votos antigos ignorados em %: %', r.id, SQLERRM;
        END;
    END LOOP;
END $$;

-- Comentários: entram sem autor (`user_id` nulo), para nada se perder.
DO $$
DECLARE
    r record;
    c jsonb;
BEGIN
    FOR r IN SELECT id, comentarios FROM public.observacoes LOOP
        BEGIN
            FOR c IN
                SELECT value
                  FROM jsonb_array_elements(
                      coalesce(nullif(r.comentarios, ''), '[]')::jsonb
                  )
            LOOP
                IF coalesce(btrim(c ->> 'id'), '') <> ''
                   AND coalesce(btrim(c ->> 'texto'), '') <> ''
                THEN
                    INSERT INTO public.observacao_comentarios (
                        observacao_id, id, user_id, nome_usuario, texto,
                        criado_em
                    )
                    VALUES (
                        r.id,
                        left(c ->> 'id', 80),
                        NULL,
                        left(coalesce(c ->> 'nome_usuario', ''), 120),
                        left(btrim(c ->> 'texto'), 1000),
                        coalesce(
                            CASE
                                WHEN (c ->> 'criado_em') ~ '^[0-9]+$'
                                    THEN (c ->> 'criado_em')::bigint
                            END,
                            (extract(epoch FROM now()) * 1000)::bigint
                        )
                    )
                    ON CONFLICT (observacao_id, id) DO NOTHING;
                END IF;
            END LOOP;
        EXCEPTION WHEN others THEN
            RAISE WARNING 'Comentários antigos ignorados em %: %', r.id, SQLERRM;
        END;
    END LOOP;
END $$;

-- Normaliza o JSON de todas as anotações com o que está nas tabelas.
DO $$
DECLARE
    r record;
BEGIN
    FOR r IN SELECT id FROM public.observacoes LOOP
        PERFORM public.projetar_mural(r.id);
    END LOOP;
END $$;

-- Conferência:
--   SELECT * FROM public.observacao_votos LIMIT 20;
--   SELECT observacao_id, id, nome_usuario, texto
--     FROM public.observacao_comentarios ORDER BY criado_em DESC LIMIT 20;
--
--   O JSON enviado pelo cliente deve ser descartado. Teste com um rascunho:
--   UPDATE public.observacoes SET votos_usuarios = '{"x":1}' WHERE id = '<id>';
--   SELECT votos_usuarios FROM public.observacoes WHERE id = '<id>';
