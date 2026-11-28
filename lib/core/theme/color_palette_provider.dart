import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_color_palette.dart';

final colorPaletteProvider =
    NotifierProvider<ColorPaletteController, AppColorPalette>(
      ColorPaletteController.new,
    );

final class ColorPaletteController extends Notifier<AppColorPalette> {
  static const _prefKey = 'app_color_palette_id';
  bool _hasUserOverride = false;

  @override
  AppColorPalette build() {
    _hasUserOverride = false;
    _restore();
    return AppColorPalette.monochrome;
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted || _hasUserOverride) return;
    final id = prefs.getString(_prefKey);
    final restored = AppColorPalette.fromId(id);
    if (restored != state) {
      state = restored;
    }
  }

  Future<void> setPalette(AppColorPalette palette) async {
    _hasUserOverride = true;
    if (state == palette) return;
    state = palette;
    final prefs = await SharedPreferences.getInstance();
    if (!ref.mounted) return;
    await prefs.setString(_prefKey, palette.id);
  }
}
