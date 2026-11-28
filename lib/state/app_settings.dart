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

/// PT10 "Hide amounts on Home" — remembered on this device.
class PayPrefs {
  static final hideAmounts = ValueNotifier<bool>(false);
  static const _key = 'famliq.pay.hideAmounts';

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      hideAmounts.value = prefs.getBool(_key) ?? false;
    } catch (_) {}
  }

  static Future<void> set(bool value) async {
    hideAmounts.value = value;
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, value);
    } catch (_) {}
  }
}
