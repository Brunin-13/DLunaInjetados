# Operação segura

Passos que não são código: painel do Supabase, backup, keystore e publicação.
Cada item diz o que fazer e como conferir.

## 1. Ordem das migrations

Aplique no SQL Editor, nesta ordem, e só depois de as anteriores estarem OK:

| Migration | Para quê |
|---|---|
| `20261215_retencao_dados.sql` | Cria o expurgo e o job `dluna_expurgo`. |
| `20261216_expurgo_seguro.sql` | Expurgo por tabela com log; retenção de 24 meses; RPC do botão "Limpar registros excluídos". |
| `20261216_autoria_historico.sql` | Preenche o autor antigo e remove o fallback por nome. |
| `20261216_log_admin.sql` | Registra papel, remoção de membro e revogação de aparelho. |
| `20261217_historico_append_only.sql` | Histórico só de leitura e inserção. |
| `20261217_autoria_mural.sql` | Autor do mural e da classificação vem do perfil. |
| `20261217_mural_limites.sql` | Limite de 2.000 caracteres e lista fechada de tags. |
| `20261217_revogacao_aparelho.sql` | Revogação de aparelho vale na API: sessão guardada, `tem_acesso()` nega e `auth.sessions` é encerrada. |
| `20261218_votos_comentarios.sql` | Votos e comentários em tabela própria, autor carimbado; JSON de `observacoes` só de leitura (recalculado pelo banco). |
| `20261219_funcao_membros.sql` | Tags de função **Chefe**, **Misturador** e **Auxiliar**; RPC `definir_funcao` restrito ao administrador. |

Reaplicar `20261214_trava_acesso_fabrica.sql` é seguro: ela já trata o
histórico como append-only.

Conferência depois de tudo:

```sql
SELECT tabela, removidos, erro, executado_em
  FROM public.expurgo_log ORDER BY executado_em DESC LIMIT 20;

SELECT * FROM public.listar_usuarios();

SELECT quando, acao, alvo, detalhe
  FROM public.log_admin ORDER BY quando DESC LIMIT 20;

SELECT id, user_id, nome, session_id, revogado_em
  FROM public.dispositivos ORDER BY visto_em DESC;

SELECT count(*) AS votos FROM public.observacao_votos;
SELECT count(*) AS comentarios FROM public.observacao_comentarios;

-- Deve falhar com "permission denied":
UPDATE public.historico SET valor_novo = 'x' WHERE id = '<um-id>';
```

## 1.1 Ordem de instalação do APK

As migrations `20261217_revogacao_aparelho.sql` e
`20261218_votos_comentarios.sql` mudam o jeito de votar e comentar. Aplique as
duas **junto com a distribuição do APK novo**:

- o APK novo grava votos/comentários pelas RPCs, com autor;
- o APK antigo continua sincronizando texto e demais campos, mas votos e
  comentários que ele enviar no JSON são descartados pelo banco.

Se o APK novo demorar a chegar em algum aparelho, os votos feitos nele não
aparecem para os outros. A atualização do aplicativo resolve.

## 2. Desligar o cadastro público

O app permite criar conta na tela de login, mas quem tem o APK pode criar
quantas contas quiser e ganhar 5 tentativas de código por conta. O limite de
tentativas é por conta, não por aparelho.

No painel do Supabase:

1. **Authentication → Sign In / Providers → Email**.
2. Desligue **Allow new users to sign up**.
3. Mantenha **Confirm email** ligado.
4. Crie as contas pela aba **Authentication → Users → Add user**, ou peça para
   a pessoa se cadastrar antes de você desligar.

Se o cadastro estiver desligado, o botão **Criar conta** do app vai mostrar o
erro devolvido pelo Supabase. Avise a equipe de que a conta é criada pelo
administrador.

## 3. Backup do Supabase

O backup do app (`Configurações → Backup`) protege o aparelho. Ele não protege
o banco entre aparelhos: a fonte da verdade é o Supabase.

1. Abra **Project Settings → Database → Backups** e confira o que o plano
   oferece. No plano gratuito normalmente não há backup automático nem PITR.
2. Se houver PITR, ligue e anote a janela de recuperação.
3. Se não houver, faça um `pg_dump` agendado para um storage fora do projeto.
4. **Ensaio de restauração (trimestral):** restaure uma cópia em um projeto
   separado, rode `SELECT count(*)` em `membros`, `historico`, `calcados`,
   `observacoes` e tente um login de teste. Sem ensaio, backup é fé.
5. Registre por escrito o RPO (quanto se perde) e o RTO (quanto demora).

## 4. Keystore fora da pasta do projeto

A pasta do projeto pode ir para OneDrive/Drive. O keystore não vai para o Git,
mas pode ir nessa cópia.

```powershell
# Copia para %LOCALAPPDATA%\DLuna\assinatura e aponta o key.properties
.\scripts\proteger_keystore.ps1

# Depois de conferir que o build de release continua assinando:
.\scripts\proteger_keystore.ps1 -RemoverOriginal
```

Guarde uma cópia da pasta de destino em cofre de senhas ou unidade
criptografada. Sem o keystore, não existe atualização por cima de uma
instalação existente.

## 5. Manifesto com SHA-256

O app recusa atualização cujo manifesto não traga `sha256` ou cujo arquivo não
bata com o hash.

Para uma release feita pelo workflow, nada a fazer: ele calcula o hash, roda
`apksigner verify` e publica o `latest.json`.

Para um APK montado localmente:

```powershell
.\scripts\gerar_manifesto.ps1 -Versao 1.10.0 -Build 36 `
  -NotasArquivo notas.txt
```

Suba o APK e o `dist/latest.json` nos assets da **release mais recente** (pelo
site do GitHub ou por `gh release upload <tag> dist/latest.json --clobber`).
O app lê o manifesto do asset, não o do repositório.

## 6. Checklist antes de liberar um APK

- [ ] `flutter analyze --no-pub` limpo e `flutter test --no-pub` passando.
- [ ] Migrations da seção 1 aplicadas e conferidas.
- [ ] Cadastro público desligado.
- [ ] Backup/PITR conferido e ensaio de restauração em dia.
- [ ] APK assinado com a chave de release (`apksigner verify --print-certs`).
- [ ] `latest.json` com `sha256` do APK publicado.
- [ ] Uma conta de operador testou login, código da fábrica, sincronização,
      mural e exclusão de um registro próprio.
