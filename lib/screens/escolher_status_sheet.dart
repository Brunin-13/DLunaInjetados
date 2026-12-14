import 'package:material_ui/material_ui.dart';

import '../utils/presenca_visual.dart';
import '../utils/status_presenca.dart';

/// Abre a folha com as quatro opções de status do próprio membro.
///
/// Devolve o status escolhido ou `null` se a pessoa fechar sem escolher.
Future<String?> abrirEscolhaDeStatus(
  BuildContext context, {
  required String atual,
}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => EscolherStatusSheet(atual: atual),
  );
}

/// Folha de escolha do próprio status, com bolinha colorida e descrição.
class EscolherStatusSheet extends StatelessWidget {
  const EscolherStatusSheet({super.key, required this.atual});

  final String atual;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
              child: Text(
                'Meu status',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: Text(
                'A equipe vê esta escolha na aba Usuários. O status muda '
                'sozinho para Ausente depois de 10 minutos sem uso e para '
                'Offline depois de 10 minutos sem sinal.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
              ),
            ),
            for (final status in StatusPresenca.escolhas)
              _OpcaoStatus(
                status: status,
                selecionado: status == atual,
                onTap: () => Navigator.pop(context, status),
              ),
          ],
        ),
      ),
    );
  }
}

class _OpcaoStatus extends StatelessWidget {
  const _OpcaoStatus({
    required this.status,
    required this.selecionado,
    required this.onTap,
  });

  final String status;
  final bool selecionado;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cor = PresencaVisual.cor(status);
    final cores = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: selecionado
          ? cor.withValues(alpha: 0.12)
          : cores.surfaceContainerHighest.withValues(alpha: 0.5),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: onTap,
        leading: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
        ),
        title: Text(
          StatusPresenca.rotulo(status),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: selecionado ? cor : null,
          ),
        ),
        subtitle: Text(StatusPresenca.descricao(status)),
        trailing: selecionado
            ? Icon(Icons.check_circle_rounded, color: cor)
            : const Icon(Icons.circle_outlined, size: 20),
      ),
    );
  }
}
