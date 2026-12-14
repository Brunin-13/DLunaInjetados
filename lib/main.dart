import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/supabase_config.dart';
import 'services/acesso_fabrica.dart';
import 'services/backup_service.dart';
import 'services/cache_local_service.dart';
import 'services/cofre_sessao.dart';
import 'services/db_service.dart';
import 'services/dispositivo_service.dart';
import 'services/presenca_service.dart';
import 'services/retencao_service.dart';
import 'services/tema_app.dart';
import 'screens/dispositivo_revogado_screen.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'screens/entrar_fabrica_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicia a nuvem, o banco local e o idioma ao mesmo tempo para abrir o app
  // mais rápido. A nuvem não é necessária para usar o aplicativo offline.
  final inicializacaoNuvem = _iniciarSupabase();
  final inicializacaoBanco = DbService.instance.init();

  await Future.wait([
    initializeDateFormatting('pt_BR'),
    inicializacaoNuvem,
    inicializacaoBanco,
  ]);

  final temaSalvo = await DbService.instance.lerConfiguracao('modo_escuro');
  temaApp.value = temaSalvo == 'escuro' ? ThemeMode.dark : ThemeMode.light;

  runApp(const ProducaoCalcadosApp());
  unawaited(_manutencaoInicial());
}

/// Tarefas silenciosas da abertura: conta atual, temporários, retenção e
/// backup do dia. Nenhuma delas pode impedir o app de abrir.
Future<void> _manutencaoInicial() async {
  try {
    await AcessoFabrica.registrarContaAtual();
  } catch (_) {
    // Sem internet: a conta atual é atualizada na próxima verificação.
  }
  try {
    await CacheLocalService.instance.limparAntigos();
  } catch (_) {
    // A pasta temporária pode estar indisponível neste sistema.
  }
  await RetencaoService.instance.aplicarNaAbertura();
  await BackupService.instance.backupDiario();
}

Future<void> _iniciarSupabase() async {
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabaseAnonKey,
    // A sessão (refresh token) fica no cofre do aparelho, não em texto puro.
    authOptions: FlutterAuthClientOptions(localStorage: CofreSessao()),
  );
  // Não faz signOut automático: mantém a sessão de login aberta entre reinicializações.
}

class ProducaoCalcadosApp extends StatelessWidget {
  const ProducaoCalcadosApp({super.key});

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

    return ValueListenableBuilder<ThemeMode>(
      valueListenable: temaApp,
      builder: (context, tema, _) {
        return MaterialApp(
          title: 'DLuna Calcados',
          themeMode: tema,
          theme: _temaAplicativo(esquemaClaro),
          darkTheme: _temaAplicativo(esquemaEscuro),
          themeAnimationDuration: const Duration(milliseconds: 250),
          themeAnimationCurve: Curves.easeInOut,
          // Datas, menus de texto e diálogos internos em português do Brasil.
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          // Limita o aumento de fonte do sistema para não estourar layouts,
          // mantendo a leitura confortável em telas grandes.
          builder: (context, child) {
            final media = MediaQuery.of(context);
            return Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) =>
                  PresencaService.instance.registrarInteracao(),
              child: MediaQuery(
                data: media.copyWith(
                  textScaler: media.textScaler.clamp(
                    minScaleFactor: 0.9,
                    maxScaleFactor: 1.35,
                  ),
                ),
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: const AppRouter(onThemeChanged: alterarModoEscuro),
          debugShowCheckedModeBanner: false,
        );
      },
    );
  }
}

ThemeData _temaAplicativo(ColorScheme cores) {
  final escuro = cores.brightness == Brightness.dark;
  final contornoCartao = escuro
      ? cores.outlineVariant.withValues(alpha: 0.35)
      : const Color(0xFFE5EBF1);
  final superficie = escuro ? const Color(0xFF192630) : Colors.white;
  final fundo = escuro ? const Color(0xFF101A22) : const Color(0xFFF3F6F9);
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: cores,
    fontFamily: 'Inter',
  );

  // Tipografia única: tamanhos e pesos definidos em um só lugar. As telas
  // devem usar Theme.of(context).textTheme em vez de fontSize solto.
  final textTheme = base.textTheme
      .copyWith(
        headlineLarge: const TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          height: 1.15,
          letterSpacing: -0.5,
        ),
        headlineMedium: const TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w800,
          height: 1.2,
          letterSpacing: -0.3,
        ),
        headlineSmall: const TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
        titleLarge: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          height: 1.3,
        ),
        titleMedium: const TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        titleSmall: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 1.35,
        ),
        bodyLarge: const TextStyle(fontSize: 15.5, height: 1.45),
        bodyMedium: const TextStyle(fontSize: 14, height: 1.45),
        bodySmall: const TextStyle(fontSize: 12.5, height: 1.4),
        labelLarge: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        labelMedium: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        labelSmall: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      )
      .apply(
        bodyColor: cores.onSurface,
        displayColor: cores.onSurface,
        fontFamily: 'Inter',
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: cores,
    fontFamily: 'Inter',
    textTheme: textTheme,
    scaffoldBackgroundColor: fundo,
    // Transição suave e consistente entre telas em todas as plataformas.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: ZoomPageTransitionsBuilder(),
        TargetPlatform.macOS: ZoomPageTransitionsBuilder(),
        TargetPlatform.windows: ZoomPageTransitionsBuilder(),
        TargetPlatform.linux: ZoomPageTransitionsBuilder(),
        TargetPlatform.fuchsia: ZoomPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 1,
      surfaceTintColor: Colors.transparent,
      backgroundColor: fundo,
      foregroundColor: cores.onSurface,
      titleTextStyle: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: superficie,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: contornoCartao),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: cores.onSurfaceVariant,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: superficie,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: cores.primary,
      unselectedLabelColor: cores.onSurfaceVariant,
      indicatorColor: cores.primary,
      dividerColor: contornoCartao,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: cores.primary,
      selectedColor: cores.onPrimaryContainer,
      selectedTileColor: cores.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: escuro ? const Color(0xFF192630) : const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      prefixIconColor: cores.onSurfaceVariant,
      hintStyle: TextStyle(
        color: cores.onSurfaceVariant.withValues(alpha: 0.8),
      ),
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
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: cores.outlineVariant),
      labelStyle: TextStyle(color: cores.onSurfaceVariant),
      selectedColor: cores.primaryContainer,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: cores.outlineVariant)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: superficie,
      surfaceTintColor: Colors.transparent,
      indicatorColor: cores.primaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: cores.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith((estados) {
        final selecionado = estados.contains(WidgetState.selected);
        return IconThemeData(
          size: 24,
          color: selecionado
              ? cores.onPrimaryContainer
              : cores.onSurfaceVariant,
        );
      }),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: cores.primary,
      linearTrackColor: cores.primary.withValues(alpha: 0.16),
      linearMinHeight: 3,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: cores.primary,
      foregroundColor: cores.onPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      showCloseIcon: true,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: cores.inverseSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(color: cores.onInverseSurface, fontSize: 12),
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

class _AppRouterState extends State<AppRouter> with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _assinaturaAuth;
  bool _verificando = true;
  bool _temAcesso = false;
  bool _dispositivoRevogado = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Reconstrói a rota sempre que o usuário entra ou sai da conta.
    _assinaturaAuth = Supabase.instance.client.auth.onAuthStateChange.listen((
      estado,
    ) {
      if (!mounted) return;
      setState(() {});
      if (estado.event == AuthChangeEvent.signedIn ||
          estado.event == AuthChangeEvent.initialSession) {
        _verificarAcesso();
      } else if (estado.event == AuthChangeEvent.signedOut) {
        setState(() {
          _temAcesso = false;
          _dispositivoRevogado = false;
          _verificando = false;
        });
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _verificarAcesso());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ao voltar para o app, confere de novo se este aparelho continua liberado.
    if (state == AppLifecycleState.resumed &&
        _temAcesso &&
        Supabase.instance.client.auth.currentSession != null) {
      _verificarDispositivo();
    }
  }

  /// Pergunta ao banco se a conta logada é membro da fábrica.
  Future<void> _verificarAcesso() async {
    if (Supabase.instance.client.auth.currentSession == null) {
      if (mounted) {
        setState(() {
          _temAcesso = false;
          _dispositivoRevogado = false;
          _verificando = false;
        });
      }
      return;
    }
    if (!_verificando && mounted) setState(() => _verificando = true);
    final acesso = await AcessoFabrica.souMembro();
    if (!mounted) return;
    if (!acesso) {
      setState(() {
        _temAcesso = false;
        _dispositivoRevogado = false;
        _verificando = false;
      });
      return;
    }
    setState(() {
      _temAcesso = true;
      _verificando = false;
    });
    await _verificarDispositivo();
  }

  Future<void> _verificarDispositivo() async {
    final estado = await DispositivoService.instance.verificar();
    if (!mounted) return;
    setState(() {
      _dispositivoRevogado = estado == EstadoDispositivo.revogado;
    });
  }

  Future<void> _sair() async {
    try {
      await AcessoFabrica.sair();
    } catch (_) {
      // Sem internet: o cache local já foi limpo.
    }
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      // A sessão pode já ter expirado; a tela de login aparece mesmo assim.
    }
    if (!mounted) return;
    setState(() {
      _temAcesso = false;
      _dispositivoRevogado = false;
    });
  }

  void _marcarAcesso() {
    if (!mounted) return;
    setState(() {
      _temAcesso = true;
      _verificando = false;
    });
    unawaited(_verificarDispositivo());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _assinaturaAuth?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessao = Supabase.instance.client.auth.currentSession;
    if (sessao == null) {
      return const LoginScreen();
    }
    if (_verificando) {
      return const _CarregandoAcesso();
    }
    if (_dispositivoRevogado) {
      return DispositivoRevogadoScreen(
        onVerificar: _verificarAcesso,
        onSair: _sair,
      );
    }
    if (!_temAcesso) {
      return EntrarFabricaScreen(onEntrou: _marcarAcesso);
    }
    return HomeScreen(onThemeChanged: widget.onThemeChanged);
  }
}

/// Tela curta enquanto o app confere se a conta tem acesso à fábrica.
class _CarregandoAcesso extends StatelessWidget {
  const _CarregandoAcesso();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Verificando acesso...'),
          ],
        ),
      ),
    );
  }
}
