import 'dart:typed_data';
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
        avatarPath = r['avatar_path'] as String?,
        banner = r['banner'] as String? ?? 'city_day',
        note = r['verification_note'] as String?,
        trialEndsAt = DateTime.parse(r['trial_ends_at'] as String).toLocal();

  final String name;
  final String? phone;
  final String? address;
  final String? cacNumber;
  final LatLng? point;
  final String verification;
  final String? avatarPath;

  /// The chosen daytime profile banner.
  final String banner;

  /// Why the admin rejected the documents, if they did.
  final String? note;
  final DateTime trialEndsAt;
}

class Rider {
  Rider.fromRow(Map<String, dynamic> r)
      : id = r['id'] as String,
        name = r['name'] as String,
        phone = r['phone'] as String,
        userId = r['user_id'] as String?,
        employed = r['employed'] as bool? ?? true,
        inviteCode = r['invite_code'] as String?;

  final String id;
  final String name;
  final String phone;

  /// Set once this person has joined with KIVO Rider.
  final String? userId;

  /// False for independent riders who took one of your deliveries.
  final bool employed;
  final String? inviteCode;

  bool get usesApp => userId != null;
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
        openToAll = r['open_to_all'] as bool? ?? false,
        riderStage = r['rider_stage'] as String?,
        failReason = r['fail_reason'] as String?,
        status = DeliveryStatus.values.firstWhere((s) => s.value == r['status']),
        fee = r['fee'] as int,
        paid = r['paid'] as bool,
        createdAt = DateTime.parse(r['created_at'] as String).toLocal(),
        deliveredAt = r['delivered_at'] == null
            ? null
            : DateTime.parse(r['delivered_at'] as String).toLocal();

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
  final bool openToAll;
  final String? riderStage;
  final String? failReason;
  final DeliveryStatus status;
  final int fee;
  final bool paid;
  final DateTime createdAt;
  final DateTime? deliveredAt;
}

/// The delivery code the customer gives the rider.
class Otp {
  Otp(this.code, this.attempts);

  final String code;
  final int attempts;

  /// Five wrong tries lock the code.
  bool get locked => attempts >= 5;
}

/// A rider's latest reported position.
class RiderSpot {
  RiderSpot(this.point, this.name, this.updatedAt);

  final LatLng point;
  final String? name;
  final DateTime? updatedAt;
}

/// What a business may know about a KIVO Rider before they accept.
class RiderCard {
  RiderCard.fromRow(Map<String, dynamic> r)
      : userId = r['user_id'] as String,
        name = r['name'] as String,
        avatarPath = r['avatar_path'] as String?,
        vehicleType = r['vehicle_type'] as String?,
        plate = r['vehicle_plate'] as String?,
        verified = r['verified'] as bool,
        own = r['own'] as bool,
        completed = r['completed'] as int,
        point = _point(r['lat'], r['lng']);

  final String userId;
  final String name;
  final String? avatarPath;
  final String? vehicleType;
  final String? plate;
  final bool verified;
  final bool own;
  final int completed;

  /// Only set for riders on the map.
  final LatLng? point;

  String get vehicle {
    final parts = [vehicleType, plate].whereType<String>().where((s) => s.trim().isNotEmpty);
    return parts.isEmpty ? 'Vehicle not added' : parts.join(' · ');
  }
}

class Dispute {
  Dispute.fromRow(Map<String, dynamic> r)
      : deliveryId = r['delivery_id'] as String?,
        description = r['description'] as String;

  final String? deliveryId;
  final String description;
}

/// ₦15,000.00: commas at every thousand, with kobo.
String naira(num amount) {
  final parts = amount.toStringAsFixed(2).split('.');
  return '₦${parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',')}.${parts[1]}';
}

/// Set when "Return to home" is pressed, so the Home tab is shown.
final goHome = ValueNotifier<int>(0);

String shortDate(DateTime d) => '${d.day}/${d.month}/${d.year}';

/// Everything the signed-in business sees. All of it comes from Supabase.
class KivoStore extends ChangeNotifier {
  Business? business;
  List<Rider> riders = [];
  List<Delivery> deliveries = [];
  List<Dispute> disputes = [];
  Map<String, Otp> otps = {};

  /// A link to the business's profile picture.
  String? photoUrl;

  /// Names of the files the business has uploaded.
  Set<String> files = {};

  /// Your employed riders (not independents who took a job).
  List<Rider> get myRiders => riders.where((r) => r.employed).toList();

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
    await _loadOtps();
    await _loadFiles();
    notifyListeners();
  }

  Future<void> _loadFiles() async {
    try {
      final uid = db.auth.currentUser!.id;
      final bucket = db.storage.from('business-files');
      files = (await bucket.list(path: uid)).map((f) => f.name).toSet();
      final path = business?.avatarPath;
      if (path != null && photoUrl == null) {
        photoUrl = await bucket.createSignedUrl(path, 60 * 60 * 24 * 7);
      }
    } catch (_) {
      // The rest of the app still works; pictures return on the next refresh.
    }
  }

  /// Saves a picture or document. [name] is 'photo', 'owner_id' or 'cac_certificate'.
  Future<void> upload(String name, Uint8List bytes, String type) async {
    final uid = db.auth.currentUser!.id;
    await db.storage.from('business-files').uploadBinary('$uid/$name', bytes,
        fileOptions: FileOptions(upsert: true, contentType: type));
    if (name == 'photo') {
      await db.from('businesses').update({'avatar_path': '$uid/$name'}).eq('id', uid);
      photoUrl = null;
    }
    await load();
  }

  Future<void> setBanner(String name) async {
    final uid = db.auth.currentUser!.id;
    await db.from('businesses').update({'banner': name}).eq('id', uid);
    await load();
  }

  Future<void> submitForApproval() async {
    await db.rpc('submit_business_verification');
    await load();
  }

  Future<void> _loadOtps() async {
    final rows = await db.from('delivery_otps').select('delivery_id, code, attempts');
    otps = {
      for (final o in rows)
        o['delivery_id'] as String: Otp(o['code'] as String, o['attempts'] as int),
    };
  }

  /// Fetches what the rider may have changed on one delivery.
  Future<void> refresh(String id) async {
    final row = await db.from('deliveries').select().eq('id', id).single();
    final updated = Delivery.fromRow(row);
    deliveries = [for (final x in deliveries) x.id == id ? updated : x];
    // The rider may have just joined, or an independent may have accepted.
    final r = await db.from('riders').select().order('name', ascending: true);
    riders = r.map(Rider.fromRow).toList();
    await _loadOtps();
    notifyListeners();
  }

  /// Where the assigned rider is, or null if not shared yet.
  Future<RiderSpot?> riderLocation(String deliveryId) async {
    final rows = await db.rpc('delivery_rider_location', params: {'p_id': deliveryId}) as List;
    if (rows.isEmpty) return null;
    final r = rows.first as Map<String, dynamic>;
    return RiderSpot(_point(r['lat'], r['lng'])!, null,
        DateTime.parse(r['updated_at'] as String).toLocal());
  }

  Future<List<RiderCard>> independentRiders() async {
    final rows = await db.rpc('independent_riders') as List;
    return rows.cast<Map<String, dynamic>>().map(RiderCard.fromRow).toList();
  }

  /// Picture and vehicle of a rider on one of your deliveries.
  Future<RiderCard?> riderCard(String riderId) async {
    final rows = await db.rpc('rider_card', params: {'p_rider': riderId}) as List;
    return rows.isEmpty ? null : RiderCard.fromRow(rows.first as Map<String, dynamic>);
  }

  final Map<String, Future<String?>> _riderPhotos = {};

  /// A link to a rider's uploaded photo, asked for once.
  Future<String?> riderPhoto(String path) => _riderPhotos[path] ??= db.storage
      .from('rider-files')
      .createSignedUrl(path, 60 * 60 * 24)
      .then<String?>((url) => url)
      .catchError((Object _) => null);

  Future<void> requestRider(String deliveryId, String userId) async {
    await db.rpc('request_rider', params: {'p_delivery': deliveryId, 'p_user': userId});
    await refresh(deliveryId);
  }

  Future<void> cancelRiderRequest(String deliveryId) async {
    await db.rpc('cancel_rider_request', params: {'p_delivery': deliveryId});
    await refresh(deliveryId);
  }

  void clear() {
    business = null;
    riders = [];
    deliveries = [];
    disputes = [];
    otps = {};
    photoUrl = null;
    files = {};
    _riderPhotos.clear();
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
      required LatLng from, required LatLng to, required int fee, bool openToAll = false}) async {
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
      'open_to_all': openToAll,
      'fee': fee,
    }).select().single();
    final delivery = Delivery.fromRow(row);
    deliveries = [delivery, ...deliveries];
    try {
      await _loadOtps();
    } catch (_) {
      // The delivery is saved; the code appears on the next refresh.
    }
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

  Future<void> setFee(Delivery d, int fee) => _update(d, {'fee': fee});

  Future<void> assign(Delivery d, Rider r) => _update(d, {'rider_id': r.id});
  Future<void> setStatus(Delivery d, DeliveryStatus s) => _update(d, {'status': s.value});
  Future<void> setOpen(Delivery d, bool open) => _update(d, {'open_to_all': open});

  /// Puts a failed delivery back to Pending with no rider.
  Future<void> reassign(Delivery d) => _update(d, {'status': 'pending', 'rider_id': null});
  Future<void> markPaid(Delivery d) => _update(d, {'paid': true});

  Future<List<RiderCard>> _riderCards(String function, [Map<String, dynamic>? params]) async {
    final rows = await db.rpc(function, params: params) as List;
    return rows.cast<Map<String, dynamic>>().map(RiderCard.fromRow).toList();
  }

  Future<List<RiderCard>> bookedRiders() => _riderCards('booked_riders');

  Future<List<RiderCard>> findRider(String kivoId) =>
      _riderCards('find_rider', {'p_kivo_id': kivoId});

  /// Riders asked to join who have not answered, as id and name.
  Future<List<Map<String, dynamic>>> sentInvites() async =>
      List<Map<String, dynamic>>.from(await db.rpc('sent_invites') as List);

  Future<void> inviteRider(String userId) =>
      db.rpc('invite_rider', params: {'p_user': userId});

  Future<void> cancelInvite(String userId) =>
      db.rpc('cancel_invite', params: {'p_user': userId});

  /// Ids of the riders on your list who are verified.
  Future<Set<String>> verifiedRiders() async => {
        for (final r in await db.rpc('verified_riders') as List) (r as Map)['rider_id'] as String
      };

  Future<void> removeRider(String riderId) async {
    await db.rpc('remove_rider', params: {'p_rider': riderId});
    await load();
  }

  Future<void> newInviteCode(String riderId) async {
    await db.rpc('new_invite_code', params: {'p_rider': riderId});
    await load();
  }

  /// "4.8 (12)", or "No ratings yet".
  Future<String> ratingText(String userId) async {
    final rows = await db.rpc('rider_rating', params: {'p_user': userId}) as List;
    final r = rows.first as Map<String, dynamic>;
    final total = r['total'] as int;
    return total == 0
        ? 'No ratings yet'
        : '${(r['average'] as num).toStringAsFixed(1)} ($total)';
  }

  Future<int?> deliveryRating(String deliveryId) async =>
      await db.rpc('delivery_rating', params: {'p_delivery': deliveryId}) as int?;

  Future<void> rateDelivery(String deliveryId, int stars, String comment) => db.rpc(
      'rate_delivery',
      params: {'p_delivery': deliveryId, 'p_stars': stars, 'p_comment': comment});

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
