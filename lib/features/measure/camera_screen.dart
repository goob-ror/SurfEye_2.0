import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../ui/surf_card.dart';
import 'capture.dart';

/// Live capture with the back camera: tap to focus, pinch to zoom. When the
/// camera can't be opened (no permission, emulator, tests) the shutter falls
/// back to the system camera app.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _unavailable = false;
  bool _taking = false;
  double _minZoom = 1, _maxZoom = 1, _zoom = 1, _zoomStart = 1;
  Offset? _focusAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  Future<void> _open() async {
    try {
      // some hosts never answer the plugin call: give up after a moment
      final cams = await availableCameras().timeout(const Duration(seconds: 3));
      if (cams.isEmpty) throw CameraException('none', 'no camera');
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        ResolutionPreset.max,
        enableAudio: false,
      );
      await c.initialize();
      await c.setFlashMode(FlashMode.off).catchError((_) {});
      _minZoom = await c.getMinZoomLevel();
      _maxZoom = math.min(8, await c.getMaxZoomLevel());
      _zoom = _minZoom;
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _controller = c;
        _unavailable = false;
      });
    } catch (_) {
      if (mounted) setState(() => _unavailable = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (c != null) {
        _controller = null;
        c.dispose();
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed &&
        c == null &&
        !_unavailable) {
      _open();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _shoot() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      await pickAndAnalyze(context, CaptureSource.camera, replace: true);
      return;
    }
    if (_taking) return;
    setState(() => _taking = true);
    try {
      final file = await c.takePicture();
      if (!mounted) return;
      startAnalysis(context, file.path, CaptureSource.camera, replace: true);
    } catch (_) {
      if (mounted) {
        showSurfSnack(
          ScaffoldMessenger.of(context),
          'Gagal mengambil foto. Coba lagi.',
          success: false,
        );
      }
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  void _focus(Offset local, Size size) {
    final c = _controller;
    if (c == null) return;
    final p = Offset(
      (local.dx / size.width).clamp(0.0, 1.0),
      (local.dy / size.height).clamp(0.0, 1.0),
    );
    c.setFocusPoint(p).catchError((_) {});
    c.setExposurePoint(p).catchError((_) {});
    setState(() => _focusAt = local);
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted && _focusAt == local) setState(() => _focusAt = null);
    });
  }

  Widget _preview(ThemeData theme) {
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      return ColoredBox(
        color: SurfTokens.charcoal,
        child: _unavailable
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.no_photography_outlined,
                        color: SurfTokens.paper,
                        size: 40,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Pratinjau kamera tidak tersedia. Tombol rana akan '
                        'membuka aplikasi kamera perangkat.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: SurfTokens.paper,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : null,
      );
    }
    // preview size is reported in landscape; the app is portrait-only
    final ps = c.value.previewSize ?? const Size(1920, 1080);
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onTapUp: (d) => _focus(d.localPosition, box.biggest),
        onScaleStart: (_) => _zoomStart = _zoom,
        onScaleUpdate: (d) {
          final z = (_zoomStart * d.scale).clamp(_minZoom, _maxZoom);
          if ((z - _zoom).abs() < 0.01) return;
          setState(() => _zoom = z);
          c.setZoomLevel(z).catchError((_) {});
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: ps.height,
                  height: ps.width,
                  child: CameraPreview(c),
                ),
              ),
            ),
            if (_focusAt case final f?)
              Positioned(
                left: f.dx - 32,
                top: f.dy - 32,
                child: IgnorePointer(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: SurfTokens.signal, width: 2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final chip = SurfFonts.monoStyle(fontSize: 12, color: SurfTokens.paper);
    final live = _controller?.value.isInitialized ?? false;

    Widget pill(String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: ShapeDecoration(
        color: SurfTokens.charcoal.withValues(alpha: 0.7),
        shape: const StadiumBorder(),
      ),
      child: Text(text, style: chip),
    );

    return Scaffold(
      backgroundColor: SurfTokens.charcoal,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            label: 'Pratinjau kamera',
            child: _preview(Theme.of(context)),
          ),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.25, 0.7, 1],
                  colors: [
                    SurfTokens.charcoal.withValues(alpha: 0.7),
                    SurfTokens.charcoal.withValues(alpha: 0),
                    SurfTokens.charcoal.withValues(alpha: 0),
                    SurfTokens.charcoal.withValues(alpha: 0.9),
                  ],
                ),
              ),
            ),
          ),
          // Framing guide with the expected baseline.
          IgnorePointer(
            child: LayoutBuilder(
              builder: (context, c) => Padding(
                padding: EdgeInsets.fromLTRB(
                  40,
                  c.maxHeight * 0.30,
                  40,
                  c.maxHeight * 0.34,
                ),
                child: CustomPaint(
                  painter: _DashedFramePainter(
                    SurfTokens.paper.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Kembali ke beranda',
                        color: SurfTokens.paper,
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go(Routes.home),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      const Spacer(),
                      if (live) pill('${_zoom.toStringAsFixed(1)}×'),
                    ],
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 40),
                  child: Column(
                    children: [
                      Text(
                        'Sejajarkan kamera dengan permukaan, tetesan di '
                        'tengah bingkai. Ketuk untuk fokus, cubit untuk '
                        'memperbesar.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: SurfTokens.paper.withValues(alpha: 0.9),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton.outlined(
                            tooltip: 'Unggah dari galeri',
                            onPressed: () => pickAndAnalyze(
                              context,
                              CaptureSource.gallery,
                              replace: true,
                            ),
                            color: SurfTokens.paper,
                            style: IconButton.styleFrom(
                              side: BorderSide(
                                color: SurfTokens.paper.withValues(alpha: 0.4),
                              ),
                              backgroundColor: SurfTokens.charcoal.withValues(
                                alpha: 0.6,
                              ),
                            ),
                            icon: const Icon(Icons.file_upload_outlined),
                          ),
                          _ShutterButton(
                            busy: _taking,
                            primary: t.primary,
                            onTap: _shoot,
                          ),
                          const SizedBox(width: 48),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({
    required this.onTap,
    required this.primary,
    this.busy = false,
  });

  final VoidCallback onTap;
  final Color primary;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Ambil foto',
      excludeSemantics: true,
      child: Material(
        type: MaterialType.circle,
        color: Colors.transparent,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: Container(
            width: 80,
            height: 80,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: SurfTokens.paper, width: 4),
            ),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: busy ? primary.withValues(alpha: 0.5) : primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedFramePainter extends CustomPainter {
  _DashedFramePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(SurfTokens.radiusCard),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final ui.PathMetric m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedFramePainter old) => old.color != color;
}
