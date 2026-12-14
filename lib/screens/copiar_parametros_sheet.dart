import 'package:material_ui/material_ui.dart';

import '../utils/valores_parametro.dart';
import '../models/calcado.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/parametro.dart';
import '../services/db_service.dart';

/// Abre a folha de cópia de configuração.
///
/// Devolve quantas numerações foram gravadas, ou `null` quando a pessoa fecha
/// sem copiar.
Future<int?> mostrarCopiarParametros({
  required BuildContext context,
  required ModeloSapato modelo,
  required List<Calcado> calcados,
  Injetora? injetoraAtual,
  String? calcadoInicialId,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => CopiarParametrosSheet(
      modelo: modelo,
      calcados: calcados,
      injetoraAtual: injetoraAtual,
      calcadoInicialId: calcadoInicialId,
    ),
  );
}

/// Escolhe de onde copiar, para onde copiar e quais valores levar.
///
/// Com uma numeração de origem, os destinos são livres (inclusive em outra
/// máquina). Com várias, cada origem vai para a numeração igual na máquina de
/// destino — e aí a máquina precisa ser diferente da origem.
class CopiarParametrosSheet extends StatefulWidget {
  const CopiarParametrosSheet({
    super.key,
    required this.modelo,
    required this.calcados,
    this.injetoraAtual,
    this.calcadoInicialId,
  });

  final ModeloSapato modelo;
  final List<Calcado> calcados;
  final Injetora? injetoraAtual;
  final String? calcadoInicialId;

  @override
  State<CopiarParametrosSheet> createState() => _CopiarParametrosSheetState();
}

class _CopiarParametrosSheetState extends State<CopiarParametrosSheet> {
  static const List<String> _todosOsCampos = ['dosagem', 'fluxo', 'pressao'];

  List<Injetora> _injetoras = const [];
  bool _carregando = true;
  String? _erro;

  String? _maquinaOrigemId;
  String? _maquinaDestinoId;
  final Set<String> _origens = {};
  final Set<String> _destinos = {};
  final Set<String> _campos = {..._todosOsCampos};
  bool _sobrescrever = false;
  bool _copiando = false;

  /// Parâmetros já carregados, por máquina e por numeração.
  final Map<String, Map<String, Parametro>> _parametros = {};

  String get _modeloId => widget.modelo.id ?? '';

  bool get _variasOrigens => _origens.length > 1;

  bool get _mesmaMaquina => _maquinaOrigemId == _maquinaDestinoId;

  @override
  void initState() {
    super.initState();
    _carregarMaquinas();
  }

  Future<void> _carregarMaquinas() async {
    try {
      var maquinas = await DbService.instance.getInjetorasDoModelo(_modeloId);
      final atual = widget.injetoraAtual;
      if (atual != null && !maquinas.any((maquina) => maquina.id == atual.id)) {
        maquinas = [atual, ...maquinas];
      }
      if (!mounted) return;
      if (maquinas.isEmpty) {
        setState(() {
          _carregando = false;
          _erro =
              'Vincule este modelo a uma máquina antes de copiar os valores.';
        });
        return;
      }
      final origem = widget.injetoraAtual?.id ?? maquinas.first.id;
      final calcadoOrigem =
          widget.calcadoInicialId ??
          (widget.calcados.isEmpty ? null : widget.calcados.first.id);
      setState(() {
        _injetoras = maquinas;
        _maquinaOrigemId = origem;
        _maquinaDestinoId = origem;
        _origens.clear();
        if (calcadoOrigem != null) _origens.add(calcadoOrigem);
        _carregando = false;
      });
      await _carregarParametros(origem!);
      _selecionarVazias();
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = 'Não foi possível carregar as máquinas: $erro';
      });
    }
  }

  Future<void> _carregarParametros(String maquinaId) async {
    if (_parametros.containsKey(maquinaId)) return;
    final lista = await DbService.instance.getParametrosPorInjetora(maquinaId);
    if (!mounted) return;
    setState(() {
      _parametros[maquinaId] = {
        for (final parametro in lista)
          if (parametro.calcadoId.isNotEmpty) parametro.calcadoId: parametro,
      };
    });
  }

  Parametro? _parametroDe(String? maquinaId, String? calcadoId) {
    if (maquinaId == null || calcadoId == null) return null;
    return _parametros[maquinaId]?[calcadoId];
  }

  List<Calcado> get _destinosDisponiveis => [
    for (final calcado in widget.calcados)
      if (!_mesmaMaquina || calcado.id != _origemUnica) calcado,
  ];

  /// Primeiro id de origem, usado nas regras de seleção simples.
  String? get _origemUnica => _origens.isEmpty ? null : _origens.first;

  bool _temValores(Parametro? parametro) =>
      _campos.any((campo) => valorDoParametro(parametro, campo) != null);

  int get _origensComValores => _origens
      .where((id) => _temValores(_parametroDe(_maquinaOrigemId, id)))
      .length;

  bool get _origemTemValores => _origensComValores > 0;

  bool _vaiReceber(String? calcadoId) {
    if (calcadoId == null) return false;
    final origem = _parametroDe(_maquinaOrigemId, calcadoId);
    final destino = _parametroDe(_maquinaDestinoId, calcadoId);
    return _campos.any((campo) {
      if (valorDoParametro(origem, campo) == null) return false;
      return _sobrescrever || valorDoParametro(destino, campo) == null;
    });
  }

  int get _quantidadeEfetiva {
    if (_variasOrigens) {
      if (_mesmaMaquina) return 0;
      return _origens.where(_vaiReceber).length;
    }

    final mapa = _parametros[_maquinaDestinoId] ?? const <String, Parametro>{};
    var total = 0;
    for (final id in _destinos) {
      final parametro = mapa[id];
      final recebe = _campos.any((campo) {
        if (valorDoParametro(
              _parametroDe(_maquinaOrigemId, _origemUnica),
              campo,
            ) ==
            null) {
          return false;
        }
        final atual = valorDoParametro(parametro, campo);
        return _sobrescrever || atual == null;
      });
      if (recebe) total++;
    }
    return total;
  }

  void _selecionarVazias() {
    if (!mounted) return;
    final mapa = _parametros[_maquinaDestinoId] ?? const <String, Parametro>{};
    final selecionados = <String>{};
    for (final calcado in _destinosDisponiveis) {
      final id = calcado.id;
      if (id == null) continue;
      final parametro = mapa[id];
      final vazio = _campos.every(
        (campo) => valorDoParametro(parametro, campo) == null,
      );
      if (vazio) selecionados.add(id);
    }
    setState(() {
      _destinos
        ..clear()
        ..addAll(selecionados);
    });
  }

  Future<void> _trocarMaquinaDestino(String id) async {
    if (_maquinaDestinoId == id) return;
    setState(() => _maquinaDestinoId = id);
    await _carregarParametros(id);
    if (mounted && !_variasOrigens) _selecionarVazias();
  }

  Future<void> _trocarMaquinaOrigem(String id) async {
    if (_maquinaOrigemId == id) return;
    setState(() => _maquinaOrigemId = id);
    await _carregarParametros(id);
    _marcarDestinosValidos();
  }

  /// Mantém a origem fora dos destinos quando as duas pontas estão na mesma
  /// máquina (copiar uma numeração para ela mesma não faz sentido).
  void _marcarDestinosValidos() {
    if (!mounted) return;
    setState(() {
      if (_mesmaMaquina) _destinos.remove(_origemUnica);
    });
  }

  Future<void> _alternarOrigem(String? id) async {
    if (id == null) return;
    final eraMulti = _variasOrigens;
    setState(() {
      if (!_origens.remove(id)) _origens.add(id);
      if (_origens.isEmpty) _origens.add(id);
    });
    if (!eraMulti && _variasOrigens) {
      await _ajustarDestinoParaMulti();
    } else if (eraMulti && !_variasOrigens) {
      _selecionarVazias();
    }
  }

  Future<void> _selecionarTodasOrigens() async {
    setState(() {
      _origens
        ..clear()
        ..addAll(
          widget.calcados.map((calcado) => calcado.id).whereType<String>(),
        );
    });
    if (_variasOrigens) await _ajustarDestinoParaMulti();
  }

  void _limparOrigens() {
    final primeiro = widget.calcados.isEmpty ? null : widget.calcados.first.id;
    setState(() {
      _origens.clear();
      if (primeiro != null) _origens.add(primeiro);
    });
    _selecionarVazias();
  }

  /// Com várias numerações a cópia é sempre para a máquina de destino, então
  /// não faz sentido manter a própria máquina selecionada.
  Future<void> _ajustarDestinoParaMulti() async {
    if (!_mesmaMaquina) return;
    Injetora? outra;
    for (final maquina in _injetoras) {
      if (maquina.id != _maquinaOrigemId) {
        outra = maquina;
        break;
      }
    }
    if (outra == null) return;
    setState(() {
      _maquinaDestinoId = outra!.id;
      _destinos.clear();
    });
    await _carregarParametros(outra.id!);
  }

  Future<void> _copiar() async {
    final origemMaquina = _maquinaOrigemId;
    final destinoMaquina = _maquinaDestinoId;
    final origemCalcado = _origemUnica;
    if (origemMaquina == null ||
        destinoMaquina == null ||
        origemCalcado == null ||
        _copiando) {
      return;
    }

    setState(() => _copiando = true);
    try {
      final nomeUsuario = await DbService.instance.getNomeUsuario() ?? '';
      final total = _variasOrigens
          ? await DbService.instance.copiarParametrosPorNumeracao(
              injetoraOrigemId: origemMaquina,
              injetoraDestinoId: destinoMaquina,
              calcadoIds: _origens,
              campos: _campos,
              sobrescrever: _sobrescrever,
              nomeUsuario: nomeUsuario,
            )
          : await DbService.instance.copiarParametros(
              injetoraOrigemId: origemMaquina,
              calcadoOrigemId: origemCalcado,
              injetoraDestinoId: destinoMaquina,
              calcadoDestinoIds: _destinos,
              campos: _campos,
              sobrescrever: _sobrescrever,
              nomeUsuario: nomeUsuario,
            );
      if (!mounted) return;
      Navigator.pop(context, total);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _copiando = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Não foi possível copiar: $erro')));
    }
  }

  String get _rotuloBotao {
    final total = _quantidadeEfetiva;
    if (total == 0) return 'Nada para copiar';
    return total == 1
        ? 'Copiar para 1 numeração'
        : 'Copiar para $total numerações';
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Column(
        children: [
          Expanded(child: _conteudo(cores)),
          if (!_carregando && _erro == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _origemTemValores && _quantidadeEfetiva > 0
                      ? _copiar
                      : null,
                  icon: _copiando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.copy_all_rounded),
                  label: Text(_copiando ? 'Copiando...' : _rotuloBotao),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _conteudo(ColorScheme cores) {
    if (_carregando) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.info_outline_rounded, size: 40, color: cores.primary),
              const SizedBox(height: 12),
              Text(_erro!, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      children: [
        Text(
          'Copiar configuração',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          '${widget.modelo.nome} · os valores vão para o banco local e '
          'sincronizam como qualquer edição.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        _titulo('De', cores),
        const SizedBox(height: 8),
        if (_injetoras.length > 1) ...[
          _rotulo('Máquina', cores),
          const SizedBox(height: 6),
          _chipsMaquinas(cores, origem: true),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: Text(
                '${_origens.length} selecionada(s)',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: _selecionarTodasOrigens,
              child: const Text('Todas'),
            ),
            TextButton(onPressed: _limparOrigens, child: const Text('Limpar')),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final calcado in widget.calcados)
              FilterChip(
                label: Text(calcado.numeracao),
                selected: _origens.contains(calcado.id),
                onSelected: (_) => _alternarOrigem(calcado.id),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (_variasOrigens)
          _caixaResumo(
            cores,
            '$_origensComValores de ${_origens.length} numerações têm valores. '
            'Cada uma vai para a numeração igual na máquina de destino.',
          )
        else
          _caixaResumo(
            cores,
            _origemTemValores
                ? resumoDoParametro(
                    _parametroDe(_maquinaOrigemId, _origemUnica),
                  )
                : 'Esta numeração ainda não tem valores nesta máquina.',
            vazio: !_origemTemValores,
          ),
        const SizedBox(height: 20),
        _titulo('Para', cores),
        const SizedBox(height: 8),
        if (_injetoras.length > 1) ...[
          _rotulo('Máquina', cores),
          const SizedBox(height: 6),
          _chipsMaquinas(cores, origem: false),
          const SizedBox(height: 12),
        ],
        if (_variasOrigens) ...[
          if (_mesmaMaquina)
            _caixaResumo(
              cores,
              _injetoras.length > 1
                  ? 'Escolha uma máquina de destino diferente da origem para '
                        'copiar várias numerações.'
                  : 'Este modelo só está vinculado a esta máquina. Para copiar '
                        'várias numerações, vincule o modelo a outra máquina.',
              erro: true,
            )
          else ...[
            Text(
              'Cada numeração vai para ela mesma:',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            for (final calcado in widget.calcados)
              if (_origens.contains(calcado.id))
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(
                    Icons.subdirectory_arrow_right_rounded,
                    size: 18,
                    color: cores.onSurfaceVariant,
                  ),
                  title: Text('Numeração ${calcado.numeracao}'),
                  subtitle: Text(
                    '${resumoDoParametro(_parametroDe(_maquinaDestinoId, calcado.id))}'
                    '${_vaiReceber(calcado.id) ? ' · será preenchida' : ' · mantida'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: _vaiReceber(calcado.id)
                      ? Icon(
                          Icons.check_circle_rounded,
                          size: 20,
                          color: cores.primary,
                        )
                      : null,
                ),
          ],
        ] else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_destinos.length} selecionada(s)',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cores.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _destinos
                    ..clear()
                    ..addAll(
                      _destinosDisponiveis
                          .map((calcado) => calcado.id)
                          .whereType<String>(),
                    );
                }),
                child: const Text('Todas'),
              ),
              TextButton(
                onPressed: _selecionarVazias,
                child: const Text('Só vazias'),
              ),
              TextButton(
                onPressed: () => setState(_destinos.clear),
                child: const Text('Limpar'),
              ),
            ],
          ),
          for (final calcado in _destinosDisponiveis)
            CheckboxListTile(
              value: _destinos.contains(calcado.id),
              onChanged: (marcado) {
                setState(() {
                  if (marcado == true) {
                    _destinos.add(calcado.id!);
                  } else {
                    _destinos.remove(calcado.id);
                  }
                });
              },
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text('Numeração ${calcado.numeracao}'),
              subtitle: Text(
                resumoDoParametro(_parametroDe(_maquinaDestinoId, calcado.id)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        const SizedBox(height: 20),
        _titulo('O que copiar', cores),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chipCampo('dosagem', 'Dosagem'),
            _chipCampo('fluxo', 'Fluxo'),
            _chipCampo('pressao', 'Pressão'),
            _chipCampo('tempo', 'Tempo de ciclo'),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          value: _sobrescrever,
          onChanged: (valor) => setState(() => _sobrescrever = valor),
          contentPadding: EdgeInsets.zero,
          title: const Text('Substituir valores já preenchidos'),
          subtitle: const Text(
            'Desligado, só completa o que estiver vazio em cada numeração.',
          ),
        ),
        if (!_mesmaMaquina) ...[
          const SizedBox(height: 4),
          _caixaResumo(
            cores,
            'Dosagem costuma ser a mesma; fluxo e pressão podem mudar de '
            'uma máquina para outra. Confira depois de copiar.',
          ),
        ],
        if (_campos.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Escolha pelo menos um valor para copiar.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: cores.error),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _chipsMaquinas(ColorScheme cores, {required bool origem}) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final maquina in _injetoras)
          ChoiceChip(
            label: Text(maquina.nome),
            selected: origem
                ? _maquinaOrigemId == maquina.id
                : _maquinaDestinoId == maquina.id,
            onSelected: (_) => origem
                ? _trocarMaquinaOrigem(maquina.id!)
                : _trocarMaquinaDestino(maquina.id!),
          ),
      ],
    );
  }

  Widget _chipCampo(String valor, String texto) {
    return FilterChip(
      label: Text(texto),
      selected: _campos.contains(valor),
      onSelected: (marcado) {
        setState(() {
          if (marcado) {
            _campos.add(valor);
          } else {
            _campos.remove(valor);
          }
        });
      },
    );
  }

  Widget _titulo(String texto, ColorScheme cores) {
    return Text(
      texto,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: cores.onSurface,
      ),
    );
  }

  Widget _rotulo(String texto, ColorScheme cores) {
    return Text(
      texto,
      style: Theme.of(
        context,
      ).textTheme.labelMedium?.copyWith(color: cores.onSurfaceVariant),
    );
  }

  Widget _caixaResumo(
    ColorScheme cores,
    String texto, {
    bool vazio = false,
    bool erro = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: erro
            ? cores.errorContainer.withValues(alpha: 0.5)
            : cores.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        texto,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: erro
              ? cores.onErrorContainer
              : vazio
              ? cores.onSurfaceVariant
              : cores.onSurface,
        ),
      ),
    );
  }
}
