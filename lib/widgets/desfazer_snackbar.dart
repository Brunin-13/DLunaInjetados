import 'package:material_ui/material_ui.dart';

/// Mostra uma mensagem com o botão "Desfazer".
///
/// Use depois de excluir um item que pode ser restaurado (anotações,
/// materiais). A exclusão continua acontecendo na hora; o botão apenas
/// reativa o registro no banco, sem depender de nova confirmação.
void mostrarSnackComDesfazer(
  BuildContext context, {
  required String mensagem,
  required Future<void> Function() onDesfazer,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(mensagem),
      duration: const Duration(seconds: 6),
      action: SnackBarAction(
        label: 'Desfazer',
        onPressed: () async {
          try {
            await onDesfazer();
          } catch (erro) {
            messenger.showSnackBar(
              SnackBar(content: Text('Não foi possível desfazer: $erro')),
            );
          }
        },
      ),
    ),
  );
}
