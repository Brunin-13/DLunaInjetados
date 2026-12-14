import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config/paleta.dart';
import '../models/app_release.dart';
import '../services/app_update_service.dart';
import '../services/papeis_service.dart';
import 'area_admin_screen.dart';
import 'armazenamento_screen.dart';
import 'backup_screen.dart';
import 'central_atualizacoes_screen.dart';
import 'manutencao_sync_screen.dart';
import 'privacidade_screen.dart';
import 'tour_app_screen.dart';

class ConfiguracoesScreen extends StatefulWidget {
  final bool modoEscuro;
  final Future<void> Function(bool)? onModoEscuroAlterado;

  const ConfiguracoesScreen({
    super.key,
    required this.modoEscuro,
    this.onModoEscuroAlterado,
  });

  @override
  State<ConfiguracoesScreen> createState() => _ConfiguracoesScreenState();
}

class _ConfiguracoesScreenState extends State<ConfiguracoesScreen> {
  late final Future<PackageInfo> _informacoesApp = PackageInfo.fromPlatform();
  bool _salvandoTema = false;
  bool _admin = false;
  late bool _modoEscuro = widget.modoEscuro;

  /// Versão publicada mais nova que a instalada, quando existe.
  AppRelease? _atualizacao;

  @override
  void initState() {
    super.initState();
    _carregarPapel();
    _verificarAtualizacao();
  }

  Future<void> _verificarAtualizacao() async {
    try {
      final release = await AppUpdateService.instance.checkForUpdate();
      if (!mounted) return;
      setState(() => _atualizacao = release);
    } catch (_) {
      // Sem rede, manifesto antigo ou projeto sem GitHub: fica sem a bolinha.
      if (!mounted) return;
      setState(() => _atualizacao = null);
    }
  }

  Future<void> _abrirAtualizacoes() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const CentralAtualizacoesScreen()),
    );
    if (!mounted) return;
    await _verificarAtualizacao();
  }

  Future<void> _carregarPapel() async {
    final admin = await PapeisService.souAdmin();
    if (!mounted) return;
    setState(() => _admin = admin);
  }

  Future<void> _alterarTema(bool modoEscuro) async {
    final temaAnterior = _modoEscuro;
    setState(() {
      _salvandoTema = true;
      _modoEscuro = modoEscuro;
    });
    try {
      if (widget.onModoEscuroAlterado != null) {
        await widget.onModoEscuroAlterado!(modoEscuro);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _modoEscuro = temaAnterior);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Não foi possível salvar o tema: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _salvandoTema = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: SwitchListTile(
                      secondary: const Icon(Icons.dark_mode_rounded),
                      title: const Text('Modo escuro'),
                      subtitle: Text(
                        _salvandoTema
                            ? 'Salvando preferência...'
                            : 'Ative para usar o tema escuro',
                      ),
                      value: _modoEscuro,
                      onChanged: _salvandoTema ? null : _alterarTema,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.system_update_rounded),
                      title: const Text('Atualizações'),
                      subtitle: Text(
                        _atualizacao == null
                            ? 'Verificar a versão publicada e ler as notas'
                            : 'Versão ${_atualizacao!.version} disponível — '
                                  'toque para atualizar',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_atualizacao != null) ...[
                            Semantics(
                              label: 'Atualização disponível',
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: const BoxDecoration(
                                  color: Paleta.pendente,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                      onTap: _abrirAtualizacoes,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.help_outline_rounded),
                      title: const Text('Como usar o aplicativo'),
                      subtitle: const Text(
                        'Tour completo por todas as funções do app',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const TourAppScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.sync_rounded),
                      title: const Text('Sincronização'),
                      subtitle: const Text(
                        'Diagnóstico, conflitos e limpeza de excluídos',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ManutencaoSyncScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.storage_rounded),
                      title: const Text('Armazenamento e retenção'),
                      subtitle: const Text(
                        'Espaço usado, prazos e arquivos temporários',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ArmazenamentoScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.backup_rounded),
                      title: const Text('Backup e restauração'),
                      subtitle: const Text(
                        'Cópia diária do banco e teste de restauração',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(builder: (_) => const BackupScreen()),
                      ),
                    ),
                  ),
                  if (_admin) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.admin_panel_settings_rounded),
                        title: const Text('Área Admin'),
                        subtitle: const Text(
                          'Membros, papéis, aparelhos, backup e comandos',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const AreaAdminScreen(),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.shield_rounded),
                      title: const Text('Privacidade e dados'),
                      subtitle: const Text(
                        'O que guardamos, por quanto tempo e quem vê',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PrivacidadeScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12, top: 8),
              child: FutureBuilder<PackageInfo>(
                future: _informacoesApp,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Tooltip(
                      message: snapshot.error.toString(),
                      child: const Text('Versão indisponível'),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    );
                  }
                  final info = snapshot.data!;
                  return Text(
                    'Versão ${info.version} (${info.buildNumber})',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
