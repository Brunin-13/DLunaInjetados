import 'package:flutter/material.dart';
import '../models/injetora.dart';
import '../models/parametro.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import 'cadastro_registro_matriz_screen.dart';
import 'injetora_detalhe_screen.dart';

class _ItemPainel {
  final String rotulo;
  final Parametro? parametro;

  const _ItemPainel({required this.rotulo, required this.parametro});
}

class PainelScreen extends StatefulWidget {
  const PainelScreen({super.key});

  @override
  State<PainelScreen> createState() => _PainelScreenState();
}

class _PainelScreenState extends State<PainelScreen> {
  Injetora? _injetora;
  List<_ItemPainel> _itens = [];
  String _categoria = 'dosagem';
  bool _carregando = true;
  Object? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final injetora = await DbService.instance.getInjetoraMaisAcessada();
      if (injetora == null) {
        if (mounted) {
          setState(() {
            _injetora = null;
            _itens = [];
            _carregando = false;
          });
        }
        return;
      }

      final db = await DbService.instance.database;
      final modeloIds = await DbService.instance
          .getModeloIdsVinculadosAInjetora(injetora.id!);
      if (modeloIds.isEmpty) {
        if (mounted) {
          setState(() {
            _injetora = injetora;
            _itens = [];
            _carregando = false;
          });
        }
        return;
      }

      final modeloPlaceholders = modeloIds.map((_) => '?').join(',');
      final calcadoMaps = await db.rawQuery('''
        SELECT c.id, c.numeracao, m.nome AS modelo_nome
        FROM calcados c
        JOIN modelos_sapato m ON m.id = c.modelo_id
        WHERE c.modelo_id IN ($modeloPlaceholders)
          AND c.deletado_em IS NULL
          AND m.deletado_em IS NULL
        ORDER BY m.nome ASC, c.numeracao ASC
        ''', modeloIds);
      final calcadoIds = calcadoMaps.map((c) => c['id'] as String).toList();
      final parametrosPorCalcado = <String, Parametro>{};

      if (calcadoIds.isNotEmpty) {
        final calcadoPlaceholders = calcadoIds.map((_) => '?').join(',');
        final parametroMaps = await db.query(
          'parametros',
          where:
              'injetora_id = ? AND calcado_id IN ($calcadoPlaceholders) '
              'AND deletado_em IS NULL',
          whereArgs: [injetora.id!, ...calcadoIds],
        );
        for (final map in parametroMaps) {
          final parametro = Parametro.fromMap(map);
          parametrosPorCalcado[parametro.calcadoId] = parametro;
        }
      }

      final itens = calcadoMaps.map((calcado) {
        return _ItemPainel(
          rotulo: '${calcado['modelo_nome']} · ${calcado['numeracao']}',
          parametro: parametrosPorCalcado[calcado['id']],
        );
      }).toList();

      if (mounted) {
        setState(() {
          _injetora = injetora;
          _itens = itens;
          _carregando = false;
          _erro = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = e;
          _carregando = false;
        });
      }
    }
  }

  double? _valor(Parametro? parametro) {
    switch (_categoria) {
      case 'dosagem':
        return parametro?.dosagemGramas;
      case 'fluxo':
        return parametro?.fluxo;
      case 'pressao':
        return parametro?.pressao;
      default:
        return null;
    }
  }

  String get _unidade {
    switch (_categoria) {
      case 'dosagem':
        return 'g';
      case 'fluxo':
        return 'L/min';
      case 'pressao':
        return 'bar';
      default:
        return '';
    }
  }

  Color get _corCategoria {
    switch (_categoria) {
      case 'dosagem':
        return Colors.deepOrange;
      case 'fluxo':
        return Colors.green;
      case 'pressao':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  String _formatar(double? valor) {
    if (valor == null) return 'Pendente';
    return '${valor == valor.toInt() ? valor.toInt() : valor.toStringAsFixed(2)} '
        '$_unidade';
  }

  bool _completo(Parametro? parametro) =>
      (parametro?.dosagemGramas ?? 0) > 0 &&
      (parametro?.fluxo ?? 0) > 0 &&
      (parametro?.pressao ?? 0) > 0;

  Future<void> _abrirInjetora() async {
    final injetora = _injetora;
    if (injetora == null) return;
    try {
      await DbService.instance.registrarAberturaInjetora(injetora.id!);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível registrar o acesso: $e')),
        );
      }
    }
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => InjetoraDetalheScreen(injetora: injetora),
      ),
    );
    if (mounted) await _carregar();
  }

  Future<void> _abrirClassificacaoRapida() async {
    final injetora = _injetora;
    if (injetora == null) return;
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CadastroRegistroMatrizScreen(injetoraInicial: injetora),
      ),
    );
    if (salvou != true || !mounted) return;

    await _carregar();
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
              'Salvo no aparelho; sincronização pendente: '
              '${resultado['mensagem']}',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao sincronizar Matriz: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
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
              const Icon(Icons.error_outline, color: Colors.red, size: 40),
              const SizedBox(height: 8),
              const Text('Não foi possível carregar o painel'),
              Text('$_erro', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() => _carregando = true);
                  _carregar();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }
    if (_injetora == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.factory_outlined, size: 64, color: Colors.grey),
              SizedBox(height: 16),
              Text(
                'Seu painel rápido aparecerá aqui',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 8),
              Text(
                'Abra uma injetora uma vez. A mais acessada será exibida neste painel.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final valores = _itens
        .map((item) => _valor(item.parametro))
        .whereType<double>()
        .where((valor) => valor > 0)
        .toList();
    final maiorValor = valores.isEmpty
        ? 0.0
        : valores.reduce((a, b) => a > b ? a : b);
    final completas = _itens.where((item) => _completo(item.parametro)).length;
    final pendentes = _itens.length - completas;

    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _cartaoInjetoraEmDestaque(completas: completas, pendentes: pendentes),
          const SizedBox(height: 20),
          Text(
            'Parâmetros por numeração',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Compare os valores cadastrados nesta máquina.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _categoriaChip('dosagem', 'Dosagem', Icons.scale_outlined),
              _categoriaChip('fluxo', 'Fluxo', Icons.water_drop_outlined),
              _categoriaChip('pressao', 'Pressão', Icons.speed_outlined),
            ],
          ),
          const SizedBox(height: 12),
          if (_itens.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Vincule um modelo e cadastre numerações para ver os gráficos.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else if (valores.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Ainda não há valores para exibir nesta categoria.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    for (final item in _itens) _graficoLinha(item, maiorValor),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _cartaoInjetoraEmDestaque({
    required int completas,
    required int pendentes,
  }) {
    final cores = Theme.of(context).colorScheme;
    final progresso = _itens.isEmpty ? 0.0 : completas / _itens.length;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [cores.primary, cores.secondary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: cores.primary.withValues(alpha: 0.2),
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.precision_manufacturing_outlined,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'MÁQUINA EM DESTAQUE',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.84),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              IconButton(
                onPressed: _abrirInjetora,
                tooltip: 'Abrir máquina',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _injetora!.nome,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${_itens.length} numerações · $completas completas · '
            '$pendentes pendentes',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progresso,
              minHeight: 8,
              color: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _abrirInjetora,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: cores.primary,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Abrir máquina'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _abrirClassificacaoRapida,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Classificar peça'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _categoriaChip(String valor, String texto, IconData icone) {
    return ChoiceChip(
      avatar: Icon(icone, size: 18),
      label: Text(texto),
      selected: _categoria == valor,
      onSelected: (selecionado) {
        if (selecionado) setState(() => _categoria = valor);
      },
    );
  }

  Widget _graficoLinha(_ItemPainel item, double maiorValor) {
    final valor = _valor(item.parametro);
    final temValor = valor != null && valor > 0;
    final completa = _completo(item.parametro);
    final corStatus = completa ? Colors.green : Colors.orange;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              item.rotulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: temValor && maiorValor > 0 ? valor / maiorValor : 0,
                minHeight: 14,
                color: _corCategoria,
                backgroundColor: Colors.grey.shade200,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 66,
            child: Text(
              _formatar(valor),
              textAlign: TextAlign.end,
              style: TextStyle(
                color: temValor ? corStatus.shade800 : Colors.orange.shade800,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
