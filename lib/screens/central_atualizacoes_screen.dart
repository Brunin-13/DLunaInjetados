import 'package:material_ui/material_ui.dart';

import 'atualizacoes_screen.dart';
import 'patch_notes_screen.dart';

/// Central de atualizações: verificar/instalar a versão publicada e consultar
/// as notas de cada versão. Fica em uma tela separada para não duplicar
/// botões na lista de Configurações.
class CentralAtualizacoesScreen extends StatelessWidget {
  const CentralAtualizacoesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Atualizações')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text(
              'Verifique se há uma versão nova ou consulte o que mudou em '
              'cada atualização. Escolha uma opção:',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: cores.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            Card(
              child: ListTile(
                leading: const Icon(Icons.system_update_rounded),
                title: const Text('Atualizações do aplicativo'),
                subtitle: const Text(
                  'Verificar a versão publicada, baixar e instalar',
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
            const SizedBox(height: 10),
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
          ],
        ),
      ),
    );
  }
}
