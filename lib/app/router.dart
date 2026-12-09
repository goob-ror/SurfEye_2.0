import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/history/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/measure/camera_screen.dart';
import '../features/measure/processing_screen.dart';
import '../features/measure/results_screen.dart';
import '../features/measure/calibration_screen.dart';
import '../features/samples/compare_screen.dart';
import '../features/samples/sample_detail_screen.dart';
import '../features/samples/samples_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/splash/splash_screen.dart';
import '../ui/bottom_nav.dart';

/// Route paths, one per v0 screen.
abstract final class Routes {
  static const splash = '/splash';
  static const home = '/home';
  static const history = '/history';
  static const samples = '/samples';
  static const compare = '/samples/compare';
  static String sample(String id) => '/samples/$id';
  static const settings = '/settings';
  static const camera = '/camera';
  static const processing = '/processing';
  static String results(String id) => '/results/$id';

  /// Drop area + baseline editor. [fromResults]: return to the results page
  /// that opened it instead of replacing this page with a new one.
  static String calibrate(String id, {bool fromResults = false}) =>
      '/calibrate/$id${fromResults ? '?from=results' : ''}';
}

GoRouter createRouter() => GoRouter(
  initialLocation: Routes.splash,
  routes: [
    GoRoute(path: Routes.splash, builder: (_, _) => const SplashScreen()),

    // Screens with the bottom navigation bar.
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.history,
              builder: (_, _) => const HistoryScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.samples,
              builder: (_, _) => const SamplesScreen(),
              routes: [
                // Before ':id' so "compare" is not read as a sample id.
                GoRoute(
                  path: 'compare',
                  builder: (_, _) => const CompareScreen(),
                ),
                GoRoute(
                  path: ':id',
                  builder: (_, state) =>
                      SampleDetailScreen(sampleId: state.pathParameters['id']!),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.settings,
              builder: (_, _) => const SettingsScreen(),
            ),
          ],
        ),
      ],
    ),

    // Full-screen measurement flow (no bottom nav).
    GoRoute(path: Routes.camera, builder: (_, _) => const CameraScreen()),
    GoRoute(
      path: Routes.processing,
      builder: (_, _) => const ProcessingScreen(),
    ),
    GoRoute(
      path: '/results/:id',
      builder: (_, state) =>
          ResultsScreen(measurementId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/calibrate/:id',
      builder: (_, state) => CalibrationScreen(
        measurementId: state.pathParameters['id']!,
        fromResults: state.uri.queryParameters['from'] == 'results',
      ),
    ),
  ],
);

/// Scaffold for the bottom-nav branches.
///
/// System back never leaves the app by surprise:
/// 1. pages pushed inside a tab (e.g. sample detail) pop first — go_router
///    handles those before this widget is asked;
/// 2. then back walks through the tabs in the order they were visited;
/// 3. on Beranda with no history left, the first back shows a hint and only a
///    second back within 2 s closes the app.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const exitHint = 'Tekan kembali sekali lagi untuk keluar';

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// Previously visited tab indices, most recent last. Never holds the
  /// current tab.
  final List<int> _visited = [];
  bool _goingBack = false;
  DateTime? _lastBackOnRoot;

  @override
  void didUpdateWidget(AppShell old) {
    super.didUpdateWidget(old);
    final from = old.shell.currentIndex;
    final to = widget.shell.currentIndex;
    if (from != to) {
      if (!_goingBack) {
        _visited
          ..remove(from)
          ..add(from);
      }
      _visited.remove(to);
    }
    _goingBack = false;
  }

  void _back() {
    if (_visited.isNotEmpty) {
      _goingBack = true;
      widget.shell.goBranch(_visited.removeLast());
      return;
    }
    if (widget.shell.currentIndex != 0) {
      _goingBack = true;
      widget.shell.goBranch(0);
      return;
    }
    final now = DateTime.now();
    final last = _lastBackOnRoot;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackOnRoot = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(AppShell.exitHint),
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: SurfBottomNav(
          currentIndex: shell.currentIndex,
          onSelect: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
          onCamera: () => context.push(Routes.camera),
        ),
      ),
    );
  }
}
