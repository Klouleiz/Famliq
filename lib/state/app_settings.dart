import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ST8 Appearance: Light, Dark or System, remembered on this device.
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController([super.value = ThemeMode.system, this._prefs]);
  final SharedPreferences? _prefs;
  static const _key = 'famliq.themeMode';

  static Future<ThemeController> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_key);
      var mode = ThemeMode.system;
      for (final m in ThemeMode.values) {
        if (m.name == saved) mode = m;
      }
      return ThemeController(mode, prefs);
    } catch (_) {
      return ThemeController();
    }
  }

  Future<void> set(ThemeMode mode) async {
    value = mode;
    await _prefs?.setString(_key, mode.name);
  }

  String get label => switch (value) {
        ThemeMode.light => 'Light',
        ThemeMode.dark => 'Dark',
        ThemeMode.system => 'System',
      };
}
