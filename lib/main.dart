import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'core/app_colors.dart';
import 'core/app_settings.dart';
import 'core/app_theme.dart';
import 'features/auth/screens/login_screen.dart';
import 'features/auth/screens/sign_up_screen.dart';
import 'features/shell/main_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AppSettings.load();
  runApp(const EntrevistIAApp());
}

class EntrevistIAApp extends StatefulWidget {
  const EntrevistIAApp({super.key});

  @override
  State<EntrevistIAApp> createState() => _EntrevistIAAppState();
}

/// Aplica el tema elegido en Configuración. WidgetsBindingObserver avisa
/// cuando el teléfono cambia entre claro y oscuro (opción "Automático").
class _EntrevistIAAppState extends State<EntrevistIAApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppSettings.themeMode.addListener(_applyTheme);
    AppColors.dark = _isDark();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppSettings.themeMode.removeListener(_applyTheme);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _applyTheme();

  bool _isDark() => switch (AppSettings.themeMode.value) {
    'dark' => true,
    'light' => false,
    _ =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark,
  };

  void _applyTheme() {
    final dark = _isDark();
    if (dark == AppColors.dark) return;
    setState(() => AppColors.dark = dark);
    // Las pantallas leen AppColors directamente, así que se pide que
    // TODOS los widgets se vuelvan a construir con los colores nuevos.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EntrevistIA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.current,
      // En toda la app: tocar una zona vacía cierra el teclado.
      // Los botones y campos siguen recibiendo sus toques normalmente.
      builder: (context, child) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: child,
      ),
      initialRoute: '/login',
      routes: {
        '/login': (_) => const LoginScreen(),
        '/signup': (_) => const SignUpScreen(),
        '/home': (_) => const MainShell(),
      },
    );
  }
}
