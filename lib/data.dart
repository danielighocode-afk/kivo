import 'package:flutter/material.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'theme.dart';

SupabaseClient get db => Supabase.instance.client;

enum DeliveryStatus {
  pending('pending', 'Pending Pickup', KivoColors.orange, Icons.schedule_rounded),
  inTransit('in_transit', 'In Transit', KivoColors.blue, Icons.two_wheeler_rounded),
  delayed('delayed', 'Delayed', KivoColors.red, Icons.warning_amber_rounded),
  delivered('delivered', 'Delivered', KivoColors.green, Icons.check_circle_rounded),
  cancelled('cancelled', 'Cancelled', KivoColors.grey, Icons.cancel_rounded);

  const DeliveryStatus(this.value, this.label, this.color, this.icon);
  final String value;
  final String label;
  final Color color;
  final IconData icon;

  bool get isActive => this == pending || this == inTransit || this == delayed;
}

LatLng? _point(Object? lat, Object? lng) => lat == null || lng == null
    ? null
    : LatLng((lat as num).toDouble(), (lng as num).toDouble());

class Business {
  Business.fromRow(Map<String, dynamic> r)
      : name = r['name'] as String,
        phone = r['phone'] as String?,
        address = r['address'] as String?,
        cacNumber = r['cac_number'] as String?,
        point = _point(r['lat'], r['lng']),
        verification = r['verification_status'] as String,
        trialEndsAt = DateTime.parse(r['trial_ends_at'] as String).toLocal();

  final String name;
  final String? phone;
  final String? address;
  final String? cacNumber;
  final LatLng? point;
  final String verification;
  final DateTime trialEndsAt;
}

class Rider {
  Rider.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String,
        phone = r['phone'] as String;

  final String id;
  final String name;
  final String phone;
}

class Delivery {
  Delivery.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        code = r['code'] as String,
        riderId = r['rider_id'] as String?,
        recipient = r['recipient_name'] as String,
        phone = r['recipient_phone'] as String,
        pickup = r['pickup_address'] as String,
        address = r['dropoff_address'] as String,
        pickupPoint = _point(r['pickup_lat'], r['pickup_lng']),
        dropoffPoint = _point(r['dropoff_lat'], r['dropoff_lng']),
        preference = r['preference'] as String,
        status = DeliveryStatus.values.firstWhere((s) => s.value == r['status']),
        fee = r['fee'] as int,
        paid = r['paid'] as bool,
        createdAt = DateTime.parse(r['created_at'] as String).toLocal();

  final String id;
  final String code;
  final String? riderId;
  final String recipient;
  final String phone;
  final String pickup;
  final String address;
  final LatLng? pickupPoint;
  final LatLng? dropoffPoint;
  final String preference;
  final DeliveryStatus status;
  final int fee;
  final bool paid;
  final DateTime createdAt;
}

class Dispute {
  Dispute.fromRow(Map<String, dynamic> r)
      : deliveryId = r['delivery_id'] as String?,
        description = r['description'] as String;

  final String? deliveryId;
  final String description;
}

String naira(int amount) =>
    '₦${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',')}';

String shortDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

/// Everything the signed-in business sees. All of it comes from Supabase.
class KivoStore extends ChangeNotifier {
  Business? business;
  List<Rider> riders = [];
  List<Delivery> deliveries = [];
  List<Dispute> disputes = [];

  Future<void> load() async {
    final uid = db.auth.currentUser!.id;
    final me = await db.from('businesses').select().eq('id', uid).single();
    final r = await db.from('riders').select().order('name', ascending: true);
    final d = await db.from('deliveries').select().order('created_at', ascending: false);
    final p = await db.from('disputes').select().order('created_at', ascending: false);
    business = Business.fromRow(me);
    riders = r.map(Rider.fromRow).toList();
    deliveries = d.map(Delivery.fromRow).toList();
    disputes = p.map(Dispute.fromRow).toList();
    notifyListeners();
  }

  void clear() {
    business = null;
    riders = [];
    deliveries = [];
    disputes = [];
  }

  Rider? riderById(String? id) {
    for (final r in riders) {
      if (r.id == id) return r;
    }
    return null;
  }

  Delivery? deliveryById(String? id) {
    for (final d in deliveries) {
      if (d.id == id) return d;
    }
    return null;
  }

  int count(DeliveryStatus s) => deliveries.where((d) => d.status == s).length;

  Future<Delivery> create({required String recipient, required String phone,
      required String pickup, required String address, required String preference,
      required LatLng from, required LatLng to}) async {
    final row = await db.from('deliveries').insert({
      'recipient_name': recipient,
      'recipient_phone': phone,
      'pickup_address': pickup,
      'dropoff_address': address,
      'preference': preference,
      'pickup_lat': from.latitude,
      'pickup_lng': from.longitude,
      'dropoff_lat': to.latitude,
      'dropoff_lng': to.longitude,
    }).select().single();
    final delivery = Delivery.fromRow(row);
    deliveries = [delivery, ...deliveries];
    notifyListeners();
    return delivery;
  }

  Future<void> _update(Delivery d, Map<String, dynamic> changes) async {
    final row = await db.from('deliveries').update(changes).eq('id', d.id).select().single();
    final updated = Delivery.fromRow(row);
    deliveries = [for (final x in deliveries) x.id == d.id ? updated : x];
    notifyListeners();
  }

  Future<void> setPoints(Delivery d, LatLng from, LatLng to) => _update(d, {
        'pickup_lat': from.latitude,
        'pickup_lng': from.longitude,
        'dropoff_lat': to.latitude,
        'dropoff_lng': to.longitude,
      });

  Future<void> saveBusinessPoint(LatLng p) async {
    await db.from('businesses').update({'lat': p.latitude, 'lng': p.longitude}).eq(
        'id', db.auth.currentUser!.id);
    await load();
  }

  Future<void> assign(Delivery d, Rider r) => _update(d, {'rider_id': r.id});
  Future<void> setStatus(Delivery d, DeliveryStatus s) => _update(d, {'status': s.value});
  Future<void> markPaid(Delivery d) => _update(d, {'paid': true});

  Future<void> addRider(String name, String phone) async {
    await db.from('riders').insert({'name': name, 'phone': phone});
    await load();
  }

  Future<void> addDispute(String? deliveryId, String description) async {
    await db.from('disputes').insert({'delivery_id': deliveryId, 'description': description});
    await load();
  }

  Future<void> saveVerification(String address, String cacNumber) async {
    await db.from('businesses').update({
      'address': address,
      'cac_number': cacNumber.isEmpty ? null : cacNumber,
    }).eq('id', db.auth.currentUser!.id);
    await load();
  }
}

final store = KivoStore();
