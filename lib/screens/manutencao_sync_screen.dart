import 'package:material_ui/material_ui.dart';

import '../services/sync_service.dart';
import 'conflitos_screen.dart';
import 'diagnostico_sync_screen.dart';

/// Central de sincronização: diagnóstico, conflitos e limpeza de excluídos.
///
/// Fica em uma tela separada para não encher a lista de Configurações com três
/// botões. Cada ação continua abrindo a tela ou o diálogo que já existia.
class ManutencaoSyncScreen extends StatefulWidget {
  const ManutencaoSyncScreen({super.key});

  @override
  State<ManutencaoSyncScreen> createState() => _ManutencaoSyncScreenState();
}

class _ManutencaoSyncScreenState extends State<ManutencaoSyncScreen> {
  bool _limpandoExclusoes = false;

  Future<void> _abrirDiagnostico() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const DiagnosticoSyncScreen()),
    );
  }

  Future<void> _abrirConflitos() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const ConflitosScreen()),
    );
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
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível limpar agora: $erro')),
      );
    } finally {
      if (mounted) setState(() => _limpandoExclusoes = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Sincronização')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text(
              'Diagnóstico, conflitos e limpeza de registros excluídos em um '
              'lugar só. Escolha uma opção:',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: cores.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('Diagnóstico de sincronização'),
                subtitle: const Text(
                  'Conexão, última sincronização, pendências e conflitos',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _abrirDiagnostico,
              ),
            ),
            const SizedBox(height: 10),
            Card(
              child: ListTile(
                leading: const Icon(Icons.sync_problem_rounded),
                title: const Text('Ver conflitos de sincronização'),
                subtitle: const Text(
                  'Registros que divergiram entre o aparelho e a nuvem',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _abrirConflitos,
              ),
            ),
            const SizedBox(height: 10),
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
    );
  }
}
