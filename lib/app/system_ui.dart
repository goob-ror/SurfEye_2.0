import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme/surf_tokens.dart';

/// Device chrome for a measuring instrument:
/// * portrait only, but either way up (the phone may be mounted upside down
///   on the rig);
/// * status bar hidden, system navigation bar kept.
abstract final class SystemUi {
  static Future<void> configure() async {
    // Orientation is applied from the saved choice (see screen_rotation.dart)
    // once the settings are loaded.
    await hideStatusBar();
    // A swipe from the top reveals the status bar; tuck it away again.
    await SystemChrome.setSystemUIChangeCallback((visible) async {
      if (visible) {
        await Future<void>.delayed(const Duration(seconds: 3));
        await hideStatusBar();
      }
    });
  }

  /// Also called on resume: Android can restore the status bar after another
  /// activity (camera, photo picker) returns.
  static Future<void> hideStatusBar() => SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.manual,
    overlays: const [SystemUiOverlay.bottom],
  );

  /// Navigation-bar colours that match the current theme.
  static SystemUiOverlayStyle styleFor(BuildContext context) {
    final t = context.surf;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: t.surface,
      systemNavigationBarDividerColor: t.hairline,
      systemNavigationBarIconBrightness: dark
          ? Brightness.light
          : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );
  }
}
