import 'package:flutter/material.dart';
import 'data.dart';
import 'shared.dart';

/// A rider's avatar or uploaded photo, with their initial until it loads.
class RiderPicture extends StatelessWidget {
  const RiderPicture(this.rider, {super.key, this.radius = 24});

  final RiderCard rider;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final path = rider.avatarPath;
    if (path != null && path.startsWith('avatar:')) {
      return CircleAvatar(
          radius: radius,
          backgroundImage: AssetImage('assets/images/avatar_${path.substring(7)}.jpg'));
    }
    if (path == null) return Avatar(rider.name, radius: radius);
    return FutureBuilder<String?>(
      future: store.riderPhoto(path),
      builder: (context, link) => link.data == null
          ? Avatar(rider.name, radius: radius)
          : CircleAvatar(radius: radius, backgroundImage: NetworkImage(link.data!)),
    );
  }
}
