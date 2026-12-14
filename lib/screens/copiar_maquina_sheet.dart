import 'package:material_ui/material_ui.dart';

import '../models/calcado.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/parametro.dart';
import '../services/db_service.dart';
import '../utils/valores_parametro.dart';

/// Abre o painel de cópia entre máquinas.
///
/// Ao fechar, quem chamou deve recarregar os dados: a cópia grava no banco
/// local e o sync envia como qualquer outra edição.
Future<void> mostrarCopiarEntreMaquinas({
  required BuildContext context,
  required Injetora injetora,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => CopiarEntreMaquinasSheet(injetora: injetora),
  );
}

class _ModeloResumo {
  _ModeloResumo({
    required this.modelo,
    required this.calcados,
    required this.maquinasDestino,
  });

  final ModeloSapato modelo;
  final List<Calcado> calcados;

  /// Ids das outras máquinas em que este modelo está vinculado.
  final Set<String> maquinasDestino;
}

/// Painel com os modelos e numerações da máquina atual, para levar os valores
/// para a mesma numeração em outra máquina.
class CopiarEntreMaquinasSheet extends StatefulWidget {
  const CopiarEntreMaquinasSheet({super.key, required this.injetora});

  final Injetora injetora;

  @override
  State<CopiarEntreMaquinasSheet> createState() =>
      _CopiarEntreMaquinasSheetState();
}

class _CopiarEntreMaquinasSheetState extends State<CopiarEntreMaquinasSheet> {
  bool _carregando = true;
  String? _erro;
  List<Injetora> _outrasMaquinas = const [];
  String? _destinoId;
  List<_ModeloResumo> _modelos = const [];
  Map<String, Parametro> _paramsOrigem = const {};
  Map<String, Parametro> _paramsDestino = const {};
  final Set<String> _campos = {'dosagem', 'fluxo', 'pressao'};
  bool _sobrescrever = false;
  bool _copiando = false;

  String get _injetoraId => widget.injetora.id ?? '';

  Injetora? get _destino {
    for (final maquina in _outrasMaquinas) {
      if (maquina.id == _destinoId) return maquina;
    }
    return null;
  }

  String get _nomeDestino => _destino?.nome ?? 'outra máquina';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<Map<String, Parametro>> _buscarParametros(String injetoraId) async {
    final lista = await DbService.instance.getParametrosPorInjetora(injetoraId);
    return {
      for (final parametro in lista)
        if (parametro.calcadoId.isNotEmpty) parametro.calcadoId: parametro,
    };
  }

  Future<void> _carregar() async {
    try {
      final modelos = await DbService.instance.getModelosDaInjetora(
        _injetoraId,
      );
      final resumos = <_ModeloResumo>[];
      for (final modelo in modelos) {
        final calcados = await DbService.instance.getCalcadosDoModelo(
          modelo.id!,
        );
        final maquinas = await DbService.instance.getInjetorasDoModelo(
          modelo.id!,
        );
        resumos.add(
          _ModeloResumo(
            modelo: modelo,
            calcados: calcados,
            maquinasDestino: {
              for (final maquina in maquinas)
                if (maquina.id != null && maquina.id != _injetoraId)
                  maquina.id!,
            },
          ),
        );
      }

      final outras = await DbService.instance.getInjetorasQueCompartilhamModelo(
        _injetoraId,
      );
      final paramsOrigem = await _buscarParametros(_injetoraId);
      final destinoId = outras.isEmpty ? null : outras.first.id;
      final paramsDestino = destinoId == null
          ? const <String, Parametro>{}
          : await _buscarParametros(destinoId);

      if (!mounted) return;
      setState(() {
        _modelos = resumos;
        _outrasMaquinas = outras;
        _destinoId = destinoId;
        _paramsOrigem = paramsOrigem;
        _paramsDestino = paramsDestino;
        _carregando = false;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _carregando = false;
        _erro = 'Não foi possível carregar as máquinas: $erro';
      });
    }
  }

  Future<void> _trocarDestino(String id) async {
    if (_destinoId == id) return;
    setState(() {
      _destinoId = id;
      _paramsDestino = const {};
    });
    final params = await _buscarParametros(id);
    if (!mounted) return;
    setState(() => _paramsDestino = params);
  }

  Iterable<Calcado> get _comValores => [
    for (final resumo in _modelos)
      for (final calcado in resumo.calcados)
        if (parametroTemValor(_paramsOrigem[calcado.id], _campos)) calcado,
  ];

  bool _vaiReceber(Calcado calcado) {
    if (_destinoId == null) return false;
    final origem = _paramsOrigem[calcado.id];
    final destino = _paramsDestino[calcado.id];
    return _campos.any((campo) {
      if (valorDoParametro(origem, campo) == null) return false;
      return _sobrescrever || valorDoParametro(destino, campo) == null;
    });
  }

  int _quantidadeDoModelo(_ModeloResumo resumo) {
    if (_destinoId == null || !resumo.maquinasDestino.contains(_destinoId)) {
      return 0;
    }
    return resumo.calcados.where(_vaiReceber).length;
  }

  int get _quantidadeTotal {
    var total = 0;
    for (final resumo in _modelos) {
      total += _quantidadeDoModelo(resumo);
    }
    return total;
  }

  Future<int> _copiarModelo(_ModeloResumo resumo) async {
    final destinoId = _destinoId;
    if (destinoId == null) return 0;
    final ids = [
      for (final calcado in resumo.calcados)
        if (calcado.id != null && _vaiReceber(calcado)) calcado.id!,
    ];
    if (ids.isEmpty) return 0;

    return DbService.instance.copiarParametrosPorNumeracao(
      injetoraOrigemId: _injetoraId,
      injetoraDestinoId: destinoId,
      calcadoIds: ids,
      campos: _campos,
      sobrescrever: _sobrescrever,
      nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
    );
  }

  Future<void> _copiarUm(_ModeloResumo resumo) async {
    if (_copiando) return;
    setState(() => _copiando = true);
    try {
      final total = await _copiarModelo(resumo);
      await _recarregarDestino();
      if (!mounted) return;
      _avisar(total);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _copiando = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Não foi possível copiar: $erro')));
    }
  }

  Future<void> _copiarTudo() async {
    if (_copiando || _destinoId == null) return;
    setState(() => _copiando = true);
    try {
      var total = 0;
      for (final resumo in _modelos) {
        if (!resumo.maquinasDestino.contains(_destinoId)) continue;
        total += await _copiarModelo(resumo);
      }
      await _recarregarDestino();
      if (!mounted) return;
      _avisar(total);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _copiando = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Não foi possível copiar: $erro')));
    }
  }

  Future<void> _recarregarDestino() async {
    final destinoId = _destinoId;
    if (destinoId == null) return;
    final params = await _buscarParametros(destinoId);
    if (!mounted) return;
    setState(() {
      _paramsDestino = params;
      _copiando = false;
    });
  }

  void _avisar(int total) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          total == 0
              ? 'Nada mudou: os destinos já estão preenchidos.'
              : total == 1
              ? '1 numeração copiada para $_nomeDestino.'
              : '$total numerações copiadas para $_nomeDestino.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.9,
      child: Column(
        children: [
          Expanded(child: _conteudo(cores)),
          if (!_carregando && _erro == null && _outrasMaquinas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _copiando || _quantidadeTotal == 0
                      ? null
                      : _copiarTudo,
                  icon: _copiando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.copy_all_rounded),
                  label: Text(
                    _quantidadeTotal == 0
                        ? 'Nada para copiar'
                        : 'Copiar tudo para $_nomeDestino '
                              '($_quantidadeTotal)',
                  ),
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
          'Copiar entre máquinas',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Leve dosagem, fluxo e pressão desta máquina para a mesma numeração '
          'em outra máquina.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        _caixaResumo(cores, 'De: ${widget.injetora.nome}'),
        const SizedBox(height: 12),
        Text(
          'Para',
          style: Theme.of(
            context,
          ).textTheme.labelMedium?.copyWith(color: cores.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        if (_outrasMaquinas.isEmpty)
          _caixaResumo(
            cores,
            'Nenhuma outra máquina compartilha modelo com esta. Vincule um '
            'modelo à outra máquina para poder copiar.',
            erro: true,
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final maquina in _outrasMaquinas)
                ChoiceChip(
                  label: Text(maquina.nome),
                  selected: _destinoId == maquina.id,
                  onSelected: (_) => _trocarDestino(maquina.id!),
                ),
            ],
          ),
        const SizedBox(height: 16),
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
        SwitchListTile(
          value: _sobrescrever,
          onChanged: (valor) => setState(() => _sobrescrever = valor),
          contentPadding: EdgeInsets.zero,
          title: const Text('Substituir valores já preenchidos'),
          subtitle: const Text(
            'Desligado, só completa o que estiver vazio em cada numeração.',
          ),
        ),
        if (_outrasMaquinas.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '${_comValores.length} numeração(ões) com valores nesta máquina.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          for (final resumo in _modelos) _cartaoModelo(resumo, cores),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _cartaoModelo(_ModeloResumo resumo, ColorScheme cores) {
    final comValores = resumo.calcados
        .where(
          (calcado) => parametroTemValor(_paramsOrigem[calcado.id], _campos),
        )
        .length;
    final quantidade = _quantidadeDoModelo(resumo);
    final vinculado =
        _destinoId != null && resumo.maquinasDestino.contains(_destinoId);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        title: Text(
          resumo.modelo.nome,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '$comValores de ${resumo.calcados.length} numerações com valores'
          '${vinculado ? '' : ' · modelo fora da máquina de destino'}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: vinculado ? cores.onSurfaceVariant : cores.error,
          ),
        ),
        children: [
          if (resumo.calcados.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Sem numerações cadastradas neste modelo.',
                style: TextStyle(color: cores.onSurfaceVariant),
              ),
            )
          else
            for (final calcado in resumo.calcados)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 52,
                      child: Text(
                        calcado.numeracao,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        resumoDoParametro(
                          _paramsOrigem[calcado.id],
                          campos: _campos,
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    if (_vaiReceber(calcado))
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 16,
                        color: cores.primary,
                      ),
                  ],
                ),
              ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: _copiando || !vinculado || quantidade == 0
                  ? null
                  : () => _copiarUm(resumo),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: Text(
                quantidade == 0
                    ? 'Sem valores para copiar'
                    : quantidade == 1
                    ? 'Copiar 1 numeração para $_nomeDestino'
                    : 'Copiar $quantidade numerações para $_nomeDestino',
              ),
            ),
          ),
        ],
      ),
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

  Widget _caixaResumo(ColorScheme cores, String texto, {bool erro = false}) {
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
          color: erro ? cores.onErrorContainer : cores.onSurface,
        ),
      ),
    );
  }
}
