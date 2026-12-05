-- Permite que o app apague de vez, na nuvem, os registros que já foram
-- excluídos no aparelho. Antes disto o papel `anon` só podia inserir e
-- atualizar; os DELETE eram descartados silenciosamente e o registro voltava
-- no próximo sync.
--
-- O app continua usando o mesmo acesso compartilhado sem login, então esta
-- permissão deve ser aplicada apenas em projetos de grupo confiável.

GRANT DELETE ON
    public.injetoras,
    public.modelos_sapato,
    public.materiais,
    public.calcados,
    public.injetora_modelos,
    public.aquecimentos_modelo,
    public.configuracoes_injecao,
    public.parametros,
    public.matriz_qualidade,
    public.matrizes,
    public.observacoes,
    public.configuracao_geral
TO anon;

DROP POLICY IF EXISTS "anon_delete_injetoras" ON public.injetoras;
CREATE POLICY "anon_delete_injetoras"
    ON public.injetoras FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_modelos_sapato" ON public.modelos_sapato;
CREATE POLICY "anon_delete_modelos_sapato"
    ON public.modelos_sapato FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_materiais" ON public.materiais;
CREATE POLICY "anon_delete_materiais"
    ON public.materiais FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_calcados" ON public.calcados;
CREATE POLICY "anon_delete_calcados"
    ON public.calcados FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_injetora_modelos" ON public.injetora_modelos;
CREATE POLICY "anon_delete_injetora_modelos"
    ON public.injetora_modelos FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_aquecimentos_modelo" ON public.aquecimentos_modelo;
CREATE POLICY "anon_delete_aquecimentos_modelo"
    ON public.aquecimentos_modelo FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_configuracoes_injecao" ON public.configuracoes_injecao;
CREATE POLICY "anon_delete_configuracoes_injecao"
    ON public.configuracoes_injecao FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_parametros" ON public.parametros;
CREATE POLICY "anon_delete_parametros"
    ON public.parametros FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_matriz_qualidade" ON public.matriz_qualidade;
CREATE POLICY "anon_delete_matriz_qualidade"
    ON public.matriz_qualidade FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_matrizes" ON public.matrizes;
CREATE POLICY "anon_delete_matrizes"
    ON public.matrizes FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_observacoes" ON public.observacoes;
CREATE POLICY "anon_delete_observacoes"
    ON public.observacoes FOR DELETE TO anon USING (true);

DROP POLICY IF EXISTS "anon_delete_configuracao_geral" ON public.configuracao_geral;
CREATE POLICY "anon_delete_configuracao_geral"
    ON public.configuracao_geral FOR DELETE TO anon USING (true);
