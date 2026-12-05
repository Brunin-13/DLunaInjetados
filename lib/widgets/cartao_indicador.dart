import 'package:material_ui/material_ui.dart';

/// Cartão de indicador do painel inicial (valor + rótulo + ícone).
class CartaoIndicador extends StatelessWidget {
  final IconData icone;
  final String valor;
  final String rotulo;
  final Color? cor;
  final VoidCallback? onTap;

  const CartaoIndicador({
    super.key,
    required this.icone,
    required this.valor,
    required this.rotulo,
    this.cor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final destaque = cor ?? cores.primary;
    return Material(
      color: Theme.of(context).cardTheme.color ?? cores.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: cores.outlineVariant.withValues(alpha: 0.55),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: destaque.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icone, size: 19, color: destaque),
              ),
              const SizedBox(height: 10),
              Text(
                valor,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                rotulo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: cores.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botão grande de acesso rápido usado no painel inicial.
class BotaoAcaoRapida extends StatelessWidget {
  final IconData icone;
  final String titulo;
  final VoidCallback onTap;

  const BotaoAcaoRapida({
    super.key,
    required this.icone,
    required this.titulo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Material(
      color: cores.primaryContainer.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: cores.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icone, size: 20, color: cores.onPrimary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: cores.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
