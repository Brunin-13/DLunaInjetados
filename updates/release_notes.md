## 1.10.4

- ?rea Admin (somente administrador): bot?o para enviar keepalive manual ao banco, criando registro simples de atividade no Supabase.
- ?rea Admin: painel de status do keepalive com ?ltimo ping, total de registros e estimativa de dias restantes da janela de inatividade.
- Sincroniza??o: refor?o no tratamento de reenvio duplicado de hist?rico.
- Seguran?a/dados: migration com valida??es no banco (CHECK) para valores num?ricos e limites de texto, sem quebrar dados antigos.
- Supabase: migration com tabela/fun??es RPC de keepalive administrativo protegidas por admin.
