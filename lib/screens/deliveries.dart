import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../charts.dart';
import '../chat.dart';
import '../data.dart';
import '../motion.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';
import 'create_delivery.dart';
import 'tracking.dart';

/// Opens the phone's dialler with the number filled in.
/// Opens the phone's messaging app with the text already typed.
Future<void> sendText(BuildContext context, String phone, String message) async {
  final ok = await launchUrl(Uri(
      scheme: 'sms',
      path: phone.replaceAll(' ', ''),
      query: 'body=${Uri.encodeComponent(message)}'));
  if (!ok && context.mounted) toast(context, 'Could not open messages');
}

Future<void> callNumber(BuildContext context, String phone) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')));
  if (!ok && context.mounted) toast(context, 'Could not open the phone app');
}

void openDelivery(BuildContext context, Delivery d) =>
    push<void>(context, TrackingScreen(deliveryId: d.id));

/// Created, picked up, delivered: the three steps the database records.
class DeliveryProgress extends StatelessWidget {
  const DeliveryProgress(this.status, {super.key});

  final DeliveryStatus status;

  @override
  Widget build(BuildContext context) {
    final step = switch (status) {
      DeliveryStatus.pending || DeliveryStatus.cancelled => 0,
      DeliveryStatus.inTransit || DeliveryStatus.delayed => 1,
      DeliveryStatus.delivered => 2,
    };
    final off = KivoColors.line;
    final labels = ['Created', 'Picked up', 'Delivered'];
    return Column(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: step / 2),
          duration: const Duration(milliseconds: 900),
          curve: Curves.easeInOutCubic,
          builder: (context, value, _) => Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0)
                  Expanded(
                    child: LinearProgressIndicator(
                      value: (value * 2 - (i - 1)).clamp(0.0, 1.0),
                      minHeight: 4,
                      color: KivoColors.orange,
                      backgroundColor: off,
                    ),
                  ),
                CircleAvatar(
                  radius: 11,
                  backgroundColor: i <= step ? KivoColors.orange : off,
                  child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final label in labels)
              Text(label,
                  style: TextStyle(
                      fontSize: 11, color: KivoColors.muted)),
          ],
        ),
      ],
    );
  }
}

class DeliveryTile extends StatelessWidget {
  const DeliveryTile(this.delivery, {super.key});

  final Delivery delivery;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Pressable(
          onTap: () => openDelivery(context, delivery),
          child: KivoCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                      color: KivoColors.lavender, borderRadius: BorderRadius.circular(18)),
                  child: Image.asset('assets/images/box.png'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(delivery.code, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('${delivery.recipient} · ${delivery.address}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: KivoColors.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                UnreadBadge(delivery.id),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                      color: delivery.status.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(delivery.status.icon, size: 14, color: delivery.status.color),
                    const SizedBox(width: 4),
                    Text(delivery.status.label,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: delivery.status.color)),
                  ]),
                ),
              ],
            ),
          ),
        ),
      );
}

class AllDeliveriesScreen extends StatefulWidget {
  const AllDeliveriesScreen({super.key});

  @override
  State<AllDeliveriesScreen> createState() => _AllDeliveriesScreenState();
}

class _AllDeliveriesScreenState extends State<AllDeliveriesScreen> {
  String _filter = 'All';
  String _query = '';
  DeliveryStatus? _status;
  String _period = 'Month';

  /// Day is today; Week and Month are the last 7 and 30 days.
  bool _inPeriod(Delivery d) {
    final now = DateTime.now();
    final days = switch (_period) { 'Day' => 1, 'Week' => 7, _ => 30 };
    return !d.createdAt.isBefore(DateTime(now.year, now.month, now.day - days + 1));
  }

  Widget _pills(List<String> names, String chosen, ValueChanged<String> onPick) => Row(
        children: [
          for (final (i, name) in names.indexed) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => onPick(name),
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: chosen == name ? KivoColors.purple : KivoColors.lavender,
                      borderRadius: BorderRadius.circular(14)),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(name,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: chosen == name ? Colors.white : KivoColors.text)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      );

  bool _matches(Delivery d) {
    final inFilter = switch (_filter) {
      'Active' => d.status.isActive,
      'Completed' => d.status == DeliveryStatus.delivered,
      'Cancelled' => d.status == DeliveryStatus.cancelled,
      _ => true,
    };
    return inFilter &&
        (_status == null || d.status == _status) &&
        '${d.code} ${d.recipient}'.toLowerCase().contains(_query.toLowerCase());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final recent = store.deliveries.where(_inPeriod).toList();
          final list = recent.where(_matches).toList();
          return KivoPage(
            title: 'All Deliveries',
            actions: [
              IconButton(
                tooltip: 'Create delivery',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => startDelivery(context),
              ),
            ],
            children: [
              TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                    hintText: 'Search deliveries...', prefixIcon: Icon(Icons.search_rounded)),
              ),
              const SizedBox(height: 12),
              _pills(['Day', 'Week', 'Month'], _period, (p) => setState(() => _period = p)),
              const SizedBox(height: 12),
              StatusDonut(
                counts: {
                  for (final s in DeliveryStatus.values)
                    s: recent.where((d) => d.status == s).length
                },
                selected: _status,
                onSelect: (s) => setState(() {
                  _status = _status == s ? null : s;
                  _filter = 'All';
                }),
              ),
              const SizedBox(height: 12),
              _pills(
                  ['All', 'Active', 'Completed', 'Cancelled'],
                  _filter,
                  (f) => setState(() {
                        _filter = f;
                        _status = null;
                      })),
              const SizedBox(height: 12),
              if (list.isEmpty) const EmptyState('No deliveries here yet.'),
              for (final (i, d) in list.indexed)
                Appear(key: ValueKey('$_filter-$_status-${d.id}'), order: i, child: DeliveryTile(d)),
            ],
          );
        },
      );
}
