import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

Future<T?> push<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => screen));

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

String errorText(Object e) {
  if (e is AuthException) return e.message;
  if (e is PostgrestException) return e.message;
  return 'Something went wrong. Check your internet connection and try again.';
}

/// A button that shows a spinner while its task runs and reports errors.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed});

  final String label;
  final Future<void> Function() onPressed;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: _busy ? null : _run,
        child: _busy
            ? const SizedBox.square(
                dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : Text(widget.label),
      );
}

/// Standard page: title bar and a padded scrolling list.
class KivoPage extends StatelessWidget {
  const KivoPage({super.key, required this.title, required this.children, this.actions});

  final String title;
  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        body: SafeArea(child: ListView(padding: const EdgeInsets.all(20), children: children)),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Appear(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
          child: Column(
            children: [
              Image.asset('assets/images/empty.png', height: 170),
              const SizedBox(height: 10),
              Text(message,
                  textAlign: TextAlign.center, style: TextStyle(color: KivoColors.muted)),
            ],
          ),
        ),
      );
}

class KivoTile extends StatelessWidget {
  const KivoTile({super.key, this.icon, this.leading, required this.title,
      this.subtitle, this.subtitleColor, this.trailing, this.onTap});

  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: KivoCard(
          padding: const EdgeInsets.all(12),
          onTap: onTap,
          child: Row(
            children: [
              leading ??
                  CircleAvatar(
                    backgroundColor: KivoColors.lavender,
                    child: Icon(icon, color: KivoColors.purple),
                  ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (subtitle != null)
                      Text(subtitle!,
                          style: TextStyle(fontSize: 13, color: subtitleColor ?? KivoColors.muted)),
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else if (onTap != null)
                const Icon(Icons.chevron_right_rounded, color: KivoColors.purple),
            ],
          ),
        ),
      );
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.radius = 20});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: KivoColors.lavender,
        child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
            style: TextStyle(
                color: KivoColors.purple, fontSize: radius * 0.9, fontWeight: FontWeight.w800)),
      );
}

class StatBox extends StatelessWidget {
  const StatBox(this.value, this.label,
      {super.key, this.icon, this.color = KivoColors.purple, this.money});

  /// Shown as counting money in place of [value].
  final int? money;

  final String value;
  final String label;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: KivoCard(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          child: Column(
            children: [
              if (icon != null) Icon(icon, color: color),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: money == null
                    ? Text(value,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))
                    : Money(money!,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    style: TextStyle(fontSize: 11, color: KivoColors.muted)),
              ),
            ],
          ),
        ),
      );
}

/// Round back button that floats over maps.
class RoundBackButton extends StatelessWidget {
  const RoundBackButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton.filled(
        tooltip: 'Back',
        style: IconButton.styleFrom(
            backgroundColor: KivoColors.card, foregroundColor: KivoColors.text),
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.arrow_back_rounded),
      );
}
