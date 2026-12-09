import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../services/sync_service.dart';
import 'atualizacoes_screen.dart';
import 'conflitos_screen.dart';
import 'diagnostico_sync_screen.dart';
import 'patch_notes_screen.dart';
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
  bool _limpandoExclusoes = false;
  late bool _modoEscuro = widget.modoEscuro;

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

  Future<void> _limparExclusoes() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Limpar registros excluídos'),
        content: const Text(
          'Isso apaga definitivamente do aparelho e da nuvem tudo o que já '
          'foi excluído no app.\n\n'
          'Sincronize os outros aparelhos antes de continuar. Se algum '
          'estiver offline, ele pode continuar mostrando registros antigos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() => _limpandoExclusoes = true);
    try {
      final removidos = await SyncService.instance.limparExclusoesAgora();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removidos == 0
                ? 'Nenhum registro excluído para apagar.'
                : '$removidos registro(s) apagado(s) definitivamente.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível limpar agora: $e')),
      );
    } finally {
      if (mounted) setState(() => _limpandoExclusoes = false);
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
                      subtitle: const Text(
                        'Verificar e instalar a versão mais recente',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AtualizacoesScreen(),
                        ),
                      ),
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
                      leading: const Icon(Icons.new_releases_rounded),
                      title: const Text('Notas de atualização'),
                      subtitle: const Text('Veja o que mudou em cada versão'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const PatchNotesScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.sync_rounded),
                      title: const Text('Diagnóstico de sincronização'),
                      subtitle: const Text(
                        'Conexão, última sincronização, pendências e conflitos',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DiagnosticoSyncScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.sync_problem_rounded),
                      title: const Text('Ver conflitos de sincronização'),
                      subtitle: const Text(
                        'Registros que divergiram entre o aparelho e a nuvem',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ConflitosScreen(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.delete_forever_rounded),
                      title: const Text('Limpar registros excluídos'),
                      subtitle: Text(
                        _limpandoExclusoes
                            ? 'Apagando...'
                            : 'Remove de vez do aparelho e da nuvem',
                      ),
                      trailing: _limpandoExclusoes
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: _limpandoExclusoes ? null : _limparExclusoes,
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
