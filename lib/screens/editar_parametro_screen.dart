import 'package:material_ui/material_ui.dart';
import '../config/paleta.dart';
import '../services/db_service.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/parametro.dart';
import '../widgets/mensagem_confirmacao.dart';
import '../config/unidades.dart';

class EditarParametroScreen extends StatefulWidget {
  final Injetora injetora;
  final Calcado calcado;
  final ModeloSapato modelo;
  final Parametro? parametroExistente;
  final String? categoria;

  /// Numerações do mesmo modelo, na ordem em que aparecem na lista.
  /// Permite navegar para a numeração anterior/seguinte sem voltar à tela.
  final List<Calcado>? calcados;

  const EditarParametroScreen({
    super.key,
    required this.injetora,
    required this.calcado,
    required this.modelo,
    this.parametroExistente,
    this.categoria,
    this.calcados,
  });

  @override
  State<EditarParametroScreen> createState() => _EditarParametroScreenState();
}

class _EditarParametroScreenState extends State<EditarParametroScreen> {
  final _dosagemController = TextEditingController();
  final _fluxoController = TextEditingController();
  final _pressaoController = TextEditingController();
  final _tempoController = TextEditingController();
  final _obsController = TextEditingController();
  final _pesoController = TextEditingController();
  bool _salvando = false;
  String? _msgSucesso;

  late List<Calcado> _calcados;
  late int _indiceAtual;
  late Calcado _calcadoAtual;
  Parametro? _parametroAtual;
  bool _carregandoNumero = false;
  bool _salvoNestaSessao = false;
  String _estadoSalvo = '';

  bool get _temAnterior => _indiceAtual > 0;
  bool get _temProxima => _indiceAtual < _calcados.length - 1;

  @override
  void initState() {
    super.initState();
    final lista = widget.calcados;
    _calcados = lista == null || lista.isEmpty
        ? [widget.calcado]
        : List<Calcado>.from(lista);
    _indiceAtual = _calcados.indexWhere(
      (calcado) => calcado.id == widget.calcado.id,
    );
    if (_indiceAtual < 0) {
      _calcados = [widget.calcado];
      _indiceAtual = 0;
    }
    _calcadoAtual = _calcados[_indiceAtual];
    _parametroAtual = widget.parametroExistente;
    _aplicarCalcado(_calcadoAtual);
    _aplicarParametro(widget.parametroExistente);
  }

  void _aplicarCalcado(Calcado calcado) {
    _pesoController.text = calcado.pesoGramas?.toString() ?? '';
  }

  void _aplicarParametro(Parametro? parametro) {
    _dosagemController.text = parametro?.dosagemGramas?.toString() ?? '';
    _fluxoController.text = parametro?.fluxo?.toString() ?? '';
    _pressaoController.text = parametro?.pressao?.toString() ?? '';
    _tempoController.text = parametro?.tempoCicloSegundos?.toString() ?? '';
    _obsController.text = parametro?.observacao ?? '';
    _estadoSalvo = _estadoAtual();
  }

  String _estadoAtual() {
    return [
      _pesoController.text,
      _dosagemController.text,
      _fluxoController.text,
      _pressaoController.text,
      _tempoController.text,
      _obsController.text,
    ].join('|');
  }

  bool get _temAlteracoes => _estadoAtual() != _estadoSalvo;

  Future<bool> _confirmaDescarte() async {
    if (!_temAlteracoes) return true;
    final descartar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Descartar alterações?'),
        content: Text(
          'Os valores preenchidos para a numeração '
          '${_calcadoAtual.numeracao} ainda não foram salvos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    return descartar == true;
  }

  Future<void> _irPara(int novoIndice) async {
    if (_carregandoNumero) return;
    if (novoIndice < 0 || novoIndice >= _calcados.length) return;
    if (!await _confirmaDescarte() || !mounted) return;

    setState(() {
      _indiceAtual = novoIndice;
      _calcadoAtual = _calcados[novoIndice];
      _aplicarCalcado(_calcadoAtual);
      _carregandoNumero = true;
      _msgSucesso = null;
    });

    try {
      final parametro = await DbService.instance.getParametro(
        widget.injetora.id!,
        _calcadoAtual.id!,
      );
      if (!mounted || _calcados[_indiceAtual].id != _calcadoAtual.id) return;
      setState(() {
        _parametroAtual = parametro;
        _aplicarCalcado(_calcadoAtual);
        _aplicarParametro(parametro);
        _carregandoNumero = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _carregandoNumero = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível abrir a numeração: $e')),
      );
    }
  }

  @override
  void dispose() {
    _dosagemController.dispose();
    _fluxoController.dispose();
    _pressaoController.dispose();
    _tempoController.dispose();
    _obsController.dispose();
    _pesoController.dispose();
    super.dispose();
  }

  Future<void> _salvar() async {
    final pesoTexto = _pesoController.text.trim();
    final peso = pesoTexto.isEmpty
        ? null
        : double.tryParse(pesoTexto.replaceAll(',', '.'));
    if (pesoTexto.isNotEmpty && (peso == null || peso <= 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Informe um valor válido para o peso do calçado'),
        ),
      );
      return;
    }
    final dosagem = _valorCategoria(
      'dosagem',
      _dosagemController,
      _parametroAtual?.dosagemGramas,
    );
    if (_campoAtivo('dosagem') &&
        _dosagemController.text.trim().isNotEmpty &&
        dosagem == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um valor válido para dosagem')),
      );
      return;
    }
    final fluxo = _valorCategoria(
      'fluxo',
      _fluxoController,
      _parametroAtual?.fluxo,
    );
    if (_campoAtivo('fluxo') &&
        _fluxoController.text.trim().isNotEmpty &&
        fluxo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um valor válido para fluxo')),
      );
      return;
    }
    final pressao = _valorCategoria(
      'pressao',
      _pressaoController,
      _parametroAtual?.pressao,
    );
    if (_campoAtivo('pressao') &&
        _pressaoController.text.trim().isNotEmpty &&
        pressao == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe um valor válido para pressão')),
      );
      return;
    }
    final tempo = widget.categoria == null
        ? int.tryParse(_tempoController.text.trim())
        : _parametroAtual?.tempoCicloSegundos;

    setState(() => _salvando = true);

    try {
      final parametro = Parametro(
        id: _parametroAtual?.id,
        injetoraId: widget.injetora.id!,
        calcadoId: _calcadoAtual.id!,
        dosagemGramas: dosagem,
        fluxo: fluxo,
        pressao: pressao,
        tempoCicloSegundos: tempo,
        observacao: widget.categoria == null
            ? (_obsController.text.trim().isEmpty
                  ? null
                  : _obsController.text.trim())
            : _parametroAtual?.observacao,
        criadoEm: _parametroAtual?.criadoEm,
        atualizadoEm: DateTime.now(),
      );

      final jaExistia = _parametroAtual != null;

      if (jaExistia) {
        await DbService.instance.atualizarParametro(parametro);
        await DbService.instance.adicionarHistorico(
          tipo: 'parametro',
          tabela: 'parametros',
          registroId: parametro.id!,
          campo: 'atualizacao',
          valorAntigo: _parametroAtual != null
              ? 'dosagem=${_parametroAtual!.dosagemGramas}, fluxo=${_parametroAtual!.fluxo}, pressao=${_parametroAtual!.pressao}'
              : null,
          valorNovo:
              'dosagem=${parametro.dosagemGramas}, fluxo=${parametro.fluxo}, pressao=${parametro.pressao}',
          contexto:
              '${widget.injetora.nome} · ${widget.modelo.nome} · Calçado ${_calcadoAtual.numeracao}',
          nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
        );
      } else {
        final registroId = await DbService.instance.inserirParametro(parametro);
        await DbService.instance.adicionarHistorico(
          tipo: 'parametro',
          tabela: 'parametros',
          registroId: registroId,
          campo: 'criacao',
          valorNovo:
              'dosagem=${parametro.dosagemGramas}, fluxo=${parametro.fluxo}, pressao=${parametro.pressao}',
          contexto:
              '${widget.injetora.nome} · ${widget.modelo.nome} · Calçado ${_calcadoAtual.numeracao}',
          nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
        );
      }

      // Recarrega o registro salvo para que um novo "Salvar" atualize o mesmo
      // parâmetro em vez de criar outro.
      final parametroSalvo = await DbService.instance.getParametro(
        widget.injetora.id!,
        _calcadoAtual.id!,
      );

      if (peso != _calcadoAtual.pesoGramas) {
        final calcadoAtualizado = _calcadoAtual.copyWith(
          pesoGramas: peso,
          limparPeso: peso == null,
          atualizadoEm: DateTime.now(),
        );
        await DbService.instance.atualizarCalcado(calcadoAtualizado);
        await DbService.instance.adicionarHistorico(
          tipo: 'calcado',
          tabela: 'calcados',
          registroId: _calcadoAtual.id!,
          campo: 'peso_gramas',
          valorAntigo: _calcadoAtual.pesoGramas?.toString(),
          valorNovo: peso?.toString(),
          contexto:
              '${widget.injetora.nome} · ${widget.modelo.nome} · Calçado ${_calcadoAtual.numeracao}',
          nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
        );
        _calcados[_indiceAtual] = calcadoAtualizado;
        _calcadoAtual = calcadoAtualizado;
      }

      if (mounted) {
        setState(() {
          _salvando = false;
          _salvoNestaSessao = true;
          _parametroAtual = parametroSalvo ?? parametro;
          _msgSucesso = 'Valores salvos';
          _estadoSalvo = _estadoAtual();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _salvando = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erro ao salvar: $e')));
      }
    }
  }

  bool _campoAtivo(String categoria) =>
      widget.categoria == null || widget.categoria == categoria;

  double? _valorCategoria(
    String categoria,
    TextEditingController controller,
    double? valorExistente,
  ) {
    return _campoAtivo(categoria)
        ? double.tryParse(controller.text.trim())
        : valorExistente;
  }

  Widget _campoDeCategoria() {
    switch (widget.categoria) {
      case 'dosagem':
        return _campoNumerico(
          'Dosagem (${Unidades.dosagem})',
          _dosagemController,
          icon: Icons.fitness_center,
          cor: Paleta.dosagem,
        );
      case 'fluxo':
        return _campoNumerico(
          'Fluxo (${Unidades.fluxo})',
          _fluxoController,
          icon: Icons.water_drop,
          cor: Paleta.fluxo,
        );
      case 'pressao':
        return _campoNumerico(
          'Pressão (${Unidades.pressao})',
          _pressaoController,
          icon: Icons.speed,
          cor: Paleta.pressao,
        );
      default:
        return const SizedBox.shrink();
    }
  }

  Future<bool> _confirmarSaida() async {
    if (!_temAlteracoes) return true;
    final sair = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair sem salvar?'),
        content: Text(
          'As alterações feitas na numeração '
          '${_calcadoAtual.numeracao} ainda não foram salvas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuar editando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sair sem salvar'),
          ),
        ],
      ),
    );
    return sair == true;
  }

  Future<void> _tentarSair() async {
    if (_salvando) return;
    if (await _confirmarSaida() && mounted) {
      Navigator.pop(context, _salvoNestaSessao);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _tentarSair();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            '${widget.categoria ?? 'Valores'} - ${_calcadoAtual.numeracao}',
          ),
        ),
        body: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
              child: Column(
                children: [
                  if (_msgSucesso != null)
                    MensagemConfirmacao(mensagem: _msgSucesso!),
                  const SizedBox(height: 16),
                  Text(
                    '${widget.injetora.nome} · ${widget.modelo.nome} · Calçado ${_calcadoAtual.numeracao}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  if (widget.categoria == null) ...[
                    _campoNumerico(
                      'Dosagem (${Unidades.dosagem})',
                      _dosagemController,
                      icon: Icons.fitness_center,
                      cor: Paleta.dosagem,
                    ),
                    const SizedBox(height: 16),
                    _campoNumerico(
                      'Fluxo (${Unidades.fluxo})',
                      _fluxoController,
                      icon: Icons.water_drop,
                      cor: Paleta.fluxo,
                    ),
                    const SizedBox(height: 16),
                    _campoNumerico(
                      'Pressão (${Unidades.pressao})',
                      _pressaoController,
                      icon: Icons.speed,
                      cor: Paleta.pressao,
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    _campoDeCategoria(),
                    const SizedBox(height: 16),
                  ],
                  if (widget.categoria == null) ...[
                    _campoNumerico(
                      'Peso do calçado (g, opcional)',
                      _pesoController,
                      icon: Icons.scale_outlined,
                      cor: Paleta.peso,
                    ),
                    const SizedBox(height: 16),
                    _campoNumerico(
                      'Tempo de ciclo (s, opcional)',
                      _tempoController,
                      icon: Icons.timer,
                      cor: Paleta.tempoCiclo,
                      inteiro: true,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _obsController,
                      style: Theme.of(context).textTheme.titleLarge,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: 'Observações (opcional)',
                        hintText: 'Observações sobre este parâmetro',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 18,
                        ),
                        filled: true,
                        fillColor: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest,
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton.icon(
                      onPressed: _salvando ? null : _salvar,
                      icon: const Icon(Icons.save),
                      label: Text(_salvando ? 'Salvando...' : 'Salvar valores'),
                    ),
                  ),
                ],
              ),
            ),
            // Setas nos cantos inferiores para trocar de numeração sem voltar.
            if (_temAnterior)
              Positioned(
                left: 12,
                bottom: 16,
                child: _setaNumeracao(
                  tooltip:
                      'Numeração anterior (${_calcados[_indiceAtual - 1].numeracao})',
                  icone: Icons.arrow_back_rounded,
                  alinhamento: Alignment.centerLeft,
                  onPressed: _carregandoNumero
                      ? null
                      : () => _irPara(_indiceAtual - 1),
                ),
              ),
            if (_temProxima)
              Positioned(
                right: 12,
                bottom: 16,
                child: _setaNumeracao(
                  tooltip:
                      'Próxima numeração (${_calcados[_indiceAtual + 1].numeracao})',
                  icone: Icons.arrow_forward_rounded,
                  alinhamento: Alignment.centerRight,
                  onPressed: _carregandoNumero
                      ? null
                      : () => _irPara(_indiceAtual + 1),
                ),
              ),
            if (_carregandoNumero)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 26,
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _setaNumeracao({
    required String tooltip,
    required IconData icone,
    required Alignment alinhamento,
    required VoidCallback? onPressed,
  }) {
    final cores = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Align(
        alignment: alinhamento,
        child: Material(
          color: cores.secondaryContainer,
          elevation: 4,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: 58,
              height: 58,
              child: Icon(icone, size: 28, color: cores.onSecondaryContainer),
            ),
          ),
        ),
      ),
    );
  }

  Widget _campoNumerico(
    String label,
    TextEditingController controller, {
    required IconData icon,
    required Color cor,
    bool inteiro = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: inteiro
          ? const TextInputType.numberWithOptions(decimal: false)
          : const TextInputType.numberWithOptions(decimal: true),
      style: Theme.of(context).textTheme.titleLarge,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: cor),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 18,
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
    );
  }
}
