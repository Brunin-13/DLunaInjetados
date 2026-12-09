import 'package:material_ui/material_ui.dart';

/// Uma etapa do tour guiado do aplicativo.
class _EtapaTour {
  final String secao;
  final String titulo;
  final String descricao;
  final IconData icone;
  final List<String> topicos;
  final String? caminho;
  final String? dica;

  const _EtapaTour({
    required this.secao,
    required this.titulo,
    required this.descricao,
    required this.icone,
    this.topicos = const [],
    this.caminho,
    this.dica,
  });
}

/// Tour completo aberto pelo botão "Como usar o aplicativo".
///
/// Cada etapa explica uma área do app e como chegar até ela. O usuário pode
/// avançar, voltar, pular ou tocar nos indicadores para ir direto a uma seção.
class TourAppScreen extends StatefulWidget {
  const TourAppScreen({super.key});

  static const List<_EtapaTour> _etapas = [
    _EtapaTour(
      secao: 'Boas-vindas',
      titulo: 'Bem-vindo ao DLuna',
      descricao:
          'O DLuna reúne o controle da produção de calçados injetados em um só '
          'lugar: máquinas, modelos, numerações, materiais, fichas técnicas e a '
          'classificação das peças.',
      icone: Icons.rocket_launch_rounded,
      topicos: [
        'Funciona mesmo sem internet: tudo fica salvo no aparelho.',
        'Quando a conexão volta, os dados sincronizam sozinhos com a fábrica.',
        'Cada pessoa entra com a própria conta e vê os mesmos dados da equipe.',
      ],
      dica:
          'Você pode rever este guia quando quiser em Mais → Como usar o aplicativo.',
    ),
    _EtapaTour(
      secao: 'Acesso',
      titulo: 'Conta e código da fábrica',
      descricao:
          'Entre com seu e-mail e senha. Na primeira vez, o app pede o código '
          'da fábrica para unir sua conta aos dados da equipe.',
      icone: Icons.vpn_key_rounded,
      topicos: [
        'O código da fábrica é informado uma única vez por conta.',
        'Todas as contas com o mesmo código compartilham os mesmos registros.',
        'Use "Meu Perfil" para trocar o nome exibido nas alterações e anotações.',
        'Para trocar de conta, use "Sair da conta" no menu do perfil.',
      ],
      caminho: 'Login → Código da fábrica',
      dica:
          'Peça o código da fábrica para o responsável. Sem ele, a conta fica '
          'sem acesso aos dados da equipe.',
    ),
    _EtapaTour(
      secao: 'Início',
      titulo: 'Seu painel de produção',
      descricao:
          'A aba Início mostra um resumo do dia e os atalhos para as tarefas '
          'mais usadas, sem precisar navegar pelo menu.',
      icone: Icons.space_dashboard_rounded,
      topicos: [
        'Veja peças classificadas hoje, pendências de sincronização e conflitos.',
        'Use os atalhos para Classificar peça, criar uma anotação, abrir as '
            'máquinas ou sincronizar na hora.',
        'Se houver uma versão nova publicada, aparece um aviso no topo.',
        'Toque em uma máquina acessada recentemente para abrir direto o painel dela.',
      ],
      caminho: 'Aba Início',
    ),
    _EtapaTour(
      secao: 'Cadastros',
      titulo: 'Máquinas (injetoras)',
      descricao:
          'Cadastre cada injetora com nome, fabricante/modelo e observações. '
          'Depois abra a máquina para trabalhar com os modelos ligados a ela.',
      icone: Icons.precision_manufacturing_rounded,
      topicos: [
        'Cadastre pelo botão "+ Adicionar injetora" na aba Máquinas.',
        'Abra a máquina para ver as abas Modelos, Dosagens, Fluxo, Pressão e '
            'Aquecimento.',
        'Vincule modelos à máquina para agilizar o preenchimento dos parâmetros.',
        'Toque em uma numeração para editar dosagem, fluxo, pressão, tempo de '
            'ciclo e observações.',
        'A própria tela mostra atalhos para matrizes, peso do calçado e '
            'configurações de injeção.',
      ],
      caminho: 'Máquinas → abrir uma máquina',
      dica:
          'A máquina é opcional na classificação de peças: você pode registrar '
          'uma peça sem vincular a uma injetora.',
    ),
    _EtapaTour(
      secao: 'Cadastros',
      titulo: 'Modelos, numerações e importação',
      descricao:
          'O modelo de calçado organiza as numerações, os materiais e as fichas '
          'técnicas. Cada numeração pode ter peso e parâmetros próprios.',
      icone: Icons.checkroom_rounded,
      topicos: [
        'Cadastre nome, código interno, cor, pares por hora e observações.',
        'Dentro do modelo, cadastre as numerações e o peso de cada calçado.',
        'Use "Ler caderno ou imagem" para importar uma configuração por foto; '
            'revise o texto e complete as numerações que faltarem.',
        'Vincule o modelo às máquinas que o produzem.',
      ],
      caminho: 'Modelos → + Adicionar modelo',
      dica:
          'Na importação por foto, o app avisa quando a sequência de numerações '
          'tem buracos antes de salvar.',
    ),
    _EtapaTour(
      secao: 'Produção',
      titulo: 'Classificar peça',
      descricao:
          'Registre rapidamente o resultado da inspeção de uma peça. A máquina '
          'agora é opcional: basta escolher o modelo e a numeração.',
      icone: Icons.rule_rounded,
      topicos: [
        'Escolha a máquina (opcional), o modelo e a numeração.',
        'Marque Aprovada, Precisa de ajuste ou Refugo.',
        'Se quiser, escreva uma descrição com o defeito ou o ajuste realizado.',
        'Toque em "Salvar classificação". O registro entra na Matriz e no '
            'Histórico na hora.',
      ],
      caminho: 'Classificar (barra inferior) ou atalho na Início',
      dica:
          'Sem máquina selecionada, o app mostra todos os modelos cadastrados.',
    ),
    _EtapaTour(
      secao: 'Produção',
      titulo: 'Matriz de qualidade',
      descricao:
          'A aba Classificar peças reúne as peças já registradas, agrupadas por '
          'máquina, modelo e numeração.',
      icone: Icons.fact_check_rounded,
      topicos: [
        'Cada cartão mostra quantas peças foram aprovadas, para ajuste e refugo.',
        'Use os filtros por classificação e a busca para encontrar um grupo.',
        'Toque no cartão para ver cada registro, com data, responsável e descrição.',
        'Remova um registro pelo ícone de lixeira quando precisar corrigir um '
            'lançamento.',
        'Peças sem máquina aparecem no grupo "Sem máquina".',
      ],
      caminho: 'Aba Classificar peças',
    ),
    _EtapaTour(
      secao: 'Cadastros',
      titulo: 'Materiais e categorias',
      descricao:
          'Organize os materiais usados nos modelos e os grupos de matéria-prima '
          'da fábrica.',
      icone: Icons.inventory_2_rounded,
      topicos: [
        'Em Materiais, cadastre título, numeração, densidade, volume e peso.',
        'Toque em um material para ver os detalhes e os cálculos.',
        'Na aba Categorias, crie categorias e subcategorias com percentual.',
        'Cadastre também as matérias disponíveis usadas na composição.',
        'Itens excluídos podem ser restaurados pela lixeira da própria tela.',
      ],
      caminho: 'Materiais (aba de cadastros)',
    ),
    _EtapaTour(
      secao: 'Cadastros',
      titulo: 'Fichas técnicas',
      descricao:
          'As fichas guardam a configuração de injeção de um modelo, '
          'independentemente da máquina.',
      icone: Icons.description_rounded,
      topicos: [
        'Cada ficha tem modelo, resfriamento, temperatura do bico e zonas de '
            'aquecimento.',
        'Preencha fluxo, pressão, dosagem, peso e descrição quando precisar.',
        'Use "Copiar ficha" e "Colar ficha" para criar uma nova ficha parecida.',
        'As alterações ficam registradas no Histórico.',
      ],
      caminho: 'Fichas técnicas no menu Mais',
    ),
    _EtapaTour(
      secao: 'Registros',
      titulo: 'Anotações da equipe',
      descricao:
          'Use as Anotações como mural da fábrica: avisos, ideias, manutenção e '
          'qualidade em um só lugar.',
      icone: Icons.forum_rounded,
      topicos: [
        'Escolha uma tag: Urgente, Produção, Qualidade, Manutenção, Segurança, '
            'Ideia e outras.',
        'Fixe as anotações mais importantes e marque como concluídas.',
        'Vote com 👍 ou 👎 e escreva comentários.',
        'Busque por texto ou filtre por tag.',
        'Toque em Nova observação para publicar para toda a equipe.',
      ],
      caminho: 'Aba Anotações',
    ),
    _EtapaTour(
      secao: 'Registros',
      titulo: 'Histórico de alterações',
      descricao:
          'Toda criação, atualização e exclusão fica registrada com autor, data '
          'e o que mudou.',
      icone: Icons.history_rounded,
      topicos: [
        'Filtre por máquinas, modelos, calçados, parâmetros ou materiais.',
        'Busque pelo contexto, como o nome da máquina ou do modelo.',
        'Toque em qualquer registro para abrir a tela cheia com todos os detalhes.',
        'A tela de detalhe compara o valor antigo e o novo, campo por campo.',
        'O histórico recente fica no aparelho; a nuvem mantém o registro completo.',
      ],
      caminho: 'Aba Histórico',
    ),
    _EtapaTour(
      secao: 'Sincronização',
      titulo: 'Trabalhe offline sem perder nada',
      descricao:
          'O app salva primeiro no aparelho e sincroniza com a nuvem quando há '
          'internet. Você pode continuar produzindo mesmo sem sinal.',
      icone: Icons.cloud_sync_rounded,
      topicos: [
        'A sincronização acontece sozinha a cada 30 segundos e também em tempo real.',
        'A tela de Diagnóstico mostra conexão, última sincronização, pendências '
            'e conflitos.',
        'Se dois aparelhos alterarem o mesmo registro, o app avisa em Conflitos '
            'para você escolher.',
        'Em Configurações → Limpar registros excluídos, remova definitivamente '
            'o que já foi excluído em todos os aparelhos.',
        'Para usar em outro celular, entre com a mesma conta e o mesmo código '
            'da fábrica.',
      ],
      caminho: 'Mais → Diagnóstico de sincronização',
      dica:
          'Antes de limpar exclusões, sincronize todos os aparelhos para ninguém '
          'continuar vendo registros antigos.',
    ),
    _EtapaTour(
      secao: 'Atualizações',
      titulo: 'Atualize sem perder os dados',
      descricao:
          'As atualizações são baixadas e instaladas por dentro do app, mantendo '
          'os dados que já estão no aparelho.',
      icone: Icons.system_update_rounded,
      topicos: [
        'O app verifica atualizações ao abrir e mostra um aviso na Início.',
        'Você também pode verificar manualmente em Configurações → Atualizações.',
        'Antes de abrir o instalador, o app guarda automaticamente uma cópia '
            'do banco local.',
        'Se a versão nova encontrar o banco ausente, a cópia é restaurada na '
            'primeira abertura.',
        'As notas de atualização mostram o que mudou em cada versão.',
      ],
      caminho: 'Configurações → Atualizações',
      dica:
          'Nunca desinstale o app para atualizar: a instalação por cima preserva '
          'os dados e a cópia de segurança.',
    ),
    _EtapaTour(
      secao: 'Pronto',
      titulo: 'Tudo pronto para começar',
      descricao:
          'Siga esta ordem na primeira vez e depois use os atalhos da Início no '
          'dia a dia.',
      icone: Icons.celebration_rounded,
      topicos: [
        '1. Cadastre as máquinas.',
        '2. Cadastre os modelos e as numerações.',
        '3. Vincule os modelos às máquinas.',
        '4. Preencha as fichas e os parâmetros.',
        '5. Classifique as peças e acompanhe pela Matriz.',
        '6. Use as Anotações para avisos e o Histórico para conferir alterações.',
      ],
      caminho: 'Início → Acesso rápido',
      dica:
          'Precisa rever algo? Abra o menu do perfil → Como usar o aplicativo.',
    ),
  ];

  @override
  State<TourAppScreen> createState() => _TourAppScreenState();
}

class _TourAppScreenState extends State<TourAppScreen> {
  final PageController _controller = PageController();
  int _indice = 0;

  int get _total => TourAppScreen._etapas.length;
  bool get _ultima => _indice >= _total - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _irPara(int indice) {
    _controller.animateToPage(
      indice,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _proxima() {
    if (_ultima) {
      Navigator.pop(context);
      return;
    }
    _irPara(_indice + 1);
  }

  void _anterior() {
    if (_indice == 0) return;
    _irPara(_indice - 1);
  }

  Future<void> _abrirIndice() async {
    final escolhida = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.78,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  'Ir para uma seção',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              for (var i = 0; i < _total; i++)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  selected: i == _indice,
                  selectedTileColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer.withValues(alpha: 0.45),
                  leading: Icon(TourAppScreen._etapas[i].icone),
                  title: Text(TourAppScreen._etapas[i].titulo),
                  subtitle: Text(TourAppScreen._etapas[i].secao),
                  trailing: Text('${i + 1}'),
                  onTap: () => Navigator.pop(context, i),
                ),
            ],
          ),
        ),
      ),
    );
    if (escolhida != null && mounted) _irPara(escolhida);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Como usar o aplicativo'),
        actions: [
          IconButton(
            tooltip: 'Ver seções',
            onPressed: _abrirIndice,
            icon: const Icon(Icons.list_alt_rounded),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Sair'),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: LinearProgressIndicator(
            value: (_indice + 1) / _total,
            minHeight: 3,
            backgroundColor: cores.primaryContainer.withValues(alpha: 0.4),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Row(
                children: [
                  Text(
                    'Etapa ${_indice + 1} de $_total',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: cores.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _abrirIndice,
                    icon: const Icon(Icons.grid_view_rounded, size: 17),
                    label: const Text('Seções'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _total,
                onPageChanged: (indice) => setState(() => _indice = indice),
                itemBuilder: (context, indice) => _EtapaConteudo(
                  etapa: TourAppScreen._etapas[indice],
                  indice: indice,
                  total: _total,
                ),
              ),
            ),
            _Navegacao(
              indice: _indice,
              total: _total,
              ultima: _ultima,
              onAnterior: _anterior,
              onProxima: _proxima,
            ),
          ],
        ),
      ),
    );
  }
}

class _EtapaConteudo extends StatelessWidget {
  final _EtapaTour etapa;
  final int indice;
  final int total;

  const _EtapaConteudo({
    required this.etapa,
    required this.indice,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [cores.primary, cores.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(28),
            ),
            child: Row(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(etapa.icone, color: Colors.white, size: 34),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          etapa.secao.toUpperCase(),
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        etapa.titulo,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${indice + 1} de $total',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            etapa.descricao,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(height: 1.45),
          ),
          if (etapa.caminho != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cores.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: cores.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.alt_route_rounded, size: 18, color: cores.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      etapa.caminho!,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (etapa.topicos.isNotEmpty) ...[
            const SizedBox(height: 18),
            for (final topico in etapa.topicos)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: cores.secondary.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: cores.secondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        topico,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (etapa.dica != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cores.tertiaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: cores.tertiary.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 20,
                    color: cores.onTertiaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      etapa.dica!,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: cores.onTertiaryContainer,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Navegacao extends StatelessWidget {
  final int indice;
  final int total;
  final bool ultima;
  final VoidCallback onAnterior;
  final VoidCallback onProxima;

  const _Navegacao({
    required this.indice,
    required this.total,
    required this.ultima,
    required this.onAnterior,
    required this.onProxima,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: cores.surface,
        border: Border(
          top: BorderSide(color: cores.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: indice == 0 ? null : onAnterior,
              icon: const Icon(Icons.arrow_back_rounded),
              label: const Text('Anterior'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: FilledButton.icon(
              onPressed: onProxima,
              icon: Icon(
                ultima ? Icons.check_rounded : Icons.arrow_forward_rounded,
              ),
              label: Text(ultima ? 'Concluir' : 'Próximo'),
            ),
          ),
        ],
      ),
    );
  }
}
