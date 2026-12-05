import 'package:material_ui/material_ui.dart';

class NumeracaoBadge extends StatelessWidget {
  final String numeracao;
  final Color cor;

  const NumeracaoBadge({super.key, required this.numeracao, required this.cor});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: cor.withAlpha(28),
        border: Border.all(color: cor.withAlpha(96), width: 1.2),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.tag, size: 13, color: cor),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                numeracao,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: cor,

                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
