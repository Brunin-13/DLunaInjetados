import 'package:material_ui/material_ui.dart';

import '../config/paleta.dart';

/// Notas de atualização exibidas na aba Configurações.
///
/// A versão mais recente deve ficar sempre no topo da lista. Ao publicar uma
/// nova versão, acrescente um novo [VersaoNotas] aqui, agrupando as mudanças
/// em [CategoriaNovidade].
class PatchNotesScreen extends StatelessWidget {
  const PatchNotesScreen({super.key});

  static const List<VersaoNotas> versoes = [
    VersaoNotas(
      versao: '1.10.4',
      build: 41,
      data: '23/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          '?rea Admin: bot?o de keepalive manual do banco (somente administrador), que registra atividade no Supabase para ajudar a evitar pausa por inatividade.',
          '?rea Admin: painel de status do banco com ?ltimo ping manual, total de registros e estimativa de dias restantes da janela de inatividade.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Sincroniza??o: refor?o no tratamento de reenvio duplicado do hist?rico quando o erro vem em formato diferente.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Seguran?a/dados: nova migration com valida??es no banco (CHECK) para valores num?ricos inv?lidos e limites de texto em observa??es, sem quebrar dados antigos.',
          'Supabase: migration nova com tabela/fun??es RPC de keepalive administrativo protegidas para admin.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.10.3',
      build: 39,
      data: '21/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Republica a correção da sincronização do histórico: reenvio de registro já salvo no Supabase (duplicate key historico_pkey) não falha mais a sincronização.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Botões de editar/excluir com área de toque maior (48x48) e mais espaço; botão Colar com alvo 48x48.',
          'Tags do mural: 5 mais recentes primeiro e seção "Outras".',
          'Dosagem, Fluxo e Pressão: item sem valor preenchido destacado em laranja com ícone de alerta.',
        ]),
        SecaoNovidades(CategoriaNovidade.removido, [
          'Importação de configuração por foto/caderno ("Ler caderno ou imagem") e sistema OCR relacionado.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.10.2',
      build: 38,
      data: '21/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Sincronização: corrige o erro "duplicate key ... historico_pkey" ao reenviar um registro de histórico que já existia na nuvem (o reenvio é ignorado e marcado como sincronizado).',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Botões de editar/excluir nos cards de numeração e modelo com área de toque maior (48x48) e mais espaço entre eles; botão Colar na configuração geral também com alvo 48x48.',
          'Seletor de tag do mural: mostra primeiro as 5 tags mais usadas recentemente e agrupa as demais em "Outras".',
          'Dosagem, Fluxo e Pressão: item sem valor preenchido fica destacado em laranja com ícone de alerta (status Completo/Incompleto mantido).',
        ]),
        SecaoNovidades(CategoriaNovidade.removido, [
          'Importação de configuração por foto/caderno ("Ler caderno ou imagem") e todo o sistema de leitura OCR relacionado.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.10.1',
      build: 37,
      data: '14/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Tags de função na equipe: Chefe, Misturador e Auxiliar. O '
              'administrador escolhe a tag de cada membro em Usuários e '
              'aparelhos; ela aparece ao lado do nome e no Meu Perfil.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.10.0',
      build: 36,
      data: '14/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Copiar configuração entre máquinas: o botão de copiar no topo da '
              'máquina abre um painel com todos os modelos, as numerações e os '
              'valores. Dá para copiar um modelo ou tudo de uma vez para outra '
              'máquina que compartilhe o mesmo modelo.',
          'Copiar várias numerações de uma vez: no painel de uma numeração, '
              'selecione quantas quiser ou toque em "Todas". Cada uma vai para '
              'a mesma numeração na máquina de destino, em uma única operação.',
          'Área Admin: nova central para administradores com membros, papéis, '
              'aparelhos, backup, armazenamento e registro de ações.',
          'Registro de ações: mostra quem trocou papel, removeu membro, '
              'autorizou ou revogou um aparelho, com data e contexto.',
          'Revogação de aparelho de verdade: ao revogar, a sessão é encerrada '
              'no servidor e o aparelho deixa de ler e gravar na nuvem. Ao '
              'abrir o app, ele mostra a tela de acesso revogado.',
          'Equipe em tempo real em Mais → Usuários: status, último sincronismo, '
              'alterações do dia e atividade recente de cada membro.',
          'Presença automática: o app envia um sinal a cada 60 segundos, fica '
              'Ausente após 10 minutos sem uso e Offline após 10 minutos sem '
              'sinal. Quem escolhe Invisível aparece como Offline para os outros.',
          'Backup diário testado: o app guarda as 7 cópias mais recentes, testa '
              'a restauração e permite voltar a uma cópia anterior.',
          'Armazenamento e retenção: prazos ajustáveis para histórico, mural e '
              'registros excluídos, sem apagar nada que ainda não subiu.',
          'Privacidade: aviso interno explica o que é guardado, para quê, por '
              'quanto tempo e quem vê, além dos direitos da equipe (LGPD).',
          'Manutenção da sincronização: uma tela mostra o que está pendente e '
              'permite tentar de novo sem esperar o próximo ciclo.',
          'Central de atualizações: instalação e notas de versão reunidas em um '
              'só lugar, com conferência do SHA-256 antes de instalar.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Corrige o app abrir vazio depois de entrar com o código da fábrica '
              'em uma conta nova: o vínculo é conferido e a carga completa é '
              'refeita.',
          'Corrige a sincronização: registros pendentes não ficam mais presos e '
              'um registro problemático não bloqueia os demais.',
          'Dados antigos da nuvem não sobrescrevem mais os novos, e alterações '
              'feitas sem internet não geram mais conflito falso.',
          'Corrige os votos das Anotações: quem votou antes de entrar na conta '
              'mantém o voto, sem aparecer votando duas vezes.',
          'Corrige contadores e cadastros que mostravam "FormatException" ao '
              'abrir painel, ficha ou importação com dados antigos incompletos.',
          'Corrige a migração do banco, que podia ser pulada em instalações '
              'antigas; o app refaz as tabelas que faltarem.',
          'Corrige a leitura por imagem para não confundir códigos de modelo '
              'com dosagem e para aproveitar o que conseguiu ler quando uma '
              'célula falha.',
          'Corrige fichas técnicas com texto corrompido, que derrubavam a '
              'sincronização inteira.',
          'Corrige desvincular um modelo da máquina deixando registros soltos; '
              'agora a exclusão é feita por inteiro.',
          'Atualização recusada quando o manifesto não traz o SHA-256 do APK, '
              'em vez de instalar um arquivo sem conferência.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Configurações → Atualizações mostra uma bolinha laranja ao lado da '
              'seta quando existe versão publicada mais nova que a instalada.',
          'Painel: os parâmetros por numeração ficam recolhidos por padrão, '
              'deixando a visão geral mais limpa.',
          'Menu Mais reorganizado, com Histórico logo abaixo de Anotações e as '
              'telas de administração agrupadas.',
          'Histórico: tocar em uma alteração abre o detalhe campo por campo, '
              'com valor antigo, valor novo, autor e local.',
          'Valores: não é possível sair da tela nem trocar de numeração sem '
              'salvar ou confirmar que quer descartar as alterações.',
        ]),
        SecaoNovidades(CategoriaNovidade.removido, [
          'Botão separado de peso na lista de numerações (o peso fica em '
              'Valores).',
          'Guia antigo de 5 passos do "Como usar o aplicativo", substituído '
              'pelo tour completo.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.2.8',
      build: 35,
      data: '09/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Novo tour completo em "Como usar o aplicativo": 14 etapas pelas '
              'telas do app, com o caminho do menu, dicas, barra de progresso e '
              'atalho para ir direto a qualquer seção. Também abre pelas '
              'Configurações e pela tela de boas-vindas.',
          'Histórico: tocar em uma alteração abre uma tela cheia com o que '
              'mudou campo por campo, o valor antigo e o novo, quem fez e onde '
              'aconteceu.',
          'Classificar peça: a máquina agora é opcional ("Sem máquina"). Sem '
              'máquina, o app mostra todos os modelos e a Matriz reúne essas '
              'peças no grupo "Sem máquina".',
          'Peso do calçado: virou um campo da própria tela de Valores, abaixo '
              'de Pressão e acima de Tempo de ciclo, salvo junto com os demais '
              'e exibido como pílula na lista de numerações.',
          'Setas nos cantos da tela de Valores para ir à numeração anterior ou '
              'seguinte sem voltar. A seta some quando está na primeira ou na '
              'última numeração.',
          'Antes de abrir o instalador de atualização, o app guarda uma cópia '
              'do banco e restaura sozinho se o banco sumir ou corromper depois '
              'de atualizar.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Corrige o app abrir vazio depois de entrar com o código da fábrica '
              'em uma conta nova: o vínculo é conferido e a carga completa é '
              'refeita.',
          'Corrige a sincronização: registros pendentes não ficam mais presos e '
              'um registro problemático não bloqueia os demais.',
          'Dados antigos da nuvem não sobrescrevem mais os novos, e alterações '
              'feitas sem internet não geram mais conflito falso. A comparação '
              'agora considera o formato de cada tabela.',
          'Corrige os votos das Anotações: quem votou antes de entrar na conta '
              'mantém o voto, sem aparecer votando duas vezes.',
          'Corrige contadores e cadastros que mostravam "FormatException" ao '
              'abrir painel, ficha ou importação com dados antigos incompletos.',
          'Corrige a migração do banco, que podia ser pulada em instalações '
              'antigas; o app refaz as tabelas que faltarem.',
          'Corrige a leitura por imagem para não confundir códigos de modelo '
              '(como "SB12") com dosagem e para aproveitar o que conseguiu ler '
              'quando uma célula falha.',
          'Corrige fichas técnicas com texto corrompido, que derrubavam a '
              'sincronização inteira.',
          'Corrige desvincular um modelo da máquina deixando registros soltos; '
              'agora a exclusão é feita por inteiro.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Menu Mais: Histórico agora aparece logo abaixo de Anotações.',
          'Histórico: o filtro usa o mesmo seletor de opções do restante do app.',
          'Classificar peça: seletores de máquina, modelo e numeração no padrão '
              'do app, com seções organizadas.',
          'Valores: não é possível sair da tela nem trocar de numeração sem '
              'salvar ou confirmar que quer descartar as alterações.',
          'Valores: depois de salvar, a tela continua aberta para preencher a '
              'numeração seguinte.',
          'Lista de numerações: o peso aparece junto de dosagem, fluxo e '
              'pressão, no mesmo estilo.',
          'Painéis e listas: máquinas sem nome ou registros sem máquina não '
              'quebram mais a exibição.',
        ]),
        SecaoNovidades(CategoriaNovidade.removido, [
          'Botão separado de peso na lista de numerações (agora o peso fica em '
              'Valores).',
          'Guia antigo de 5 passos do "Como usar o aplicativo", substituído '
              'pelo tour completo.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.2.6',
      build: 33,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Corrige o aviso "DLuna Calcados não está respondendo" ao ler a '
              'foto: o tratamento da imagem agora roda em segundo plano, sem '
              'travar a tela.',
          'A leitura ficou mais leve: os tratamentos extras só são testados '
              'quando a primeira tentativa reconhece pouca coisa.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.2.5',
      build: 32,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Toque na foto da configuração para abrir em tela cheia, com zoom '
              'por dois dedos, e conferir a tabela enquanto revisa o texto.',
          'Antes de salvar, o app avisa quais numerações ficaram faltando na '
              'sequência (por exemplo, 35, 37, 38 e 39) e deixa corrigir ou '
              'salvar mesmo assim.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.2.4',
      build: 31,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Leitura de imagem muito mais completa: a foto é ampliada, tratada '
              'com contraste e testada em várias versões (realce, preto e '
              'branco e limiar por região). O app junta o que cada tentativa '
              'conseguiu ler e corrige pequenas inclinações.',
          'O texto reconhecido para revisão agora reúne as linhas de todas as '
              'tentativas, facilitando completar o que faltou.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'O APK da atualização agora é baixado em 4 partes ao mesmo tempo, '
              'aproveitando melhor a internet. Se uma parte falhar, ela '
              'retoma de onde parou; se o servidor não aceitar, o app volta '
              'sozinho para o download normal.',
          'O app não usa mais códigos esquisitos do OCR (como "3524A" ou '
              '"35i11") como nome do modelo ou dosagem.',
          'Quando a leitura fica fraca, o app avisa para conferir o texto '
              'antes de salvar.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.2.3',
      build: 30,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Ao ler uma configuração por imagem, se o modelo reconhecido já '
              'existir (por exemplo, 2025), as numerações e dosagens vão '
              'direto para a configuração desse modelo.',
          'Novo campo "Salvar em" para escolher um modelo já cadastrado ou '
              'criar um modelo novo.',
          'A injetora do modelo é escolhida automaticamente quando houver '
              'apenas uma vinculada.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Leitura de imagem bem mais precisa: a foto é ampliada, ganha '
              'contraste e nitidez antes do reconhecimento.',
          'O app testa as quatro orientações da foto e usa a que reconheceu '
              'melhor.',
          'Numerações escritas em faixa, como "33/34 140", são separadas em '
              'duas numerações.',
          'Aceita seta e mais separadores entre numeração e dosagem, e ignora '
              'números soltos que não sejam dosagem.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.2.2',
      build: 29,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Novo menu "Meu Perfil", com o nome que aparece no app e o e-mail '
              'de acesso.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'O menu do perfil agora tem só Configurações, Meu Perfil, Como usar '
              'o aplicativo e Sair da conta.',
          'Os três pontos das anotações ficaram no canto superior direito do '
              'cartão.',
          'As anotações mostram até 7 linhas de texto, com leitura mais '
              'confortável.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Textos do Diagnóstico de sincronização estavam com acentos '
              'quebrados e foram corrigidos.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.2.1',
      build: 28,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Aviso de atualização na tela Início, com o botão "Ver" para abrir a '
              'tela de Atualizações e um botão para esconder o aviso.',
          'O download do APK agora retoma de onde parou quando a conexão cai, '
              'tentando até 3 vezes antes de mostrar erro.',
          'No cadastro de conta, um campo "Seu nome" define como a pessoa '
              'aparece no app — o e-mail não é mais usado como nome.',
          'Os nomes ficam na tabela `perfis` do banco, que o administrador '
              'pode editar pelo SQL Editor.',
          'Conta sem nome recebe um aviso com a opção de criar o nome na hora.',
          'Diagnóstico de sincronização e Ver conflitos de sincronização agora '
              'também estão em Configurações.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Botões de curtir e não curtir das anotações ficaram compactos, na '
              'mesma linha do autor e da data.',
          'Mensagens de erro de atualização deixaram de mostrar o endereço '
              'completo do GitHub e agora explicam o que fazer.',
          'Entrar em uma conta existente não troca mais o nome pelo prefixo do '
              'e-mail.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.2',
      build: 27,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.removido, [
          'Opção "Trocar nome" do menu. O nome aparece a partir da conta; se '
              'precisar mudar, ajuste no banco de dados.',
          'Atalhos "Configurações" e "Como usar o aplicativo" da seção Mais. '
              'Os dois continuam no menu do topo.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'O aviso de nome vazio nas Anotações agora orienta a pedir o ajuste '
              'ao administrador, sem botão de edição.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.1',
      build: 26,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Nova tela Atualizações, com a versão instalada, a versão publicada, '
              'as notas e o botão "Baixar e instalar".',
          'Atalho para abrir a página da release no navegador e baixar o APK '
              'manualmente.',
          'Configurações agora tem a entrada Atualizações, além do menu '
              '"Verificar atualizações".',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'A verificação mostra mensagens claras quando falta internet, quando '
              'demora demais ou quando ainda não há versão publicada.',
          'O botão "Verificar atualizações" agora abre a tela de Atualizações em '
              'vez de apenas um aviso.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.9.0',
      build: 25,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Anotações: cada voto agora é identificado pela conta (id do Supabase), '
              'e não mais pelo nome. Alternar entre 👍 e 👎, remover o voto e '
              'editar a anotação continuam funcionando.',
          'Configurações: novo Diagnóstico de sincronização, com conexão, conta, '
              'última sincronização, registros pendentes e conflitos em um só '
              'lugar.',
          'Injetoras: a aba Aquecimento voltou, mostrando o aquecimento de cada '
              'modelo vinculado à máquina.',
          'iPhone/iPad: permissões de câmera e de fotos declaradas para importar '
              'fichas por imagem.',
          'Acessibilidade: leitores de tela descrevem os botões de voto e os '
              'gráficos do painel.',
          'Publicação: APK de release assinado com chave própria e geração '
              'automática pelo GitHub Actions ao enviar uma tag.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Os totais de votos são recalculados a partir de quem votou — no '
              'aparelho e no servidor —, corrigindo contagens antigas infladas.',
          'Se o seu nome estiver vazio, a tela de Anotações avisa e oferece um '
              'botão para defini-lo.',
          'O botão voltar do celular (e o gesto de voltar) não fecha mais o '
              'aplicativo: ele retorna para o Início.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Datas, menus de texto e diálogos internos agora aparecem em português '
              'do Brasil.',
          'Tipografia unificada: os textos usam os tamanhos do tema (fonte Inter) '
              'em vez de tamanhos soltos.',
          'Botões de voto das Anotações maiores, com área de toque de 48 dp.',
          'Gráficos do painel se adaptam a fontes grandes, sem cortar valores.',
          'APK menor: o R8 agora remove código e recursos não usados, com regras '
              'para a leitura de imagem continuar funcionando.',
        ]),
        SecaoNovidades(CategoriaNovidade.removido, [
          'Tela de identificação antiga, que não era mais usada.',
          'Arquivos e imagens que não eram utilizados pelo aplicativo.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.8.1',
      build: 24,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Votação das Anotações corrigida: cada pessoa vota uma vez, tocar de '
              'novo no mesmo botão remove o voto e dá para alternar entre 👍 e 👎.',
          'Editar uma anotação não zera mais os votos nem apaga os comentários.',
          'A votação também aparece no detalhe da anotação, com rótulos para '
              'leitores de tela e destaque no botão escolhido.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.8.0',
      build: 22,
      data: '05/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Novo visual em todo o aplicativo: cores, fonte Inter e espaçamento '
              'padronizados, com modo claro e escuro ajustados.',
          'Novo ícone com o símbolo de fábrica e tela de abertura na identidade '
              'DLuna.',
          'Início virou um painel: saudação, peças classificadas hoje, máquinas, '
              'modelos, pendências de sincronização, atalhos e últimas '
              'classificações.',
          'Status de sincronização no topo. Toque na pílula para ver pendências, '
              'conflitos e a última sincronização.',
          'No celular, navegação na parte de baixo (Início, Classificar, '
              'Máquinas e Mais). No computador, menu lateral fixo.',
          'Login repaginado, com mostrar/ocultar senha, "Lembrar senha" guardada '
              'com segurança e "Esqueci minha senha" por código.',
          'Anotações (antigo Mural de Recados): votação 👍👎, comentários, fixar, '
              'concluir e cores.',
          'Materiais: nova aba "Categorizar Mat." com categorias, subcategorias, '
              'matérias-primas e percentuais.',
          'Busca em Máquinas e Materiais, além das listas que já tinham.',
          'Cadastros de injetora, modelo, material, calçado e matriz com '
              'validação no próprio campo, seções organizadas e botão salvar '
              'fixo.',
          'Listas com carregamento animado e telas vazias explicando o próximo '
              'passo.',
          'Exclusões de anotações, materiais e categorias agora têm "Desfazer".',
          'Vibração leve em ações importantes no celular e respeito à opção '
              '"reduzir animações" do sistema.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Correções: seletor de modelo nos materiais, limite de 2.000 '
              'caracteres nas anotações, rascunho preservado e bloqueio de nomes '
              'duplicados.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.7.0',
      build: 21,
      data: '03/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Fichas técnicas: depois de copiar uma ficha, aparece um botão para '
              'colar ao lado de "Nova configuração". Ao tocar, a ficha copiada '
              'abre preenchida para você ajustar e salvar como nova.',
          'Modelos da injetora: quando já existe um modelo vinculado, o botão + '
              'para adicionar outro fica no canto superior direito do resumo.',
          'Fluxo e Pressão: tela redesenhada, com cada modelo em um card, barra '
              'de progresso e valores coloridos. Os botões de editar continuam '
              'no mesmo lugar.',
          'Calçados do modelo: o botão + para adicionar numeração ficou na barra '
              'superior. Cada numeração mostra se está Completa ou Incompleta, '
              'com os valores em destaque.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Fichas técnicas: campos de preenchimento mais claros e com texto '
              'legível no modo escuro. Os parâmetros ficaram em blocos '
              'organizados, sem palavras cortadas.',
          'Modo escuro: a troca nas configurações agora funciona na hora e a '
              'escolha fica salva ao fechar o aplicativo.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Injetoras: os ícones de configuração saíram da barra superior. Para '
              'vincular modelos, use o botão de adicionar no resumo da lista.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.6.0',
      build: 20,
      data: '03/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Correção: editar um modelo logo depois de sincronizar não gera mais '
              'conflito falso. O aparelho que fez a alteração mais recente é '
              'mantido, sem interromper o trabalho.',
          'A tela de avisos de conflito ficou mais estável e mostra uma opção de '
              'tentar de novo caso ocorra uma falha ao carregar.',
          'Busca mais rápida: a lista espera você parar de digitar por um '
              'instante antes de pesquisar, então o teclado não trava.',
          'Tela inicial abre mais rápido, com menos consultas ao banco.',
          'Sincronização em segundo plano mais econômica e abertura do app mais '
              'rápida.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Aplicativo mais fluido: as abas abrem na hora e não recarregam tudo '
              'ao trocar de tela. Ao voltar para uma aba, ela mantém a busca e a '
              'posição da rolagem.',
          'Histórico mais leve: mostra as 150 alterações mais recentes e carrega '
              'as anteriores automaticamente ao rolar a lista.',
          'Modelos de calçado: o lápis de edição saiu da lista. Para editar um '
              'modelo, abra-o e use a engrenagem no topo da tela.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.5.0',
      build: 18,
      data: '03/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Pares por hora no cadastro do modelo, aceitando números e letras '
              '(ex.: 120, 100-130, ~95). O valor aparece como descrição do '
              'modelo na lista.',
          'Novo botão de engrenagem dentro do modelo para editar o nome e os '
              'demais dados rapidamente.',
          'Tela de Notas de atualização na aba Configurações, com o resumo de '
              'cada versão.',
          'Limpeza automática e silenciosa dos dados que já foram confirmados '
              'no banco de dados, liberando espaço no aparelho.',
        ]),
        SecaoNovidades(CategoriaNovidade.ajustado, [
          'Aplicativo mais leve: dependências não utilizadas foram removidas e '
              'os recursos do Android foram reduzidos.',
        ]),
      ],
    ),
    VersaoNotas(
      versao: '1.4.0',
      build: 17,
      data: '02/12/2026',
      secoes: [
        SecaoNovidades(CategoriaNovidade.implementado, [
          'Nova aba Matriz dentro dos modelos: crie matrizes e configure o bico '
              'em mm.',
        ]),
        SecaoNovidades(CategoriaNovidade.arrumado, [
          'Leitura de imagem corrigida no APK: reconhece modelo, numerações, '
              'dosagens, fluxo e pressão, reaproveita o modelo existente e '
              'preenche as abas correspondentes.',
        ]),
        SecaoNovidades(CategoriaNovidade.removido, [
          'O bico foi removido da tela de classificação da produção e a opção '
              'Aquecimento saiu da tela da máquina.',
        ]),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Notas de atualização')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          itemCount: versoes.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    Icon(Icons.new_releases_outlined, color: cores.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Veja o que mudou em cada versão do aplicativo.',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: cores.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            final versao = versoes[index - 1];
            return _CartaoVersao(versao: versao, atual: index == 1);
          },
        ),
      ),
    );
  }
}

class _CartaoVersao extends StatelessWidget {
  final VersaoNotas versao;
  final bool atual;

  const _CartaoVersao({required this.versao, required this.atual});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Versão ${versao.versao}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (atual)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cores.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Atual',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cores.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              'Build ${versao.build} · ${versao.data}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            for (final secao in versao.secoes)
              if (secao.itens.isNotEmpty) _CartaoSecao(secao: secao),
          ],
        ),
      ),
    );
  }
}

/// Bloco colorido com o título da categoria e a lista de mudanças.
class _CartaoSecao extends StatelessWidget {
  final SecaoNovidades secao;

  const _CartaoSecao({required this.secao});

  @override
  Widget build(BuildContext context) {
    final temaEscuro = Theme.of(context).brightness == Brightness.dark;
    final cor = temaEscuro
        ? Color.lerp(secao.categoria.cor, Colors.white, 0.45)!
        : secao.categoria.cor;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cor.withValues(alpha: 0.30)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(secao.categoria.icone, size: 16, color: cor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    secao.categoria.titulo,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: cor,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: cor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${secao.itens.length}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: cor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final item in secao.itens)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Icon(
                        Icons.circle,
                        size: 6,
                        color: cor.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Categorias usadas para agrupar as mudanças de cada versão.
enum CategoriaNovidade {
  implementado(
    'Implementado',
    Icons.rocket_launch_rounded,
    Paleta.temaClaroSecundaria,
  ),
  arrumado('Arrumado', Icons.build_circle_outlined, Paleta.sucesso),
  ajustado('Ajustado', Icons.tune_rounded, Paleta.pendente),
  removido('Removido', Icons.delete_outline_rounded, Paleta.erro);

  const CategoriaNovidade(this.titulo, this.icone, this.cor);

  final String titulo;
  final IconData icone;
  final Color cor;
}

class SecaoNovidades {
  final CategoriaNovidade categoria;
  final List<String> itens;

  const SecaoNovidades(this.categoria, this.itens);
}

class VersaoNotas {
  final String versao;
  final int build;
  final String data;
  final List<SecaoNovidades> secoes;

  const VersaoNotas({
    required this.versao,
    required this.build,
    required this.data,
    required this.secoes,
  });

  /// Todas as mudanças da versão, na ordem das seções.
  List<String> get novidades => [for (final secao in secoes) ...secao.itens];
}
