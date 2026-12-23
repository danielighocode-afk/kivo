import 'package:flutter/material.dart';
import '../data.dart';
import '../maps.dart';
import '../shared.dart';
import '../theme.dart';
import 'deliveries.dart';

/// Bolt-style map of nearby riders. Riders appear once KIVO Rider sends locations.
class FindRiderScreen extends StatelessWidget {
  const FindRiderScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(
          children: [
            LiveMap(centre: store.business?.point, bottomPadding: 190),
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
                            const Text('No riders online yet',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                            Text(
                                'Nearby riders will show on this map once the KIVO Rider '
                                'app is ready.',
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
            if (store.riders.isEmpty)
              const EmptyState('You have not added any riders yet.'),
            for (final r in store.riders)
              KivoTile(
                leading: Avatar(r.name),
                title: r.name,
                subtitle: r.phone,
                trailing: IconButton(
                  tooltip: 'Call ${r.name}',
                  icon: const Icon(Icons.call_outlined),
                  onPressed: () => callNumber(context, r.phone),
                ),
              ),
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
