import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';

import 'models/game_config.dart';
import 'models/stats.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';

void main() {
  runApp(const ZetamacApp());
}

class ZetamacApp extends StatefulWidget {
  const ZetamacApp({super.key});

  @override
  State<ZetamacApp> createState() => _ZetamacAppState();
}

class _ZetamacAppState extends State<ZetamacApp> {
  final _store = SettingsStore();
  final _stats = StatsStore();
  final _navKey = GlobalKey<NavigatorState>();

  // Held at the root so theme and feedback changes apply live across the app.
  final _prefs = ValueNotifier<AppPrefs>(const AppPrefs());

  @override
  void initState() {
    super.initState();
    _store.loadPrefs().then((value) => _prefs.value = value);
    _prefs.addListener(() => _store.savePrefs(_prefs.value));
  }

  @override
  void dispose() {
    _prefs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return ValueListenableBuilder<AppPrefs>(
          valueListenable: _prefs,
          builder: (context, prefs, _) {
            final useDynamic = prefs.dynamicColor;
            return MaterialApp(
              title: 'Zetamac',
              navigatorKey: _navKey,
              debugShowCheckedModeBanner: false,
              theme: buildTheme(
                Brightness.light,
                useDynamic ? lightDynamic : null,
              ),
              darkTheme: buildTheme(
                Brightness.dark,
                useDynamic ? darkDynamic : null,
              ),
              themeMode: prefs.themeMode,
              home: HomeScreen(
                store: _store,
                stats: _stats,
                prefs: prefs,
                onOpenSettings: () => _navKey.currentState?.push(
                  MaterialPageRoute(
                    builder: (_) => SettingsScreen(prefs: _prefs),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
