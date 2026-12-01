# Controle de Produção - Fábrica de Calçados

App mobile (Android e iOS) para controle de produção em fábrica de calçados com injetoras, pensado para uso no chão de fábrica com luvas ou mãos sujas.

## O que o app faz

- **Acesso:** não exige conta. O operador informa apenas o nome, salvo neste aparelho.
- **Injetoras:** cadastro, edição e exclusão de máquinas. Cada uma mostra quantos modelos estão vinculados.
- **Modelos de sapato:** cadastro com nome, código, numerações, cor e observações. Inclui busca.
- **Importação por imagem (Android):** tira uma foto ou escolhe uma imagem para reconhecer localmente o modelo, as numerações e as dosagens. Revise e corrija os dados antes de salvar; configurações existentes não são sobrescritas.
- **Atualização no Android:** verifica uma nova versão ao abrir o app e permite baixar o APK do GitHub Releases. A instalação é confirmada pelo Android e preserva os dados locais.
- **Navegação por categorias:** telas agrupadas em menus verticais expansíveis; no celular, o menu abre pelo botão ☰, e no computador permanece visível à esquerda.
- **Peso do calçado:** peso real em gramas cadastrado por modelo e numeração, separado da dosagem da injetora.
- **Dosagem por peso:** vincula modelos a injetoras com peso em gramas, tempo de ciclo e observação. Uma máquina pode ter vários modelos, cada um com seu próprio peso.
- **Histórico:** registra quem alterou, o que mudou (valor antigo e novo) e quando. Filtrável por máquina ou modelo.
- **Offline-first:** funciona sem internet, salvando localmente no SQLite. Ao detectar que a rede voltou, tenta sincronizar automaticamente; também tenta novamente ao reabrir o app. O botão de nuvem continua disponível para sincronização manual.
- **Exportação:** exporta dados em CSV para compartilhar com o supervisor.
- **Atenção:** a sincronização usa acesso anônimo do Supabase. Qualquer pessoa com o aplicativo e sua chave publicável pode acessar os dados compartilhados; use somente com um grupo confiável e não armazene dados sensíveis.

## Telas

| Tela | O que faz |
|------|-----------|
| Injetoras | Lista todas as máquinas cadastradas. Botão "+" para adicionar. |
| Modelos | Lista todos os modelos de sapato com busca por nome/código. |
| Importar configuração | Disponível no Android, reconhece texto no aparelho e permite revisar numerações e dosagens antes de gravar. A imagem não é enviada à nuvem. |
| Atualizações | No Android, avisa quando há uma nova versão publicada no Supabase Storage. |
| Dosagens | Visão cruzada: máquina → modelo → peso. |
| Histórico | Todas as alterações registradas, com filtro. |

### Publicar atualizações do APK

O app procura o arquivo `latest.json` e os APKs nos assets do GitHub Release mais recente em `Brunin-13/DLunaInjetados`. O repositório precisa ser público para que os celulares baixem os arquivos sem credenciais. O arquivo `latest.json` é obrigatório como asset do Release; sem ele, o GitHub responde HTTP 404 ao verificar atualizações.

1. Antes de tornar público o repositório, revise o código e o histórico completo para remover credenciais privadas, chaves `service_role` e chaves de assinatura. Tornar o repositório público expõe todo o código e histórico.
2. Gere os instaladores separados por arquitetura com `flutter build apk --release --split-per-abi`.
3. No GitHub, crie um Release publicado (não rascunho nem pré-lançamento) e anexe os três APKs gerados em `build/app/outputs/flutter-apk/` e o arquivo `updates/latest.json`.
4. Em cada versão, incremente `version` e `build_number` em `pubspec.yaml`, atualize esses valores e as notas em `updates/latest.json`, gere os APKs e publique os quatro arquivos no novo Release.

Os nomes dos assets devem corresponder exatamente aos caminhos em `latest.json`. O app verifica a versão ao iniciar no Android; também é possível iniciar a verificação pelo menu do usuário. A atualização exige internet e a mesma assinatura/chave usada para instalar a versão anterior; o Android sempre pede confirmação para instalar. A primeira versão que contém o atualizador ainda precisa ser instalada e distribuída manualmente.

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
- Isso cria as tabelas `injetoras`, `modelos_sapato`, `calcados`, `injetora_modelos`, `parametros`, `matriz_qualidade` e `historico`, com RLS habilitado para sincronização anônima.
- Se o projeto já tinha o schema anterior, execute também `supabase/migrations/20261130_add_injetora_modelos_updated_at.sql` no SQL Editor para habilitar a sincronização dos vínculos.
- Para projetos existentes, execute `supabase/migrations/20261130_add_matriz_qualidade.sql` para habilitar a nova Matriz de qualidade.
- Execute `supabase/migrations/20261130_add_peso_calcado.sql` para adicionar o peso real do calçado às numerações existentes.
- Se você já executou `supabase/migrations/20261130_require_supabase_auth.sql`, execute `supabase/migrations/20261130_restore_anon_sync.sql` para permitir novamente a sincronização sem login. Não execute a migração `require_supabase_auth.sql` para esta versão.

#### 3. Identificação dos operadores
- Na primeira abertura, cada operador informa apenas o nome que deseja ver nos registros.
- O nome fica salvo localmente no aparelho e não é uma credencial nem uma restrição de acesso aos dados.
- A chave publicável do Supabase não é um segredo. As policies anônimas permitem leitura e alterações nos dados compartilhados, então não use esta configuração para dados confidenciais.

#### 4. Configurar o app
- Copie `lib/config/supabase_config.example.dart` para `lib/config/supabase_config.dart`.
- Preencha `supabaseUrl` e a chave publicável (anon) do projeto. Essa chave é usada no app cliente; nunca use nem inclua a chave `service_role` no aplicativo.
- O arquivo `supabase_config.dart` não é versionado (está no `.gitignore`).

#### 5. Gerar o APK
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
lib/config/supabase_config.dart   # URL e chave do Supabase (não versionado)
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
