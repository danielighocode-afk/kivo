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
      child: Row(children: [
        SizedBox.square(
          dimension: 110,
          child: CustomPaint(
            painter: _DonutPainter(counts, total),
            child: Center(
              child: Text('$total\ntotal',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(children: [
            for (final e in counts.entries)
              InkWell(
                onTap: () => onSelect(e.key),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                      color: selected == e.key ? KivoColors.lavender : null,
                      borderRadius: BorderRadius.circular(8)),
                  child: Row(children: [
                    Icon(e.key.icon, size: 16, color: e.key.color),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(e.key.label, style: const TextStyle(fontSize: 12))),
                    Text('${e.value}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.counts, this.total);

  final Map<DeliveryStatus, int> counts;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(8);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14;
    canvas.drawArc(rect, 0, 2 * pi, false, paint..color = KivoColors.line);
    if (total == 0) return;
    var start = -pi / 2;
    for (final e in counts.entries) {
      final sweep = 2 * pi * e.value / total;
      canvas.drawArc(rect, start, sweep, false, paint..color = e.key.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}
