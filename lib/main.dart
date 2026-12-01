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
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabaseAnonKey,
  );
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
        ColorScheme.fromSeed(seedColor: const Color(0xFF1F6FEB));
    final esquemaEscuro = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1F6FEB),
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'DLuna Calcados',
      themeMode: _tema,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: esquemaClaro,
        scaffoldBackgroundColor: esquemaClaro.surface,
        appBarTheme: const AppBarTheme(
          centerTitle: true,
          elevation: 0,
        ).copyWith(backgroundColor: esquemaClaro.surface),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: esquemaClaro.surfaceContainerHighest,
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
          backgroundColor: esquemaClaro.surface,
          selectedItemColor: esquemaClaro.primary,
          unselectedItemColor: esquemaClaro.onSurfaceVariant,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: esquemaEscuro,
        scaffoldBackgroundColor: esquemaEscuro.surface,
        appBarTheme: AppBarTheme(
          centerTitle: true,
          elevation: 0,
          backgroundColor: esquemaEscuro.surface,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: esquemaEscuro.surfaceContainerHighest,
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
          backgroundColor: esquemaEscuro.surface,
          selectedItemColor: esquemaEscuro.primary,
          unselectedItemColor: esquemaEscuro.onSurfaceVariant,
        ),
      ),
      home: AppRouter(
        onThemeChanged: _alterarTema,
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}

class AppRouter extends StatefulWidget {
  final Future<void> Function(bool) onThemeChanged;

  const AppRouter({
    super.key,
    required this.onThemeChanged,
  });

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
          return IdentificacaoScreen(
            onThemeChanged: widget.onThemeChanged,
          );
        }
        return HomeScreen(
          onThemeChanged: widget.onThemeChanged,
        );
      },
    );
  }
}
