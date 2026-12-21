import 'package:material_ui/material_ui.dart';
import '../config/paleta.dart';
import '../services/db_service.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/matriz.dart';
import '../models/parametro.dart';
import '../config/unidades.dart';
import '../utils/exclusao.dart';
import '../services/sync_service.dart';
import '../widgets/numeracao_badge.dart';
import '../widgets/esqueleto.dart';
import 'copiar_parametros_sheet.dart';
import 'editar_parametro_screen.dart';
import 'cadastro_calcado_screen.dart';
import 'cadastro_matriz_screen.dart';
import 'cadastro_modelo_screen.dart';

class CalcadosDoModeloScreen extends StatefulWidget {
  final Injetora? injetora;
  final ModeloSapato modelo;

  const CalcadosDoModeloScreen({
    super.key,
    this.injetora,
    required this.modelo,
  });

  @override
  State<CalcadosDoModeloScreen> createState() => _CalcadosDoModeloScreenState();
}

class _CalcadosDoModeloScreenState extends State<CalcadosDoModeloScreen>
    with SingleTickerProviderStateMixin {
  List<Calcado> _calcados = [];
  List<Matriz> _matrizes = [];
  late ModeloSapato _modelo = widget.modelo;
  bool _carregando = true;
  TabController? _tabController;
  int _abaAtual = 0;

  bool get _mostrarAbas => widget.injetora == null;

  @override
  void initState() {
    super.initState();
    if (_mostrarAbas) {
      _tabController = TabController(length: 2, vsync: this);
      _tabController!.addListener(_aoMudarAba);
    }
    _carregar();
    SyncService.revisaoDados.addListener(_aoReceberAlteracoes);
  }

  void _aoReceberAlteracoes() {
    if (mounted) _carregar();
  }

  @override
  void dispose() {
    SyncService.revisaoDados.removeListener(_aoReceberAlteracoes);
    _tabController?.removeListener(_aoMudarAba);
    _tabController?.dispose();
    super.dispose();
  }

  void _aoMudarAba() {
    final controller = _tabController;
    if (controller == null || controller.index == _abaAtual) return;
    if (mounted) setState(() => _abaAtual = controller.index);
  }

  Future<void> _carregar() async {
    try {
      final calcados = await DbService.instance.getCalcadosPorModelo(
        widget.modelo.id!,
      );
      final matrizes = _mostrarAbas
          ? await DbService.instance.getMatrizesPorModelo(widget.modelo.id!)
          : <Matriz>[];
      final modeloAtual = await DbService.instance.getModeloPorId(
        widget.modelo.id!,
      );
      if (mounted) {
        setState(() {
          _calcados = calcados;
          _matrizes = matrizes;
          if (modeloAtual != null) _modelo = modeloAtual;
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _editarModelo() async {
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CadastroModeloScreen(modelo: _modelo)),
    );
    if (salvo == true && mounted) {
      final atualizado = await DbService.instance.getModeloPorId(_modelo.id!);
      if (atualizado != null && mounted) {
        setState(() => _modelo = atualizado);
      }
    }
  }

  Future<void> _adicionarCalcado() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CadastroCalcadoScreen(
          modeloId: widget.modelo.id!,
          onSalvo: () {
            if (mounted) {
              _carregar();
              _sincronizarEmBackground();
            }
          },
        ),
      ),
    );
    if (mounted) await _carregar();
  }

  Future<void> _editarParametro(Calcado calcado) async {
    final injetora = widget.injetora;
    if (injetora == null) return;

    final parAtual = await DbService.instance.getParametro(
      injetora.id!,
      calcado.id!,
    );
    if (!mounted) return;
    final resultado = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditarParametroScreen(
          injetora: injetora,
          calcado: calcado,
          modelo: widget.modelo,
          parametroExistente: parAtual,
          calcados: _calcados,
        ),
      ),
    );
    await _carregar();
    if (resultado == true && mounted) {
      _sincronizarEmBackground();
    }
  }

  /// Copia dosagem, fluxo, pressão e tempo de ciclo desta numeração para
  /// outras — na mesma máquina ou em outra máquina do mesmo modelo.
  Future<void> _copiarConfiguracao(Calcado calcado) async {
    final injetora = widget.injetora;
    if (injetora == null || calcado.id == null) return;

    final total = await mostrarCopiarParametros(
      context: context,
      modelo: _modelo,
      calcados: _calcados,
      injetoraAtual: injetora,
      calcadoInicialId: calcado.id,
    );
    if (!mounted || total == null) return;

    await _carregar();
    _sincronizarEmBackground();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          total == 1
              ? 'Configuração copiada para 1 numeração.'
              : 'Configuração copiada para $total numerações.',
        ),
      ),
    );
  }

  Future<void> _editarPeso(Calcado calcado) async {
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CadastroCalcadoScreen(
          modeloId: widget.modelo.id!,
          calcado: calcado,
        ),
      ),
    );
    if (salvo == true && mounted) {
      await _carregar();
      _sincronizarEmBackground();
    }
  }

  Future<void> _excluirCalcado(Calcado calcado) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'calcados',
      id: calcado.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir numeração'),
        content: Text(
          'Deseja excluir a numeração ${calcado.numeracao} do modelo '
          '"${_modelo.nome}"? As configurações vinculadas a esta '
          'numeração também serão removidas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    try {
      await DbService.instance.excluirCalcado(calcado.id!);
      await DbService.instance.adicionarHistorico(
        tipo: 'calcado',
        tabela: 'calcados',
        registroId: calcado.id!,
        campo: 'exclusao',
        valorAntigo: calcado.numeracao,
        contexto: '${_modelo.nome} · Calçado ${calcado.numeracao}',
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
      await _carregar();
      await _sincronizarEmBackground();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Numeração ${calcado.numeracao} excluída.')),
        );
      }
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível excluir a numeração: $erro')),
      );
    }
  }

  Future<void> _adicionarMatriz() async {
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CadastroMatrizScreen(modeloId: widget.modelo.id!),
      ),
    );
    if (salvo == true && mounted) {
      await _carregar();
      _sincronizarEmBackground();
    }
  }

  Future<void> _editarMatriz(Matriz matriz) async {
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CadastroMatrizScreen(modeloId: widget.modelo.id!, matriz: matriz),
      ),
    );
    if (salvo == true && mounted) {
      await _carregar();
      _sincronizarEmBackground();
    }
  }

  Future<void> _excluirMatriz(Matriz matriz) async {
    if (!await podeExcluirOuAvisar(
      context,
      tabela: 'matrizes',
      id: matriz.id!,
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir matriz'),
        content: Text(
          'Deseja excluir a matriz "${matriz.nome}" do modelo '
          '"${_modelo.nome}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    if (matriz.id == null) return;

    try {
      await DbService.instance.excluirMatriz(matriz.id!);
      await _carregar();
      await _sincronizarEmBackground();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Matriz "${matriz.nome}" excluída.')),
        );
      }
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível excluir a matriz: $erro')),
      );
    }
  }

  Future<void> _sincronizarEmBackground() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome == null || nome.isEmpty) return;

      final resultado = await SyncService.instance.sincronizar(
        nomeUsuario: nome,
      );
      if (mounted && resultado['sucesso'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Dados salvos no aparelho; sincronização pendente: '
              '${resultado['mensagem']}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Dados salvos no aparelho; erro ao sincronizar: $e'),
          ),
        );
      }
    }
  }

  String _formatar(double? v) {
    if (v == null) return '-';
    return v == v.toInt() ? v.toInt().toString() : v.toStringAsFixed(2);
  }

  String _formatarBico(double valor) {
    return valor == valor.truncateToDouble()
        ? valor.toInt().toString()
        : valor.toString();
  }

  /// Forma padrão dos cards: cantos arredondados e borda suave.
  RoundedRectangleBorder _formaCard(ColorScheme cores) {
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: cores.outlineVariant),
    );
  }

  /// Pílula colorida para um valor (dosagem, fluxo, pressão, ciclo).
  /// Quando o valor está pendente, a pílula fica laranja.
  Widget _pilulaValor(
    IconData icone,
    Color cor,
    String texto, {
    bool pendente = false,
  }) {
    final corBase = pendente ? Paleta.pendente : cor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: corBase.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: pendente ? Border.all(color: corBase.withValues(alpha: 0.55)) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            pendente ? Icons.warning_amber_rounded : icone,
            size: 14,
            color: corBase,
          ),
          const SizedBox(width: 6),
          Text(
            texto,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: corBase,
            ),
          ),
        ],
      ),
    );
  }

  /// Selo de status do calçado: Completo (verde) ou Incompleto (laranja).
  Widget _seloStatus(bool completo) {
    final cor = Paleta.corStatus(completo);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        completo ? 'Completo' : 'Incompleto',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: cor,
        ),
      ),
    );
  }

  Widget _itemCalcado(Calcado calcado) {
    final cores = Theme.of(context).colorScheme;
    final injetora = widget.injetora;

    if (injetora == null) {
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        elevation: 0,
        color: cores.surfaceContainerLow,
        shape: _formaCard(cores),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NumeracaoBadge(numeracao: calcado.numeracao, cor: cores.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Numeração ${calcado.numeracao}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      calcado.pesoGramas == null
                          ? 'Peso do calçado: não informado'
                          : 'Peso do calçado: ${_formatar(calcado.pesoGramas)} g',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cores.onSurfaceVariant,
                      ),
                    ),
                    if (calcado.observacoes?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          calcado.observacoes!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                fontStyle: FontStyle.italic,
                                color: cores.onSurfaceVariant,
                              ),
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      tooltip: 'Editar peso do calçado',
                      icon: const Icon(Icons.scale_outlined),
                      onPressed: () => _editarPeso(calcado),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      tooltip: 'Excluir numeração',
                      icon: Icon(Icons.delete_outline, color: cores.error),
                      onPressed: () => _excluirCalcado(calcado),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<Parametro?>(
      future: DbService.instance.getParametro(injetora.id!, calcado.id!),
      builder: (context, snapshot) {
        final par = snapshot.data;
        final observacao = par?.observacao;
        final dosagem = par?.dosagemGramas;
        final fluxo = par?.fluxo;
        final pressao = par?.pressao;
        final temDosagem = dosagem != null && dosagem > 0;
        final temFluxo = fluxo != null && fluxo > 0;
        final temPressao = pressao != null && pressao > 0;
        final completo = temDosagem && temFluxo && temPressao;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: cores.surfaceContainerLow,
          shape: _formaCard(cores),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NumeracaoBadge(
                  numeracao: calcado.numeracao,
                  cor: Paleta.corStatus(completo),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Calçado ${calcado.numeracao}',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          _seloStatus(completo),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _pilulaValor(
                            Icons.fitness_center,
                            Paleta.dosagem,
                            'Dosagem: ${_formatar(dosagem)} ${Unidades.dosagem}',
                            pendente: !temDosagem,
                          ),
                          _pilulaValor(
                            Icons.water_drop,
                            Paleta.fluxo,
                            'Fluxo: ${_formatar(fluxo)} ${Unidades.fluxo}',
                            pendente: !temFluxo,
                          ),
                          _pilulaValor(
                            Icons.speed,
                            Paleta.pressao,
                            'Pressão: ${_formatar(pressao)} ${Unidades.pressao}',
                            pendente: !temPressao,
                          ),
                          _pilulaValor(
                            Icons.scale_outlined,
                            Paleta.peso,
                            'Peso: ${_formatar(calcado.pesoGramas)} g',
                            pendente: calcado.pesoGramas == null,
                          ),
                          if (par?.tempoCicloSegundos != null)
                            _pilulaValor(
                              Icons.timer_outlined,
                              cores.onSurfaceVariant,
                              '${par?.tempoCicloSegundos}s',
                            ),
                        ],
                      ),
                      if (observacao != null && observacao.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            observacao,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontStyle: FontStyle.italic,
                                  color: cores.onSurfaceVariant,
                                ),
                          ),
                        ),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: IconButton(
                        tooltip: 'Copiar configuração',
                        icon: const Icon(Icons.copy_all_outlined),
                        onPressed: () => _copiarConfiguracao(calcado),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton(
                            tooltip: 'Editar parâmetros',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _editarParametro(calcado),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: IconButton(
                            tooltip: 'Excluir numeração',
                            icon: Icon(Icons.delete_outline, color: cores.error),
                            onPressed: () => _excluirCalcado(calcado),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _itemMatriz(Matriz matriz) {
    final cores = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: cores.surfaceContainerLow,
      shape: _formaCard(cores),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: cores.tertiaryContainer,
              foregroundColor: cores.onTertiaryContainer,
              child: const Icon(Icons.grid_view),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    matriz.nome,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _pilulaValor(
                    Icons.circle_outlined,
                    cores.tertiary,
                    'Bico: ${_formatarBico(matriz.bicoMm)} mm',
                  ),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    tooltip: 'Editar matriz',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _editarMatriz(matriz),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton(
                    tooltip: 'Excluir matriz',
                    icon: Icon(Icons.delete_outline, color: cores.error),
                    onPressed: () => _excluirMatriz(matriz),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _listaCalcados() {
    final cores = Theme.of(context).colorScheme;
    if (_calcados.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.checkroom, size: 64, color: cores.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              'Nenhum calçado cadastrado para este modelo',
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      itemCount: _calcados.length,
      itemBuilder: (context, index) {
        return _itemCalcado(_calcados[index]);
      },
    );
  }

  Widget _listaMatrizes() {
    final cores = Theme.of(context).colorScheme;
    if (_matrizes.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.grid_view, size: 64, color: cores.onSurfaceVariant),
            const SizedBox(height: 16),
            const Text('Nenhuma matriz cadastrada para este modelo'),
            const SizedBox(height: 4),
            Text(
              'Toque em "Adicionar matriz" para criar',
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      itemCount: _matrizes.length,
      itemBuilder: (context, index) => _itemMatriz(_matrizes[index]),
    );
  }

  Widget _fabMatriz() {
    return FloatingActionButton.extended(
      onPressed: _adicionarMatriz,
      icon: const Icon(Icons.add),
      label: const Text('Adicionar matriz'),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const EsqueletoLista();
    }

    final mostrarAbas = _mostrarAbas;

    return Scaffold(
      appBar: AppBar(
        title: Text(mostrarAbas ? _modelo.nome : '${_modelo.nome} - Calçados'),
        actions: [
          IconButton(
            tooltip: 'Editar modelo',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _editarModelo,
          ),
          IconButton(
            tooltip: 'Adicionar numeração',
            icon: const Icon(Icons.add),
            onPressed: _adicionarCalcado,
          ),
        ],
        bottom: mostrarAbas
            ? TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: 'Numerações'),
                  Tab(text: 'Matriz'),
                ],
              )
            : null,
      ),
      body: mostrarAbas
          ? TabBarView(
              controller: _tabController,
              children: [_listaCalcados(), _listaMatrizes()],
            )
          : _listaCalcados(),
      // O FAB de matriz continua só na aba Matriz.
      floatingActionButton: mostrarAbas && _abaAtual == 1 ? _fabMatriz() : null,
    );
  }
}
