import 'package:flutter/material.dart';
import '../data.dart';
import '../google.dart';
import '../shared.dart';
import '../theme.dart';
import '../widgets.dart';
import 'onboarding.dart';

String? _required(String? v) =>
    (v == null || v.trim().isEmpty) ? 'This field is required' : null;

String? _email(String? v) =>
    RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email';

String? _phone(String? v) {
  final digits = (v ?? '').replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^(\+234|0)\d{10}$').hasMatch(digits)
      ? null
      : 'Enter a valid number, e.g. 0703 123 4567';
}

String? _password(String? v) =>
    (v ?? '').length < 8 ? 'Use at least 8 characters' : null;

void _openHome(BuildContext context) => Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => businessGate()),
      (route) => false,
    );

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _business = TextEditingController();
  final _emailText = TextEditingController();
  final _phoneText = TextEditingController();
  final _passwordText = TextEditingController();
  String? _type;

  @override
  void dispose() {
    _business.dispose();
    _emailText.dispose();
    _phoneText.dispose();
    _passwordText.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final result = await db.auth.signUp(
      email: _emailText.text.trim(),
      password: _passwordText.text,
      data: {
        'business_name': _business.text.trim(),
        'business_type': _type,
        'phone': _phoneText.text.trim(),
      },
    );
    if (!mounted) return;
    if (result.session == null) {
      // Email confirmation is switched on in Supabase.
      toast(context, 'Check your email to confirm your account, then sign in.');
      Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => const SignInScreen()));
    } else {
      _openHome(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Create your business account',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('Free for your first 30 days.',
                    style: TextStyle(color: KivoColors.muted)),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _business,
                  validator: _required,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(hintText: 'Business name'),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  hint: const Text('Business type'),
                  items: [
                    for (final t in ['Restaurant', 'Supermarket', 'Pharmacy', 'Online vendor', 'Other'])
                      DropdownMenuItem(value: t, child: Text(t)),
                  ],
                  onChanged: (v) => _type = v,
                  validator: (_) => _type == null ? 'Choose a business type' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _emailText,
                  validator: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(hintText: 'Email'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phoneText,
                  validator: _phone,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(hintText: 'Phone number'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordText,
                  validator: _password,
                  obscureText: true,
                  decoration: const InputDecoration(hintText: 'Password'),
                ),
                const SizedBox(height: 24),
                BusyButton(label: 'Create Account', onPressed: _submit),
                const GoogleButton(
                    redirect: 'com.kivo.business://login-callback', next: businessGate),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _emailText = TextEditingController();
  final _passwordText = TextEditingController();
  bool _hidden = true;

  @override
  void dispose() {
    _emailText.dispose();
    _passwordText.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await db.auth.signInWithPassword(
        email: _emailText.text.trim(), password: _passwordText.text);
    if (mounted) _openHome(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(alignment: Alignment.centerLeft, child: KivoLogo()),
                const SizedBox(height: 28),
                const Text('Welcome back',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _emailText,
                  validator: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(hintText: 'Email'),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _passwordText,
                  validator: _password,
                  obscureText: _hidden,
                  decoration: InputDecoration(
                    hintText: 'Password',
                    suffixIcon: IconButton(
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                      icon: Icon(_hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                BusyButton(label: 'Sign In', onPressed: _submit),
                const GoogleButton(
                    redirect: 'com.kivo.business://login-callback', next: businessGate),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
