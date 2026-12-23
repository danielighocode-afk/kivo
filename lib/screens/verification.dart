import 'package:flutter/material.dart';
import '../data.dart';
import '../shared.dart';
import '../theme.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _form = GlobalKey<FormState>();
  final _address = TextEditingController(text: store.business?.address);
  final _cac = TextEditingController(text: store.business?.cacNumber);

  @override
  void dispose() {
    _address.dispose();
    _cac.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    await store.saveVerification(_address.text.trim(), _cac.text.trim());
    if (!mounted) return;
    toast(context, 'Details saved');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => KivoPage(
        title: 'Business Details',
        children: [
          const Icon(Icons.verified_user_rounded, size: 72, color: KivoColors.purple),
          const SizedBox(height: 16),
          const Text('Your address is used as the pickup point for new deliveries.',
              textAlign: TextAlign.center, style: TextStyle(color: KivoColors.muted)),
          const SizedBox(height: 24),
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _address,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter your business address' : null,
                  decoration: const InputDecoration(hintText: 'Business address'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _cac,
                  decoration: const InputDecoration(hintText: 'CAC number (optional)'),
                ),
                const SizedBox(height: 24),
                BusyButton(label: 'Save', onPressed: _save),
              ],
            ),
          ),
        ],
      );
}
