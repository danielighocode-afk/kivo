import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import '../data.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';
import 'tracking.dart';
import 'new_delivery.dart';
import 'picker.dart';
import 'riders.dart';
import 'verification.dart';

/// Starts a new delivery at the route screen, asking for the pickup address first if it is missing.
void startDelivery(BuildContext context) {
  if (store.business?.address == null) {
    toast(context, 'Add your business address first');
    push<void>(context, const VerificationScreen());
  } else {
    push<void>(context, const NewDeliveryScreen());
  }
}

class CreateDeliveryScreen extends StatefulWidget {
  const CreateDeliveryScreen(
      {super.key,
      this.forRider = false,
      this.from,
      this.to,
      this.pickupAddress,
      this.dropoffAddress});

  /// Already chosen on the route screen.
  final LatLng? from;
  final LatLng? to;
  final String? pickupAddress;
  final String? dropoffAddress;

  /// True when a rider is already chosen: saves and hands the delivery back.
  final bool forRider;

  @override
  State<CreateDeliveryScreen> createState() => _CreateDeliveryScreenState();
}

class _CreateDeliveryScreenState extends State<CreateDeliveryScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  late final _address = TextEditingController(text: widget.dropoffAddress);
  final _fee = TextEditingController();
  String _preference = 'Fastest Delivery';
  bool _open = false;
  late LatLng? _from = widget.from ?? store.business?.point;
  late LatLng? _to = widget.to;
  late final String? _pickup = widget.pickupAddress ?? store.business?.address;

  Future<void> _pickFrom() async {
    final point = await pickLocation(context,
        title: 'Where is the pickup?', start: _from, query: _pickup ?? '');
    if (point == null || !mounted) return;
    setState(() => _from = point);
    if (store.business?.point == null && _pickup == store.business?.address) {
      try {
        await store.saveBusinessPoint(point);
      } catch (e) {
        if (mounted) toast(context, errorText(e));
      }
    }
  }

  Future<void> _pickTo() async {
    final point = await pickLocation(context,
        title: 'Where is the drop-off?', start: _to ?? _from, query: _address.text);
    if (point != null && mounted) setState(() => _to = point);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _fee.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (!_form.currentState!.validate()) return;
    if (_from == null || _to == null) {
      toast(context, 'Set both the pickup and drop-off pins on the map');
      return;
    }
    final delivery = await store.create(
      from: _from!,
      to: _to!,
      recipient: _name.text.trim(),
      phone: _phone.text.trim(),
      pickup: _pickup!,
      address: _address.text.trim(),
      preference: _preference,
      openToAll: !widget.forRider && _open,
      fee: int.parse(_fee.text),
    );
    if (!mounted) return;
    if (widget.forRider) {
      Navigator.of(context).pop(delivery);
      return;
    }
    // Back from tracking should not return to the finished route screen.
    if (widget.from != null) {
      Navigator.of(context).removeRouteBelow(ModalRoute.of(context)!);
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => TrackingScreen(deliveryId: delivery.id),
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
            title: _pickup == store.business?.address ? store.business?.name ?? '' : 'Pickup',
            subtitle: _pickup),
        KivoTile(
          icon: _from == null ? Icons.add_location_alt_rounded : Icons.check_circle_rounded,
          title: _from == null ? 'Set pickup pin on map' : 'Pickup pin set',
          onTap: _pickFrom,
        ),
        const SectionTitle('Recipient Details'),
        Form(
          key: _form,
          child: Column(
            children: [
              _field(_name, 'Recipient name'),
              _field(_phone, 'Recipient phone', TextInputType.phone),
              _field(_address, 'Delivery address'),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextFormField(
                  controller: _fee,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(7),
                  ],
                  validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0
                      ? null
                      : 'Enter the delivery price',
                  decoration: const InputDecoration(
                      hintText: 'Delivery price for the rider', prefixText: '₦ '),
                ),
              ),
            ],
          ),
        ),
        KivoTile(
          icon: _to == null ? Icons.add_location_alt_rounded : Icons.check_circle_rounded,
          title: _to == null ? 'Set drop-off pin on map' : 'Drop-off pin set',
          onTap: _pickTo,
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
        const SizedBox(height: 12),
        if (!widget.forRider) KivoCard(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: SwitchListTile(
            title: const Text('Open to independent riders',
                style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Verified riders who are online can accept it'),
            value: _open,
            onChanged: (v) => setState(() => _open = v),
          ),
        ),
        const SizedBox(height: 24),
        BusyButton(
            label: widget.forRider ? 'Send Request' : 'Create Delivery', onPressed: _create),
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
            if (store.myRiders.isEmpty)
              const EmptyState('You have not added any riders yet.'),
            for (final r in store.myRiders)
              KivoTile(
                leading: Avatar(r.name),
                title: r.name,
                subtitle: r.usesApp ? '${r.phone} · On KIVO Rider' : r.phone,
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
