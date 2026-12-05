import 'package:material_ui/material_ui.dart';
import 'db_service.dart';

/// Tema atual do aplicativo. O MaterialApp escuta este valor e se redesenha
/// quando ele muda.
final ValueNotifier<ThemeMode> temaApp = ValueNotifier<ThemeMode>(
  ThemeMode.light,
);

/// Salva a preferência no banco e troca o tema na hora, em qualquer tela.
Future<void> alterarModoEscuro(bool modoEscuro) async {
  await DbService.instance.salvarConfiguracao(
    'modo_escuro',
    modoEscuro ? 'escuro' : 'claro',
  );
  temaApp.value = modoEscuro ? ThemeMode.dark : ThemeMode.light;
}
