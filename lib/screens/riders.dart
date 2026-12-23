import 'package:flutter/material.dart';
import '../data.dart';
import '../shared.dart';
import 'deliveries.dart';

/// Independent riders need the KIVO Rider app, so there are none to show yet.
class FindRiderScreen extends StatelessWidget {
  const FindRiderScreen({super.key});

  @override
  Widget build(BuildContext context) => const KivoPage(
        title: 'Find a Rider',
        children: [
          EmptyState(
              Icons.person_search_rounded,
              'No independent riders yet.\n'
              'They will appear here once riders can register on KIVO Rider.'),
        ],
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
              const EmptyState(Icons.groups_rounded, 'You have not added any riders yet.'),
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
