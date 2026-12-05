import 'package:material_ui/material_ui.dart';

class BotaoGrande extends StatelessWidget {
  final String texto;
  final IconData icone;
  final VoidCallback? onPressed;
  final Color? cor;
  final Color? corTexto;

  const BotaoGrande({
    super.key,
    required this.texto,
    required this.icone,
    required this.onPressed,
    this.cor,
    this.corTexto,
  });

  @override
  Widget build(BuildContext context) {
    final corBotao = cor ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: double.infinity,
      height: 64,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icone, size: 28, color: corTexto ?? Colors.white),
        label: Text(
          texto,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: corTexto ?? Colors.white,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: corBotao,
          foregroundColor: corTexto ?? Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 4,
        ),
      ),
    );
  }
}
