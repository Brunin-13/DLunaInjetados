import 'package:material_ui/material_ui.dart';

class MensagemConfirmacao extends StatelessWidget {
  final String mensagem;
  final Color cor;

  const MensagemConfirmacao({
    super.key,
    required this.mensagem,
    this.cor = Colors.green,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cor.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: cor, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              mensagem,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: cor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
