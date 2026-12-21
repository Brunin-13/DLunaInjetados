import 'package:material_ui/material_ui.dart';
import '../config/paleta.dart';
import '../services/db_service.dart';
import '../models/injetora.dart';
import '../models/modelo_sapato.dart';
import '../models/calcado.dart';
import '../models/parametro.dart';
import '../services/sync_service.dart';
import '../widgets/numeracao_badge.dart';
import '../widgets/esqueleto.dart';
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
  bool _aplicandoLote = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final db = await DbService.instance.database;
      final modeloIds = await DbService.instance
          .getModeloIdsVinculadosAInjetora(widget.injetora.id!);

      if (modeloIds.isEmpty) {
        if (mounted) {
          setState(() {
            _itens = [];
            _carregando = false;
          });
        }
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
            (modelo.codigo ?? '').toLowerCase().contains(
              _busca.toLowerCase(),
            )) {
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

      if (mounted) {
        setState(() {
          _itens = resultado.map((e) => e.value).toList();
          _carregando = false;
        });
      }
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
    final calcadosDoModelo = <Calcado>[];
    for (final item in _itens) {
      final m = item['modelo'] as ModeloSapato?;
      if (m?.id != modelo.id) continue;
      for (final entrada in (item['calcados'] as List)) {
        final c = entrada['calcado'];
        if (c is Calcado) calcadosDoModelo.add(c);
      }
      break;
    }
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditarParametroScreen(
          injetora: widget.injetora,
          calcado: calcado,
          modelo: modelo,
          parametroExistente: parAtual,
          categoria: widget.categoria,
          calcados: calcadosDoModelo,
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

  Future<void> _aplicarValorParaModelo(ModeloSapato modelo) async {
    if (widget.categoria != 'fluxo' && widget.categoria != 'pressao') return;

    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final valor = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Aplicar ${_nomeCategoria()} em todo o modelo'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '${_nomeCategoria()} (${widget.unidade})',
              suffixText: widget.unidade,
            ),
            validator: (texto) {
              final valor = double.tryParse(
                (texto ?? '').trim().replaceAll(',', '.'),
              );
              if (valor == null || !valor.isFinite || valor <= 0) {
                return 'Informe um valor maior que zero.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              Navigator.pop(
                dialogContext,
                double.parse(controller.text.trim().replaceAll(',', '.')),
              );
            },
            child: const Text('Aplicar em todas'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (valor == null || !mounted) return;

    setState(() => _aplicandoLote = true);
    try {
      final quantidade = await DbService.instance
          .aplicarParametroCategoriaAoModelo(
            injetoraId: widget.injetora.id!,
            modeloId: modelo.id!,
            categoria: widget.categoria,
            valor: valor,
          );
      if (quantidade == 0) {
        throw StateError('Este modelo não possui numerações cadastradas.');
      }
      await DbService.instance.adicionarHistorico(
        tipo: 'parametro',
        tabela: 'parametros',
        registroId: '${widget.injetora.id}:${modelo.id}',
        campo: '${widget.categoria}_aplicacao_em_lote',
        valorNovo: '$valor ${widget.unidade} aplicado a $quantidade numerações',
        contexto: '${widget.injetora.nome} · ${modelo.nome}',
        nomeUsuario: await DbService.instance.getNomeUsuario() ?? '',
      );
      await _carregar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${_nomeCategoria()} aplicado a $quantidade numerações de '
              '${modelo.nome}.',
            ),
          ),
        );
      }
      await _sincronizarEmBackground();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível aplicar o valor: $erro')),
      );
    } finally {
      if (mounted) setState(() => _aplicandoLote = false);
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

  Color _corCategoria() => Paleta.corCategoria(widget.categoria);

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

  /// Avatar circular com a cor e o ícone da categoria.
  Widget _avatarCategoria(Color cor) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(_iconeCategoria(), color: cor, size: 22),
    );
  }

  /// Pílula com o valor da categoria. Fica laranja quando não há valor.
  Widget _pilulaValor(bool temValor, double? valor) {
    final cor = temValor ? _corCategoria() : Paleta.pendente;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: temValor ? null : Border.all(color: cor.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            temValor ? _iconeCategoria() : Icons.warning_amber_rounded,
            size: 13,
            color: cor,
          ),
          const SizedBox(width: 6),
          Text(
            temValor
                ? '${_formatarValor(valor)} ${widget.unidade}'
                : 'Sem valor preenchido',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: cor,
            ),
          ),
        ],
      ),
    );
  }

  /// Bloco de uma numeração dentro do card do modelo.
  Widget _cardNumeracao(
    Calcado calcado,
    Parametro? parametro,
    ModeloSapato modelo,
  ) {
    final cores = Theme.of(context).colorScheme;
    final valor = _valorCategoria(parametro);
    final temValor = _temValor(parametro);
    final cor = temValor ? cores.secondary : cores.tertiary;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: cores.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          NumeracaoBadge(numeracao: calcado.numeracao, cor: cor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Numeração ${calcado.numeracao}',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                _pilulaValor(temValor, valor),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: temValor ? 'Editar valor' : 'Preencher valor',
            icon: Icon(temValor ? Icons.edit_outlined : Icons.add),
            onPressed: () => _editarValor(calcado, modelo),
          ),
        ],
      ),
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

  Widget _estadoVazio(String mensagem) {
    final cores = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.checkroom_outlined,
            size: 56,
            color: cores.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(mensagem, style: TextStyle(color: cores.onSurfaceVariant)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_carregando) {
      return const EsqueletoLista();
    }

    final cores = Theme.of(context).colorScheme;
    final corCategoria = _corCategoria();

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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            onChanged: (valor) {
              setState(() => _busca = valor);
              _carregar();
            },
            decoration: InputDecoration(
              hintText: 'Buscar modelo ou numeração',
              prefixIcon: Icon(_iconeCategoria(), color: corCategoria),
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
        const SizedBox(height: 8),
        Expanded(
          child: _itens.isEmpty
              ? _estadoVazio('Nenhuma numeração encontrada')
              : itensFiltrados.isEmpty
              ? _estadoVazio(
                  _filtroStatus == 'todos'
                      ? 'Nenhuma numeração encontrada'
                      : 'Nenhuma numeração '
                            '${_filtroStatus == 'pendentes' ? 'pendente' : 'configurada'}',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: itensFiltrados.length,
                  itemBuilder: (context, index) {
                    final entry = itensFiltrados[index];
                    final modelo = entry['modelo'] as ModeloSapato;
                    final calcadosLista = entry['calcados'] as List;
                    final calcadosTodos =
                        _itens.firstWhere(
                              (item) => item['modelo'] == modelo,
                            )['calcados']
                            as List;
                    final total = calcadosTodos.length;
                    final configuradas = calcadosTodos.where((item) {
                      return _temValor(item['parametro'] as Parametro?);
                    }).length;
                    final progresso = total == 0 ? 0.0 : configuradas / total;
                    final completo = total > 0 && configuradas == total;
                    final corStatus = completo
                        ? cores.secondary
                        : cores.tertiary;

                    final cards = calcadosLista.map<Widget>((item) {
                      return _cardNumeracao(
                        item['calcado'] as Calcado,
                        item['parametro'] as Parametro?,
                        modelo,
                      );
                    }).toList();

                    final mostrarAplicarLote =
                        widget.categoria == 'fluxo' ||
                        widget.categoria == 'pressao';

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        shape: const Border(),
                        collapsedShape: const Border(),
                        tilePadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          12,
                          0,
                          12,
                          12,
                        ),
                        leading: _avatarCategoria(corCategoria),
                        title: Text(
                          modelo.nome,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (modelo.codigo != null &&
                                modelo.codigo!.isNotEmpty)
                              Text(
                                'Código: ${modelo.codigo}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: Colors.grey),
                              ),
                            const SizedBox(height: 4),
                            Text(
                              '${_nomeCategoria()}: $configuradas/$total',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    fontWeight: FontWeight.w500,
                                    color: corCategoria,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(
                              value: progresso,
                              minHeight: 6,
                              color: corStatus,
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                            ),
                          ],
                        ),
                        children: [
                          if (mostrarAplicarLote)
                            Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: FilledButton.tonalIcon(
                                  onPressed: _aplicandoLote
                                      ? null
                                      : () => _aplicarValorParaModelo(modelo),
                                  icon: const Icon(Icons.copy_all_outlined),
                                  label: const Text(
                                    'Aplicar valor em todas as numerações',
                                  ),
                                ),
                              ),
                            ),
                          ...cards,
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
