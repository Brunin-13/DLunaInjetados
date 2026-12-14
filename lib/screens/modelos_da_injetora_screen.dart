import 'package:material_ui/material_ui.dart';
import '../config/paleta.dart';
import '../services/db_service.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/parametro.dart';
import '../utils/exclusao.dart';
import '../widgets/esqueleto.dart';
import 'calcados_do_modelo_screen.dart';
import 'selecao_modelo_screen.dart';

class _ProgressoModelo {
  int numeracoes = 0;
  int configuradas = 0;
}

class ModelosDaInjetoraScreen extends StatefulWidget {
  final Injetora injetora;
  final VoidCallback? onModelosAtualizados;

  const ModelosDaInjetoraScreen({
    super.key,
    required this.injetora,
    this.onModelosAtualizados,
  });

  @override
  State<ModelosDaInjetoraScreen> createState() =>
      _ModelosDaInjetoraScreenState();
}

class _ModelosDaInjetoraScreenState extends State<ModelosDaInjetoraScreen> {
  List<ModeloSapato> _modelosVinculados = [];
  Map<String, _ProgressoModelo> _progressoPorModelo = {};
  int _totalNumeracoes = 0;
  int _totalConfiguradas = 0;
  int _modelosSemNumeracoes = 0;
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final modeloIds = await DbService.instance
          .getModeloIdsVinculadosAInjetora(widget.injetora.id!);
      final db = await DbService.instance.database;
      final modelos = <ModeloSapato>[];
      for (final id in modeloIds) {
        final maps = await db.query(
          'modelos_sapato',
          where: 'id = ? AND deletado_em IS NULL',
          whereArgs: [id],
        );
        if (maps.isNotEmpty) {
          modelos.add(ModeloSapato.fromMap(maps.first));
        }
      }

      final progresso = <String, _ProgressoModelo>{};
      if (modeloIds.isNotEmpty) {
        final modeloPlaceholders = modeloIds.map((_) => '?').join(',');
        final calcadoMaps = await db.query(
          'calcados',
          where: 'modelo_id IN ($modeloPlaceholders) AND deletado_em IS NULL',
          whereArgs: modeloIds,
        );
        final calcados = calcadoMaps.map((m) => Calcado.fromMap(m)).toList();
        final calcadoIds = calcados.map((c) => c.id!).toList();
        final parametrosPorCalcado = <String, Parametro>{};

        if (calcadoIds.isNotEmpty) {
          final calcadoPlaceholders = calcadoIds.map((_) => '?').join(',');
          final parametroMaps = await db.query(
            'parametros',
            where:
                'injetora_id = ? AND calcado_id IN ($calcadoPlaceholders) '
                'AND deletado_em IS NULL',
            whereArgs: [widget.injetora.id!, ...calcadoIds],
          );
          for (final map in parametroMaps) {
            final parametro = Parametro.fromMap(map);
            parametrosPorCalcado[parametro.calcadoId] = parametro;
          }
        }

        for (final calcado in calcados) {
          final resumo = progresso.putIfAbsent(
            calcado.modeloId,
            _ProgressoModelo.new,
          );
          resumo.numeracoes++;
          final parametro = parametrosPorCalcado[calcado.id];
          if (parametro != null &&
              (parametro.dosagemGramas ?? 0) > 0 &&
              (parametro.fluxo ?? 0) > 0 &&
              (parametro.pressao ?? 0) > 0) {
            resumo.configuradas++;
          }
        }
      }

      modelos.sort((a, b) => a.nome.compareTo(b.nome));
      if (mounted) {
        setState(() {
          _modelosVinculados = modelos;
          _progressoPorModelo = progresso;
          _totalNumeracoes = progresso.values.fold(
            0,
            (total, resumo) => total + resumo.numeracoes,
          );
          _totalConfiguradas = progresso.values.fold(
            0,
            (total, resumo) => total + resumo.configuradas,
          );
          _modelosSemNumeracoes = modelos
              .where((modelo) => (progresso[modelo.id]?.numeracoes ?? 0) == 0)
              .length;
          _carregando = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _adicionarModelo() async {
    final selecionado = await Navigator.push<String?>(
      context,
      MaterialPageRoute(
        builder: (_) => SelecaoModeloScreen(
          injetoraId: widget.injetora.id!,
          modelosJaVinculados: _modelosVinculados.map((m) => m.id!).toList(),
        ),
      ),
    );
    if (selecionado != null && mounted) {
      await DbService.instance.vincularModeloAInjetora(
        widget.injetora.id!,
        selecionado,
      );
      await _carregar();
      widget.onModelosAtualizados?.call();
    }
  }

  Future<void> _desvincularModelo(ModeloSapato modelo) async {
    if (!await podeExcluirPorChaveOuAvisar(
      context,
      tabela: 'injetora_modelos',
      where: 'injetora_id = ? AND modelo_id = ?',
      argumentos: [widget.injetora.id!, modelo.id!],
    )) {
      return;
    }
    if (!mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Desvincular modelo'),
        content: Text(
          'Tem certeza que deseja desvincular "${modelo.nome}" desta injetora?\n\nO modelo continua cadastrado no app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Desvincular'),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      await DbService.instance.desvincularModeloDeInjetora(
        widget.injetora.id!,
        modelo.id!,
      );
      await _carregar();
      widget.onModelosAtualizados?.call();
    }
  }

  Future<void> _abrirModelo(ModeloSapato modelo) async {
    await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CalcadosDoModeloScreen(injetora: widget.injetora, modelo: modelo),
      ),
    );
    if (!mounted) return;
    await _carregar();
    widget.onModelosAtualizados?.call();
  }

  Widget _resumoGeral() {
    final pendentes = _totalNumeracoes - _totalConfiguradas;
    final progresso = _totalNumeracoes == 0
        ? 0.0
        : _totalConfiguradas / _totalNumeracoes;
    final completo =
        _totalNumeracoes > 0 && pendentes == 0 && _modelosSemNumeracoes == 0;
    final cor = Paleta.corStatus(completo);
    final temModelos = _modelosVinculados.isNotEmpty;

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.factory, color: cor),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_modelosVinculados.length} modelos vinculados',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '$_totalNumeracoes numerações · $pendentes pendentes',
                        style: TextStyle(
                          color: cor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (temModelos)
                  IconButton.filled(
                    tooltip: 'Adicionar modelo',
                    icon: const Icon(Icons.add),
                    onPressed: _adicionarModelo,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progresso,
                minHeight: 8,
                color: cor,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _modelosSemNumeracoes == 0
                  ? '$_totalConfiguradas de $_totalNumeracoes numerações com '
                        'dosagem, fluxo e pressão preenchidos'
                  : '$_modelosSemNumeracoes modelo(s) sem numerações '
                        'cadastradas',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const EsqueletoLista();
    }

    return Column(
      children: [
        _resumoGeral(),
        Expanded(
          child: _modelosVinculados.isEmpty
              ? Center(
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.25,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.checkroom,
                            size: 64,
                            color: Theme.of(context).colorScheme.outline,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Nenhum modelo vinculado',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Toque em "Adicionar modelo" para vincular um',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _modelosVinculados.length,
                  itemBuilder: (context, index) {
                    final mod = _modelosVinculados[index];
                    final progresso =
                        _progressoPorModelo[mod.id] ?? _ProgressoModelo();
                    final pendentes =
                        progresso.numeracoes - progresso.configuradas;
                    final temNumeracoes = progresso.numeracoes > 0;
                    final percentual = progresso.numeracoes == 0
                        ? 0.0
                        : progresso.configuradas / progresso.numeracoes;
                    final temCompleto = temNumeracoes && pendentes == 0;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.secondaryContainer,
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSecondaryContainer,
                          child: const Icon(Icons.checkroom),
                        ),
                        title: Text(
                          mod.nome,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (mod.codigo != null && mod.codigo!.isNotEmpty)
                              Text('Código: ${mod.codigo}'),
                            if (mod.cor != null && mod.cor!.isNotEmpty)
                              Text('Cor: ${mod.cor}'),
                            const SizedBox(height: 8),
                            Text(
                              !temNumeracoes
                                  ? 'Sem numerações · cadastre tamanhos'
                                  : '${progresso.configuradas}/'
                                        '${progresso.numeracoes} numerações '
                                        'configuradas · $pendentes pendentes',
                              style: TextStyle(
                                color: temCompleto
                                    ? Paleta.sucesso
                                    : Paleta.pendente,
                              ),
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(
                              value: percentual,
                              color: temCompleto
                                  ? Paleta.sucesso
                                  : Paleta.pendente,
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Abrir numerações',
                              icon: Icon(
                                Icons.straighten,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              onPressed: () => _abrirModelo(mod),
                            ),
                            IconButton(
                              tooltip: 'Desvincular modelo',
                              icon: Icon(
                                Icons.remove_circle,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              onPressed: () => _desvincularModelo(mod),
                            ),
                          ],
                        ),
                        onTap: () => _abrirModelo(mod),
                      ),
                    );
                  },
                ),
        ),
        if (_modelosVinculados.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _adicionarModelo,
                icon: const Icon(Icons.add),
                label: const Text('Adicionar modelo'),
              ),
            ),
          ),
      ],
    );
  }
}
