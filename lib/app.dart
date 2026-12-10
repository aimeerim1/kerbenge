import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'features/authentication/data/auth.dart';
import 'features/authentication/presentation/welcome_screen.dart';
import 'features/home/presentation/app_shell.dart';
import 'features/settings/settings_controller.dart';

class SafeTooApp extends ConsumerWidget {
  const SafeTooApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const AppSettings();
    final auth = ref.watch(authProvider);
    // If the saved session is unreadable, the welcome screen is shown: safety
    // features must stay reachable.
    final session = auth.valueOrNull;
    final Widget home;
    if (session != null) {
      home = const AppShell();
    } else if (auth.isLoading) {
      home = const Scaffold(backgroundColor: AppColors.rock);
    } else {
      home = const WelcomeScreen();
    }

    return MaterialApp(
      title: 'SafeToo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: settings.theme,
      locale: Locale(settings.language),
      supportedLocales: [for (final l in supportedLanguages) Locale(l)],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );
  }
}
