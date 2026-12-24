import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'data.dart';
import 'shared.dart';
import 'theme.dart';

/// Lets the user choose a picture from the phone and saves it.
Future<void> pickAndUpload(BuildContext context, String name) async {
  try {
    final picked = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (picked == null) return;
    await store.upload(name, await picked.readAsBytes(), picked.mimeType ?? 'image/jpeg');
    if (context.mounted) toast(context, 'Uploaded');
  } catch (e) {
    if (context.mounted) toast(context, errorText(e));
  }
}

/// The business's profile picture, or a shop icon until one is added.
class BusinessAvatar extends StatelessWidget {
  const BusinessAvatar({super.key, this.radius = 22});

  final double radius;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final url = store.photoUrl;
          return CircleAvatar(
            radius: radius,
            backgroundColor: KivoColors.lavender,
            foregroundImage: url == null ? null : NetworkImage(url),
            child: Icon(Icons.storefront_rounded, size: radius, color: KivoColors.purple),
          );
        },
      );
}
