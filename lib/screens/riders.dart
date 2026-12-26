import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data.dart';
import '../rating.dart';
import '../rider_picture.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';
import 'deliveries.dart';

export 'riders_find.dart';

class MyRidersScreen extends StatefulWidget {
  const MyRidersScreen({super.key});

  @override
  State<MyRidersScreen> createState() => _MyRidersScreenState();
}

class _MyRidersScreenState extends State<MyRidersScreen> {
  Set<String>? _verified;
  List<Map<String, dynamic>> _invites = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await store.load();
      final verified = await store.verifiedRiders();
      final invites = await store.sentInvites();
      if (mounted) {
        setState(() {
          _verified = verified;
          _invites = invites;
        });
      }
    } catch (_) {
      if (mounted) toast(context, 'Could not refresh your riders.');
    }
  }

  Future<void> _remove(Rider r) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${r.name}?'),
        content: const Text('They will stop receiving your requests as your rider.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await store.removeRider(r.id);
    } catch (_) {
      if (mounted) toast(context, 'Could not remove this rider.');
    }
  }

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
                subtitle: [
                  r.phone,
                  if (_verified != null)
                    _verified!.contains(r.id) ? 'Verified' : 'Not verified',
                ].join(' · '),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Call ${r.name}',
                    icon: Icon(Icons.call_outlined, color: KivoColors.text),
                    onPressed: () => callNumber(context, r.phone),
                  ),
                  IconButton(
                    tooltip: 'Remove ${r.name}',
                    icon: Icon(Icons.person_remove_outlined, color: KivoColors.text),
                    onPressed: () => _remove(r),
                  ),
                ]),
              ),
              if (!r.usesApp && r.inviteCode != null) _InviteCard(r),
            ],
            for (final i in _invites)
              KivoTile(
                leading: Avatar(i['name'] as String),
                title: i['name'] as String,
                subtitle: 'Waiting for them to accept',
                trailing: TextButton(
                  onPressed: () async {
                    await store.cancelInvite(i['user_id'] as String);
                    await _load();
                  },
                  child: const Text('Cancel'),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                await push<void>(context, const AddRiderScreen());
                if (mounted) await _load();
              },
              child: const Text('Add Rider'),
            ),
          ],
        ),
      );
}

/// Three ways in: riders booked before, a rider's KIVO ID, or an invite code.
class AddRiderScreen extends StatefulWidget {
  const AddRiderScreen({super.key});

  @override
  State<AddRiderScreen> createState() => _AddRiderScreenState();
}

class _AddRiderScreenState extends State<AddRiderScreen> {
  final _id = TextEditingController();
  List<RiderCard> _booked = [];
  RiderCard? _found;
  Set<String> _invited = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final booked = await store.bookedRiders();
      final invites = await store.sentInvites();
      if (mounted) {
        setState(() {
          _booked = booked;
          _invited = {for (final i in invites) i['user_id'] as String};
        });
      }
    } catch (_) {
      if (mounted) toast(context, 'Could not load riders. Check your internet.');
    }
  }

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    if (_id.text.trim().isEmpty) return;
    try {
      final found = await store.findRider(_id.text);
      if (!mounted) return;
      setState(() => _found = found.isEmpty ? null : found.first);
      if (found.isEmpty) toast(context, 'No verified rider has that ID.');
    } catch (_) {
      if (mounted) toast(context, 'Could not search. Try again.');
    }
  }

  Future<void> _invite(RiderCard r) async {
    try {
      await store.inviteRider(r.userId);
      if (!mounted) return;
      setState(() => _invited.add(r.userId));
      toast(context, 'Request sent to ${r.name}');
    } catch (_) {
      if (mounted) toast(context, 'Could not send the request.');
    }
  }

  Widget _card(RiderCard r) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: KivoCard(
          child: Row(children: [
            RiderPicture(r, radius: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                      child: Text(r.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800))),
                  const SizedBox(width: 4),
                  const Icon(Icons.verified_rounded, size: 16, color: KivoColors.green),
                ]),
                RatingLine(r.userId),
              ]),
            ),
            if (r.own)
              Text('Added', style: TextStyle(color: KivoColors.muted))
            else if (_invited.contains(r.userId))
              Text('Requested', style: TextStyle(color: KivoColors.muted))
            else
              TextButton(onPressed: () => _invite(r), child: const Text('Add')),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => KivoPage(
        title: 'Add Rider',
        children: [
          const SectionTitle('Find by KIVO ID'),
          TextField(
            controller: _id,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _find(),
            decoration: InputDecoration(
              hintText: 'KVR-XXXXXX',
              suffixIcon: IconButton(
                tooltip: 'Search',
                icon: Icon(Icons.search_rounded, color: KivoColors.text),
                onPressed: _find,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_found != null) _card(_found!),
          const SectionTitle('Riders you have booked'),
          if (_booked.isEmpty)
            Text('Verified riders who complete your deliveries show here.',
                style: TextStyle(color: KivoColors.muted)),
          for (final r in _booked) _card(r),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => push<void>(context, const InviteRiderScreen()),
            child: const Text('Invite with a code'),
          ),
        ],
      );
}

/// Your own rider who has not joined yet: saving them creates their code.
class InviteRiderScreen extends StatefulWidget {
  const InviteRiderScreen({super.key});

  @override
  State<InviteRiderScreen> createState() => _InviteRiderScreenState();
}

class _InviteRiderScreenState extends State<InviteRiderScreen> {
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
    if (mounted) {
      var closed = 0;
      Navigator.popUntil(context, (route) => closed++ == 2);
    }
  }

  @override
  Widget build(BuildContext context) => KivoPage(
        title: 'Invite with a code',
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
            tooltip: 'Make a new code',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () async {
              await store.newInviteCode(rider.id);
              if (context.mounted) toast(context, 'New code made');
            },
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
