# Controle de Produção - Fábrica de Calçados

App mobile (Android e iOS) para controle de produção em fábrica de calçados com injetoras, pensado para uso no chão de fábrica com luvas ou mãos sujas.

## O que o app faz

- **Acesso:** exige login e o **código da fábrica**. O nome de exibição é salvo no aparelho e em `perfis`, e o código só vale para contas que ainda não são membros.
- **Injetoras:** cadastro, edição e exclusão de máquinas. Cada uma mostra quantos modelos estão vinculados.
- **Modelos de sapato:** cadastro com nome, pares por hora (aceita números e letras, ex.: `120` ou `100-130`), código, cor e observações. O valor de pares por hora aparece como descrição do modelo na lista. Inclui busca e edição rápida pelo ícone de engrenagem dentro do modelo.
- **Importação por imagem (Android):** tira uma foto ou escolhe uma imagem para reconhecer localmente o modelo, as numerações, as dosagens, o fluxo e a pressão. O modelo é criado se não existir ou reaproveitado se já existir, e os dados entram nas abas correspondentes. Revise e corrija antes de salvar; configurações existentes não são sobrescritas.
- **Atualização no Android:** verifica uma nova versão ao abrir o app e permite baixar o APK do GitHub Releases. A instalação é confirmada pelo Android e preserva os dados locais. Quando há versão nova, **Configurações → Atualizações** mostra uma bolinha laranja ao lado da seta.
- **Navegação:** quatro abas no celular (Início, Classificar, Máquinas e Mais); no computador, o menu lateral fica visível à esquerda.
- **Peso do calçado:** peso real em gramas cadastrado por modelo e numeração, separado da dosagem da injetora.
- **Materiais por modelo:** cadastro de título, densidade (g/cm³), volume (cm³) e peso (g).
- **Configuração geral:** várias fichas independentes de máquinas, cada uma com um modelo (ex.: 6607) e os parâmetros que você quiser (Resfriamento, Temperatura Bico, Zona 1, Zona 2, Pressão, Fluxo...). Dá para criar quantas fichas e quantos parâmetros precisar; campos em branco não são salvos. Em bases Supabase existentes, aplique as migrations `supabase/migrations/20261201_configuracoes_injecao.sql` e `supabase/migrations/20261201_configuracao_geral.sql` antes de sincronizar.
- **Matrizes por modelo:** dentro de cada modelo, a aba **Matriz** permite criar quantas matrizes precisar; cada uma tem apenas o nome e o bico em **mm**. Em bases Supabase existentes, aplique `supabase/migrations/20261201_matrizes.sql` antes de sincronizar.
- **Dosagem por peso:** vincula modelos a injetoras com peso em gramas, tempo de ciclo e observação. Uma máquina pode ter vários modelos, cada um com seu próprio peso.
- **Copiar configuração:** na tela do modelo dentro da máquina, o botão de copiar leva dosagem, fluxo, pressão e tempo de ciclo de uma numeração para várias — na mesma máquina ou em outra máquina vinculada ao modelo. Por padrão só completa o que estiver vazio; a opção **Substituir valores já preenchidos** troca o que já existe. A cópia entra na fila de sincronização como qualquer edição e fica registrada no histórico.
- **Histórico:** registra quem alterou, o que mudou (valor antigo e novo) e quando. Filtrável por máquina ou modelo.
- **Offline-first:** funciona sem internet, salvando localmente no SQLite. Ao detectar que a rede voltou, tenta sincronizar automaticamente; também tenta novamente ao reabrir o app. O botão de nuvem continua disponível para sincronização manual.
- **Sincronização rápida:** as alterações são enviadas assim que são salvas e os outros aparelhos recebem um aviso em tempo real (Supabase Realtime) para atualizar as telas abertas. Como reserva, o app sincroniza automaticamente a cada 30 segundos enquanto estiver aberto.
- **Retenção configurável:** depois de confirmar na nuvem, o app remove silenciosamente do aparelho o que não é mais necessário. Os prazos padrão são 30 dias para o histórico, 60 dias para o mural e 30 dias para registros excluídos; podem ser ajustados em **Configurações → Armazenamento e retenção**. Nada com alteração pendente (`sincronizado = 0`) é apagado, e o histórico antigo continua consultável na nuvem quando há conexão.
- **Backup diário:** o app cria uma cópia compactada do banco uma vez por dia, guarda os 7 arquivos mais recentes, testa a restauração e permite voltar a uma cópia anterior. Também mantém a cópia de segurança feita antes de cada atualização.
- **Papéis:** o primeiro membro vira **administrador**; os demais entram como **operador**. O administrador gerencia membros, papéis, aparelhos e backup pela **Área Admin**, e vê em **Registro de ações** quem trocou papel, removeu membro, revogou ou autorizou um aparelho.
- **Equipe em tempo real:** em **Mais → Usuários**, qualquer membro vê quem está no app, o status escolhido (Disponível, Ausente, Não perturbar ou Invisível), o último sincronismo, as alterações do dia e a atividade recente de cada pessoa. Em **Mais → Administração de usuários** (só admin) ficam os membros, papéis, tags de função e aparelhos. Cada membro altera somente o próprio status; ninguém revoga acesso por essa aba.
- **Presença:** enquanto o app está aberto, o aparelho envia um sinal a cada 60 segundos. Depois de 10 minutos sem uso o status vira **Ausente**; depois de 10 minutos sem sinal, **Offline**. Quem escolhe **Invisível** continua usando o app normalmente, mas os outros veem **Offline** — o valor real só aparece para a própria pessoa.
- **Aparelhos:** cada celular ou computador é registrado e pode ser revogado à distância quando for perdido, trocado ou emprestado. A revogação encerra a sessão no servidor e vale na API, não só na tela: o aparelho deixa de ler e gravar mesmo com o token ainda válido.
- **Privacidade:** aviso interno explica o que é guardado, para quê, por quanto tempo e quem vê, além dos direitos da equipe (LGPD). No servidor, o histórico é mantido por até 24 meses. A sessão de login fica no cofre do aparelho e o backup automático do Android está desligado para o app.
- **Proteção dos dados:** o acesso exige login e o **código da fábrica**. O banco (RLS) só libera leitura e gravação para contas que são membros; a chave publicável, sozinha (ela fica dentro do APK), não acessa nada. Nunca inclua a chave `service_role` no aplicativo.
- **Autoria dos registros:** quem adicionou um registro pode excluí-lo; os outros membros continuam podendo ler e editar. A regra vale no aparelho e no banco (gatilhos da migration `20261215_quem_criou_pode_excluir.sql`), não é só um botão escondido. Dados antigos, sem dono, ficam reservados ao administrador.

## Telas

| Tela | O que faz |
|------|-----------|
| Injetoras | Lista todas as máquinas cadastradas. Botão "+" para adicionar. |
| Modelos | Lista todos os modelos de sapato com busca por nome/código. |
| Importar configuração | Disponível no Android, reconhece texto no aparelho e permite revisar numerações, dosagens, fluxo e pressão antes de gravar. Reaproveita o modelo quando ele já existe. A imagem não é enviada à nuvem. |
| Atualizações | No Android, verifica o `latest.json` da última release do GitHub, confere o SHA-256 do APK e só então abre o instalador. |
| Dosagens | Visão por máquina e modelo, com as numerações recolhidas dentro de cada modelo. |
| Materiais | Densidade, volume e peso dos materiais associados a cada modelo. |
| Cadastros → Configuração geral | Lista de fichas por modelo (6607, 4929...), cada uma com os parâmetros que você quiser, sem vínculo com máquina. |
| Usuários | Seção pública em **Mais**: equipe, status, último sincronismo, alterações do dia e atividade de cada membro. |
| Administração de usuários | Só para admin: membros, papéis e revogação de aparelhos. |
| Histórico | Todas as alterações registradas, com filtro. |

### Publicar atualizações do APK

O app procura `latest.json` e o APK nos assets da **release mais recente** do GitHub em `Brunin-13/DLunaInjetados`. O repositório precisa ser público para os celulares baixarem sem credenciais. O manifesto precisa trazer o `sha256` do APK: sem ele, ou se o arquivo baixado não bater, a atualização é recusada.

Fluxo normal (automático):

1. Altere `version` e o build em `pubspec.yaml` (o número depois do `+` **sempre aumenta**, ex.: `1.9.2+28`). O Flutter aceita só 3 números antes do `+`; a versão exibida no APK vem da tag, então **tags com 4 partes funcionam** (ex.: `v1.9.2.1`).
2. (Opcional) Crie `updates/release_notes.md` com as notas desta versão. O workflow copia o texto para o `latest.json`; sem o arquivo, o manifesto recebe uma nota neutra (as notas do release anterior não são reaproveitadas). As telas de novidades continuam em `lib/screens/patch_notes_screen.dart`.
3. Commit e push na `main`.
4. Crie e envie a tag:
   ```powershell
   git tag v1.9.2.1
   git push origin v1.9.2.1
   ```
5. O workflow `.github/workflows/release.yml` roda os testes, gera o APK **arm64-v8a** assinado com a versão da tag (`--build-name`), confere a assinatura com `apksigner`, calcula o SHA-256, grava tudo no `latest.json` e publica os dois na release.

O app verifica a versão ao abrir, mostra um aviso na aba **Início** (com botão para esconder) e pelo menu **Verificar atualizações**. Se o build do manifesto for maior que o instalado, ele baixa `DLunaInjetados-arm64-v8a.apk`, retomando o download se a conexão cair, e abre o instalador do Android.

**Assinatura:** a atualização só instala por cima se o APK novo tiver a mesma chave do instalado. Ao trocar de chave, é preciso sincronizar os dados, desinstalar a versão antiga e instalar a nova **uma única vez**. Depois disso, as próximas atualizações funcionam pelo botão.

Os secrets `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS` e `KEY_PASSWORD` já estão configurados no repositório. Para gerar o base64 do keystore manualmente:
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("android\app\upload-keystore.jks"))
```


## Estrutura do projeto

```
app-producao-calcados/
├── lib/
│   ├── main.dart                 # Ponto de entrada e roteamento
│   ├── models/
│   │   ├── injetora.dart         # Modelo de dados da injetora
│   │   ├── modelo_sapato.dart    # Modelo de dados do sapato
│   │   ├── dosagem.dart          # Modelo de dados da dosagem
│   │   └── historico.dart        # Modelo de dados do histórico
│   ├── services/
│   │   ├── db_service.dart       # Banco de dados SQLite local
│   │   └── sync_service.dart     # Sincronização com nuvem e export CSV
│   ├── screens/
│   │   ├── identificacao_screen.dart   # Tela de nome do usuário
│   │   ├── home_screen.dart            # Navegação principal (4 abas)
│   │   ├── injetoras_screen.dart       # Lista de injetoras
│   │   ├── cadastro_injetora_screen.dart  # Formulário de injetora
│   │   ├── detalhe_injetora_screen.dart # Detalhe da injetora (modelos+dosagens)
│   │   ├── modelos_screen.dart         # Lista de modelos
│   │   ├── cadastro_modelo_screen.dart # Formulário de modelo
│   │   ├── dosagens_screen.dart        # Lista de dosagens
│   │   ├── cadastro_dosagem_screen.dart # Formulário de dosagem
│   │   └── historico_screen.dart       # Tela de histórico
│   └── widgets/
│       ├── botao_grande.dart       # Botão grande para uso com luvas
│       └── mensagem_confirmacao.dart # Confirmação visual ao salvar
├── pubspec.yaml                  # Dependências do Flutter
└── README.md                     # Este arquivo
```

## Pré-requisitos

- [Flutter SDK](https://docs.flutter.dev/get-started/install) instalado
- Um emulador Android ou um celular Android com depuração USB ativada

## Como instalar e rodar

### 1. Entrar na pasta do projeto

```powershell
cd C:\Users\Bruno\Desktop\Pastas e Tals\Maquina\app-producao-calcados
```

### 2. Gerar arquivos nativos (Android/iOS)

Na primeira vez, rode:

```powershell
flutter create .
```

Isso cria as pastas `android/`, `ios/`, etc.

### 3. Instalar dependências

```powershell
flutter pub get
```

### 4. Rodar em emulador ou celular

```powershell
flutter run
```

Se tiver um celular conectado com depuração USB, o app será instalado nele. Caso contrário, abre no emulador.

## Como gerar o APK para testar

### APK de debug (para testes)

```powershell
flutter build apk --debug
```

O APK será gerado em:
```
build/app/outputs/flutter-apk/app-debug.apk
```

### APK de release (para produção)

```powershell
flutter build apk --release
```

O APK será gerado em:
```
build/app/outputs/flutter-apk/app-release.apk
```

### Assinatura de release

O build de release usa a chave em `android/key.properties` e o keystore
`android/app/upload-keystore.jks`. Os dois ficam fora do Git.

```properties
storePassword=...
keyPassword=...
keyAlias=dluna
storeFile=upload-keystore.jks
```

Sem esse arquivo, o build de **release** falha de propósito — um APK assinado
com a chave de debug não instala por cima do app real e não prova de onde veio.
O build de debug continua funcionando sem keystore. Para conferir a assinatura:

```powershell
& "$env:ANDROID_HOME\build-tools\36.0.0\apksigner.bat" verify --print-certs `
  build\app\outputs\flutter-apk\app-release.apk
```

**Guarde o keystore e as senhas em local seguro.** Trocar a chave depois
impede a atualização por cima de uma instalação existente.

### Publicação automática (GitHub Actions)

- `.github/workflows/ci.yml`: roda `flutter analyze` e `flutter test` em cada
  push/PR.
- `.github/workflows/release.yml`: ao enviar uma tag `v*`, roda os testes,
  gera o APK **arm64-v8a** assinado, cria o `latest.json` e publica os dois no
  GitHub Releases (é de onde o app baixa as atualizações).

Configure os secrets `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS` e
`KEY_PASSWORD` no repositório. Para gerar o base64 do keystore:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("android\app\upload-keystore.jks"))
```

Para publicar:

```powershell
git tag v1.8.2
git push origin v1.8.2
```

### Gerar com nome amigável (DLunaInjetados)

```powershell
# Três APKs menores, um por arquitetura, em dist/
.\scripts\gerar_apk.ps1

# Um único APK compatível com todos os celulares, em dist/DLunaInjetados.apk
.\scripts\gerar_apk.ps1 -Universal
```

Os nomes gerados em `dist/` são os mesmos usados em `updates/latest.json`:
`DLunaInjetados-armeabi-v7a.apk`, `DLunaInjetados-arm64-v8a.apk` e
`DLunaInjetados-x86_64.apk`.

### Reduzindo o tamanho do APK

- Prefira **um APK por arquitetura**: `flutter build apk --release --split-per-abi`. Cada arquivo gerado em `build/app/outputs/flutter-apk/` fica bem menor que o APK universal.
- Dependências que não eram usadas (`csv`, `pdf` e `printing`) foram removidas do projeto.
- Os recursos do Android foram limitados aos idiomas `pt` e `en`.
- O maior componente restante é o ML Kit (leitura de imagem). Ele é necessário para a importação por foto e por isso não deve ser removido. O R8 está ativo (`isMinifyEnabled`/`isShrinkResources`); se a leitura de imagem falhar no release, confira `android/app/proguard-rules.pro` antes de desligar o R8.

### Aplicativo para Windows

Requer Windows 10 ou superior e o Visual Studio Build Tools com a carga
**Desenvolvimento para desktop com C++**.

```powershell
flutter config --enable-windows-desktop
flutter pub get
flutter build windows --release
```

O executável e os arquivos necessários ficam em
`build/windows/x64/runner/Release/`. Para distribuir o app, compartilhe a pasta
Release completa; não envie somente o arquivo `.exe`.

Para assinar o APK de release, configure o arquivo `android/key.properties` e o `android/app/build.gradle` conforme a documentação do Flutter:
https://docs.flutter.dev/deployment/android

## Sincronização com nuvem (Supabase)

O app agora sincroniza com o Supabase, mantendo o SQLite local como cache para funcionar offline.

### Como configurar o Supabase

#### 1. Criar o projeto no Supabase
- Acesse [supabase.com](https://supabase.com) e crie um novo projeto.
- Anote a **URL do projeto** e a **anon key** (Project Settings > API).

#### 2. Rodar o schema SQL
- No painel do Supabase, vá em **SQL Editor**.
- Cole o conteúdo do arquivo `supabase/schema.sql` e execute.
- Isso cria as tabelas `injetoras`, `modelos_sapato`, `materiais`, `calcados`, `injetora_modelos`, `aquecimentos_modelo`, `parametros`, `matriz_qualidade` e `historico` com RLS habilitado e **sem nenhuma policy** (nega por padrão: a chave publicável não lê nem grava nada).
- Se o projeto já tinha o schema anterior, execute também `supabase/migrations/20261130_add_injetora_modelos_updated_at.sql` no SQL Editor para habilitar a sincronização dos vínculos.
- Para projetos existentes, execute `supabase/migrations/20261130_add_matriz_qualidade.sql` para habilitar a nova Matriz de qualidade.
- Execute `supabase/migrations/20261130_add_peso_calcado.sql` para adicionar o peso real do calçado às numerações existentes.
- Execute `supabase/migrations/20261203_modelos_pares_por_hora.sql` para adicionar o campo **pares por hora** aos modelos.
- Execute `supabase/migrations/20261203_sync_tempo_real.sql` para habilitar o Realtime e as alterações aparecerem quase na hora nos outros aparelhos. Sem essa migração o app continua atualizando pela verificação a cada 30 segundos.
- Para projetos existentes, execute `supabase/migrations/20261201_materiais_aquecimento_modelo.sql`. Ela cria o catálogo de materiais e migra os aquecimentos antigos por numeração para o nível de injetora + modelo.
- Execute `supabase/migrations/20261204_observacoes_votos.sql` e `supabase/migrations/20261205_observacoes_votos_usuarios.sql` para habilitar a votação 👍👎 das Anotações. A segunda migração guarda o voto de cada pessoa e evita votos repetidos.
- Execute `supabase/migrations/20261207_perfis_nomes.sql` para criar a tabela `perfis` (nome de exibição de cada conta), o gatilho que cria o perfil no cadastro e o preenchimento das contas existentes com o prefixo do e-mail.
- Execute **obrigatoriamente** `supabase/migrations/20261208_fabrica_acesso.sql`. Ela cria o **código de acesso da fábrica**, a tabela de membros e troca as policies: só quem entrou com o código lê e grava. A partir dela o acesso **anônimo é revogado**.
- Execute `supabase/migrations/20261214_trava_acesso_fabrica.sql` depois de qualquer alteração de acesso (ou de novo por segurança). Ela é idempotente e garante que o papel `anon` não tenha nenhum privilégio nem policy permissiva sobrando. A antiga `20261130_restore_anon_sync.sql` foi **removida do repositório** por reabrir o banco inteiro para quem tivesse a chave publicável.
- Execute `supabase/migrations/20261215_quem_criou_pode_excluir.sql` para gravar o autor de cada registro e impedir que outra conta exclua o que não adicionou. Ela pode ser executada mais de uma vez. Registros que já existiam ficam sem dono e continuam editáveis; a exclusão deles fica com o administrador.
- Execute `supabase/migrations/20261214_papeis_admin_operador.sql` para criar os papéis **admin** e **operador**. O membro mais antigo vira administrador se ainda não houver nenhum; a área de usuários só aparece para admins.
- Execute `supabase/migrations/20261214_limite_tentativas_codigo.sql` para limitar o código da fábrica a **5 tentativas** por conta, com bloqueio de 15 minutos. O limite fica no servidor, não no aplicativo.
- Execute `supabase/migrations/20261215_dispositivos.sql` para registrar os aparelhos e permitir a revogação pela Área Admin.
- Execute `supabase/migrations/20261215_presenca_usuarios.sql` para habilitar a aba **Usuários**: status de presença, sinal a cada 60 segundos, autor no histórico e as funções `listar_usuarios`/`atividade_usuario`. A função devolve o status efetivo e esconde o valor real de quem escolheu **Invisível**; a policy só deixa cada membro alterar a própria linha e a coluna de status.
- Execute `supabase/migrations/20261215_retencao_dados.sql` para expurgar exclusões confirmadas com mais de 30 dias (esta versão ainda usa 5 anos para o histórico). Se o projeto tiver `pg_cron`, o agendamento diário é criado automaticamente; caso contrário, rode `SELECT public.expurgar_dados_antigos();` periodicamente.
- Execute `supabase/migrations/20261216_expurgo_seguro.sql` **depois** da anterior. Ela reduz a retenção do histórico para **24 meses**, faz o expurgo continuar mesmo quando uma tabela falha (com log em `expurgo_log`) e cria a função `limpar_exclusoes_confirmadas()` usada pelo botão **Limpar registros excluídos** — só o administrador pode chamar.
- Execute `supabase/migrations/20261216_autoria_historico.sql` para preencher o autor dos registros antigos e parar de atribuir atividade pelo nome de exibição. Rode depois da `20261215_presenca_usuarios.sql`; se rodar aquela de novo, rode esta em seguida.
- Execute `supabase/migrations/20261216_log_admin.sql` para registrar troca de papel, remoção de membro e revogação de aparelho em `log_admin`, visível apenas para administradores.
- Execute `supabase/migrations/20261217_historico_append_only.sql` para deixar o histórico **somente leitura**: revoga `UPDATE`/`DELETE`, separa as policies de leitura e inserção e carimba autor e nome pelo servidor. Se rodar uma versão antiga da `20261214_trava_acesso_fabrica.sql`, rode esta de novo.
- Execute `supabase/migrations/20261217_autoria_mural.sql` para carimbar o autor de `observacoes` e `matriz_qualidade` a partir de `perfis` e impedir que a edição troque o nome do autor.
- Execute `supabase/migrations/20261217_mural_limites.sql` para limitar o texto do mural a 2.000 caracteres e fechar a lista de tags no banco (`NOT VALID`; confira os registros antigos antes de validar).
- Execute `supabase/migrations/20261217_revogacao_aparelho.sql` para a revogação valer **na API**: o aparelho guarda a sessão do login, `tem_acesso()` nega a sessão revogada e a revogação encerra a sessão em `auth.sessions`. Sem ela, o bloqueio continua só na tela do aplicativo.
- Execute `supabase/migrations/20261218_votos_comentarios.sql` para dar autor a votos e comentários. Cada voto/comentário passa a ter tabela própria (`observacao_votos`, `observacao_comentarios`), o autor é carimbado por `auth.uid()`, e o JSON em `observacoes` vira só cópia de leitura recalculada pelo banco (gatilho `congela_json_mural`). JSON adulterado enviado pelo cliente é descartado.

- Execute `supabase/migrations/20261219_funcao_membros.sql` para adicionar as tags de função **Chefe**, **Misturador** e **Auxiliar**. O administrador escolhe uma tag por membro em **Usuários e aparelhos**; a tag aparece ao lado do nome e no **Meu Perfil**. A gravação passa pelo RPC `definir_funcao`, que confere se quem chamou é administrador.

Passo a passo de painel, backup, keystore e manifesto: [docs/operacao-seguranca.md](docs/operacao-seguranca.md).

#### 3. Identificação dos operadores
- No cadastro, o campo **Seu nome** define como a pessoa aparece nas anotações, votos e registros. O e-mail serve só para entrar.
- O nome oficial fica na tabela `perfis`. Para trocar, rode no **SQL Editor**:
  ```sql
  SELECT p.id, u.email, p.nome
    FROM public.perfis p
    JOIN auth.users u ON u.id = p.id
   ORDER BY p.nome;

  UPDATE public.perfis SET nome = 'Bruno' WHERE id = '<id-do-usuario>';
  ```
- O app busca o nome em `perfis` ao entrar e ao abrir; se a conta não tiver nome, mostra o aviso **Falta o seu nome** com a opção de criar na hora.
- **Exclusão:** só quem adicionou o registro vê o diálogo de exclusão. Os demais membros podem editar normalmente. A checagem aparece na tela (`lib/utils/exclusao.dart`), é reforçada no banco local (`DbService.podeExcluir`) e no Supabase pelos gatilhos da migration `20261215_quem_criou_pode_excluir.sql`. Um registro criado em outro aparelho mantém o autor original ao sincronizar.
- A chave publicável do Supabase não é um segredo — ela fica dentro do APK. Por isso a proteção de verdade fica no banco: sem ser **membro** da fábrica (migration `20261208_fabrica_acesso.sql`), a chave sozinha não lê nem grava nada.

#### 4. Código da fábrica (acesso)
- Depois do login, o app pede o **código da fábrica**. Sem ele a conta não vira membro e o banco não libera dados.
- O código é gerado pela migration e fica na tabela `acesso_fabrica`. Para ver:
  ```sql
  SELECT codigo FROM public.acesso_fabrica;
  ```
- Para trocar por um código seu, use **algo longo e aleatório** (o código gerado pela migration tem 12 caracteres de um alfabeto de 32, o que é forte). **Evite** nomes da empresa, datas, placas ou senhas curtas. A partir da migration `20261214_limite_tentativas_codigo.sql`, o servidor bloqueia a conta por 15 minutos depois de 5 tentativas erradas — mesmo que alguém chame a API direto.
  ```sql
  UPDATE public.acesso_fabrica
     SET codigo = '<gere-um-codigo-aleatorio-longo>'
   WHERE id;
  ```
- Quem já entrou continua dentro; o código novo vale para as próximas contas.
- Ao trocar o código, contas que já são membros continuam com acesso: se quiser expulsar todo mundo, apague a tabela `membros` depois de trocar o código.
- Para remover alguém da fábrica:
  ```sql
  DELETE FROM public.membros WHERE user_id = '<id-da-pessoa>';
  ```

#### 5. Configurar o app
- O arquivo `lib/config/supabase_config.dart` é versionado e contém a URL e a chave publicável da fábrica.
- A chave publicável é usada no app cliente; nunca use nem inclua a chave `service_role` no aplicativo.
- O arquivo `lib/config/supabase_config.example.dart` serve de referência para outros projetos.

#### 5.1 Segurança do repositório (repositório público)
O repositório é público porque o celular baixa o APK direto das releases. Por isso:
- **Nunca** commite `android/key.properties`, `*.jks`, `*.apk`, `.env`, `service_role` ou qualquer chave privada. O `.gitignore` já bloqueia esses arquivos, e o histórico foi conferido: nada disso está no Git.
- A chave publicável do Supabase está no código de propósito — ela vai dentro do APK e não é segredo. Quem protege os dados é o RLS (membro da fábrica).
- Quem tiver permissão de **escrita** no repositório consegue criar uma tag `v*` e publicar uma atualização assinada para todos os aparelhos. No GitHub, ative:
  1. **2FA** na conta e em todos os colaboradores.
  2. **Branch protection** em `main` (exigir PR/review, bloquear force-push).
  3. **Tag protection** para `v*` (ou um Environment `release` com revisores obrigatórios) ligado aos secrets de assinatura em Settings → Environments.
  4. **Actions → General → Workflow permissions**: deixar em "Read repository contents" por padrão (os workflows já declaram o mínimo necessário).
  5. **Secret scanning / Push protection** habilitados.
- Se algum segredo vazar: troque primeiro (chave/código/senha), depois limpe o histórico — só apagar o arquivo não basta, pois ele continua nos commits antigos.

#### 6. Gerar o APK
```powershell
flutter pub get
flutter build apk --debug
```

### Como testar offline
1. Sem internet, crie uma injetora, modelo ou dosagem normalmente. Os dados ficam salvos localmente (SQLite) marcados como "não sincronizados".
2. Reconecte à internet.
3. Ao reconectar à rede, o app tenta sincronizar automaticamente. Se o app estava fechado ou suspenso, a sincronização é tentada ao abri-lo ou retomá-lo. O botão de nuvem permite iniciar a sincronização manualmente.
4. Verifique que os dados aparecem no painel do Supabase (Table Editor) e em outro aparelho com o mesmo projeto.

### Estrutura de arquivos relacionados
```
supabase/schema.sql          # SQL para criar tabelas no Supabase
supabase/migrations/20261208_fabrica_acesso.sql  # código da fábrica + RLS por membro
supabase/migrations/20261215_quem_criou_pode_excluir.sql  # autor do registro + trava de exclusão
supabase/migrations/20261215_presenca_usuarios.sql  # status da equipe, sinal e atividade
lib/utils/exclusao.dart          # Aviso "só quem adicionou pode excluir"
lib/utils/status_presenca.dart   # Regra de status efetivo (10 min, invisível, offline)
lib/utils/presenca_visual.dart   # Cores e textos da equipe
lib/models/presenca.dart         # Membro, lista e atividade
lib/services/presenca_service.dart  # Sinal a cada 60 s, lista e atividade com cache
lib/screens/usuarios_presenca_screen.dart  # Aba pública Usuários
lib/screens/usuario_atividade_screen.dart  # Atividade de um membro
lib/screens/escolher_status_sheet.dart     # Folha do próprio status
lib/screens/usuarios_screen.dart            # Administração de membros e aparelhos
lib/utils/log_seguro.dart        # Redação de dados sensíveis nos logs
lib/services/retencao_service.dart  # Prazos e limpeza do banco local
lib/services/cache_local_service.dart  # Temporários e imagens
lib/services/diagnostico_armazenamento.dart  # Medição do espaço usado
lib/services/acesso_fabrica.dart  # Entrar na fábrica e checar membro
lib/screens/entrar_fabrica_screen.dart     # Tela do código da fábrica
lib/config/supabase_config.dart   # URL e chave publicável do Supabase (versionado)
lib/config/supabase_config.example.dart  # Exemplo com placeholders
lib/services/db_service.dart   # Banco local SQLite com soft delete e sincronizado
lib/services/sync_service.dart # Sincronização com Supabase (upsert/download)
lib/services/app_update_service.dart # Verificação e download de atualizações Android
lib/screens/conflitos_screen.dart  # Tela para resolver conflitos de sincronização
lib/screens/home_screen.dart   # Botão de sincronizar e sincronização ao abrir
```


## Tecnologias

- **Flutter** (interface)
- **SQLite** (`sqflite`) — banco local offline
- **Dart** (linguagem)
- **Material Design 3**

---

Feito para uso no chão de fábrica. ✨ Botões grandes, pouco texto, campos numéricos e confirmação visual ao salvar.
