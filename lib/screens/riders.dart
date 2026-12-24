import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data.dart';
import '../shared.dart';
import '../theme.dart';
import 'deliveries.dart';

export 'riders_find.dart';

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
