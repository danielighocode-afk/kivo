import 'dart:convert';
import 'package:flutter/material.dart';
import 'logo_data.dart';
import 'theme.dart';

final _logoBytes = base64Decode(kivoLogoBase64);

/// The KIVO "K" mark. Pass [color] to tint it (for example white on purple).
class KivoMark extends StatelessWidget {
  const KivoMark({super.key, this.size = 32, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Image.memory(
        _logoBytes,
        width: size,
        height: size,
        color: color,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      );
}

/// Mark plus the KIVO name.
class KivoLogo extends StatelessWidget {
  const KivoLogo({super.key, this.size = 28, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KivoMark(size: size * 1.3, color: color),
          SizedBox(width: size * 0.25),
          Text('KIVO',
              style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w900,
                color: color ?? KivoColors.purple,
              )),
        ],
      );
}

class KivoCard extends StatelessWidget {
  const KivoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: softShadow),
      child: Material(
        color: color ?? KivoColors.card,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
