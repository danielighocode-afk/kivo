import 'package:flutter/material.dart';
import 'data.dart';
import 'shared.dart';
import 'theme.dart';
import 'widgets.dart';

const _gold = Color(0xFFF59E0B);

/// A rider's average stars.
class RatingLine extends StatefulWidget {
  const RatingLine(this.userId, {super.key});

  final String userId;

  @override
  State<RatingLine> createState() => _RatingLineState();
}

class _RatingLineState extends State<RatingLine> {
  late Future<String> _text = store.ratingText(widget.userId);

  @override
  void didUpdateWidget(RatingLine old) {
    super.didUpdateWidget(old);
    if (old.userId != widget.userId) _text = store.ratingText(widget.userId);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: _text,
        builder: (context, snapshot) => Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.star_rounded, size: 16, color: _gold),
          const SizedBox(width: 4),
          Text(snapshot.data ?? '…', style: TextStyle(color: KivoColors.muted, fontSize: 13)),
        ]),
      );
}

/// Lets the business rate the rider once, after a completed delivery.
class RateRider extends StatefulWidget {
  const RateRider(this.deliveryId, {super.key});

  final String deliveryId;

  @override
  State<RateRider> createState() => _RateRiderState();
}

class _RateRiderState extends State<RateRider> {
  final _comment = TextEditingController();
  int _stars = 0;
  bool _loaded = false, _rated = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final stars = await store.deliveryRating(widget.deliveryId);
      if (!mounted) return;
      setState(() {
        _stars = stars ?? 0;
        _rated = stars != null;
        _loaded = true;
      });
    } catch (_) {
      // Leave the box hidden if ratings cannot be reached.
    }
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    try {
      await store.rateDelivery(widget.deliveryId, _stars, _comment.text);
      if (mounted) setState(() => _rated = true);
    } catch (_) {
      if (mounted) toast(context, 'Could not send your rating. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: KivoCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_rated ? 'Your rating' : 'Rate your rider',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: '$i ${i == 1 ? 'star' : 'stars'}',
                onPressed: _rated ? null : () => setState(() => _stars = i),
                icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 32, color: _gold),
              ),
          ]),
          if (!_rated && _stars > 0) ...[
            TextField(
                controller: _comment,
                maxLength: 300,
                decoration: const InputDecoration(hintText: 'Add a comment (optional)')),
            BusyButton(label: 'Send rating', onPressed: _send),
          ],
        ]),
      ),
    );
  }
}
