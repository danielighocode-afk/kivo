import 'dart:math';
import 'package:flutter/material.dart';
import 'data.dart';
import 'theme.dart';
import 'widgets.dart';

/// Smooth line graph. Tap a day to see its number.
class DeliveryLineChart extends StatefulWidget {
  const DeliveryLineChart({super.key, required this.values, required this.labels});

  final List<int> values;
  final List<String> labels;

  @override
  State<DeliveryLineChart> createState() => _DeliveryLineChartState();
}

class _DeliveryLineChartState extends State<DeliveryLineChart> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final picked = _picked ?? widget.values.indexOf(widget.values.reduce(max));
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => setState(() => _picked =
                (d.localPosition.dx / box.maxWidth * widget.values.length)
                    .floor()
                    .clamp(0, widget.values.length - 1)),
            child: CustomPaint(
              size: Size(box.maxWidth, 150),
              painter: _LinePainter(widget.values, picked),
            ),
          ),
        ),
        Row(children: [
          for (final label in widget.labels)
            Expanded(
              child: Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: KivoColors.muted)),
            ),
        ]),
      ],
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.picked);

  final List<int> values;
  final int picked;

  @override
  void paint(Canvas canvas, Size size) {
    final top = max(1, values.reduce(max));
    final step = size.width / values.length;
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(step * (i + .5), size.height - 8 - (size.height - 44) * values[i] / top),
    ];
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final mid = (a.dx + b.dx) / 2;
      line.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    final area = Path.from(line)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              KivoColors.purple.withValues(alpha: .35),
              KivoColors.purple.withValues(alpha: 0),
            ],
          ).createShader(Offset.zero & size));
    canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = KivoColors.purple);

    final p = points[picked];
    canvas.drawCircle(p, 6, Paint()..color = KivoColors.purple);
    canvas.drawCircle(p, 3, Paint()..color = Colors.white);
    final text = TextPainter(
      text: TextSpan(
          text: '${values[picked]}',
          style: const TextStyle(
              color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
    )..layout();
    final bubble = Rect.fromCenter(
        center: p.translate(0, -22), width: text.width + 18, height: 22);
    canvas.drawRRect(RRect.fromRectAndRadius(bubble, const Radius.circular(7)),
        Paint()..color = KivoColors.purple);
    text.paint(canvas, bubble.center - Offset(text.width / 2, text.height / 2));
  }

  @override
  bool shouldRepaint(_LinePainter old) => true;
}

/// Ring split by status, with a tappable key that filters the list.
class StatusDonut extends StatelessWidget {
  const StatusDonut(
      {super.key, required this.counts, required this.selected, required this.onSelect});

  final Map<DeliveryStatus, int> counts;
  final DeliveryStatus? selected;
  final ValueChanged<DeliveryStatus> onSelect;

  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    return KivoCard(
      child: Column(children: [
        const SizedBox(height: 6),
        SizedBox.square(
          dimension: 170,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, grow, child) =>
                CustomPaint(painter: _DonutPainter(counts, total, grow), child: child),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(selected?.label ?? 'Total',
                    style: TextStyle(fontSize: 12, color: KivoColors.muted)),
                Text('${selected == null ? total : counts[selected] ?? 0}',
                    style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final e in counts.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => onSelect(e.key),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 44,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: selected == e.key ? e.key.color : KivoColors.line)),
                child: Stack(children: [
                  // The soft bar shows this status's share of all deliveries.
                  FractionallySizedBox(
                    widthFactor: total == 0 ? 0 : e.value / total,
                    heightFactor: 1,
                    child: ColoredBox(color: e.key.color.withValues(alpha: 0.13)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(children: [
                      Icon(e.key.icon, size: 18, color: e.key.color),
                      const SizedBox(width: 10),
                      Expanded(child: Text(e.key.label, style: const TextStyle(fontSize: 13))),
                      Text('${e.value}',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.counts, this.total, this.grow);

  final Map<DeliveryStatus, int> counts;
  final int total;
  final double grow;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(9);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 13;
    final parts = counts.entries.where((e) => e.value > 0).toList();
    if (parts.isEmpty) {
      canvas.drawArc(rect, 0, 2 * pi, false, paint..color = KivoColors.line);
      return;
    }
    // The gap leaves room for the rounded ends.
    final gap = parts.length > 1 ? 0.22 : 0.0;
    var start = -pi / 2;
    for (final e in parts) {
      final sweep = 2 * pi * e.value / total;
      canvas.drawArc(rect, start + gap / 2, max(0.01, sweep - gap) * grow, false,
          paint..color = e.key.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}
