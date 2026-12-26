import 'package:flutter/material.dart';
import '../charts.dart';
import '../banner.dart';
import '../data.dart';
import '../motion.dart';
import '../photo.dart';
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
              KivoTile(
                  leading: _IconTile(icon),
                  title: title,
                  trailing: Icon(Icons.chevron_right_rounded, color: KivoColors.text),
                  onTap: () => push<void>(context, screen));
          final free = business.trialEndsAt.isAfter(DateTime.now());
          final total = store.deliveries.length;
          final delivered = store.count(DeliveryStatus.delivered);
          final active = store.deliveries.where((d) => d.status.isActive).length;
          final assigned = store.deliveries.where((d) => d.riderId != null).length;
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              SizedBox(
                height: 250,
                child: Stack(
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: 196,
                      child: const ProfileBanner(),
                    ),
                    Positioned(
                      top: 8,
                      left: 12,
                      child: SafeArea(
                        child: IconButton.filled(
                          tooltip: 'Change banner',
                          style: IconButton.styleFrom(
                              backgroundColor: KivoColors.card,
                              foregroundColor: KivoColors.purple),
                          onPressed: () => chooseBanner(context),
                          icon: const Icon(Icons.wallpaper_rounded),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 8,
                      right: 12,
                      child: SafeArea(
                        child: IconButton.filled(
                          tooltip: 'Settings',
                          style: IconButton.styleFrom(
                              backgroundColor: KivoColors.card,
                              foregroundColor: KivoColors.purple),
                          onPressed: () => push<void>(context, const SettingsScreen()),
                          icon: const Icon(Icons.settings_outlined),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Appear(
                        child: Pressable(
                          onTap: () => pickAndUpload(context, 'photo'),
                          child: Stack(children: [
                            CircleAvatar(
                              radius: 56,
                              backgroundColor: KivoColors.card,
                              child: const BusinessAvatar(radius: 50),
                            ),
                            const Positioned(
                              right: 0,
                              bottom: 4,
                              child: CircleAvatar(
                                radius: 16,
                                backgroundColor: KivoColors.purple,
                                child: Icon(Icons.photo_camera_rounded,
                                    size: 17, color: Colors.white),
                              ),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(business.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        _Badge(
                            free
                                ? 'Free until ${shortDate(business.trialEndsAt)}'
                                : 'Free period ended',
                            const Color(0xFFFDE68A),
                            const Color(0xFF7C4A03),
                            icon: Icons.workspace_premium_rounded),
                        _Badge(
                            switch (business.verification) {
                              'verified' => 'Verified',
                              'pending' => 'Waiting for approval',
                              'rejected' => 'Rejected',
                              _ => 'Not verified',
                            },
                            KivoColors.lavender,
                            KivoColors.text),
                      ],
                    ),
                    const SectionTitle('My Riders'),
                    SizedBox(
                      height: 96,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final r in store.myRiders)
                            _RiderChip(r.name,
                                onTap: () => push<void>(context, const MyRidersScreen())),
                          _RiderChip('Add',
                              icon: Icons.add_rounded,
                              onTap: () => push<void>(context, const AddRiderScreen())),
                        ],
                      ),
                    ),
                    const SectionTitle('My Progress'),
                    Appear(
                      order: 2,
                      child: Row(
                        children: [
                          _Ring('Delivered', delivered, total, KivoColors.purple),
                          _Ring('Assigned', assigned, total, KivoColors.orange),
                          _Ring('Active', active, total, KivoColors.green),
                        ],
                      ),
                    ),
                    const SectionTitle('Account'),
                    item(Icons.business_center_rounded, 'Business Information',
                        const VerificationScreen()),
                    item(Icons.groups_rounded, 'Rider Management', const MyRidersScreen()),
                    item(Icons.account_balance_wallet_rounded, 'Wallet & Payments',
                        const PaymentsScreen()),
                    item(Icons.notifications_rounded, 'Notifications',
                        const NotificationsScreen()),
                    item(Icons.gavel_rounded, 'Disputes', const DisputesScreen()),
                    item(Icons.help_rounded, 'Help & Support', const HelpScreen()),
                    item(Icons.settings_rounded, 'Settings', const SettingsScreen()),
                    KivoTile(
                        leading: const _IconTile(Icons.logout_rounded),
                        title: 'Log Out',
                        trailing: Icon(Icons.chevron_right_rounded, color: KivoColors.text),
                        onTap: () => signOut(context)),
                    KivoCard(
                      color: KivoColors.lavender,
                      onTap: () => push<void>(context, const HelpScreen()),
                      child: Row(children: [
                        Icon(Icons.headset_mic_rounded, size: 36, color: KivoColors.text),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text('Need help?\nSee answers in Help & Support',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.background, this.foreground, {this.icon});

  final IconData? icon;

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration:
            BoxDecoration(color: background, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: foreground), const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: foreground, fontSize: 12)),
        ]),
      );
}

class _RiderChip extends StatelessWidget {
  const _RiderChip(this.name, {required this.onTap, this.icon});

  final String name;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: SizedBox(
          width: 76,
          child: Column(
            children: [
              icon == null
                  ? Avatar(name, radius: 30)
                  : CircleAvatar(
                      radius: 30,
                      backgroundColor: KivoColors.purple,
                      child: Icon(icon, color: Colors.white)),
              const SizedBox(height: 6),
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
      );
}

/// Share of all deliveries, drawn as a ring that fills up.
class _Ring extends StatelessWidget {
  const _Ring(this.label, this.part, this.total, this.color);

  final String label;
  final int part;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          children: [
            Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: total == 0 ? 0.0 : part / total),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => SizedBox.square(
                dimension: 82,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: value,
                      strokeWidth: 8,
                      strokeCap: StrokeCap.round,
                      color: color,
                      backgroundColor: KivoColors.line,
                    ),
                    Center(
                      child: Text('${(value * 100).round()}%',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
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
              Row(children: [StatBox('', 'Owed to independent riders', money: due)]),
              const SectionTitle('Transaction History'),
              if (charged.isEmpty)
                const EmptyState('No payments yet.'),
              for (final d in charged)
                KivoTile(
                  icon: Icons.payments_rounded,
                  title: '${d.code} · ${naira(d.fee)}',
                  subtitle: d.paid ? 'Paid' : 'Not paid',
                  subtitleColor: d.paid ? KivoColors.green : KivoColors.orange,
                  onTap: () => openDelivery(context, d),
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
                child: DeliveryLineChart(
                  values: counts,
                  labels: [for (final day in week) names[day.weekday - 1]],
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                StatBox(finished == 0 ? '—' : '${(100 * delivered / finished).round()}%',
                    'Success Rate'),
                const SizedBox(width: 8),
                StatBox('$delivered', 'Delivered'),
                const SizedBox(width: 8),
                StatBox('', 'Total Paid', money: spent),
              ]),
              const SectionTitle('By status'),
              for (final s in DeliveryStatus.values)
                KivoTile(
                  leading: CircleAvatar(
                    backgroundColor: s.color.withValues(alpha: 0.12),
                    child: Icon(s.icon, color: s.color),
                  ),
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
        children: [EmptyState('No notifications yet.')],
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
              const EmptyState('No disputes reported.'),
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

class _IconTile extends StatelessWidget {
  const _IconTile(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 40, height: 40, child: Icon(icon, color: KivoColors.text));
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) => KivoPage(
        title: 'Settings',
        children: [
          const SectionTitle('Appearance'),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: themeMode,
            builder: (context, mode, _) => SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Phone')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {mode},
              onSelectionChanged: (choice) => saveThemeMode(choice.first),
            ),
          ),
        ],
      );
}
