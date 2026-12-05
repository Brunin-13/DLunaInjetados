import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/paleta.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import 'conflitos_screen.dart';

/// Mostra o estado da sincronizaÃ§Ã£o em um lugar sÃ³: conexÃ£o, conta, Ãºltima
/// sincronizaÃ§Ã£o, registros pendentes e conflitos.
class DiagnosticoSyncScreen extends StatefulWidget {
  const DiagnosticoSyncScreen({super.key});

  @override
  State<DiagnosticoSyncScreen> createState() => _DiagnosticoSyncScreenState();
}

class _DiagnosticoSyncScreenState extends State<DiagnosticoSyncScreen> {
  bool _carregando = true;
  bool _sincronizando = false;
  bool _online = false;
  String _nome = '';
  String? _email;
  DateTime? _ultima;
  int _pendencias = 0;
  int _conflitos = 0;
  PackageInfo? _versao;
  Object? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final conexoes = await Connectivity().checkConnectivity();
      final online = conexoes.any(
        (resultado) => resultado != ConnectivityResult.none,
      );
      final ultima = await SyncService.instance.ultimaSincronizacao();
      final pendencias = await SyncService.instance.contarPendencias();
      final conflitos = await SyncService.instance.contarConflitos();
      final nome = await DbService.instance.getNomeUsuario() ?? '';

      String? email;
      try {
        email = Supabase.instance.client.auth.currentUser?.email;
      } catch (_) {
        // Sem sessÃ£o/Supabase: a tela continua Ãºtil para o modo offline.
      }

      PackageInfo? versao;
      try {
        versao = await PackageInfo.fromPlatform();
      } catch (_) {
        // Em testes ou plataformas sem o plugin, mostra "â€”".
      }

      if (!mounted) return;
      setState(() {
        _online = online;
        _ultima = ultima;
        _pendencias = pendencias;
        _conflitos = conflitos;
        _nome = nome;
        _email = email;
        _versao = versao;
        _erro = null;
        _carregando = false;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erro = erro;
        _carregando = false;
      });
    }
  }

  Future<void> _sincronizarAgora() async {
    if (_sincronizando) return;
    final nome = _nome.isNotEmpty
        ? _nome
        : (await DbService.instance.getNomeUsuario() ?? '');
    if (nome.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Defina seu nome antes de sincronizar.')),
      );
      return;
    }

    setState(() => _sincronizando = true);
    try {
      final resultado = await SyncService.instance.sincronizar(
        nomeUsuario: nome,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${resultado['mensagem']}')));
      await _carregar();
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('NÃ£o foi possÃ­vel sincronizar: $erro')),
      );
    } finally {
      if (mounted) setState(() => _sincronizando = false);
    }
  }

  Future<void> _abrirConflitos() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const ConflitosScreen()),
    );
    if (mounted) await _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('DiagnÃ³stico de sincronizaÃ§Ã£o')),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carregar,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_erro != null) _cartaoErro(cores),
                  _cartaoConexao(),
                  const SizedBox(height: 12),
                  _cartaoSincronizacao(),
                  const SizedBox(height: 12),
                  _cartaoAplicativo(),
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _sincronizando ? null : _sincronizarAgora,
                      icon: _sincronizando
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.sync_rounded),
                      label: Text(
                        _sincronizando
                            ? 'Sincronizando...'
                            : 'Sincronizar agora',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: _abrirConflitos,
                      icon: const Icon(Icons.sync_problem_rounded),
                      label: Text(
                        _conflitos == 0
                            ? 'Ver conflitos'
                            : 'Resolver $_conflitos conflito(s)',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Puxe a tela para baixo para atualizar os nÃºmeros.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cores.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _cartaoErro(ColorScheme cores) {
    return Card(
      color: cores.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: cores.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'NÃ£o foi possÃ­vel ler todos os dados: $_erro',
                style: TextStyle(color: cores.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoConexao() {
    final cor = _online ? Paleta.sucesso : Paleta.erro;
    final identificacao = _email?.isNotEmpty == true
        ? _email!
        : (_nome.isEmpty ? 'Sem conta identificada' : _nome);
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              _online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
              color: cor,
            ),
            title: Text(_online ? 'Conectado' : 'Sem conexÃ£o'),
            subtitle: Text(identificacao),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.schedule_rounded),
            title: Text(
              _ultima == null
                  ? 'Ainda nÃ£o sincronizou'
                  : 'Ãšltima sincronizaÃ§Ã£o',
            ),
            subtitle: Text(
              _ultima == null
                  ? 'Toque em Sincronizar agora'
                  : DateFormat('dd/MM/yyyy HH:mm', 'pt_BR').format(_ultima!),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartaoSincronizacao() {
    final corPendencias = _pendencias == 0 ? Paleta.sucesso : Paleta.pendente;
    final corConflitos = _conflitos == 0 ? Paleta.sucesso : Paleta.erro;
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              _pendencias == 0
                  ? Icons.cloud_done_rounded
                  : Icons.cloud_upload_rounded,
              color: corPendencias,
            ),
            title: Text(
              _pendencias == 0
                  ? 'Tudo enviado para a nuvem'
                  : '$_pendencias registro(s) aguardando envio',
            ),
            subtitle: Text(
              _pendencias == 0
                  ? 'Nenhuma alteraÃ§Ã£o local pendente'
                  : 'SerÃ£o enviados na prÃ³xima sincronizaÃ§Ã£o com internet',
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: Icon(
              _conflitos == 0
                  ? Icons.verified_rounded
                  : Icons.sync_problem_rounded,
              color: corConflitos,
            ),
            title: Text(
              _conflitos == 0
                  ? 'Nenhum conflito pendente'
                  : '$_conflitos conflito(s) para resolver',
            ),
            subtitle: const Text(
              'Conflito acontece quando o mesmo registro mudou em dois aparelhos',
            ),
            trailing: _conflitos == 0
                ? null
                : const Icon(Icons.chevron_right_rounded),
            onTap: _conflitos == 0 ? null : _abrirConflitos,
          ),
        ],
      ),
    );
  }

  Widget _cartaoAplicativo() {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.info_outline_rounded),
        title: const Text('VersÃ£o do aplicativo'),
        subtitle: Text(
          _versao == null
              ? 'IndisponÃ­vel'
              : '${_versao!.version} (${_versao!.buildNumber})',
        ),
      ),
    );
  }
}
