import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'crop.dart';
import 'data.dart';
import 'shared.dart';
import 'theme.dart';

/// Lets the user choose a picture from the phone and saves it.
Future<void> pickAndUpload(BuildContext context, String name) async {
  try {
    final picked = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (picked == null) return;
    var bytes = await picked.readAsBytes();
    var type = picked.mimeType ?? 'image/jpeg';
    // The profile photo is cropped first; documents are sent whole.
    if (name == 'photo') {
      if (!context.mounted) return;
      final cropped = await Navigator.push<Uint8List>(
          context, MaterialPageRoute(builder: (_) => CropPage(bytes: bytes)));
      if (cropped == null) return;
      bytes = cropped;
      type = 'image/png';
    }
    await store.upload(name, bytes, type);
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
