import 'package:flutter/material.dart';

import '../theme/theme_choice.dart';
import 'glass/glass.dart';

/// Same as phone / Light / Dark, for Settings. Changes the app at once
/// and is remembered on this device.
class AppearanceChoice extends StatelessWidget {
  const AppearanceChoice({super.key});

  static const List<(ThemeMode, String, IconData, IconData)> _options = [
    (
      ThemeMode.system,
      "Same as phone",
      Icons.smartphone_outlined,
      Icons.smartphone,
    ),
    (ThemeMode.light, "Light", Icons.light_mode_outlined, Icons.light_mode),
    (ThemeMode.dark, "Dark", Icons.dark_mode_outlined, Icons.dark_mode),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeChoice.mode,
      builder: (context, current, _) => Row(
        children: [
          for (final (mode, label, icon, selectedIcon) in _options) ...[
            if (mode != ThemeMode.system) const SizedBox(width: 8),
            Expanded(
              child: GlassChip(
                selected: current == mode,
                onSelected: (_) => ThemeChoice.set(mode),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                icon: Icon(current == mode ? selectedIcon : icon, size: 18),
                // Shrinks rather than cut the words on a narrow phone.
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label, maxLines: 1),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
