import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final liquidGlassProvider = NotifierProvider<LiquidGlassController, bool>(
  LiquidGlassController.new,
);

final class LiquidGlassController extends Notifier<bool> {
  static const _prefKey = 'app_liquid_glass_enabled';
  bool _hasUserOverride = false;

  @override
  bool build() {
    _hasUserOverride = false;
    _restore();
    return true;
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted || _hasUserOverride) return;
    final isEnabled = prefs.getBool(_prefKey) ?? true;
    if (isEnabled != state) {
      state = isEnabled;
    }
  }

  Future<void> setLiquidGlassEnabled(bool isEnabled) async {
    _hasUserOverride = true;
    if (state == isEnabled) return;
    state = isEnabled;
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) return;
    await prefs.setBool(_prefKey, isEnabled);
  }
}
