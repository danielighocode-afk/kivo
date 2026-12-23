import 'package:flutter/material.dart';
import '../data.dart';
import '../shared.dart';
import '../theme.dart';
import 'deliveries.dart';
import 'riders.dart';
import 'verification.dart';

/// Opens Create Delivery, asking for the pickup address first if it is missing.
void startDelivery(BuildContext context) {
  if (store.business?.address == null) {
    toast(context, 'Add your business address first');
    push<void>(context, const VerificationScreen());
  } else {
    push<void>(context, const CreateDeliveryScreen());
  }
}

class CreateDeliveryScreen extends StatefulWidget {
  const CreateDeliveryScreen({super.key});

  @override
  State<CreateDeliveryScreen> createState() => _CreateDeliveryScreenState();
}

class _CreateDeliveryScreenState extends State<CreateDeliveryScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  String _preference = 'Fastest Delivery';

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    final delivery = await store.create(
      recipient: _name.text.trim(),
      phone: _phone.text.trim(),
      pickup: store.business!.address!,
      address: _address.text.trim(),
      preference: _preference,
    );
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => DeliveryDetailsScreen(deliveryId: delivery.id),
    ));
  }

  Widget _field(TextEditingController c, String hint, [TextInputType? type]) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: c,
          keyboardType: type,
          validator: (v) => (v == null || v.trim().isEmpty) ? 'This field is required' : null,
          decoration: InputDecoration(hintText: hint),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return KivoPage(
      title: 'Create Delivery',
      children: [
        const SectionTitle('Pickup Location'),
        KivoTile(
            icon: Icons.location_on_rounded,
            title: store.business?.name ?? '',
            subtitle: store.business?.address),
        const SectionTitle('Recipient Details'),
        Form(
          key: _form,
          child: Column(
            children: [
              _field(_name, 'Recipient name'),
              _field(_phone, 'Recipient phone', TextInputType.phone),
              _field(_address, 'Delivery address'),
            ],
          ),
        ),
        const SectionTitle('Delivery Preferences'),
        Wrap(
          spacing: 8,
          children: [
            for (final p in ['Fastest Delivery', 'Schedule Delivery', 'Special Handling'])
              ChoiceChip(
                label: Text(p),
                selected: _preference == p,
                selectedColor: KivoColors.lavender,
                onSelected: (_) => setState(() => _preference = p),
              ),
          ],
        ),
        const SizedBox(height: 24),
        BusyButton(label: 'Create Delivery', onPressed: _create),
      ],
    );
  }
}

/// Lets the business pick one of its own riders.
void chooseRider(BuildContext context, Delivery delivery) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Assign one of my riders'),
            if (store.riders.isEmpty)
              const EmptyState(Icons.groups_rounded, 'You have not added any riders yet.'),
            for (final r in store.riders)
              KivoTile(
                leading: Avatar(r.name),
                title: r.name,
                subtitle: r.phone,
                onTap: () async {
                  Navigator.pop(sheet);
                  try {
                    await store.assign(delivery, r);
                    if (context.mounted) toast(context, '${r.name} assigned');
                  } catch (e) {
                    if (context.mounted) toast(context, errorText(e));
                  }
                },
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                Navigator.pop(sheet);
                push<void>(context, const AddRiderScreen());
              },
              child: const Text('Add a Rider'),
            ),
          ],
        ),
      ),
    ),
  );
}
