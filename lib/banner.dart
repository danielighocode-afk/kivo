import 'package:flutter/material.dart';
import 'data.dart';
import 'motion.dart';
import 'shared.dart';
import 'theme.dart';

/// The daytime pictures a business can choose from. Dark mode shows the night city.
const dayBanners = {'city_day': 'City Day', 'coast': 'Coast', 'mountains': 'Mountains'};

/// The picture behind the profile photo: the chosen scene by day, the city by night.
class ProfileBanner extends StatelessWidget {
  const ProfileBanner({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final chosen = store.business?.banner ?? 'city_day';
          final name = KivoColors.dark
              ? 'city_night'
              : dayBanners.containsKey(chosen)
                  ? chosen
                  : 'city_day';
          return AnimatedSwitcher(
            duration: const Duration(milliseconds: 600),
            child: Image.asset(
              'assets/images/banner_$name.jpg',
              key: ValueKey(name),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              alignment: const Alignment(0, 0.5),
            ),
          );
        },
      );
}

/// A sheet with a preview of each daytime picture.
Future<void> chooseBanner(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: KivoColors.card,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Choose your banner',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('Dark mode shows City Night automatically.',
                  style: TextStyle(color: KivoColors.muted)),
              for (final entry in dayBanners.entries) ...[
                const SizedBox(height: 14),
                Pressable(
                  onTap: () async {
                    try {
                      await store.setBanner(entry.key);
                      if (sheet.mounted) Navigator.pop(sheet);
                    } catch (e) {
                      if (context.mounted) toast(context, errorText(e));
                    }
                  },
                  child: Container(
                    height: 110,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(18)),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: store.business?.banner == entry.key
                          ? Border.all(color: KivoColors.purple, width: 3)
                          : null,
                    ),
                    child: Stack(fit: StackFit.expand, children: [
                      Image.asset('assets/images/banner_${entry.key}.jpg',
                          fit: BoxFit.cover, alignment: const Alignment(0, 0.5)),
                      Positioned(
                        left: 10,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                              color: const Color(0xCC12102A),
                              borderRadius: BorderRadius.circular(12)),
                          child: Text(entry.value,
                              style: const TextStyle(
                                  color: Colors.white, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ]),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
