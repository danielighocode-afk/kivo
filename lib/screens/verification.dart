import 'package:flutter/material.dart';
import '../data.dart';
import '../photo.dart';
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
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await store.saveVerification(_address.text.trim(), _cac.text.trim());
    await store.submitForApproval();
    if (mounted) toast(context, 'Sent for approval');
  }

  Widget _document(String name, String title, bool locked) {
    final done = store.files.contains(name);
    return KivoTile(
      icon: done ? Icons.check_circle_rounded : Icons.upload_file_rounded,
      title: title,
      subtitle: done
          ? 'Uploaded'
          : locked
              ? 'Not uploaded'
              : 'Tap to upload a clear photo',
      onTap: locked ? null : () => pickAndUpload(context, name),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final business = store.business;
          final status = business?.verification ?? 'unverified';
          final locked = status == 'pending' || status == 'verified';
          final (icon, color, text) = switch (status) {
            'verified' => (Icons.verified_rounded, KivoColors.green, 'Your business is verified.'),
            'pending' => (
                Icons.hourglass_top_rounded,
                KivoColors.orange,
                'Your documents are waiting for approval.'
              ),
            'rejected' => (
                Icons.error_rounded,
                KivoColors.red,
                'Not approved: ${business?.note ?? 'check your documents'}. Upload again.'
              ),
            _ => (
                Icons.verified_user_rounded,
                KivoColors.purple,
                'Add your address and documents to get verified.'
              ),
          };
          return KivoPage(
            title: 'Business Details',
            children: [
              Icon(icon, size: 72, color: color),
              const SizedBox(height: 16),
              Text(text, textAlign: TextAlign.center, style: TextStyle(color: KivoColors.muted)),
              const SizedBox(height: 24),
              Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _address,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Enter your business address'
                          : null,
                      decoration: const InputDecoration(
                          hintText: 'Business address (your pickup point)'),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _cac,
                      decoration: const InputDecoration(hintText: 'CAC number (optional)'),
                    ),
                    const SizedBox(height: 14),
                    BusyButton(label: 'Save details', onPressed: _save),
                  ],
                ),
              ),
              const SectionTitle('Documents'),
              _document('owner_id', "Owner's ID", locked),
              _document('cac_certificate', 'CAC certificate (optional)', locked),
              if (!locked) ...[
                const SizedBox(height: 8),
                if (store.files.contains('owner_id'))
                  BusyButton(
                      key: const ValueKey('submit'),
                      label: 'Submit for approval',
                      onPressed: _submit)
                else
                  Text("Upload the owner's ID to submit.",
                      textAlign: TextAlign.center, style: TextStyle(color: KivoColors.muted)),
              ],
            ],
          );
        },
      );
}
