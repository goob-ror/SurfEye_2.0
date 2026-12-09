import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/app_data.dart';
import '../../data/mock_data.dart';
import '../../ui/captured_image.dart';
import '../../ui/surf_card.dart';
import 'capture.dart';

/// Runs the pipeline on the pending photo: decode, automatic detection and
/// the contour fits. A confident result goes straight to the results; an
/// unsure one (or a failure) opens the calibration page.
class ProcessingScreen extends StatefulWidget {
  const ProcessingScreen({super.key});

  static const steps = [
    'Memuat foto',
    'Deteksi tetesan dan garis dasar',
    'Fitting elips dan Young–Laplace',
  ];

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  int _active = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final service = context.appData.analysis;
    final capture = pendingCapture.value;
    if (capture == null) {
      router.go(Routes.home);
      return;
    }
    try {
      final image = capture.image ?? await service.decode(capture.path);
      if (!mounted) return;
      setState(() => _active = 1);
      final outcome = await service.analyze(image);
      if (!mounted || pendingCapture.value?.path != capture.path) return;
      setState(() => _active = ProcessingScreen.steps.length);
      pendingCapture.value = capture.copyWith(image: image, outcome: outcome);
      // every photo is confirmed by the user before it becomes a result
      router.pushReplacement(Routes.calibrate(newMeasurementId));
    } catch (_) {
      if (!mounted) return;
      showSurfSnack(
        messenger,
        'Foto tidak dapat dibaca. Coba foto lain.',
        success: false,
      );
      pendingCapture.value = null;
      router.canPop() ? router.pop() : router.go(Routes.home);
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (pendingCapture.value case final capture?)
            CapturedImage(path: capture.path, fit: BoxFit.cover)
          else
            Image.asset(
              Drops.ptfe.asset,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ColoredBox(color: t.background.withValues(alpha: 0.5)),
          // Scan line sweeping over the drop.
          if (!MediaQuery.disableAnimationsOf(context))
            AnimatedBuilder(
              animation: _scan,
              builder: (context, _) => Align(
                alignment: Alignment(
                  0,
                  -0.8 + 1.2 * Curves.easeInOut.transform(_scan.value),
                ),
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    color: SurfTokens.water,
                    boxShadow: [
                      BoxShadow(
                        color: SurfTokens.water.withValues(alpha: 0.6),
                        blurRadius: 18,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 40 + MediaQuery.paddingOf(context).bottom,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: t.surface.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(SurfTokens.radiusCard),
                border: Border.all(color: t.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'MEMPROSES',
                    style: SurfFonts.monoStyle(
                      fontSize: 12,
                      color: t.mutedForeground,
                    ).copyWith(letterSpacing: 2.4),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Menganalisis tetesan',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 20),
                  Semantics(
                    liveRegion: true,
                    child: Column(
                      children: [
                        for (final (i, label)
                            in ProcessingScreen.steps.indexed) ...[
                          if (i > 0) const SizedBox(height: 12),
                          _StepRow(
                            label: label,
                            state: i < _active
                                ? _StepState.done
                                : i == _active
                                ? _StepState.active
                                : _StepState.pending,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _StepState { done, active, pending }

class _StepRow extends StatelessWidget {
  const _StepRow({required this.label, required this.state});

  final String label;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final icon = switch (state) {
      _StepState.done => Container(
        width: 20,
        height: 20,
        decoration: const BoxDecoration(
          color: SurfTokens.verified,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.check, size: 14, color: t.background),
      ),
      _StepState.active => const SizedBox(
        width: 20,
        height: 20,
        child: Padding(
          padding: EdgeInsets.all(2),
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: SurfTokens.water,
          ),
        ),
      ),
      _StepState.pending => Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: t.hairline),
        ),
      ),
    };
    final status = switch (state) {
      _StepState.done => 'selesai',
      _StepState.active => 'sedang berjalan',
      _StepState.pending => 'menunggu',
    };
    return Semantics(
      label: '$label, $status',
      excludeSemantics: true,
      child: Row(
        children: [
          icon,
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: state == _StepState.pending
                  ? t.mutedForeground
                  : t.foreground,
            ),
          ),
        ],
      ),
    );
  }
}
