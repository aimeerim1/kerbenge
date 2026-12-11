import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/geo.dart';
import '../../../core/widgets/ethno.dart';
import '../../../core/widgets/ui.dart';
import '../../emergency/presentation/sos_screen.dart';
import '../../localization/localization.dart';
import '../../settings/settings_controller.dart';
import '../../weather/domain/weather.dart';
import '../data/auth.dart';
import 'auth_screen.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    // Sunset in Bishkek.
    final sun = sunTimes(42.87, 74.59, DateTime.now());

    return Theme(
      data: AppTheme.dark,
      child: Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/images/welcome.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: AppColors.night)),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.4, 0.78],
                colors: [Colors.transparent, AppColors.rock],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 16, bottom: 120),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                const TundukMark(size: 38),
                                const SizedBox(width: 10),
                                const BigText('SafeToo',
                                    size: 32, color: AppColors.cream),
                                const Spacer(),
                                SosPill(
                                    onPressed: () => openScreen(
                                        context, const SosScreen())),
                              ]),
                              if (sun != null)
                                Text(
                                  t('today.sunset_at', {
                                    'x': formatTime(toKyrgyzTime(sun.sunset)),
                                  }),
                                  style: const TextStyle(
                                      color: AppColors.cream,
                                      fontWeight: FontWeight.w600),
                                ),
                            ]),
                      ),
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(t('welcome.greeting'),
                                style: const TextStyle(
                                    color: AppColors.ochre,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                            BigText(t('welcome.title'),
                                size: 64, color: AppColors.cream),
                            const SizedBox(height: 14),
                            Text(t('welcome.text'),
                                style: const TextStyle(
                                    color: AppColors.cream, fontSize: 17)),
                            const SizedBox(height: 16),
                            const HornBand(),
                            const SizedBox(height: 14),
                            FilledButton(
                              key: const Key('welcome_register'),
                              onPressed: () => openScreen(
                                  context, const AuthScreen(register: true)),
                              child: Text(t('auth.register')),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton(
                              key: const Key('welcome_signin'),
                              onPressed: () => openScreen(
                                  context, const AuthScreen(register: false)),
                              child: Text(t('auth.signin')),
                            ),
                            TextButton(
                              key: const Key('welcome_guest'),
                              onPressed: () async {
                                try {
                                  await ref
                                      .read(authProvider.notifier)
                                      .continueAsGuest();
                                } catch (_) {
                                  if (context.mounted) {
                                    showMessage(context, t('common.error'));
                                  }
                                }
                              },
                              child: Text(t('auth.guest'),
                                  style: const TextStyle(
                                      color: AppColors.cream)),
                            ),
                            Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                for (final l in const {
                                  'ru': 'Русский',
                                  'ky': 'Кыргызча',
                                  'en': 'English',
                                }.entries)
                                  TextButton(
                                    onPressed: () => ref
                                        .read(settingsProvider.notifier)
                                        .change(language: l.key),
                                    child: Text(l.value,
                                        style: TextStyle(
                                            color: l.key == t.lang
                                                ? AppColors.accent
                                                : AppColors.cream)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                          ]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
