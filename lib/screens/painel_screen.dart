import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../models/injetora.dart';
import '../models/parametro.dart';
import '../services/db_service.dart';
import '../config/paleta.dart';
import '../services/recarga_por_aba.dart';
import '../services/sync_service.dart';
import '../widgets/cartao_indicador.dart';
import '../widgets/esqueleto.dart';
import 'cadastro_injetora_screen.dart';
import 'cadastro_modelo_screen.dart';
import 'cadastro_registro_matriz_screen.dart';
import 'injetora_detalhe_screen.dart';

class _ItemPainel {
  final String rotulo;
  final Parametro? parametro;

  const _ItemPainel({required this.rotulo, required this.parametro});
}

class PainelScreen extends StatefulWidget {
  /// Atalhos disparados pelo painel inicial (classificar, observação, etc.).
  final ValueChanged<String>? onAcaoRapida;

  /// Navega para outra aba principal (ex.: Histórico, Materiais).
  final ValueChanged<int>? onAbrirAba;

  const PainelScreen({super.key, this.onAcaoRapida, this.onAbrirAba});

  @override
  State<PainelScreen> createState() => _PainelScreenState();
}

class _PainelScreenState extends State<PainelScreen>
    with RecargaAoFicarVisivel<PainelScreen> {
  Injetora? _injetora;
  List<_ItemPainel> _itens = [];
  String _categoria = 'dosagem';
  bool _carregando = true;
  Object? _erro;

  // Resumo do painel inicial.
  int _pecasHoje = 0;
  int _totalMaquinas = 0;
  int _totalModelos = 0;
  int _pendencias = 0;
  int _conflitos = 0;
  String _nomeUsuario = '';
  List<Map<String, Object?>> _ultimas = [];

  @override
  int get indiceAba => 0;

  @override
  Future<void> recarregar() => _carregar();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  /// Carrega os números do topo (peças do dia, totais e pendências).
  Future<void> _carregarResumo() async {
    try {
      final dados = await DbService.instance.resumoInicio();
      final resumo = (dados['resumo'] as Map?)?.cast<String, Object?>() ?? {};
      final ultimas =
          (dados['ultimas'] as List?)?.cast<Map<String, Object?>>() ?? [];
      final nome = await DbService.instance.getNomeUsuario();
      if (!mounted) return;
      setState(() {
        _totalMaquinas = (resumo['maquinas'] as num?)?.toInt() ?? 0;
        _totalModelos = (resumo['modelos'] as num?)?.toInt() ?? 0;
        _pecasHoje = (resumo['pecas_hoje'] as num?)?.toInt() ?? 0;
        _pendencias = (resumo['pendencias'] as num?)?.toInt() ?? 0;
        _conflitos = (resumo['conflitos'] as num?)?.toInt() ?? 0;
        _ultimas = ultimas;
        _nomeUsuario = nome ?? '';
      });
    } catch (_) {
      // O resumo é complementar: uma falha aqui não impede o painel.
    }
  }

  Future<void> _carregar() async {
    if (mounted) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    }
    await _carregarResumo();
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

  Color get _corCategoria => Paleta.corCategoria(_categoria);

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

  Future<void> _abrirCadastroInjetora() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CadastroInjetoraScreen()),
    );
    if (salvou == true && mounted) await _carregar();
  }

  Future<void> _abrirCadastroModelo() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CadastroModeloScreen()),
    );
    if (salvou == true && mounted) await _carregar();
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
      return const EsqueletoPainel();
    }

    return RefreshIndicator(
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _cabecalhoBoasVindas(),
          const SizedBox(height: 16),
          _gradeResumo(),
          const SizedBox(height: 16),
          _acoesRapidas(),
          const SizedBox(height: 20),
          if (_erro != null)
            _cartaoErro()
          else if (_injetora == null)
            _cartaoOnboarding()
          else
            ..._conteudoMaquina(),
          const SizedBox(height: 24),
          _ultimasClassificacoes(),
        ],
      ),
    );
  }

  String get _saudacao {
    final hora = DateTime.now().hour;
    if (hora < 12) return 'Bom dia';
    if (hora < 18) return 'Boa tarde';
    return 'Boa noite';
  }

  String _dataHoje() {
    final texto = DateFormat(
      "EEEE, d 'de' MMMM",
      'pt_BR',
    ).format(DateTime.now());
    if (texto.isEmpty) return texto;
    return texto[0].toUpperCase() + texto.substring(1);
  }

  Widget _cabecalhoBoasVindas() {
    final cores = Theme.of(context).colorScheme;
    final nome = _nomeUsuario.isEmpty ? '' : ', $_nomeUsuario';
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
            color: cores.primary.withValues(alpha: 0.18),
            blurRadius: 22,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$_saudacao$nome',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _dataHoje(),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: 0.86),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Icon(Icons.insights_rounded, color: Colors.white, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _pecasHoje == 0
                      ? 'Nenhuma peça classificada hoje ainda.'
                      : '$_pecasHoje peça(s) classificada(s) hoje.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _gradeResumo() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final colunas = constraints.maxWidth >= 760 ? 4 : 2;
        final largura = (constraints.maxWidth - (colunas - 1) * 12) / colunas;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            SizedBox(
              width: largura,
              child: CartaoIndicador(
                icone: Icons.fact_check_rounded,
                valor: '$_pecasHoje',
                rotulo: 'Peças hoje',
                cor: Paleta.sucesso,
                onTap: () => widget.onAbrirAba?.call(1),
              ),
            ),
            SizedBox(
              width: largura,
              child: CartaoIndicador(
                icone: Icons.precision_manufacturing_rounded,
                valor: '$_totalMaquinas',
                rotulo: 'Máquinas',
                onTap: () => widget.onAbrirAba?.call(2),
              ),
            ),
            SizedBox(
              width: largura,
              child: CartaoIndicador(
                icone: Icons.checkroom_rounded,
                valor: '$_totalModelos',
                rotulo: 'Modelos',
                onTap: () => widget.onAbrirAba?.call(3),
              ),
            ),
            SizedBox(
              width: largura,
              child: CartaoIndicador(
                icone: _pendencias > 0
                    ? Icons.cloud_upload_rounded
                    : Icons.cloud_done_rounded,
                valor: _pendencias > 0 ? '$_pendencias' : 'OK',
                rotulo: _conflitos > 0
                    ? '$_conflitos conflito(s)'
                    : 'Pendências de sync',
                cor: _pendencias > 0 || _conflitos > 0
                    ? Paleta.pendente
                    : Paleta.sucesso,
                onTap: () => widget.onAcaoRapida?.call('sincronizar'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _acoesRapidas() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final colunas = constraints.maxWidth >= 760 ? 4 : 2;
        final largura = (constraints.maxWidth - (colunas - 1) * 12) / colunas;
        final acoes = <({IconData icone, String titulo, VoidCallback onTap})>[
          (
            icone: Icons.rule_rounded,
            titulo: 'Classificar peça',
            onTap: () => widget.onAcaoRapida?.call('classificar'),
          ),
          (
            icone: Icons.edit_note_rounded,
            titulo: 'Nova anotação',
            onTap: () => widget.onAcaoRapida?.call('observacao'),
          ),
          (
            icone: Icons.inventory_2_rounded,
            titulo: 'Materiais',
            onTap: () => widget.onAbrirAba?.call(5),
          ),
          (
            icone: Icons.sync_rounded,
            titulo: 'Sincronizar',
            onTap: () => widget.onAcaoRapida?.call('sincronizar'),
          ),
        ];
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final acao in acoes)
              SizedBox(
                width: largura,
                child: BotaoAcaoRapida(
                  icone: acao.icone,
                  titulo: acao.titulo,
                  onTap: acao.onTap,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _cartaoErro() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: Theme.of(context).colorScheme.error,
              size: 40,
            ),
            const SizedBox(height: 8),
            const Text('Não foi possível carregar o painel'),
            Text('$_erro', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                setState(() => _carregando = true);
                _carregar();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Tentar novamente'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoOnboarding() {
    final cores = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: cores.primaryContainer,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(
                Icons.rocket_launch_outlined,
                size: 34,
                color: cores.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Vamos começar?',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Cadastre sua primeira injetora e um modelo. Depois de abrir '
              'a máquina, o seu painel rápido aparecerá aqui.',
              textAlign: TextAlign.center,
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _abrirCadastroInjetora,
                icon: const Icon(Icons.add),
                label: const Text('Cadastrar injetora'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _abrirCadastroModelo,
                icon: const Icon(Icons.checkroom_outlined),
                label: const Text('Cadastrar modelo'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _conteudoMaquina() {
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

    return [
      _cartaoInjetoraEmDestaque(completas: completas, pendentes: pendentes),
      const SizedBox(height: 20),
      _cartaoParametros(maiorValor: maiorValor, valores: valores),
    ];
  }

  /// Lista de parâmetros escondida atrás de um cabeçalho.
  ///
  /// O painel abre com o essencial (máquina e classificações); os gráficos por
  /// numeração só ocupam espaço quando a pessoa toca no cabeçalho.
  Widget _cartaoParametros({
    required double maiorValor,
    required List<double> valores,
  }) {
    final cores = Theme.of(context).colorScheme;

    if (_itens.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Text(
                'Vincule um modelo e cadastre numerações para ver os gráficos.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _abrirInjetora,
                icon: const Icon(Icons.factory_outlined),
                label: const Text('Abrir máquina e configurar'),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        leading: Icon(Icons.insights_rounded, color: cores.primary),
        title: Text(
          'Parâmetros por numeração',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          'Compare os valores cadastrados nesta máquina.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
        ),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _categoriaChip('dosagem', 'Dosagem', Icons.scale_outlined),
                _categoriaChip('fluxo', 'Fluxo', Icons.water_drop_outlined),
                _categoriaChip('pressao', 'Pressão', Icons.speed_outlined),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (valores.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Ainda não há valores para exibir nesta categoria.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cores.onSurfaceVariant),
              ),
            )
          else
            for (final item in _itens) _graficoLinha(item, maiorValor),
        ],
      ),
    );
  }

  Color _corClassificacao(String? classificacao) {
    switch (classificacao) {
      case 'Aprovada':
        return Paleta.sucesso;
      case 'Refugo':
        return Paleta.erro;
      default:
        return Paleta.pendente;
    }
  }

  Widget _ultimasClassificacoes() {
    final cores = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.history_rounded, size: 20, color: cores.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Últimas classificações',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => widget.onAbrirAba?.call(4),
                  child: const Text('Ver histórico'),
                ),
              ],
            ),
            if (_ultimas.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Nenhuma peça classificada ainda. Use "Classificar peça" '
                  'para começar.',
                  style: TextStyle(color: cores.onSurfaceVariant),
                ),
              )
            else
              for (final item in _ultimas)
                Semantics(
                  container: true,
                  excludeSemantics: true,
                  label:
                      '${item['modelo_nome']}, numeração '
                      '${item['numeracao']}, '
                      '${item['injetora_nome'] ?? 'Sem máquina'}, '
                      '${item['classificacao']}, às '
                      '${DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch((item['criado_em'] as num).toInt()))}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: _corClassificacao(
                              item['classificacao'] as String?,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item['modelo_nome']} · ${item['numeracao']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                '${item['injetora_nome'] ?? 'Sem máquina'} · '
                                '${item['classificacao']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: cores.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          DateFormat('HH:mm').format(
                            DateTime.fromMillisecondsSinceEpoch(
                              (item['criado_em'] as num).toInt(),
                            ),
                          ),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cores.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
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
    final corStatus = completa ? Paleta.sucesso : Paleta.pendente;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label:
          '${item.rotulo}: ${_formatar(valor)}'
          '${completa ? '' : ', pendente'}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                item.rotulo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: temValor && maiorValor > 0 ? valor / maiorValor : 0,
                  minHeight: 14,
                  color: _corCategoria,
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  _formatar(valor),
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: temValor ? corStatus : Paleta.pendente,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
