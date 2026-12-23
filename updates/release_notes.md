## 1.10.4.1

- Corre??o da migration `20261223_validacao_dados.sql`: agora verifica se tabela/coluna existem antes de criar CHECKs (compat?vel com schemas onde `injetora_modelos` n?o tem dosagem/fluxo/press?o).
- ?rea Admin (somente administrador): bot?o para enviar keepalive manual ao banco, criando registro simples de atividade no Supabase.
- ?rea Admin: painel de status do keepalive com ?ltimo ping, total de registros e estimativa de dias restantes da janela de inatividade.
- Sincroniza??o: refor?o no tratamento de reenvio duplicado de hist?rico.
- Supabase: migration com tabela/fun??es RPC de keepalive administrativo protegidas por admin.
