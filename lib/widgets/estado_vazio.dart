import 'package:material_ui/material_ui.dart';

import '../config/espacos.dart';

/// Estado vazio padrão: ícone, título, explicação e (opcional) ação.
///
/// Em vez de uma lista em branco ou um simples "Nenhum item", mostra ao
/// usuário o que fazer em seguida.
class EstadoVazio extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final String? mensagem;
  final String? rotuloAcao;
  final IconData? iconeAcao;
  final VoidCallback? onAcao;

  const EstadoVazio({
    super.key,
    required this.icone,
    required this.titulo,
    this.mensagem,
    this.rotuloAcao,
    this.iconeAcao,
    this.onAcao,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Espacos.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: cores.primaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(Espacos.raioXl),
                ),
                child: Icon(icone, size: 36, color: cores.onPrimaryContainer),
              ),
              const SizedBox(height: Espacos.lg),
              Text(
                titulo,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (mensagem != null) ...[
                const SizedBox(height: Espacos.sm),
                Text(
                  mensagem!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cores.onSurfaceVariant,
                  ),
                ),
              ],
              if (rotuloAcao != null && onAcao != null) ...[
                const SizedBox(height: Espacos.lg),
                FilledButton.icon(
                  onPressed: onAcao,
                  icon: Icon(iconeAcao ?? Icons.add_rounded),
                  label: Text(rotuloAcao!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
