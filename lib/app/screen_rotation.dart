import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, debugPrint, defaultTargetPlatform;
import 'package:flutter/services.dart';

/// Which way up the app is drawn. The phone may sit upside down on the rig.
enum ScreenRotation {
  auto('Otomatis', 'Mengikuti sensor, tegak atau terbalik'),
  upright('Tegak', 'Selalu tegak'),
  upsideDown('Terbalik', 'Diputar 180°, untuk ponsel terpasang terbalik');

  const ScreenRotation(this.label, this.description);
  final String label;
  final String description;
}

/// Current choice; the home screen's rotate button reads and changes it.
final ValueNotifier<ScreenRotation> screenRotation = ValueNotifier(
  ScreenRotation.auto,
);

const _channel = MethodChannel('surfeye/orientation');

/// Applies [mode] to the device.
///
/// Android goes through MainActivity: the system only turns a
/// `sensorPortrait` app upside down on phones that allow all rotations,
/// whereas an explicit reverse-portrait request always works.
Future<void> applyScreenRotation(ScreenRotation mode) async {
  screenRotation.value = mode;
  try {
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _channel.invokeMethod<void>('setMode', mode.name);
      return;
    }
    await SystemChrome.setPreferredOrientations(switch (mode) {
      ScreenRotation.auto => const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ],
      ScreenRotation.upright => const [DeviceOrientation.portraitUp],
      ScreenRotation.upsideDown => const [DeviceOrientation.portraitDown],
    });
  } on MissingPluginException {
    // tests and platforms without the channel
  } on PlatformException catch (e) {
    debugPrint('Screen rotation not applied: $e');
  }
}
