import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/app_tabs.dart';
import '../config/paleta.dart';
import '../models/app_release.dart';
import '../utils/haptics.dart';
import '../services/app_update_service.dart';
import '../services/db_service.dart';
import '../services/perfil_service.dart';
import '../services/sync_service.dart';
import 'injetoras_screen.dart';
import 'modelos_screen.dart';
import 'historico_screen.dart';
import 'cadastro_injetora_screen.dart';
import 'cadastro_modelo_screen.dart';
import 'conflitos_screen.dart';
import 'configuracoes_screen.dart';
import 'atualizacoes_screen.dart';
import 'diagnostico_sync_screen.dart';
import 'painel_screen.dart';
import 'matriz_screen.dart';
import 'cadastro_registro_matriz_screen.dart';
import 'cadastro_material_screen.dart';
import 'materiais_screen.dart';
import 'configuracao_geral_screen.dart';
import 'observacoes_screen.dart';

class HomeScreen extends StatefulWidget {
  final Future<void> Function(bool)? onThemeChanged;

  const HomeScreen({super.key, this.onThemeChanged});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _indiceAtual = 0;
  String _nomeUsuario = '';
  bool _sincronizando = false;
  bool _sincronizacaoSolicitada = false;
  bool _verificandoAtualizacao = false;
  bool _avisoNomeExibido = false;
  AppRelease? _atualizacaoDisponivel;
  bool _avisoAtualizacaoOculto = false;
  int _pendenciasSync = 0;
  int _conflitosPendentes = 0;
  DateTime? _ultimaSincronizacao;
  bool? _ultimaSincronizacaoSucesso;
  String? _erroStatusSync;
  late final StreamSubscription<List<ConnectivityResult>>
  _conectividadeSubscription;

  // Sincronização automática: tempo real (Supabase Realtime) + verificação
  // periódica como reserva quando o Realtime não está habilitado no projeto.
  static const Duration _intervaloSyncAutomatico = Duration(seconds: 30);
  static const Duration _debounceRealtime = Duration(milliseconds: 1200);
  static const List<String> _tabelasRealtime = [
    'injetoras',
    'modelos_sapato',
    'calcados',
    'injetora_modelos',
    'parametros',
    'materiais',
    'aquecimentos_modelo',
    'configuracoes_injecao',
    'configuracao_geral',
    'matriz_qualidade',
    'matrizes',
    'observacoes',
    'categorias_material',
    'subcategorias_material',
    'materias_disponiveis',
  ];
  Timer? _timerSyncAutomatico;
  Timer? _timerRealtime;
  RealtimeChannel? _canalRealtime;
  bool _temConexao = true;

  // As abas só são montadas quando abertas pela primeira vez e continuam
  // montadas depois, para trocar de tela sem recarregar tudo.
  final Set<int> _abasIniciadas = {0};

  // Permite abrir o formulário de observação direto pelo Acesso rápido.
  final GlobalKey<ObservacoesScreenState> _observacoesKey =
      GlobalKey<ObservacoesScreenState>();

  late final List<Widget> _telas = [
    PainelScreen(onAcaoRapida: _executarAcaoRapida, onAbrirAba: _selecionarAba),
    const MatrizScreen(),
    const InjetorasScreen(),
    const ModelosScreen(),
    const HistoricoScreen(),
    const MateriaisScreen(),
    const ConfiguracaoGeralScreen(),
    ObservacoesScreen(key: _observacoesKey),
  ];

  final List<String> _titulos = [
    'Início',
    'Classificar peças',
    'Máquinas',
    'Modelos de calçado',
    'Histórico',
    'Materiais',
    'Fichas técnicas',
    'Anotações',
  ];

  final List<IconData> _icones = [
    Icons.space_dashboard_rounded,
    Icons.rule_rounded,
    Icons.precision_manufacturing_rounded,
    Icons.checkroom_rounded,
    Icons.history_rounded,
    Icons.inventory_2_rounded,
    Icons.description_rounded,
    Icons.forum_rounded,
  ];

  @override
  void initState() {
    super.initState();
    AppTabs.indiceAtivo.value = 0;
    WidgetsBinding.instance.addObserver(this);
    _conectividadeSubscription = Connectivity().onConnectivityChanged.listen(
      _aoMudarConectividade,
      onError: (Object erro, StackTrace stackTrace) {
        debugPrint('Erro ao monitorar conexão: $erro');
        if (mounted) {
          setState(
            () => _erroStatusSync = 'Não foi possível monitorar a conexão',
          );
        }
      },
    );
    unawaited(
      Connectivity().checkConnectivity().then((resultados) {
        _temConexao = resultados.any(
          (resultado) => resultado != ConnectivityResult.none,
        );
      }),
    );
    _iniciarSincronizacaoAutomatica();
    _carregarNome();
  }

  void _iniciarSincronizacaoAutomatica() {
    _timerSyncAutomatico?.cancel();
    _timerSyncAutomatico = Timer.periodic(_intervaloSyncAutomatico, (_) {
      _sincronizarEmSegundoPlano();
    });
    _assinarRealtime();
  }

  void _pararSincronizacaoAutomatica() {
    _timerSyncAutomatico?.cancel();
    _timerSyncAutomatico = null;
    _timerRealtime?.cancel();
    _timerRealtime = null;
  }

  void _sincronizarEmSegundoPlano() {
    if (!mounted || _nomeUsuario.isEmpty || !_temConexao) return;
    unawaited(_sincronizar(notificar: false));
  }

  // Escuta alterações feitas por outros aparelhos e sincroniza quase na hora.
  // Se o projeto Supabase não tiver o Realtime habilitado, o Timer periódico
  // continua atualizando a cada 30 segundos.
  void _assinarRealtime() {
    if (_canalRealtime != null) return;
    try {
      var canal = Supabase.instance.client.channel('mudancas-producao');
      for (final tabela in _tabelasRealtime) {
        canal = canal.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: tabela,
          callback: (_) {
            _timerRealtime?.cancel();
            _timerRealtime = Timer(
              _debounceRealtime,
              _sincronizarEmSegundoPlano,
            );
          },
        );
      }
      _canalRealtime = canal.subscribe();
    } catch (erro) {
      debugPrint('Realtime indisponível; usando verificação periódica: $erro');
    }
  }

  void _aoMudarConectividade(List<ConnectivityResult> resultados) {
    final conectado = resultados.any(
      (resultado) => resultado != ConnectivityResult.none,
    );
    _temConexao = conectado;
    if (!conectado || _nomeUsuario.isEmpty) return;
    if (_sincronizando) {
      _sincronizacaoSolicitada = true;
      return;
    }
    unawaited(_sincronizar(notificar: false));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _iniciarSincronizacaoAutomatica();
      if (_nomeUsuario.isNotEmpty) {
        unawaited(_sincronizar(notificar: false));
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _pararSincronizacaoAutomatica();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pararSincronizacaoAutomatica();
    final canal = _canalRealtime;
    _canalRealtime = null;
    if (canal != null) {
      unawaited(Supabase.instance.client.removeChannel(canal));
    }
    unawaited(_conectividadeSubscription.cancel());
    super.dispose();
  }

  Future<void> _carregarNome() async {
    final nome = await DbService.instance.getNomeUsuario();
    if (!mounted) return;
    setState(() => _nomeUsuario = nome ?? '');
    await _atualizarNomeDoPerfil();
    if (!mounted) return;
    if (_nomeUsuario.isEmpty) {
      unawaited(_avisarNomeAusente());
      await _carregarStatusSync();
      return;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      unawaited(_verificarAtualizacao());
    }
    unawaited(_mostrarBoasVindasSeNecessario());
    await _sincronizar();
  }

  /// O nome oficial fica na tabela `perfis`. Se o administrador trocar por
  /// SQL, o aparelho recebe o novo nome na próxima abertura do app.
  Future<void> _atualizarNomeDoPerfil() async {
    final remoto = await PerfilService.sincronizar();
    if (!mounted || remoto == null || remoto == _nomeUsuario) return;
    setState(() => _nomeUsuario = remoto);
  }

  /// Contas antigas que ainda não têm nome em `perfis` recebem este aviso uma
  /// vez por sessão, com a opção de criar o nome na hora.
  Future<void> _avisarNomeAusente() async {
    if (_avisoNomeExibido || _nomeUsuario.isNotEmpty || !mounted) return;
    _avisoNomeExibido = true;
    final criar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.badge_outlined),
            SizedBox(width: 8),
            Flexible(child: Text('Falta o seu nome')),
          ],
        ),
        content: const Text(
          'Sua conta ainda não tem um nome de exibição. Sem ele, suas '
          'anotações, votos e registros aparecem como "Sem nome".\n\n'
          'Você pode criar agora ou pedir ao administrador para definir em '
          'Configurações do banco (tabela perfis).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Agora não'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Criar nome'),
          ),
        ],
      ),
    );
    if (criar == true) await _criarNomeInicial();
  }

  Future<void> _criarNomeInicial() async {
    final nome = await showDialog<String>(
      context: context,
      builder: (context) {
        final controlador = TextEditingController(text: _nomeUsuario);
        return AlertDialog(
          title: const Text('Seu nome'),
          content: TextField(
            controller: controlador,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: 'Como você aparece para a equipe',
              hintText: 'Ex.: Bruno',
              counterText: '',
            ),
            onSubmitted: (valor) => Navigator.pop(context, valor),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controlador.text),
              child: const Text('Salvar'),
            ),
          ],
        );
      },
    );
    final limpo = nome?.trim() ?? '';
    if (limpo.isEmpty || !mounted) return;
    await DbService.instance.salvarNomeUsuario(limpo);
    await PerfilService.salvarNome(limpo);
    if (!mounted) return;
    setState(() => _nomeUsuario = limpo);
  }

  Future<void> _mostrarBoasVindasSeNecessario() async {
    if (!mounted) return;
    final jaVisto = await DbService.instance.lerConfiguracao(
      'guia_inicial_visto',
    );
    if (jaVisto != null || !mounted) return;
    await DbService.instance.salvarConfiguracao('guia_inicial_visto', 'sim');
    if (!mounted) return;

    final cores = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bem-vindo ao DLuna! 👋'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Em 3 passos você já consegue usar o aplicativo:',
                style: TextStyle(color: cores.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              _passoAjuda(
                1,
                'Cadastre suas máquinas e modelos',
                'Menu → Cadastros → Máquinas / Modelos de calçado.',
              ),
              _passoAjuda(
                2,
                'Abra a máquina e preencha os valores',
                'Toque na máquina para ver as numerações e parâmetros.',
              ),
              _passoAjuda(
                3,
                'Classifique as peças do dia',
                'Use Classificar peça para marcar Aprovada, Ajuste ou Refugo.',
              ),
              Text(
                'Tudo fica salvo no aparelho, mesmo sem internet.',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(color: cores.onSurfaceVariant),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _abrirAjuda();
            },
            child: const Text('Ver guia completo'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Começar'),
          ),
        ],
      ),
    );
  }

  Future<void> _carregarStatusSync() async {
    try {
      final db = await DbService.instance.database;
      final resultado = await db.rawQuery('''
        SELECT
          (SELECT COUNT(*) FROM injetoras WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM modelos_sapato WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM calcados WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM injetora_modelos WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM materiais WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM aquecimentos_modelo WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM configuracoes_injecao WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM configuracao_geral WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM parametros WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM matriz_qualidade WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM matrizes WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM observacoes WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM categorias_material WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM subcategorias_material WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM materias_disponiveis WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM historico
            WHERE sincronizado = 0 AND deletado_em IS NULL)
          AS pendencias,
          (SELECT COUNT(*) FROM conflitos WHERE deletado_em IS NULL)
          AS conflitos
      ''');
      final valor = resultado.first['pendencias'];
      final conflitos = resultado.first['conflitos'];
      if (valor is! num || conflitos is! num) {
        throw const FormatException('Contagem de pendências inválida');
      }

      final ultimoSync = await DbService.instance.lerConfiguracao(
        'ultimo_sync',
      );
      DateTime? dataUltimoSync;
      if (ultimoSync != null) {
        final timestamp = int.tryParse(ultimoSync);
        if (timestamp == null) {
          throw const FormatException('Data da última sincronização inválida');
        }
        dataUltimoSync = DateTime.fromMillisecondsSinceEpoch(timestamp);
      }

      if (mounted) {
        setState(() {
          _pendenciasSync = valor.toInt();
          _conflitosPendentes = conflitos.toInt();
          _ultimaSincronizacao = dataUltimoSync;
          _erroStatusSync = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _erroStatusSync = e.toString());
    }
  }

  Future<void> _sincronizar({bool notificar = true}) async {
    if (!mounted) return;
    if (_sincronizando) {
      if (!notificar) _sincronizacaoSolicitada = true;
      return;
    }
    setState(() {
      _sincronizando = true;
      _ultimaSincronizacaoSucesso = null;
    });
    try {
      final resultado = await SyncService.instance.sincronizar(
        nomeUsuario: _nomeUsuario,
      );
      if (mounted) {
        setState(
          () => _ultimaSincronizacaoSucesso = resultado['sucesso'] == true,
        );
        await _carregarStatusSync();
        if (!mounted) return;
        if (notificar) {
          final temConflitos =
              resultado['conflitos'] is num &&
              (resultado['conflitos'] as num) > 0;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(resultoMensagem(resultado)),
              backgroundColor: temConflitos
                  ? Paleta.pendente
                  : resultado['sucesso'] == true
                  ? Paleta.sucesso
                  : Paleta.pendente,
            ),
          );
        }
        // Se houver conflitos, navega para a tela de resolução
        final db = await DbService.instance.database;
        final conflitos = await db.query(
          'conflitos',
          where: 'deletado_em IS NULL',
        );
        if (notificar && conflitos.isNotEmpty && mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ConflitosScreen()),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _sincronizando = false);
        if (_sincronizacaoSolicitada) {
          _sincronizacaoSolicitada = false;
          unawaited(_sincronizar(notificar: false));
        }
      }
    }
  }

  String resultoMensagem(Map<String, dynamic> r) {
    final sucesso = r['sucesso'] == true;
    final msg = r['mensagem'] as String? ?? '';
    if (r['conflitos'] is num && (r['conflitos'] as num) > 0) {
      return msg;
    }
    if (sucesso) return msg;
    if (msg == 'Sem conexão') {
      return 'Dados salvos no aparelho. Sem conexão para sincronizar agora.';
    }
    return 'Dados salvos no aparelho. $msg.';
  }

  String get _statusSync {
    if (_erroStatusSync != null) return 'Status de sincronização indisponível';
    if (_sincronizando) return 'Processando sincronização...';
    if (_ultimaSincronizacaoSucesso == false) {
      return 'Sem conexão · dados salvos no aparelho';
    }
    if (_conflitosPendentes > 0) {
      return '$_conflitosPendentes conflito(s) aguardando resolução';
    }
    if (_pendenciasSync > 0) {
      return 'Salvo no aparelho · $_pendenciasSync pendentes';
    }
    if (_ultimaSincronizacao != null) {
      return 'Sincronizado com sucesso · '
          '${DateFormat('HH:mm').format(_ultimaSincronizacao!)}';
    }
    return 'Ainda não sincronizado';
  }

  Color get _corStatusSync {
    final cores = Theme.of(context).colorScheme;
    if (_erroStatusSync != null || _ultimaSincronizacaoSucesso == false) {
      return cores.error;
    }
    if (_sincronizando) return cores.primary;
    if (_pendenciasSync > 0 || _conflitosPendentes > 0) return cores.tertiary;
    if (_ultimaSincronizacao != null) return Paleta.sucesso;
    return cores.onSurfaceVariant;
  }

  IconData get _iconeStatusSync {
    if (_erroStatusSync != null || _ultimaSincronizacaoSucesso == false) {
      return Icons.cloud_off_rounded;
    }
    if (_sincronizando) return Icons.cloud_sync_rounded;
    if (_conflitosPendentes > 0) return Icons.sync_problem_rounded;
    if (_pendenciasSync > 0) return Icons.cloud_upload_rounded;
    if (_ultimaSincronizacao != null) return Icons.cloud_done_rounded;
    return Icons.cloud_queue_rounded;
  }

  /// Texto curto do chip de status (o detalhe completo fica no toque).
  String get _rotuloCurtoStatus {
    if (_erroStatusSync != null || _ultimaSincronizacaoSucesso == false) {
      return 'Offline';
    }
    if (_sincronizando) return 'Sincronizando';
    if (_conflitosPendentes > 0) return 'Conflito';
    if (_pendenciasSync > 0) return 'Pendente';
    if (_ultimaSincronizacao != null) return 'Sincronizado';
    return 'Pendente';
  }

  Future<void> _mostrarStatusSync() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(_iconeStatusSync, color: _corStatusSync),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _statusSync,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _linhaStatus('Pendências', '$_pendenciasSync'),
              _linhaStatus('Conflitos', '$_conflitosPendentes'),
              _linhaStatus(
                'Última sincronização',
                _ultimaSincronizacao == null
                    ? 'Ainda não sincronizado'
                    : DateFormat(
                        'dd/MM/yyyy HH:mm',
                      ).format(_ultimaSincronizacao!),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _sincronizar();
                      },
                      icon: const Icon(Icons.sync_rounded),
                      label: const Text('Processar pendências'),
                    ),
                  ),
                  if (_conflitosPendentes > 0) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _verConflitos();
                      },
                      child: const Text('Ver conflitos'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _linhaStatus(String rotulo, String valor) {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              rotulo,
              style: TextStyle(color: cores.onSurfaceVariant),
            ),
          ),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Future<void> _abrirMais() async {
    final selecionada = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(
                  'Mais seções',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (var i = 0; i < _titulos.length; i++)
                ListTile(
                  leading: Icon(_icones[i]),
                  title: Text(_titulos[i]),
                  selected: _indiceAtual == i,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  onTap: () => Navigator.pop(context, i),
                ),
              const Divider(height: 24),
              ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('Diagnóstico de sincronização'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _abrirDiagnostico();
                },
              ),
              ListTile(
                leading: const Icon(Icons.logout_rounded),
                title: const Text('Sair da conta'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _sair();
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (selecionada != null && mounted) _selecionarAba(selecionada);
  }

  Future<void> _abrirDiagnostico() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const DiagnosticoSyncScreen()),
    );
  }

  Future<void> _abrirAtualizacoes() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const AtualizacoesScreen()),
    );
  }

  Future<void> _abrirConfiguracoes() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ConfiguracoesScreen(
          modoEscuro: Theme.of(context).brightness == Brightness.dark,
          onModoEscuroAlterado: widget.onThemeChanged ?? (_) async {},
        ),
      ),
    );
  }

  Future<void> _sair() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sair da conta'),
        content: const Text(
          'Deseja sair? Os dados continuam salvos no aparelho.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Não foi possível sair: $erro')));
    }
  }

  Future<void> _verificarAtualizacao({bool manual = false}) async {
    if (_verificandoAtualizacao) return;
    setState(() => _verificandoAtualizacao = true);
    try {
      final release = await AppUpdateService.instance.checkForUpdate();
      if (!mounted) return;
      if (release == null) {
        if (manual) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('O aplicativo já está atualizado.')),
          );
        }
        return;
      }

      final ocultada = await DbService.instance.lerConfiguracao(
        'atualizacao_ocultada',
      );
      if (!mounted) return;
      setState(() {
        _atualizacaoDisponivel = release;
        _avisoAtualizacaoOculto = ocultada == '${release.buildNumber}';
      });
      if (manual) {
        await _abrirAtualizacoes();
      }
    } on Exception catch (erro) {
      debugPrint('Não foi possível verificar atualizações: $erro');
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(mensagemDeErroDeAtualizacao(erro)),
            action: SnackBarAction(
              label: 'Tentar',
              onPressed: () => _verificarAtualizacao(manual: true),
            ),
          ),
        );
      }
    } finally {
      _verificandoAtualizacao = false;
    }
  }

  /// Esconde o aviso de atualização neste build. O menu "Verificar
  /// atualizações" continua disponível para instalar quando quiser.
  Future<void> _ocultarAvisoAtualizacao() async {
    final release = _atualizacaoDisponivel;
    if (release == null) return;
    setState(() => _avisoAtualizacaoOculto = true);
    await DbService.instance.salvarConfiguracao(
      'atualizacao_ocultada',
      '${release.buildNumber}',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Aviso ocultado. Você pode atualizar em Configurações → '
          'Atualizações.',
        ),
      ),
    );
  }

  Future<void> _abrirCadastroInjetora() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CadastroInjetoraScreen()),
    );
    if (salvou == true && mounted) {
      setState(() => _telas[2] = InjetorasScreen(key: UniqueKey()));
      await _carregarStatusSync();
    }
  }

  Future<void> _abrirCadastroModelo() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CadastroModeloScreen()),
    );
    if (salvou == true && mounted) {
      setState(() => _telas[3] = ModelosScreen(key: UniqueKey()));
      await _carregarStatusSync();
    }
  }

  Future<void> _abrirCadastroMaterial() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CadastroMaterialScreen()),
    );
    if (salvou == true && mounted) {
      setState(() => _telas[5] = MateriaisScreen(key: UniqueKey()));
      await _sincronizar();
    }
  }

  Future<void> _abrirCadastroMatriz() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CadastroRegistroMatrizScreen()),
    );
    if (salvou == true && mounted) {
      setState(() => _telas[1] = MatrizScreen(key: UniqueKey()));
      await _sincronizar();
    }
  }

  void _selecionarAba(int indice) {
    if (indice != _indiceAtual) Haptico.selecao();
    setState(() {
      _abasIniciadas.add(indice);
      _indiceAtual = indice;
    });
    AppTabs.indiceAtivo.value = indice;
    unawaited(_carregarStatusSync());
  }

  void _executarAcaoRapida(String acao, {bool fecharMenu = false}) {
    if (fecharMenu) Navigator.of(context).pop();
    switch (acao) {
      case 'classificar':
        unawaited(_abrirCadastroMatriz());
        break;
      case 'observacao':
        _abrirNovaObservacaoRapida();
        break;
      case 'maquinas':
        _selecionarAba(2);
        break;
      case 'sincronizar':
        unawaited(_sincronizar());
        break;
    }
  }

  void _abrirNovaObservacaoRapida() {
    _selecionarAba(7);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _observacoesKey.currentState?.abrirNovaObservacao();
    });
  }

  Future<void> _abrirAjuda() async {
    final cores = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.help_outline_rounded),
            SizedBox(width: 8),
            Flexible(child: Text('Como usar o aplicativo')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Siga esta ordem para começar:',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: cores.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              _passoAjuda(
                1,
                'Cadastre suas máquinas e modelos',
                'No menu, abra Cadastros → Injetoras e Modelos.',
              ),
              _passoAjuda(
                2,
                'Abra a máquina e preencha os valores',
                'Toque na injetora para ver modelos, numerações e parâmetros.',
              ),
              _passoAjuda(
                3,
                'Classifique as peças',
                'Use o atalho Classificar peça para registrar Aprovada, Ajuste ou Refugo.',
              ),
              _passoAjuda(
                4,
                'Deixe anotações para a equipe',
                'Use Anotações para avisos, com tags de Produção, Qualidade e outras.',
              ),
              _passoAjuda(
                5,
                'Pode trabalhar sem internet',
                'Tudo fica salvo no aparelho e sincroniza sozinho quando a conexão voltar.',
              ),
              const SizedBox(height: 4),
              Text(
                'Dica: o menu Acesso rápido reúne os atalhos mais usados.',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(color: cores.onSurfaceVariant),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
  }

  /// Faixa de aviso exibida na aba Início quando há uma versão nova publicada.
  Widget _avisoAtualizacao(AppRelease release) {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Material(
        color: cores.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _abrirAtualizacoes,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
            child: Row(
              children: [
                Icon(
                  Icons.system_update_rounded,
                  color: cores.onPrimaryContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Atualização disponível: ${release.version}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: cores.onPrimaryContainer,
                        ),
                      ),
                      Text(
                        'Toque para ver as novidades e instalar',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cores.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _abrirAtualizacoes,
                  child: const Text('Ver'),
                ),
                IconButton(
                  tooltip: 'Ocultar aviso',
                  onPressed: _ocultarAvisoAtualizacao,
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: cores.onPrimaryContainer,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _passoAjuda(int numero, String titulo, String descricao) {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: cores.primaryContainer,
            child: Text(
              '$numero',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: cores.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  descricao,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: cores.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final larguraTela = MediaQuery.sizeOf(context).width;
    final usaMenuLateralFixo = larguraTela >= 900;
    final telaEstreita = larguraTela < 520;

    return PopScope(
      // O botão/gesto de voltar do Android não fecha o app: leva para o
      // Início. Na própria tela inicial, o evento é apenas consumido.
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_indiceAtual != 0) _selecionarAba(0);
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: false,
          titleSpacing: 16,
          // Barra de sincronização: aparece na AppBar enquanto os dados estão
          // sendo processados e enviados para a nuvem.
          bottom: _sincronizando
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(3),
                  child: LinearProgressIndicator(minHeight: 3),
                )
              : null,
          title: Text(
            _titulos[_indiceAtual],
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: _ChipStatusSync(
                icone: _iconeStatusSync,
                cor: _corStatusSync,
                rotulo: _rotuloCurtoStatus,
                compacto: telaEstreita,
                onTap: _mostrarStatusSync,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              onSelected: (valor) {
                if (valor == 'processar') _sincronizar();
                if (valor == 'ver_conflitos') _verConflitos();
                if (valor == 'configuracoes') _abrirConfiguracoes();
                if (valor == 'diagnostico') _abrirDiagnostico();
                if (valor == 'ajuda') _abrirAjuda();
                if (valor == 'sair') _sair();
                if (valor == 'verificar_atualizacoes') {
                  _abrirAtualizacoes();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'configuracoes',
                  child: ListTile(
                    leading: Icon(Icons.settings_rounded),
                    title: Text('Configurações'),
                  ),
                ),
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                  const PopupMenuItem(
                    value: 'verificar_atualizacoes',
                    child: ListTile(
                      leading: Icon(Icons.system_update_alt_rounded),
                      title: Text('Verificar atualizações'),
                    ),
                  ),
                const PopupMenuItem(
                  value: 'processar',
                  child: ListTile(
                    leading: Icon(Icons.play_circle_outline_rounded),
                    title: Text('Processar pendências'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'diagnostico',
                  child: ListTile(
                    leading: Icon(Icons.sync_rounded),
                    title: Text('Diagnóstico de sincronização'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'ver_conflitos',
                  child: ListTile(
                    leading: Icon(Icons.sync_problem_rounded),
                    title: Text('Ver conflitos de sincronização'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'ajuda',
                  child: ListTile(
                    leading: Icon(Icons.help_outline_rounded),
                    title: Text('Como usar o aplicativo'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'sair',
                  child: ListTile(
                    leading: Icon(Icons.logout_rounded),
                    title: Text('Sair da conta'),
                  ),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                  child: Text(
                    _nomeUsuario.isNotEmpty
                        ? _nomeUsuario.substring(0, 1).toUpperCase()
                        : 'U',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Row(
          children: [
            if (usaMenuLateralFixo) ...[
              SizedBox(
                width: 256,
                child: _MenuNavegacao(
                  selectedIndex: _indiceAtual,
                  titulos: _titulos,
                  icones: _icones,
                  compacto: true,
                  onDestinationSelected: _selecionarAba,
                  onAcaoRapida: _executarAcaoRapida,
                ),
              ),
              const VerticalDivider(width: 1),
            ],
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: Column(
                    children: [
                      if (_indiceAtual == 0 &&
                          _atualizacaoDisponivel != null &&
                          !_avisoAtualizacaoOculto)
                        _avisoAtualizacao(_atualizacaoDisponivel!),
                      Expanded(
                        child: IndexedStack(
                          index: _indiceAtual,
                          children: [
                            for (var i = 0; i < _telas.length; i++)
                              _abasIniciadas.contains(i)
                                  ? _telas[i]
                                  : const SizedBox.shrink(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: usaMenuLateralFixo
            ? null
            : NavigationBar(
                selectedIndex: _indiceAtual <= 2 ? _indiceAtual : 3,
                onDestinationSelected: (indice) {
                  if (indice == 3) {
                    _abrirMais();
                  } else {
                    _selecionarAba(indice);
                  }
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.space_dashboard_outlined),
                    selectedIcon: Icon(Icons.space_dashboard_rounded),
                    label: 'Início',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.rule_outlined),
                    selectedIcon: Icon(Icons.rule_rounded),
                    label: 'Classificar',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.precision_manufacturing_outlined),
                    selectedIcon: Icon(Icons.precision_manufacturing_rounded),
                    label: 'Máquinas',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.more_horiz_rounded),
                    label: 'Mais',
                  ),
                ],
              ),
        floatingActionButton: _indiceAtual == 0
            ? null
            : _indiceAtual == 1
            ? FloatingActionButton.extended(
                onPressed: _abrirCadastroMatriz,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Classificar peça'),
              )
            : _indiceAtual == 2
            ? FloatingActionButton.extended(
                onPressed: _abrirCadastroInjetora,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Adicionar injetora'),
              )
            : _indiceAtual == 3
            ? FloatingActionButton.extended(
                onPressed: _abrirCadastroModelo,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Adicionar modelo'),
              )
            : _indiceAtual == 5
            ? FloatingActionButton.extended(
                onPressed: _abrirCadastroMaterial,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Adicionar material'),
              )
            : _indiceAtual == 7
            ? FloatingActionButton.extended(
                onPressed: () =>
                    _observacoesKey.currentState?.abrirNovaObservacao(),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Nova observação'),
              )
            : null,
      ),
    );
  }

  Future<void> _verConflitos() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ConflitosScreen()),
    );
  }
}

class _MenuNavegacao extends StatelessWidget {
  final int selectedIndex;
  final List<String> titulos;
  final List<IconData> icones;
  final bool compacto;
  final ValueChanged<int> onDestinationSelected;
  final ValueChanged<String> onAcaoRapida;

  const _MenuNavegacao({
    required this.selectedIndex,
    required this.titulos,
    required this.icones,
    required this.compacto,
    required this.onDestinationSelected,
    required this.onAcaoRapida,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final categorias =
        <({String titulo, String descricao, IconData icone, List<int> telas})>[
          (
            titulo: 'Produção',
            descricao: 'Painel e classificação de peças',
            icone: Icons.factory_rounded,
            telas: [0, 1],
          ),
          (
            titulo: 'Cadastros',
            descricao: 'Máquinas, modelos, materiais e ajustes',
            icone: Icons.dashboard_customize_rounded,
            telas: [2, 3, 5, 6],
          ),
          (
            titulo: 'Registros',
            descricao: 'Histórico e anotações',
            icone: Icons.assignment_rounded,
            telas: [4, 7],
          ),
        ];

    return SafeArea(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            margin: EdgeInsets.fromLTRB(
              compacto ? 16 : 12,
              12,
              compacto ? 16 : 12,
              16,
            ),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primary,
                  Theme.of(context).colorScheme.secondary,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Image.asset(
                      'assets/images/factory_branco.png',
                      fit: BoxFit.contain,
                      semanticLabel: 'Fábrica',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DLUNA',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.3,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'CONTROLE DE PRODUÇÃO',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.86),
                          letterSpacing: 0.55,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cores.primaryContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: cores.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bolt_rounded, size: 17, color: cores.primary),
                      const SizedBox(width: 6),
                      Text(
                        'ACESSO RÁPIDO',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: cores.onSurfaceVariant,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final largura = (constraints.maxWidth - 8) / 2;
                      final acoes = [
                        (
                          id: 'classificar',
                          titulo: 'Classificar peça',
                          icone: Icons.rule_rounded,
                        ),
                        (
                          id: 'observacao',
                          titulo: 'Nova observação',
                          icone: Icons.edit_note_rounded,
                        ),
                        (
                          id: 'maquinas',
                          titulo: 'Ver máquinas',
                          icone: Icons.precision_manufacturing_outlined,
                        ),
                        (
                          id: 'sincronizar',
                          titulo: 'Sincronizar',
                          icone: Icons.sync_rounded,
                        ),
                      ];
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final acao in acoes)
                            SizedBox(
                              width: largura,
                              child: _AcaoRapida(
                                icone: acao.icone,
                                titulo: acao.titulo,
                                onTap: () => onAcaoRapida(acao.id),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 16, 8),
            child: Text(
              'NAVEGAÇÃO',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ),
          for (final categoria in categorias)
            ExpansionTile(
              key: PageStorageKey<String>('categoria-${categoria.titulo}'),
              tilePadding: const EdgeInsets.symmetric(horizontal: 20),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              collapsedShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              leading: Icon(categoria.icone),
              title: Text(
                categoria.titulo,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                categoria.descricao,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
              ),
              initiallyExpanded: categoria.telas.contains(selectedIndex),
              children: [
                for (final indice in categoria.telas)
                  ListTile(
                    contentPadding: const EdgeInsetsDirectional.only(
                      start: 56,
                      end: 16,
                    ),
                    selected: selectedIndex == indice,
                    selectedTileColor: Theme.of(
                      context,
                    ).colorScheme.primaryContainer,
                    selectedColor: Theme.of(
                      context,
                    ).colorScheme.onPrimaryContainer,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                    leading: Icon(icones[indice]),
                    title: Text(titulos[indice]),
                    onTap: () => onDestinationSelected(indice),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _AcaoRapida extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final VoidCallback onTap;

  const _AcaoRapida({
    required this.icone,
    required this.titulo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).cardTheme.color ?? cores.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: cores.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icone, size: 18, color: cores.primary),
              const SizedBox(height: 5),
              Text(
                titulo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: cores.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pílula de status de sincronização exibida na AppBar.
class _ChipStatusSync extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String rotulo;
  final bool compacto;
  final VoidCallback onTap;

  const _ChipStatusSync({
    required this.icone,
    required this.cor,
    required this.rotulo,
    required this.compacto,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final conteudo = Material(
      color: cor.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compacto ? 9 : 11,
            vertical: 6,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icone, size: 15, color: cor),
              if (!compacto) ...[
                const SizedBox(width: 5),
                Text(
                  rotulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cor,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      label: 'Status de sincronização: $rotulo. Toque para ver detalhes.',
      child: compacto ? Tooltip(message: rotulo, child: conteudo) : conteudo,
    );
  }
}
