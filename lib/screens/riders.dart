import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data.dart';
import '../maps.dart';
import '../shared.dart';
import '../theme.dart';
import 'deliveries.dart';

/// Bolt-style map of riders who are online, refreshed every 10 seconds.
class FindRiderScreen extends StatefulWidget {
  const FindRiderScreen({super.key});

  @override
  State<FindRiderScreen> createState() => _FindRiderScreenState();
}

class _FindRiderScreenState extends State<FindRiderScreen> {
  List<RiderSpot> _spots = [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final spots = await store.nearbyRiders();
      if (mounted) setState(() => _spots = spots);
    } catch (_) {
      // Keep the last known positions; the next tick tries again.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(
          children: [
            LiveMap(
              centre: store.business?.point,
              bottomPadding: 190,
              riders: [for (final s in _spots) MapRider(s.point)],
            ),
            const SafeArea(
              child: Padding(padding: EdgeInsets.all(12), child: RoundBackButton()),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: KivoColors.card,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Image.asset('assets/images/rider.png', height: 110),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                _spots.isEmpty
                                    ? 'No riders online yet'
                                    : '${_spots.length} '
                                        '${_spots.length == 1 ? 'rider' : 'riders'} online',
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w800)),
                            Text(
                                _spots.isEmpty
                                    ? 'Your riders and verified riders nearby show here.'
                                    : 'To reach independent riders, open a delivery to them.',
                                style: TextStyle(color: KivoColors.muted)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
}

class MyRidersScreen extends StatelessWidget {
  const MyRidersScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => KivoPage(
          title: 'My Riders',
          children: [
            if (store.myRiders.isEmpty)
              const EmptyState('You have not added any riders yet.'),
            for (final r in store.myRiders) ...[
              KivoTile(
                leading: Avatar(r.name),
                title: r.name,
                subtitle: r.usesApp ? '${r.phone} · On KIVO Rider' : r.phone,
                trailing: IconButton(
                  tooltip: 'Call ${r.name}',
                  icon: const Icon(Icons.call_outlined),
                  onPressed: () => callNumber(context, r.phone),
                ),
              ),
              if (!r.usesApp && r.inviteCode != null) _InviteCard(r),
            ],
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => push<void>(context, const AddRiderScreen()),
              child: const Text('Add Rider'),
            ),
          ],
        ),
      );
}

class AddRiderScreen extends StatefulWidget {
  const AddRiderScreen({super.key});

  @override
  State<AddRiderScreen> createState() => _AddRiderScreenState();
}

class _AddRiderScreenState extends State<AddRiderScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'This field is required' : null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await store.addRider(_name.text.trim(), _phone.text.trim());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => KivoPage(
        title: 'Add Rider',
        children: [
          Form(
            key: _form,
            child: Column(children: [
              TextFormField(
                  controller: _name,
                  validator: _required,
                  decoration: const InputDecoration(hintText: 'Rider name')),
              const SizedBox(height: 12),
              TextFormField(
                  controller: _phone,
                  validator: _required,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(hintText: 'Phone number')),
            ]),
          ),
          const SizedBox(height: 20),
          BusyButton(label: 'Save Rider', onPressed: _save),
        ],
      );
}

/// The code a rider types in KIVO Rider to join this business.
class _InviteCard extends StatelessWidget {
  const _InviteCard(this.rider);

  final Rider rider;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        decoration: BoxDecoration(
            color: KivoColors.lavender, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(
            child: Text('Invite code: ${rider.inviteCode}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          IconButton(
            tooltip: 'Copy code',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: rider.inviteCode!));
              if (context.mounted) toast(context, 'Code copied');
            },
          ),
          IconButton(
            tooltip: 'Text it to ${rider.name}',
            icon: const Icon(Icons.sms_rounded),
            onPressed: () => sendText(
                context,
                rider.phone,
                'Join ${store.business?.name ?? 'us'} on KIVO Rider. In Profile > Settings, '
                    'enter invite code ${rider.inviteCode}'),
          ),
        ]),
      );
}
