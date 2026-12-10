import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/ui.dart';
import '../../localization/localization.dart';
import '../../packages/data/package_repository.dart';
import '../data/booking_repository.dart';
import '../data/service_repository.dart';
import '../domain/service_offer.dart';

/// The tourist's demo bookings, with the platform's view of the money below.
class BookingsScreen extends ConsumerWidget {
  const BookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final offers = {
      for (final o
          in ref.watch(servicesProvider).valueOrNull ?? const <ServiceOffer>[])
        o.id: o,
    };
    return Scaffold(
      appBar: AppBar(title: Text(t('booking.mine'))),
      body: AsyncBody<List<Booking>>(
        value: ref.watch(bookingsProvider),
        onRetry: () => ref.invalidate(bookingsProvider),
        builder: (all) {
          final booked = [
            for (final b in all)
              if (offers[b.serviceId] != null) (b, offers[b.serviceId]!),
          ];
          final totals = ref
              .watch(packageCalculatorProvider)
              .totals([for (final x in booked) x.$2]);
          String som(int n) => t('unit.som', {'n': groupDigits(n)});
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              NoticeBox(t('booking.demo')),
              if (booked.isEmpty)
                EmptyState(
                    icon: Icons.event_available, text: t('booking.empty')),
              for (final (booking, offer) in booked)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    child: Row(children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(offer.name.of(t.lang),
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              Text(
                                  '${formatDate(booking.date)}  ·  ${som(offer.priceSom)}'),
                            ]),
                      ),
                      TextButton(
                        onPressed: () async {
                          try {
                            await ref
                                .read(bookingRepositoryProvider)
                                .cancel(booking.id);
                          } catch (_) {
                            if (context.mounted) {
                              showMessage(context, t('common.error'));
                            }
                          }
                          ref.invalidate(bookingsProvider);
                        },
                        child: Text(t('common.cancel')),
                      ),
                    ]),
                  ),
                ),
              SectionTitle(t('business.title'), trailing: const DemoBadge()),
              AppCard(
                child: Column(children: [
                  _Line(t('business.count'), '${booked.length}'),
                  _Line(t('business.turnover'), som(totals.total)),
                  _Line(t('pkg.commission'), som(totals.commission)),
                  _Line(t('pkg.providers'), som(totals.providers)),
                  if (totals.ownSales > 0)
                    _Line(t('pkg.own'), som(totals.ownSales)),
                ]),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}
