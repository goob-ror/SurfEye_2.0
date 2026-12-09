import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_data.dart';
import 'router.dart';
import 'system_ui.dart';
import 'theme/app_theme.dart';

/// App-wide theme mode. Follows the device setting by default; Settings can
/// override it. Restored from / saved to SQLite by [SurfEyeApp].
final ValueNotifier<ThemeMode> themeMode = ValueNotifier(ThemeMode.system);

class SurfEyeApp extends StatefulWidget {
  const SurfEyeApp({super.key, required this.data});

  final AppData data;

  @override
  State<SurfEyeApp> createState() => _SurfEyeAppState();
}

class _SurfEyeAppState extends State<SurfEyeApp> {
  late final GoRouter _router = createRouter();
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: SystemUi.hideStatusBar,
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // start listening
    themeMode.addListener(_saveTheme);
  }

  void _saveTheme() => widget.data.saveThemeMode(themeMode.value);

  @override
  void dispose() {
    themeMode.removeListener(_saveTheme);
    _lifecycle.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeMode,
      builder: (context, mode, _) => MaterialApp.router(
        title: 'Surf Eye',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        routerConfig: _router,
        builder: (context, child) => AppDataScope(
          data: widget.data,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUi.styleFor(context),
            child: child!,
          ),
        ),
      ),
    );
  }
}
