import 'package:flutter/material.dart';
import '../data.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';
import 'deliveries.dart';
import 'onboarding.dart';
import 'riders.dart';
import 'verification.dart';

Future<void> signOut(BuildContext context) async {
  try {
    await db.auth.signOut();
  } catch (e) {
    if (context.mounted) toast(context, errorText(e));
    return;
  }
  store.clear();
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const WelcomeScreen()),
    (route) => false,
  );
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final business = store.business;
          if (business == null) return const SizedBox.shrink();
          Widget item(IconData icon, String title, Widget screen) =>
              KivoTile(icon: icon, title: title, onTap: () => push<void>(context, screen));
          final free = business.trialEndsAt.isAfter(DateTime.now());
          return KivoPage(
            title: 'My Business',
            children: [
              KivoTile(
                  icon: Icons.storefront_rounded,
                  title: business.name,
                  subtitle: free
                      ? 'Free until ${shortDate(business.trialEndsAt)}'
                      : 'Free period ended'),
              item(Icons.badge_outlined, 'Business Details', const VerificationScreen()),
              item(Icons.groups_rounded, 'Rider Management', const MyRidersScreen()),
              item(Icons.account_balance_wallet_outlined, 'Payments', const PaymentsScreen()),
              item(Icons.notifications_none_rounded, 'Notifications', const NotificationsScreen()),
              item(Icons.gavel_rounded, 'Disputes', const DisputesScreen()),
              item(Icons.help_outline_rounded, 'Help & Support', const HelpScreen()),
              KivoTile(
                  icon: Icons.logout_rounded, title: 'Log Out', onTap: () => signOut(context)),
            ],
          );
        },
      );
}

class PaymentsScreen extends StatelessWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final charged = store.deliveries.where((d) => d.fee > 0).toList();
          final due = charged
              .where((d) => !d.paid && d.status != DeliveryStatus.cancelled)
              .fold<int>(0, (sum, d) => sum + d.fee);
          return KivoPage(
            title: 'Payments',
            children: [
              Row(children: [StatBox(naira(due), 'Owed to independent riders')]),
              const SectionTitle('Transaction History'),
              if (charged.isEmpty)
                const EmptyState(Icons.payments_outlined, 'No payments yet.'),
              for (final d in charged)
                KivoTile(
                  icon: Icons.payments_rounded,
                  title: '${d.code} · ${naira(d.fee)}',
                  subtitle: d.paid ? 'Paid' : 'Not paid',
                  subtitleColor: d.paid ? KivoColors.green : KivoColors.orange,
                  onTap: () => push<void>(context, DeliveryDetailsScreen(deliveryId: d.id)),
                ),
            ],
          );
        },
      );
}

class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final now = DateTime.now();
          const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
          final week = [
            for (var back = 6; back >= 0; back--)
              DateTime(now.year, now.month, now.day - back),
          ];
          final counts = [
            for (final day in week)
              store.deliveries
                  .where((d) =>
                      d.createdAt.year == day.year &&
                      d.createdAt.month == day.month &&
                      d.createdAt.day == day.day)
                  .length,
          ];
          final top = counts.fold<int>(1, (a, b) => a > b ? a : b);
          final delivered = store.count(DeliveryStatus.delivered);
          final finished = delivered + store.count(DeliveryStatus.cancelled);
          final spent = store.deliveries
              .where((d) => d.paid)
              .fold<int>(0, (sum, d) => sum + d.fee);
          return KivoPage(
            title: 'Analytics',
            children: [
              const SectionTitle('Deliveries created in the last 7 days'),
              KivoCard(
                child: SizedBox(
                  height: 160,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text('${counts[i]}', style: const TextStyle(fontSize: 11)),
                              Container(
                                height: 4 + 90 * counts[i] / top,
                                margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                decoration: BoxDecoration(
                                    color: KivoColors.purple,
                                    borderRadius: BorderRadius.circular(6)),
                              ),
                              Text(names[week[i].weekday - 1],
                                  style: const TextStyle(fontSize: 11)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                StatBox(finished == 0 ? '—' : '${(100 * delivered / finished).round()}%',
                    'Success Rate'),
                const SizedBox(width: 8),
                StatBox('$delivered', 'Delivered'),
                const SizedBox(width: 8),
                StatBox(naira(spent), 'Total Paid'),
              ]),
              const SectionTitle('By status'),
              for (final s in DeliveryStatus.values)
                KivoTile(
                  icon: Icons.summarize_outlined,
                  title: s.label,
                  trailing: Text('${store.count(s)}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ),
            ],
          );
        },
      );
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => const KivoPage(
        title: 'Notifications',
        children: [EmptyState(Icons.notifications_none_rounded, 'No notifications yet.')],
      );
}

class DisputesScreen extends StatelessWidget {
  const DisputesScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => KivoPage(
          title: 'Disputes',
          children: [
            if (store.disputes.isEmpty)
              const EmptyState(Icons.gavel_rounded, 'No disputes reported.'),
            for (final p in store.disputes)
              KivoTile(
                icon: Icons.gavel_rounded,
                title: store.deliveryById(p.deliveryId)?.code ?? 'General',
                subtitle: p.description,
              ),
            FilledButton(
              onPressed: () => push<void>(context, const DisputeScreen()),
              child: const Text('Report a problem'),
            ),
          ],
        ),
      );
}

class DisputeScreen extends StatefulWidget {
  const DisputeScreen({super.key, this.deliveryId});

  final String? deliveryId;

  @override
  State<DisputeScreen> createState() => _DisputeScreenState();
}

class _DisputeScreenState extends State<DisputeScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_text.text.trim().isEmpty) {
      toast(context, 'Describe the problem first');
      return;
    }
    await store.addDispute(widget.deliveryId, _text.text.trim());
    if (!mounted) return;
    toast(context, 'Problem recorded');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => KivoPage(
        title: 'Report a problem',
        children: [
          Text('Delivery: ${store.deliveryById(widget.deliveryId)?.code ?? 'General'}'),
          const SizedBox(height: 12),
          TextField(
              controller: _text,
              maxLines: 5,
              decoration: const InputDecoration(hintText: 'What happened?')),
          const SizedBox(height: 16),
          BusyButton(label: 'Submit', onPressed: _submit),
        ],
      );
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) => const KivoPage(
        title: 'Help & Support',
        children: [
          ExpansionTile(title: Text('How do I create a delivery?'), children: [
            Padding(padding: EdgeInsets.all(16), child: Text('Tap Create Delivery on the home screen.')),
          ]),
          ExpansionTile(title: Text('How do I add my riders?'), children: [
            Padding(padding: EdgeInsets.all(16), child: Text('Open Manage My Riders, then Add Rider.')),
          ]),
          ExpansionTile(title: Text('What does it cost?'), children: [
            Padding(padding: EdgeInsets.all(16), child: Text('KIVO is free for 30 days from sign-up.')),
          ]),
        ],
      );
}
