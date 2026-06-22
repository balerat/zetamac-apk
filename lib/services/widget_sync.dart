import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

/// Pushes the current streak to the Android home-screen widget. A no-op on
/// every other platform (the widget is Android-only).
class WidgetSync {
  static const _provider = 'ZetamacWidgetProvider';

  static Future<void> updateStreak(int streak) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await HomeWidget.saveWidgetData<int>('streak', streak);
      await HomeWidget.updateWidget(androidName: _provider);
    } catch (_) {
      // The widget may not be added, or the plugin unavailable — ignore.
    }
  }
}
