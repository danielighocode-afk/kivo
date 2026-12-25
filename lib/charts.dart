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

/// Ring split by status. Each status with deliveries branches out from its own
/// glowing slice; the empty ones wait as small chips underneath.
class StatusDonut extends StatefulWidget {
  const StatusDonut(
      {super.key, required this.counts, required this.selected, required this.onSelect});

  final Map<DeliveryStatus, int> counts;
  final DeliveryStatus? selected;
  final ValueChanged<DeliveryStatus> onSelect;

  @override
  State<StatusDonut> createState() => _StatusDonutState();
}

class _StatusDonutState extends State<StatusDonut> with SingleTickerProviderStateMixin {
  late final AnimationController _glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  static const _radius = 62.0, _height = 260.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Stays still for people who have turned animations off.
    if (MediaQuery.of(context).disableAnimations) {
      _glow.stop();
    } else if (!_glow.isAnimating) {
      _glow.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  List<_Branch> _branches(int total, double width) {
    final parts = widget.counts.entries.where((e) => e.value > 0).toList();
    final branches = <_Branch>[];
    var start = -pi / 2;
    for (final e in parts) {
      final sweep = 2 * pi * e.value / total;
      final angle = start + sweep / 2;
      branches.add(_Branch(e.key, e.value, start, sweep, angle,
          _height / 2 + sin(angle) * (_radius + 28)));
      start += sweep;
    }
    // Keep labels on the same side from sitting on top of each other.
    for (final right in [true, false]) {
      final side = branches.where((b) => b.right == right).toList()
        ..sort((a, b) => a.y.compareTo(b.y));
      var lowest = 26.0;
      for (final b in side) {
        b.y = max(b.y, lowest);
        lowest = b.y + 50;
      }
      var highest = _height - 26;
      for (final b in side.reversed) {
        b.y = min(b.y, highest);
        highest = b.y - 50;
      }
    }
    return branches;
  }

  Widget _label(_Branch b, double width) => Positioned(
        left: b.right ? null : 0,
        right: b.right ? 0 : null,
        top: b.y - 23,
        width: width,
        height: 46,
        child: AnimatedBuilder(
          animation: _glow,
          builder: (context, child) => DecoratedBox(
            decoration: BoxDecoration(
              color: KivoColors.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: b.status.color
                      .withValues(alpha: widget.selected == b.status ? 1 : 0.35)),
              boxShadow: [
                BoxShadow(
                    color: b.status.color.withValues(alpha: 0.10 + 0.25 * _glow.value),
                    blurRadius: 6 + 10 * _glow.value),
              ],
            ),
            child: child,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => widget.onSelect(b.status),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${b.value}',
                    style: const TextStyle(
                        fontSize: 16, height: 1.1, fontWeight: FontWeight.w800)),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(b.status.label, style: const TextStyle(fontSize: 11))),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final counts = widget.counts, selected = widget.selected;
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    final empty = counts.entries.where((e) => e.value == 0).toList();
    return KivoCard(
      child: Column(children: [
        LayoutBuilder(builder: (context, box) {
          final branches = _branches(total, box.maxWidth);
          final labelWidth = box.maxWidth / 2 - _radius - 22;
          return SizedBox(
            height: _height,
            width: box.maxWidth,
            child: Stack(children: [
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (context, grow, _) => CustomPaint(
                      painter: _DonutPainter(branches, _radius, grow, _glow)),
                ),
              ),
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(selected == null ? 'Total' : '',
                      style: TextStyle(fontSize: 12, color: KivoColors.muted)),
                  Text('${selected == null ? total : counts[selected] ?? 0}',
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                ]),
              ),
              for (final b in branches) _label(b, labelWidth),
            ]),
          );
        }),
        if (empty.isNotEmpty)
          Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
            for (final e in empty)
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => widget.onSelect(e.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: selected == e.key ? e.key.color : KivoColors.line)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(e.key.icon, size: 14, color: e.key.color),
                    const SizedBox(width: 4),
                    Text('${e.key.label} 0', style: const TextStyle(fontSize: 11)),
                  ]),
                ),
              ),
          ]),
      ]),
    );
  }
}

class _Branch {
  _Branch(this.status, this.value, this.start, this.sweep, this.angle, this.y);

  final DeliveryStatus status;
  final int value;
  final double start, sweep, angle;
  double y;

  bool get right => cos(angle) >= -0.001;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.branches, this.radius, this.grow, this.glow) : super(repaint: glow);

  final List<_Branch> branches;
  final double radius, grow;
  final Animation<double> glow;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final rect = Rect.fromCircle(center: centre, radius: radius);
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color;
    if (branches.isEmpty) {
      canvas.drawArc(rect, 0, 2 * pi, false, stroke(KivoColors.line, 13));
      return;
    }
    final gap = branches.length > 1 ? 0.22 : 0.0;
    for (final b in branches) {
      final from = b.start + gap / 2;
      final sweep = max(0.01, b.sweep - gap) * grow;
      final color = b.status.color;
      canvas.drawArc(
          rect,
          from,
          sweep,
          false,
          stroke(color.withValues(alpha: 0.2 + 0.35 * glow.value), 18)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 + 5 * glow.value));
      canvas.drawArc(rect, from, sweep, false, stroke(color, 13));

      final side = b.right ? 1.0 : -1.0;
      final dot = centre + Offset(cos(b.angle), sin(b.angle)) * (radius + 11);
      final line = Path()
        ..moveTo(dot.dx, dot.dy)
        ..lineTo(centre.dx + side * (radius + 15), b.y)
        ..lineTo(centre.dx + side * (radius + 22), b.y);
      canvas.drawPath(line, stroke(color.withValues(alpha: grow), 1.5));
      canvas.drawCircle(dot, 3, Paint()..color = color.withValues(alpha: grow));
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}
