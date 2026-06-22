import 'package:flutter/material.dart';

import '../models/game_config.dart';

/// Presentation preferences. Writes straight to the shared [prefs] notifier so
/// changes apply live across the app (and are persisted by its root listener).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.prefs});

  final ValueNotifier<AppPrefs> prefs;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ValueListenableBuilder<AppPrefs>(
        valueListenable: prefs,
        builder: (context, value, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _label('Appearance', scheme),
            const SizedBox(height: 12),
            _ThemeSelector(
              value: value.themeMode,
              onChanged: (m) => prefs.value = value.copyWith(themeMode: m),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dynamic colour'),
              subtitle: const Text('Use wallpaper-based colours (Android 12+)'),
              value: value.dynamicColor,
              onChanged: (v) => prefs.value = value.copyWith(dynamicColor: v),
            ),
            const SizedBox(height: 24),
            _label('Gameplay', scheme),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Zen mode'),
              subtitle: const Text('Hide the timer & score while playing solo'),
              secondary: const Icon(Icons.self_improvement_rounded),
              value: value.zenMode,
              onChanged: (v) => prefs.value = value.copyWith(zenMode: v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Battle power-ups'),
              subtitle: const Text('Skip & special hits — off for vanilla duels'),
              secondary: const Icon(Icons.auto_awesome_rounded),
              value: value.powerUpsOn,
              onChanged: (v) => prefs.value = value.copyWith(powerUpsOn: v),
            ),
            const SizedBox(height: 24),
            _label('Feedback', scheme),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sound effects'),
              secondary: const Icon(Icons.volume_up_rounded),
              value: value.soundOn,
              onChanged: (v) => prefs.value = value.copyWith(soundOn: v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Haptics'),
              secondary: const Icon(Icons.vibration_rounded),
              value: value.hapticsOn,
              onChanged: (v) => prefs.value = value.copyWith(hapticsOn: v),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text, ColorScheme scheme) => Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: scheme.onSurfaceVariant,
        ),
      );
}

class _ThemeSelector extends StatelessWidget {
  const _ThemeSelector({required this.value, required this.onChanged});

  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<ThemeMode>(
      segments: const [
        ButtonSegment(
          value: ThemeMode.light,
          label: Text('Light'),
          icon: Icon(Icons.light_mode_rounded),
        ),
        ButtonSegment(
          value: ThemeMode.system,
          label: Text('System'),
          icon: Icon(Icons.brightness_auto_rounded),
        ),
        ButtonSegment(
          value: ThemeMode.dark,
          label: Text('Dark'),
          icon: Icon(Icons.dark_mode_rounded),
        ),
      ],
      selected: {value},
      onSelectionChanged: (s) => onChanged(s.first),
      showSelectedIcon: false,
    );
  }
}
