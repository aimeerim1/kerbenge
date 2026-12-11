import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/localization/localization.dart';
import '../../features/risk_assessment/domain/risk_engine.dart';
import '../media/route_photos.dart';
import '../theme/app_theme.dart';
import 'ethno.dart';

Future<T?> openScreen<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => screen));

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// 12000 -> "12 000".
String groupDigits(int n) {
  final s = n.abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(' ');
    out.write(s[i]);
  }
  return out.toString();
}

/// 55.0 -> "55", 10.7 -> "10.7".
String formatNumber(double v) =>
    v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

String _two(int n) => n.toString().padLeft(2, '0');
String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';
/// 6 h 40 min -> "6:40".
String formatClock(Duration d) =>
    '${d.isNegative ? '-' : ''}${d.abs().inHours}:${_two(d.abs().inMinutes % 60)}';

String formatDate(DateTime t) => '${_two(t.day)}.${_two(t.month)}.${t.year}';
String formatDateTime(DateTime t) =>
    '${_two(t.day)}.${_two(t.month)}.${t.year} ${formatTime(t)}';

Color riskColor(RiskLevel level) => switch (level) {
      RiskLevel.low => AppColors.emerald,
      RiskLevel.moderate => AppColors.mountainBlue,
      RiskLevel.high => AppColors.warning,
      RiskLevel.veryHigh || RiskLevel.closed => AppColors.emergency,
    };

/// A heading. [ornament] adds the ram's-horn motif; leave it off on
/// emergency screens, which stay plain.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text,
      {super.key, this.trailing, this.ornament = true});
  final String text;
  final Widget? trailing;
  final bool ornament;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 24, 0, 10),
        child: Row(children: [
          if (ornament) ...[const HornMotif(), const SizedBox(width: 10)],
          Flexible(
            flex: 4,
            fit: ornament ? FlexFit.loose : FlexFit.tight,
            child: Text(text,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontSize: 28)),
          ),
          if (ornament) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                  height: 1.5,
                  color: AppColors.ochre.withValues(alpha: 0.45)),
            ),
          ],
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
      );
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      );
}

/// A coloured strip for warnings and notes.
class NoticeBox extends StatelessWidget {
  const NoticeBox(this.text,
      {super.key,
      this.color = AppColors.warning,
      this.icon = Icons.warning_amber_rounded});
  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ]),
      );
}

class DemoBadge extends ConsumerWidget {
  const DemoBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.warning,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(ref.watch(trProvider)('common.demo'),
            style: const TextStyle(
                color: Colors.black,
                fontSize: 11,
                fontWeight: FontWeight.w700)),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(
      {super.key, required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 44, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ]),
        ),
      );
}

/// Pulsing placeholder shown while data loads.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 96});
  final double height;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 0.35, end: 0.8).animate(_c),
        child: Container(
          height: widget.height,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      );
}

/// Loading, error and data states of a provider in one place.
class AsyncBody<T> extends ConsumerWidget {
  const AsyncBody({
    super.key,
    required this.value,
    required this.builder,
    required this.onRetry,
    this.skeletonHeight = 96,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback onRetry;
  final double skeletonHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) => value.when(
        skipLoadingOnReload: true,
        data: builder,
        loading: () => Skeleton(height: skeletonHeight),
        error: (e, _) {
          final t = ref.watch(trProvider);
          return EmptyState(
            icon: Icons.error_outline,
            text: t('common.error'),
            action: OutlinedButton(
                onPressed: onRetry, child: Text(t('common.retry'))),
          );
        },
      );
}

/// A photo of the place (Wikimedia Commons, kept on the phone after the first
/// download). Until it is there, or where there is none, a drawn illustration
/// made for SafeToo shows instead.
class MountainArt extends ConsumerWidget {
  const MountainArt(
      {super.key, required this.seed, this.height = 150, this.credit = false});

  /// Route id.
  final String seed;
  final double height;

  /// Shows the author and licence of the photo.
  final bool credit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = ref.watch(routePhotoFileProvider(seed)).valueOrNull;
    final drawn = Image.asset(
      'assets/images/route_$seed.jpg',
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.night),
    );
    final photo = routePhotos[seed];
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(fit: StackFit.expand, children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: file == null
              ? KeyedSubtree(key: const ValueKey('drawn'), child: drawn)
              : Image.file(file,
                  key: const ValueKey('photo'),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => drawn),
        ),
        if (credit && file != null && photo != null)
          Positioned(
            right: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              color: Colors.black54,
              child: Text(photo.credit,
                  style: const TextStyle(fontSize: 9, color: Colors.white)),
            ),
          ),
      ]),
    );
  }
}

/// Large condensed headline.
class BigText extends StatelessWidget {
  const BigText(this.text, {super.key, this.size = 44, this.color});
  final String text;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          fontFamily: 'Display',
          fontWeight: FontWeight.w700,
          fontSize: size,
          height: 1.02,
          color: color ?? Theme.of(context).colorScheme.onSurface));
}

class SosPill extends StatelessWidget {
  const SosPill({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.cream,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onPressed,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            child: Text('SOS',
                style: TextStyle(
                    color: Color(0xFFC22D10),
                    fontSize: 17,
                    fontWeight: FontWeight.w700)),
          ),
        ),
      );
}
