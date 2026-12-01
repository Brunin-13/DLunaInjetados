import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/app_update_service.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../widgets/update_download_dialog.dart';
import 'injetoras_screen.dart';
import 'modelos_screen.dart';
import 'historico_screen.dart';
import 'cadastro_injetora_screen.dart';
import 'cadastro_modelo_screen.dart';
import 'conflitos_screen.dart';
import 'configuracoes_screen.dart';
import 'painel_screen.dart';
import 'matriz_screen.dart';
import 'cadastro_registro_matriz_screen.dart';

class HomeScreen extends StatefulWidget {
  final Future<void> Function(bool) onThemeChanged;

  const HomeScreen({super.key, required this.onThemeChanged});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _indiceAtual = 0;
  String _nomeUsuario = '';
  bool _sincronizando = false;
  bool _sincronizacaoSolicitada = false;
  bool _verificandoAtualizacao = false;
  bool _dialogAtualizacaoExibido = false;
  int _pendenciasSync = 0;
  DateTime? _ultimaSincronizacao;
  bool? _ultimaSincronizacaoSucesso;
  String? _erroStatusSync;
  late final StreamSubscription<List<ConnectivityResult>>
  _conectividadeSubscription;

  final List<Widget> _telas = [
    const PainelScreen(),
    const MatrizScreen(),
    const InjetorasScreen(),
    const ModelosScreen(),
    const HistoricoScreen(),
  ];

  final List<String> _titulos = [
    'Painel',
    'Matriz',
    'Injetoras',
    'Modelos',
    'Histórico',
  ];

  final List<IconData> _icones = [
    Icons.dashboard,
    Icons.fact_check,
    Icons.factory,
    Icons.checkroom,
    Icons.history,
  ];

  @override
  void initState() {
    super.initState();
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
    _carregarNome();
  }

  void _aoMudarConectividade(List<ConnectivityResult> resultados) {
    final conectado = resultados.any(
      (resultado) => resultado != ConnectivityResult.none,
    );
    if (!conectado || _nomeUsuario.isEmpty) return;
    if (_sincronizando) {
      _sincronizacaoSolicitada = true;
      return;
    }
    unawaited(_sincronizar(notificar: false));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _nomeUsuario.isNotEmpty) {
      unawaited(_sincronizar(notificar: false));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_conectividadeSubscription.cancel());
    super.dispose();
  }

  Future<void> _carregarNome() async {
    final nome = await DbService.instance.getNomeUsuario();
    if (!mounted) return;
    setState(() => _nomeUsuario = nome ?? '');
    if (nome != null && nome.isNotEmpty) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        unawaited(_verificarAtualizacao());
      }
      await _sincronizar();
    } else {
      await _carregarStatusSync();
    }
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
          (SELECT COUNT(*) FROM parametros WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM matriz_qualidade WHERE sincronizado = 0) +
          (SELECT COUNT(*) FROM historico
            WHERE sincronizado = 0 AND deletado_em IS NULL)
          AS pendencias
      ''');
      final valor = resultado.first['pendencias'];
      if (valor is! num) {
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
          _ultimaSincronizacao = dataUltimoSync;
          _erroStatusSync = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _erroStatusSync = e.toString());
    }
  }

  Future<void> _trocarNome() async {
    final nome = await showDialog<String>(
      context: context,
      builder: (context) {
        final ctrl = TextEditingController(text: _nomeUsuario);
        return AlertDialog(
          title: const Text('Trocar nome'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Novo nome'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, ctrl.text.trim()),
              child: const Text('Salvar'),
            ),
          ],
        );
      },
    );
    if (nome != null && nome.isNotEmpty) {
      await DbService.instance.salvarNomeUsuario(nome);
      if (mounted) setState(() => _nomeUsuario = nome);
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(resultoMensagem(resultado)),
              backgroundColor: resultado['sucesso'] == true
                  ? Colors.green
                  : Colors.orange,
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
    return sucesso ? 'Sincronizado: $msg' : 'Aviso: $msg';
  }

  String get _statusSync {
    if (_erroStatusSync != null) return 'Status de sincronização indisponível';
    if (_sincronizando) return 'Sincronizando...';
    if (_ultimaSincronizacaoSucesso == false) {
      return 'Sem conexão · dados salvos no aparelho';
    }
    if (_pendenciasSync > 0) {
      return 'Salvo no aparelho · $_pendenciasSync pendentes';
    }
    if (_ultimaSincronizacao != null) {
      return 'Sincronizado às ${DateFormat('HH:mm').format(_ultimaSincronizacao!)}';
    }
    return 'Ainda não sincronizado';
  }

  Color get _corStatusSync {
    if (_erroStatusSync != null) return Colors.red;
    if (_sincronizando) return Colors.blue;
    if (_ultimaSincronizacaoSucesso == false || _pendenciasSync > 0) {
      return Colors.orange;
    }
    if (_ultimaSincronizacao != null) return Colors.green;
    return Colors.grey;
  }

  IconData get _iconeStatusSync {
    if (_erroStatusSync != null || _ultimaSincronizacaoSucesso == false) {
      return Icons.cloud_off;
    }
    if (_sincronizando) return Icons.cloud_sync;
    if (_pendenciasSync > 0) return Icons.cloud_upload;
    if (_ultimaSincronizacao != null) return Icons.cloud_done;
    return Icons.cloud_queue;
  }

  Future<void> _abrirConfiguracoes() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ConfiguracoesScreen(
          modoEscuro: Theme.of(context).brightness == Brightness.dark,
          onModoEscuroAlterado: widget.onThemeChanged,
        ),
      ),
    );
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
      if (_dialogAtualizacaoExibido) return;

      _dialogAtualizacaoExibido = true;
      final atualizar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Atualização disponível'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Versão ${release.version}'),
              if (release.releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(release.releaseNotes),
              ],
              const SizedBox(height: 12),
              const Text(
                'O Android pedirá confirmação para instalar. Seus dados locais '
                'permanecem no aparelho.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Depois'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Atualizar'),
            ),
          ],
        ),
      );
      if (atualizar != true || !mounted) return;

      final instaladorAberto = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => UpdateDownloadDialog(release: release),
      );
      if (instaladorAberto == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Confirme a atualização na tela do Android.'),
          ),
        );
      }
    } on Exception catch (erro) {
      debugPrint('Não foi possível verificar atualizações: $erro');
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Falha ao verificar atualização: $erro')),
        );
      }
    } finally {
      _verificandoAtualizacao = false;
    }
  }

  Future<void> _abrirCadastroInjetora() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CadastroInjetoraScreen()),
    );
    if (salvou == true && mounted) {
      setState(() => _telas[2] = InjetorasScreen(key: UniqueKey()));
      await _carregarStatusSync();
    }
  }

  Future<void> _abrirCadastroModelo() async {
    final salvou = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CadastroModeloScreen()),
    );
    if (salvou == true && mounted) {
      setState(() => _telas[3] = ModelosScreen(key: UniqueKey()));
      await _carregarStatusSync();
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
    setState(() => _indiceAtual = indice);
    unawaited(_carregarStatusSync());
  }

  @override
  Widget build(BuildContext context) {
    final usaMenuLateralFixo = MediaQuery.sizeOf(context).width >= 900;

    return Scaffold(
      drawer: usaMenuLateralFixo
          ? null
          : Drawer(
              child: _MenuNavegacao(
                selectedIndex: _indiceAtual,
                titulos: _titulos,
                icones: _icones,
                compacto: false,
                onDestinationSelected: (indice) {
                  _selecionarAba(indice);
                  Navigator.of(context).pop();
                },
              ),
            ),
      appBar: AppBar(
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_titulos[_indiceAtual]),
            Row(
              children: [
                Icon(_iconeStatusSync, size: 14, color: _corStatusSync),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    _statusSync,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: _corStatusSync),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: _sincronizando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            onPressed: _sincronizando ? null : _sincronizar,
            tooltip: 'Sincronizar',
          ),
          PopupMenuButton<String>(
            onSelected: (valor) {
              if (valor == 'trocar_nome') _trocarNome();
              if (valor == 'ver_conflitos') _verConflitos();
              if (valor == 'configuracoes') _abrirConfiguracoes();
              if (valor == 'verificar_atualizacoes') {
                _verificarAtualizacao(manual: true);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'configuracoes',
                child: ListTile(
                  leading: Icon(Icons.settings),
                  title: Text('Configurações'),
                ),
              ),
              if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                const PopupMenuItem(
                  value: 'verificar_atualizacoes',
                  child: ListTile(
                    leading: Icon(Icons.system_update_alt),
                    title: Text('Verificar atualizações'),
                  ),
                ),
              const PopupMenuItem(
                value: 'trocar_nome',
                child: ListTile(
                  leading: Icon(Icons.person),
                  title: Text('Trocar nome'),
                ),
              ),
              const PopupMenuItem(
                value: 'ver_conflitos',
                child: ListTile(
                  leading: Icon(Icons.sync_problem),
                  title: Text('Ver conflitos de sincronização'),
                ),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                _nomeUsuario.isNotEmpty ? _nomeUsuario : 'Usuário',
                style: const TextStyle(fontWeight: FontWeight.w600),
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
              ),
            ),
            const VerticalDivider(width: 1),
          ],
          Expanded(child: _telas[_indiceAtual]),
        ],
      ),
      floatingActionButton: _indiceAtual == 0
          ? null
          : _indiceAtual == 1
          ? FloatingActionButton.extended(
              onPressed: _abrirCadastroMatriz,
              icon: const Icon(Icons.add),
              label: const Text('Classificar peça'),
            )
          : _indiceAtual == 2
          ? FloatingActionButton.extended(
              onPressed: _abrirCadastroInjetora,
              icon: const Icon(Icons.add),
              label: const Text('Adicionar injetora'),
            )
          : _indiceAtual == 3
          ? FloatingActionButton.extended(
              onPressed: _abrirCadastroModelo,
              icon: const Icon(Icons.add),
              label: const Text('Adicionar modelo'),
            )
          : null,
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

  const _MenuNavegacao({
    required this.selectedIndex,
    required this.titulos,
    required this.icones,
    required this.compacto,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    final categorias = <({String titulo, IconData icone, List<int> telas})>[
      (titulo: 'Produção', icone: Icons.precision_manufacturing, telas: [0, 1]),
      (titulo: 'Cadastros', icone: Icons.inventory_2_outlined, telas: [2, 3]),
      (titulo: 'Registros', icone: Icons.assignment_outlined, telas: [4]),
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
                  child: const Icon(
                    Icons.factory_outlined,
                    color: Colors.white,
                    size: 28,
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
              title: Text(categoria.titulo),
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
