import 'package:flutter/material.dart';
import '../services/db_service.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/parametro.dart';
import '../services/sync_service.dart';
import '../widgets/numeracao_badge.dart';
import 'editar_parametro_screen.dart';

class ParametrosCategoriaScreen extends StatefulWidget {
  final Injetora injetora;
  final String categoria; // 'dosagem', 'fluxo', 'pressao'
  final String unidade;

  const ParametrosCategoriaScreen({
    super.key,
    required this.injetora,
    required this.categoria,
    required this.unidade,
  });

  @override
  State<ParametrosCategoriaScreen> createState() =>
      _ParametrosCategoriaScreenState();
}

class _ParametrosCategoriaScreenState extends State<ParametrosCategoriaScreen> {
  List<Map<String, dynamic>> _itens = [];
  bool _carregando = true;
  String _busca = '';
  String _filtroStatus = 'todos';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final db = await DbService.instance.database;
      final modeloIds =
          await DbService.instance.getModeloIdsVinculadosAInjetora(
        widget.injetora.id!,
      );

      if (modeloIds.isEmpty) {
        if (mounted)
          setState(() {
            _itens = [];
            _carregando = false;
          });
        return;
      }

      final placeholders = modeloIds.map((_) => '?').join(',');
      final calcadosMaps = await db.query(
        'calcados',
        where: 'modelo_id IN ($placeholders) AND deletado_em IS NULL',
        whereArgs: modeloIds,
        orderBy: 'numeracao ASC',
      );

      final calcados = calcadosMaps.map((m) => Calcado.fromMap(m)).toList();

      final calcadoIds = calcados.map((c) => c.id!).toList();
      final calcadoPlaceholders = calcadoIds.map((_) => '?').join(',');

      List<Map<String, dynamic>> parametrosMap = [];
      if (calcadoIds.isNotEmpty) {
        parametrosMap = await db.query(
          'parametros',
          where:
              'injetora_id = ? AND calcado_id IN ($calcadoPlaceholders) AND deletado_em IS NULL',
          whereArgs: [widget.injetora.id!, ...calcadoIds],
        );
      }

      final parametrosPorCalcado = <String, Parametro>{};
      for (final p in parametrosMap) {
        final par = Parametro.fromMap(p);
        parametrosPorCalcado[par.calcadoId] = par;
      }

      final modelosMap = <String, ModeloSapato>{};
      for (final c in calcados) {
        if (!modelosMap.containsKey(c.modeloId)) {
          final modMaps = await db.query(
            'modelos_sapato',
            where: 'id = ? AND deletado_em IS NULL',
            whereArgs: [c.modeloId],
          );
          if (modMaps.isNotEmpty) {
            modelosMap[c.modeloId] = ModeloSapato.fromMap(modMaps.first);
          }
        }
      }

      final itensPorModelo = <String, Map<String, dynamic>>{};
      for (final c in calcados) {
        final modeloId = c.modeloId;
        final parametro = parametrosPorCalcado[c.id!];
        if (!itensPorModelo.containsKey(modeloId)) {
          itensPorModelo[modeloId] = {
            'modelo': modelosMap[modeloId],
            'calcados': <Map<String, dynamic>>[],
          };
        }
        (itensPorModelo[modeloId]!['calcados'] as List).add({
          'calcado': c,
          'parametro': parametro,
        });
      }

      final resultado = itensPorModelo.entries.where((entry) {
        final modelo = entry.value['modelo'] as ModeloSapato;
        final calcadosLista = entry.value['calcados'] as List;
        if (modelo.nome.toLowerCase().contains(_busca.toLowerCase()) ||
            (modelo.codigo ?? '')
                .toLowerCase()
                .contains(_busca.toLowerCase())) {
          return true;
        }
        return calcadosLista.any((item) {
          final calc = item['calcado'] as Calcado;
          return calc.numeracao.toLowerCase().contains(_busca.toLowerCase());
        });
      }).toList();

      resultado.sort((a, b) {
        final ma = a.value['modelo'] as ModeloSapato;
        final mb = b.value['modelo'] as ModeloSapato;
        return ma.nome.compareTo(mb.nome);
      });

      if (mounted)
        setState(() {
          _itens = resultado.map((e) => e.value).toList();
          _carregando = false;
        });
    } catch (e) {
      if (mounted) setState(() => _carregando = false);
    }
  }

  double? _valorCategoria(Parametro? p) {
    switch (widget.categoria) {
      case 'dosagem':
        return p?.dosagemGramas;
      case 'fluxo':
        return p?.fluxo;
      case 'pressao':
        return p?.pressao;
      default:
        return null;
    }
  }

  bool _temValor(Parametro? p) {
    final v = _valorCategoria(p);
    return v != null && v > 0;
  }

  String _formatarValor(double? v) {
    if (v == null) return '-';
    return v == v.toInt() ? v.toInt().toString() : v.toStringAsFixed(2);
  }

  Future<void> _editarValor(Calcado calcado, ModeloSapato modelo) async {
    final parAtual = await DbService.instance.getParametro(
      widget.injetora.id!,
      calcado.id!,
    );
    if (!mounted) return;
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditarParametroScreen(
          injetora: widget.injetora,
          calcado: calcado,
          modelo: modelo,
          parametroExistente: parAtual,
          categoria: widget.categoria,
        ),
      ),
    );
    if (salvo == true && mounted) {
      await _carregar();
      _sincronizarEmBackground();
    }
  }

  Future<void> _sincronizarEmBackground() async {
    try {
      final nome = await DbService.instance.getNomeUsuario();
      if (nome == null || nome.isEmpty) return;

      final resultado =
          await SyncService.instance.sincronizar(nomeUsuario: nome);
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
            content: Text(
              'Dados salvos no aparelho; erro ao sincronizar: $e',
            ),
          ),
        );
      }
    }
  }

  IconData _iconeCategoria() {
    switch (widget.categoria) {
      case 'dosagem':
        return Icons.fitness_center;
      case 'fluxo':
        return Icons.water_drop;
      case 'pressao':
        return Icons.speed;
      default:
        return Icons.settings;
    }
  }

  Color _corCategoria() {
    switch (widget.categoria) {
      case 'dosagem':
        return const Color(0xFFF57C00);
      case 'fluxo':
        return const Color(0xFF2E7D32);
      case 'pressao':
        return const Color(0xFF1F6FEB);
      default:
        return Colors.grey;
    }
  }

  String _nomeCategoria() {
    switch (widget.categoria) {
      case 'dosagem':
        return 'dosagem';
      case 'fluxo':
        return 'fluxo';
      case 'pressao':
        return 'pressão';
      default:
        return 'valor';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const Center(child: CircularProgressIndicator());
    }

    final itensFiltrados = _itens
        .map((entry) {
          final calcados = (entry['calcados'] as List).where((item) {
            final parametro = item['parametro'] as Parametro?;
            final temValor = _temValor(parametro);
            if (_filtroStatus == 'configurados') return temValor;
            if (_filtroStatus == 'pendentes') return !temValor;
            return true;
          }).toList();
          return {...entry, 'calcados': calcados};
        })
        .where((entry) => (entry['calcados'] as List).isNotEmpty)
        .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            onChanged: (valor) {
              setState(() => _busca = valor);
              _carregar();
            },
            decoration: InputDecoration(
              hintText: 'Buscar modelo ou numeração',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              prefixIcon: Icon(_iconeCategoria(), color: _corCategoria()),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              _filtroChip('todos', 'Todos'),
              _filtroChip('pendentes', 'Pendentes'),
              _filtroChip('configurados', 'Configurados'),
            ],
          ),
        ),
        Expanded(
          child: _itens.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.checkroom, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('Nenhuma numeração encontrada'),
                    ],
                  ),
                )
              : itensFiltrados.isEmpty
                  ? Center(
                      child: Text(
                        _filtroStatus == 'todos'
                            ? 'Nenhuma numeração encontrada'
                            : 'Nenhuma numeração ${_filtroStatus == 'pendentes' ? 'pendente' : 'configurada'}',
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: itensFiltrados.length,
                      itemBuilder: (context, index) {
                        final entry = itensFiltrados[index];
                        final modelo = entry['modelo'] as ModeloSapato;
                        final calcadosLista = entry['calcados'] as List;
                        final calcadosTodos = _itens.firstWhere(
                                (item) => item['modelo'] == modelo)['calcados']
                            as List;
                        final configuradas = calcadosTodos.where((item) {
                          return _temValor(item['parametro'] as Parametro?);
                        }).length;
                        final progresso = calcadosTodos.isEmpty
                            ? 0.0
                            : configuradas / calcadosTodos.length;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                              child: Row(
                                children: [
                                  const Icon(Icons.checkroom,
                                      size: 18, color: Colors.grey),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      modelo.nome,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  if (modelo.codigo != null &&
                                      modelo.codigo!.isNotEmpty)
                                    Text(
                                      '(${modelo.codigo})',
                                      style: const TextStyle(
                                          fontSize: 14, color: Colors.grey),
                                    ),
                                ],
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '$configuradas/${calcadosTodos.length} '
                                      '${_nomeCategoria()} configurados',
                                      style: TextStyle(
                                        color:
                                            configuradas == calcadosTodos.length
                                                ? Colors.green.shade700
                                                : Colors.orange.shade800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 96,
                                    child: LinearProgressIndicator(
                                      value: progresso,
                                      color:
                                          configuradas == calcadosTodos.length
                                              ? Colors.green
                                              : Colors.orange,
                                      backgroundColor: Colors.grey.shade200,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ...calcadosLista.map((item) {
                              final calcado = item['calcado'] as Calcado;
                              final parametro = item['parametro'] as Parametro?;
                              final valor = _valorCategoria(parametro);
                              final temValor = _temValor(parametro);
                              final corStatus =
                                  temValor ? Colors.green : Colors.orange;
                              return Card(
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 3),
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                child: ListTile(
                                  dense: true,
                                  visualDensity:
                                      const VisualDensity(vertical: -2),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  leading: NumeracaoBadge(
                                    numeracao: calcado.numeracao,
                                    cor: corStatus,
                                  ),
                                  title: Text(
                                    'Numeração ${calcado.numeracao}',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    temValor
                                        ? '${_formatarValor(valor)} ${widget.unidade}'
                                        : 'Sem valor preenchido',
                                    style: TextStyle(
                                      color: temValor
                                          ? Colors.green.shade800
                                          : Colors.orange.shade800,
                                    ),
                                  ),
                                  trailing: IconButton(
                                    icon: Icon(
                                      temValor ? Icons.edit : Icons.add,
                                      color: _corCategoria(),
                                    ),
                                    onPressed: () =>
                                        _editarValor(calcado, modelo),
                                  ),
                                ),
                              );
                            }).toList(),
                          ],
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _filtroChip(String valor, String texto) {
    return ChoiceChip(
      label: Text(texto),
      selected: _filtroStatus == valor,
      onSelected: (selecionado) {
        if (selecionado) setState(() => _filtroStatus = valor);
      },
    );
  }
}
