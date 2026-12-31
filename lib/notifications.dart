import 'dart:async';
import 'package:flutter/material.dart';
import 'data.dart';
import 'screens/tracking.dart';
import 'shared.dart';
import 'theme.dart';

String _ago(String at) {
  final d = DateTime.now().difference(DateTime.parse(at));
  if (d.inMinutes < 1) return 'Just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} hr ago';
  return '${d.inDays} ${d.inDays == 1 ? 'day' : 'days'} ago';
}

/// The bell, with the number of unread notifications.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _unread = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _count();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _count());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _count() async {
    try {
      final rows = await db.from('notifications').select('id').eq('read', false).limit(100);
      if (mounted) setState(() => _unread = rows.length);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => IconButton.filled(
        tooltip: 'Notifications',
        style: IconButton.styleFrom(
            backgroundColor: KivoColors.card, foregroundColor: KivoColors.text),
        icon: Badge(
            isLabelVisible: _unread > 0,
            label: Text('$_unread'),
            child: const Icon(Icons.notifications_none_rounded)),
        onPressed: () async {
          await push<void>(context, const NotificationsScreen());
          if (mounted) _count();
        },
      );
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>>? _items;
  final _fresh = <int>{};
  bool _failed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await db.from('notifications').select().order('id', ascending: false).limit(50);
      if (!mounted) return;
      setState(() {
        _items = rows;
        _failed = false;
        _fresh.addAll([for (final n in rows) if (n['read'] != true) n['id'] as int]);
      });
      if (rows.any((n) => n['read'] != true)) {
        await db.rpc('read_notifications', params: {'p_up_to': rows.first['id']});
      }
    } catch (_) {
      if (mounted && _items == null) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => KivoPage(
        title: 'Notifications',
        children: [
          if (_failed)
            const EmptyState('Could not load. Check your internet.')
          else if (_items == null)
            const Center(child: CircularProgressIndicator())
          else if (_items!.isEmpty)
            const EmptyState('No notifications yet.')
          else
            for (final n in _items!)
              KivoTile(
                icon: _fresh.contains(n['id'])
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                title: n['title'] as String,
                subtitle: '${n['body']}\n${_ago(n['created_at'] as String)}',
                onTap: store.deliveries.any((d) => d.id == n['delivery_id'])
                    ? () => push<void>(
                        context, TrackingScreen(deliveryId: n['delivery_id'] as String))
                    : null,
              ),
        ],
      );
}
