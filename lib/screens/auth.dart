import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data.dart';
import '../google.dart';
import '../shared.dart';
import '../signup_ui.dart';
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
  final _business = TextEditingController();
  final _emailText = TextEditingController();
  final _phoneText = TextEditingController();
  final _passwordText = TextEditingController();
  final _address = TextEditingController();
  String? _type;

  @override
  void dispose() {
    _business.dispose();
    _emailText.dispose();
    _phoneText.dispose();
    _passwordText.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = nigerianPhone(_phoneText.text);
    final problem = _required(_business.text) != null ||
            _type == null ||
            _required(_address.text) != null
        ? 'Fill every box'
        : _email(_emailText.text) ??
            (phone == null ? 'Enter a valid phone number' : _password(_passwordText.text));
    if (problem != null) {
      toast(context, problem);
      return;
    }
    final AuthResponse result;
    try {
      result = await db.auth.signUp(
        email: _emailText.text.trim(),
        password: _passwordText.text,
        data: {
          'business_name': _business.text.trim(),
          'business_type': _type,
          'address': _address.text.trim(),
          'phone': phone,
        },
      );
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
      return;
    } catch (_) {
      if (mounted) toast(context, 'No connection. Try again.');
      return;
    }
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
  Widget build(BuildContext context) => SignUpLayout(
        art: 'assets/images/signup_vendor.png',
        google: const GoogleButton(
            redirect: 'com.kivo.business://login-callback', next: businessGate),
        fields: [
          Field(_business, 'Business Name', Icons.storefront),
          CategoryField(value: _type, onChanged: (v) => _type = v),
          Field(_address, 'Business Address', Icons.location_on),
          Field(_emailText, 'Email Address', Icons.mail,
              type: TextInputType.emailAddress),
          PhoneField(_phoneText),
          PasswordField(_passwordText),
        ],
        onSubmit: _submit,
        onSwitch: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const SignInScreen())),
      );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _emailText = TextEditingController();
  final _passwordText = TextEditingController();

  @override
  void dispose() {
    _emailText.dispose();
    _passwordText.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final problem = _email(_emailText.text) ?? _password(_passwordText.text);
    if (problem != null) {
      toast(context, problem);
      return;
    }
    try {
      await db.auth.signInWithPassword(
          email: _emailText.text.trim(), password: _passwordText.text);
      if (mounted) _openHome(context);
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'No connection. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) => SignUpLayout(
        signIn: true,
        art: 'assets/images/signup_vendor.png',
        google: const GoogleButton(
            redirect: 'com.kivo.business://login-callback', next: businessGate),
        fields: [
          Field(_emailText, 'Email Address', Icons.mail,
              type: TextInputType.emailAddress),
          PasswordField(_passwordText, hint: 'Password'),
        ],
        onSubmit: _submit,
        onSwitch: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => const RegisterScreen())),
      );
}
