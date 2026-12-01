import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/supabase_config.dart';
import 'services/db_service.dart';
import 'screens/identificacao_screen.dart';
import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');

  // Inicializa o Supabase antes de abrir o app
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
  await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);

  await DbService.instance.init();
  final temaSalvo = await DbService.instance.lerConfiguracao('modo_escuro');
  runApp(
    ProducaoCalcadosApp(
      temaInicial: temaSalvo == 'escuro' ? ThemeMode.dark : ThemeMode.light,
    ),
  );
}

class ProducaoCalcadosApp extends StatefulWidget {
  final ThemeMode temaInicial;

  const ProducaoCalcadosApp({super.key, required this.temaInicial});

  @override
  State<ProducaoCalcadosApp> createState() => _ProducaoCalcadosAppState();
}

class _ProducaoCalcadosAppState extends State<ProducaoCalcadosApp> {
  late ThemeMode _tema;

  @override
  void initState() {
    super.initState();
    _tema = widget.temaInicial;
  }

  Future<void> _alterarTema(bool modoEscuro) async {
    final novoTema = modoEscuro ? ThemeMode.dark : ThemeMode.light;
    await DbService.instance.salvarConfiguracao(
      'modo_escuro',
      modoEscuro ? 'escuro' : 'claro',
    );
    if (mounted) setState(() => _tema = novoTema);
  }

  @override
  Widget build(BuildContext context) {
    final esquemaClaro =
        ColorScheme.fromSeed(seedColor: const Color(0xFF155E75)).copyWith(
          primary: const Color(0xFF155E75),
          secondary: const Color(0xFF0F8B8D),
          tertiary: const Color(0xFFE7A83E),
          surface: const Color(0xFFF5F8FB),
        );
    final esquemaEscuro =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF54C5C2),
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFF75D4D0),
          secondary: const Color(0xFF8DD9C5),
          tertiary: const Color(0xFFF1C36D),
        );
    return MaterialApp(
      title: 'DLuna Calcados',
      themeMode: _tema,
      theme: _temaAplicativo(esquemaClaro),
      darkTheme: _temaAplicativo(esquemaEscuro),
      home: AppRouter(onThemeChanged: _alterarTema),
      debugShowCheckedModeBanner: false,
    );
  }
}

ThemeData _temaAplicativo(ColorScheme cores) {
  final escuro = cores.brightness == Brightness.dark;
  final contornoCartao = escuro
      ? cores.outlineVariant.withValues(alpha: 0.35)
      : const Color(0xFFE5EBF1);

  return ThemeData(
    useMaterial3: true,
    colorScheme: cores,
    scaffoldBackgroundColor: escuro
        ? const Color(0xFF101A22)
        : const Color(0xFFF3F6F9),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 1,
      backgroundColor: escuro
          ? const Color(0xFF101A22)
          : const Color(0xFFF3F6F9),
      foregroundColor: cores.onSurface,
      titleTextStyle: TextStyle(
        color: cores.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: escuro ? const Color(0xFF192630) : Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: contornoCartao),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: escuro ? const Color(0xFF192630) : const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cores.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cores.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cores.primary, width: 1.7),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: BorderSide(color: cores.outlineVariant),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: cores.outlineVariant),
      labelStyle: TextStyle(color: cores.onSurfaceVariant),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: cores.primary,
      foregroundColor: cores.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(
      color: cores.outlineVariant.withValues(alpha: 0.55),
      space: 1,
    ),
  );
}

class AppRouter extends StatefulWidget {
  final Future<void> Function(bool) onThemeChanged;

  const AppRouter({super.key, required this.onThemeChanged});

  @override
  State<AppRouter> createState() => _AppRouterState();
}

class _AppRouterState extends State<AppRouter> {
  late final Future<String?> _nomeUsuario = DbService.instance.getNomeUsuario();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _nomeUsuario,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data == null || snapshot.data!.isEmpty) {
          return IdentificacaoScreen(onThemeChanged: widget.onThemeChanged);
        }
        return HomeScreen(onThemeChanged: widget.onThemeChanged);
      },
    );
  }
}
