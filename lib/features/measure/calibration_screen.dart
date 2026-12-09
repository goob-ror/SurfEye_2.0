import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/app_data.dart';
import '../../engine/analysis.dart';
import '../../engine/geometry.dart';
import '../../engine/image_ops.dart';
import '../../ui/analysis_overlay.dart' show dashedLine, paintAngleMarker;
import '../../ui/captured_image.dart';
import '../../ui/screen_header.dart';
import '../../ui/surf_card.dart';
import 'analysis_service.dart';
import 'capture.dart';

/// Detect-then-confirm editor: drop area (blue box), baseline (orange line)
/// and the fitted ellipse with its tangents, re-measured live while any of
/// them is dragged. "Deteksi tetesan" fits the ellipse inside the area,
/// "Konfirmasi" accepts what is shown.
class CalibrationScreen extends StatefulWidget {
  const CalibrationScreen({
    super.key,
    required this.measurementId,
    this.fromResults = false,
  });

  /// A stored id, or [newMeasurementId] for the pending photo.
  final String measurementId;

  /// Opened from the results page: go back to it when done.
  final bool fromResults;

  static const editorAspect = 3 / 4;

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

enum _Target {
  p1,
  p2,
  tl,
  tr,
  bl,
  br,
  box,
  drawArea,
  drawLine,
  eCenter,
  eA1,
  eA2,
  eB1,
  eB2,
}

bool _isEllipseTarget(_Target? t) =>
    t == _Target.eCenter ||
    t == _Target.eA1 ||
    t == _Target.eA2 ||
    t == _Target.eB1 ||
    t == _Target.eB2;

/// What a drag on the photo does.
enum _Tool { area, baseline, ellipse }

/// Grab points of an ellipse: centre and both ends of both axes.
List<(_Target, Pt)> _ellipseHandles(EllipseParams e) => [
  (_Target.eCenter, Pt(e.cx, e.cy)),
  (_Target.eA1, e.pointAt(0)),
  (_Target.eA2, e.pointAt(math.pi)),
  (_Target.eB1, e.pointAt(math.pi / 2)),
  (_Target.eB2, e.pointAt(-math.pi / 2)),
];

class _CalibrationScreenState extends State<CalibrationScreen> {
  String? _path;
  GrayImage? _image;
  DropSetup? _setup;
  Rect? _view;
  bool _whole = false;
  bool _busy = false;
  bool _loading = true;
  bool _missing = false;

  /// Explanation shown above the editor.
  String? _message;
  bool _messageIsWarning = true;

  _Tool _tool = _Tool.area;
  _Target? _drag;
  Pt? _drawStart; // image px where a new box / line began
  DropSetup? _beforeDraw;
  Offset? _loupeAt; // screen position of the dragged baseline handle

  /// Ellipse shown and measured (image px), null before a detection.
  EllipseParams? _ellipse;

  /// Engine run the ellipse came from, and the setup it measured.
  DropAnalysis? _result;
  DropSetup? _resultSetup;

  /// The user moved or reshaped the ellipse by hand.
  bool _edited = false;

  bool get _isNew => widget.measurementId == newMeasurementId;

  /// Live angles of [_ellipse] on the current baseline.
  EllipseContact? get _live {
    final e = _ellipse, s = _setup;
    if (e == null || s == null) return null;
    return measureEllipse(e, s.p1, s.p2);
  }

  /// The engine result still describes what is on screen.
  bool get _resultCurrent =>
      _result != null && !_edited && identical(_resultSetup, _setup);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (_isNew) {
      final c = pendingCapture.value;
      if (c == null || c.image == null) {
        setState(() {
          _loading = false;
          _missing = true;
        });
        return;
      }
      _path = c.path;
      _image = c.image;
      final o = c.outcome;
      _setup = o?.setup;
      _result = o?.result;
      _resultSetup = _setup;
      _ellipse = o?.ellipse;
      if (o != null) _describe(o);
    } else {
      final m = context.appData.measurements.byId(widget.measurementId);
      if (m == null || m.imagePath == null) {
        setState(() {
          _loading = false;
          _missing = true;
        });
        return;
      }
      _path = m.imagePath;
      try {
        _image = await context.appData.analysis.decode(m.imagePath!);
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _missing = true;
        });
        return;
      }
      final a = m.analysis;
      if (a != null) {
        final f = _image!.width / a.imageWidth;
        _setup = f == 1 ? a.setup : a.setup.scale(f);
        _ellipse = f == 1 ? a.ellipse : a.ellipse?.scale(f);
        _edited = a.manual;
        if (f == 1) _result = a;
        _resultSetup = _setup;
      }
      _messageIsWarning = false;
      _message = _ellipse == null
          ? 'Tandai area tetesan dan garis dasar, lalu tekan Deteksi tetesan.'
          : 'Sesuaikan garis dasar atau elips, lalu tekan Konfirmasi.';
    }
    if (!mounted) return;
    setState(() {
      _setup ??= _defaultSetup(_image!);
      if (_ellipse != null) _tool = _Tool.baseline;
      _view = _zoomView();
      _loading = false;
    });
  }

  /// A centred guess used when nothing was detected.
  static DropSetup _defaultSetup(GrayImage img) {
    final w = img.width.toDouble(), h = img.height.toDouble();
    final roi = Box(w * 0.25, h * 0.45, w * 0.5, h * 0.2);
    final y = roi.bottom - roi.height * 0.1;
    return DropSetup(roi: roi, p1: Pt(roi.left, y), p2: Pt(roi.right, y));
  }

  Rect _zoomView() {
    final img = _image!;
    const aspect = CalibrationScreen.editorAspect;
    if (_whole) {
      final h = img.height.toDouble();
      final w = math.max(img.width.toDouble(), h * aspect);
      final hh = w / aspect;
      return Rect.fromLTWH((img.width - w) / 2, (img.height - hh) / 2, w, hh);
    }
    final s = _setup!;
    final r = s.roi;
    var w = math.max(r.width * 1.8, r.height * 2.2 * aspect);
    w = math.max(w, 60);
    w = math.min(w, img.width.toDouble());
    final h = w / aspect;
    var left = r.left + r.width / 2 - w / 2;
    var top = r.top + r.height / 2 - h / 2;
    left = left.clamp(0, math.max(0, img.width - w));
    if (h <= img.height) top = top.clamp(0, img.height - h);
    return Rect.fromLTWH(left, top, w, h);
  }

  // ── Dragging ─────────────────────────────────────────────────────────────

  Offset _toScreen(Pt p, double s) =>
      Offset((p.x - _view!.left) * s, (p.y - _view!.top) * s);

  _Target? _hit(Offset pos, double s) {
    final st = _setup!;
    const tol = 28.0;
    final r = st.roi;
    final e = _ellipse;
    final editEllipse = _tool == _Tool.ellipse && e != null;
    final cands = <(_Target, Offset)>[
      (_Target.p1, _toScreen(st.p1, s)),
      (_Target.p2, _toScreen(st.p2, s)),
      if (editEllipse)
        for (final (t, h) in _ellipseHandles(e)) (t, _toScreen(h, s))
      else ...[
        (_Target.tl, _toScreen(Pt(r.left, r.top), s)),
        (_Target.tr, _toScreen(Pt(r.right, r.top), s)),
        (_Target.bl, _toScreen(Pt(r.left, r.bottom), s)),
        (_Target.br, _toScreen(Pt(r.right, r.bottom), s)),
      ],
    ];
    _Target? best;
    var bestD = tol;
    for (final (t, o) in cands) {
      final d = (o - pos).distance;
      if (d < bestD) {
        bestD = d;
        best = t;
      }
    }
    if (best != null) return best;
    // with the ellipse tool a drag anywhere moves the ellipse
    if (editEllipse) return _Target.eCenter;
    // empty photo (or the line tool anywhere): draw a new shape
    if (_tool == _Tool.baseline) return _Target.drawLine;
    final tl = _toScreen(Pt(r.left, r.top), s);
    final br = _toScreen(Pt(r.right, r.bottom), s);
    if (Rect.fromPoints(tl, br).contains(pos)) return _Target.box;
    return _Target.drawArea;
  }

  Pt _toImage(Offset screen, double s) {
    final w = _image!.width.toDouble(), h = _image!.height.toDouble();
    return Pt(
      (_view!.left + screen.dx / s).clamp(0, w - 1),
      (_view!.top + screen.dy / s).clamp(0, h - 1),
    );
  }

  /// Drawing a new box or baseline from [_drawStart] to [screen].
  void _draw(Offset screen, double s) {
    final a = _drawStart!, b = _toImage(screen, s);
    final st = _setup!;
    setState(() {
      if (_drag == _Target.drawLine) {
        // keep p1 on the left so the frame points the right way
        final (p1, p2) = a.x <= b.x ? (a, b) : (b, a);
        _setup = DropSetup(roi: st.roi, p1: p1, p2: p2);
        _loupeAt = _toScreen(b, s);
        return;
      }
      final roi = Box(
        math.min(a.x, b.x),
        math.min(a.y, b.y),
        (a.x - b.x).abs(),
        (a.y - b.y).abs(),
      );
      // A baseline outside the new box is useless: put it near the box
      // bottom until the user draws their own.
      var p1 = st.p1, p2 = st.p2;
      final midY = (p1.y + p2.y) / 2;
      if (midY < roi.top + roi.height * 0.5 || midY > roi.bottom + 4) {
        final y = roi.bottom - roi.height * 0.08;
        p1 = Pt(roi.left, y);
        p2 = Pt(roi.right, y);
      }
      _setup = DropSetup(roi: roi, p1: p1, p2: p2);
    });
  }

  /// Reshapes the ellipse for a handle dragged to [screen].
  void _dragEllipse(Offset screen, Offset deltaScreen, double s) {
    final e = _ellipse!;
    const minAxis = 3.0;
    final EllipseParams next;
    switch (_drag) {
      case _Target.eA1 || _Target.eA2:
        // the axis end follows the finger: length and rotation
        final f = _toImage(screen, s);
        final v = Pt(f.x - e.cx, f.y - e.cy);
        final sign = _drag == _Target.eA1 ? 1.0 : -1.0;
        next = e.copyWith(
          rx: math.max(minAxis, v.length),
          angle: math.atan2(v.y * sign, v.x * sign),
        );
      case _Target.eB1 || _Target.eB2:
        // the other axis: length only, along its own direction
        final f = _toImage(screen, s);
        final v = Pt(f.x - e.cx, f.y - e.cy);
        final b = Pt(-math.sin(e.angle), math.cos(e.angle));
        next = e.copyWith(ry: math.max(minAxis, (v.x * b.x + v.y * b.y).abs()));
      default:
        next = e.copyWith(
          cx: e.cx + deltaScreen.dx / s,
          cy: e.cy + deltaScreen.dy / s,
        );
    }
    setState(() {
      _ellipse = next;
      _edited = true;
    });
  }

  void _move(Offset deltaScreen, double s) {
    final st = _setup!;
    final dx = deltaScreen.dx / s, dy = deltaScreen.dy / s;
    final w = _image!.width.toDouble(), h = _image!.height.toDouble();
    Pt clampPt(Pt p) => Pt(p.x.clamp(0, w - 1), p.y.clamp(0, h - 1));
    var l = st.roi.left, t = st.roi.top, r = st.roi.right, b = st.roi.bottom;
    const minSize = 12.0;
    var p1 = st.p1, p2 = st.p2;
    switch (_drag) {
      case _Target.p1:
        p1 = clampPt(p1 + Pt(dx, dy));
      case _Target.p2:
        p2 = clampPt(p2 + Pt(dx, dy));
      case _Target.tl:
        l = math.min(l + dx, r - minSize);
        t = math.min(t + dy, b - minSize);
      case _Target.tr:
        r = math.max(r + dx, l + minSize);
        t = math.min(t + dy, b - minSize);
      case _Target.bl:
        l = math.min(l + dx, r - minSize);
        b = math.max(b + dy, t + minSize);
      case _Target.br:
        r = math.max(r + dx, l + minSize);
        b = math.max(b + dy, t + minSize);
      case _Target.box:
        final mx = dx.clamp(-l, w - r), my = dy.clamp(-t, h - b);
        l += mx;
        r += mx;
        t += my;
        b += my;
        // the baseline moves with the area
        p1 = p1 + Pt(mx, my);
        p2 = p2 + Pt(mx, my);
      default:
        return;
    }
    l = l.clamp(0, w);
    r = r.clamp(0, w);
    t = t.clamp(0, h);
    b = b.clamp(0, h);
    setState(() {
      _setup = DropSetup(roi: Box(l, t, r - l, b - t), p1: p1, p2: p2);
      if (_drag == _Target.p1) _loupeAt = _toScreen(p1, s);
      if (_drag == _Target.p2) _loupeAt = _toScreen(p2, s);
    });
  }

  void _endDrag() {
    final drew = _drag == _Target.drawArea;
    setState(() {
      final st = _setup!;
      // a tap (or a tiny drag) must not leave a degenerate box or line
      if (_drag == _Target.drawArea &&
          (st.roi.width < 12 || st.roi.height < 12)) {
        _setup = _beforeDraw ?? st;
      }
      if (_drag == _Target.drawLine && (st.p2 - st.p1).length < 12) {
        _setup = _beforeDraw ?? st;
      }
      _drag = null;
      _drawStart = null;
      _loupeAt = null;
    });
    final kept = drew && !identical(_setup, _beforeDraw);
    _beforeDraw = null;
    if (kept) _placeBaseline();
  }

  /// Finds the substrate under a freshly drawn area and puts the baseline
  /// there (SurfEye 1 did the same before every detection).
  Future<void> _placeBaseline() async {
    final drawn = _setup!;
    final g = await context.appData.analysis.findBaseline(_image!, drawn.roi);
    // the user may have moved on meanwhile; never overwrite their edit
    if (!mounted || !identical(_setup, drawn)) return;
    setState(() {
      _messageIsWarning = g == null;
      if (g == null) {
        _message =
            'Garis dasar tidak terdeteksi. Gambar garis dasar di permukaan, '
            'dari titik kontak kiri ke kanan.';
        return;
      }
      // the surface just below a box drawn a little short: grow the box
      // to it, so the fit and the line both stay inside the area
      var roi = drawn.roi;
      final lowest = math.max(g.p1.y, g.p2.y);
      final pad = math.max(4.0, 0.04 * roi.height);
      if (lowest + pad > roi.bottom) {
        final bottom = math.min(_image!.height.toDouble(), lowest + pad);
        roi = Box(roi.left, roi.top, roi.width, bottom - roi.top);
      }
      _setup = DropSetup(roi: roi, p1: g.p1, p2: g.p2);
      _message = _ellipse == null
          ? 'Garis dasar ditempatkan otomatis. Periksa posisinya, lalu tekan '
                'Deteksi tetesan.'
          : 'Garis dasar ditempatkan otomatis. Tekan Deteksi ulang untuk '
                'mencocokkan elips di area baru.';
    });
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  /// Message card text for an engine run.
  void _describe(AnalysisOutcome o) {
    _messageIsWarning = o.result == null || o.needsCalibration;
    if (o.error case final err?) {
      _message = o.ellipse != null
          ? err
          : '$err Gambar kotak di sekitar tetesan dan garis dasar di '
                'permukaannya, lalu tekan Deteksi tetesan.';
    } else if (o.needsCalibration) {
      _message =
          '${o.result!.reviewReason ?? 'Hasil kurang yakin'}. Periksa elips '
          'dan garis singgung, lalu tekan Konfirmasi.';
    } else {
      _message =
          'Elips terdeteksi. Periksa garis singgung, lalu tekan Konfirmasi.';
    }
  }

  void _applyOutcome(AnalysisOutcome o, {required bool auto}) {
    if (o.setup != null) _setup = o.setup;
    // a failed run without any ellipse keeps the previous one on screen
    if (o.ellipse != null || auto) {
      _ellipse = o.ellipse;
      _result = o.result;
      _resultSetup = _setup;
      _edited = false;
    }
    if (_ellipse != null && _tool == _Tool.area) _tool = _Tool.baseline;
    if (_ellipse == null && _tool == _Tool.ellipse) _tool = _Tool.area;
    if (auto && o.setup != null) _whole = false;
    _view = _zoomView();
    _describe(o);
  }

  /// Fits the ellipse inside the current area and baseline.
  Future<void> _detect() async {
    setState(() => _busy = true);
    final o = await context.appData.analysis.analyze(_image!, setup: _setup);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _applyOutcome(o, auto: false);
    });
  }

  /// Finds the drop and baseline from scratch.
  Future<void> _autoDetect() async {
    setState(() => _busy = true);
    final o = await context.appData.analysis.analyze(_image!);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _applyOutcome(o, auto: true);
    });
  }

  /// Accepts what is on screen.
  Future<void> _confirm() async {
    final router = GoRouter.of(context);
    final data = context.appData;
    final setup = _setup!;
    final img = _image!;
    setState(() => _busy = true);
    DropAnalysis? r;
    if (_resultCurrent) {
      r = _result;
    } else if (!_edited) {
      // the engine's ellipse on a moved baseline: measure again so the fit
      // (and Young–Laplace) uses the new contact line
      final o = await data.analysis.analyze(img, setup: setup);
      if (!mounted) return;
      r = o.result;
    }
    try {
      r ??= manualAnalysis(
        imageWidth: img.width,
        imageHeight: img.height,
        setup: setup,
        ellipse: _ellipse!,
      );
    } on AnalysisException catch (e) {
      setState(() {
        _busy = false;
        _messageIsWarning = true;
        _message = e.message;
      });
      return;
    }
    if (_isNew) {
      final c = pendingCapture.value;
      if (c != null) {
        pendingCapture.value = c.copyWith(
          outcome: AnalysisOutcome(result: r, setup: setup),
        );
      }
    } else {
      final m = data.measurements.byId(widget.measurementId);
      if (m != null) await data.measurements.update(m.withAnalysis(r));
    }
    if (!mounted) return;
    if (widget.fromResults && router.canPop()) {
      router.pop();
    } else {
      router.pushReplacement(Routes.results(widget.measurementId));
    }
  }

  void _toggleWhole() => setState(() {
    _whole = !_whole;
    _view = _zoomView();
  });

  // ── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final header = ScreenHeader(
      eyebrow: _isNew
          ? 'Kalibrasi · foto baru'
          : 'Kalibrasi · ${widget.measurementId}',
      title: 'Deteksi & konfirmasi',
      onBack: () => context.canPop() ? context.pop() : context.go(Routes.home),
    );
    if (_loading) {
      return Scaffold(
        body: ScreenBody(
          children: [
            header,
            const Center(child: CircularProgressIndicator()),
          ],
        ),
      );
    }
    if (_missing) {
      return Scaffold(
        body: ScreenBody(
          children: [
            header,
            const EmptyState(
              icon: Icons.image_not_supported_outlined,
              title: 'Foto tidak tersedia',
              message: 'Foto pengukuran ini tidak ditemukan di perangkat.',
            ),
          ],
        ),
      );
    }
    final muted = TextStyle(fontSize: 13, color: t.mutedForeground);

    return Scaffold(
      body: ScreenBody(
        children: [
          header,
          if (_message case final msg?)
            _notice(context, msg, warning: _messageIsWarning, live: true),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  for (final (i, (tool, label, icon)) in [
                    (_Tool.area, 'Area', Icons.crop_free),
                    (_Tool.baseline, 'Garis dasar', Icons.horizontal_rule),
                    if (_ellipse != null)
                      (_Tool.ellipse, 'Elips', Icons.circle_outlined),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceTile(
                        label: label,
                        icon: icon,
                        selected: _tool == tool,
                        onTap: () => setState(() => _tool = tool),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(switch (_tool) {
                _Tool.area =>
                  'Seret di foto untuk menggambar kotak di sekitar tetesan. '
                      'Seret sudut biru untuk mengubah ukuran, seret bagian '
                      'dalam untuk memindahkan.',
                _Tool.baseline =>
                  'Seret dari titik kontak kiri ke titik kontak kanan untuk '
                      'menggambar garis dasar. Geser bulatan oranye untuk '
                      'menyetel dengan kaca pembesar.',
                _Tool.ellipse =>
                  'Seret elips untuk memindahkan. Titik besar mengubah '
                      'panjang dan rotasi, titik kecil mengubah lebarnya.',
              }, style: muted),
            ],
          ),
          _editor(context),
          if (_ellipse != null) _readout(context),
          Align(
            alignment: Alignment.centerRight,
            child: FilterPill(
              label: _whole ? 'Perbesar ke area' : 'Seluruh foto',
              selected: _whole,
              onTap: _toggleWhole,
            ),
          ),
          Column(
            children: [
              if (_ellipse == null)
                BigButton(
                  label: _busy ? 'Mendeteksi…' : 'Deteksi tetesan',
                  icon: Icons.center_focus_strong_outlined,
                  onPressed: _busy ? null : _detect,
                )
              else ...[
                BigButton(
                  label: _busy ? 'Memproses…' : 'Konfirmasi',
                  icon: Icons.check,
                  onPressed: _busy || _live == null ? null : _confirm,
                ),
                const SizedBox(height: 8),
                BigButton(
                  label: 'Deteksi ulang',
                  icon: Icons.center_focus_strong_outlined,
                  outlined: true,
                  onPressed: _busy ? null : _detect,
                ),
              ],
              const SizedBox(height: 8),
              BigButton(
                label: 'Deteksi otomatis',
                icon: Icons.auto_fix_high_outlined,
                outlined: true,
                onPressed: _busy ? null : _autoDetect,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _notice(
    BuildContext context,
    String msg, {
    required bool warning,
    bool live = false,
  }) {
    final c = warning ? SurfTokens.signal : SurfTokens.water;
    return Semantics(
      liveRegion: live,
      child: SurfCard(
        color: c.withValues(alpha: 0.10),
        borderColor: c.withValues(alpha: 0.6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              warning ? Icons.warning_amber_rounded : Icons.info_outline,
              size: 20,
              color: c,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                msg,
                style: TextStyle(fontSize: 14, color: context.surf.foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Live contact angles of the ellipse on screen.
  Widget _readout(BuildContext context) {
    final t = context.surf;
    final m = _live;
    if (m == null) {
      return _notice(
        context,
        'Elips tidak memotong garis dasar. Geser garis dasar ke titik kontak '
        'atau sesuaikan elips.',
        warning: true,
      );
    }
    final r = _resultCurrent ? _result : null;
    final yl = r != null && r.usedYoungLaplace ? r.thetaYL : null;
    Widget stat(String label, double v, {bool strong = false}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: t.mutedForeground)),
          const SizedBox(height: 2),
          Text(
            '${v.toStringAsFixed(1)}°',
            style: SurfFonts.monoStyle(
              fontSize: strong ? 22 : 18,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
            ).copyWith(color: t.foreground),
          ),
        ],
      ),
    );
    final note = yl != null
        ? 'Young–Laplace ${yl.toStringAsFixed(1)}° dipakai saat konfirmasi'
        : _edited
        ? 'Elips disesuaikan manual'
        : _result != null && !identical(_resultSetup, _setup)
        ? 'Garis dasar berubah · diukur ulang saat konfirmasi'
        : 'Fitting elips';
    return Semantics(
      container: true,
      label:
          'Sudut kontak elips: kiri ${m.thetaL.toStringAsFixed(1)}, kanan '
          '${m.thetaR.toStringAsFixed(1)}, rata-rata '
          '${m.mean.toStringAsFixed(1)} derajat. $note',
      excludeSemantics: true,
      child: SurfCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                stat('θ kiri', m.thetaL),
                stat('θ kanan', m.thetaR),
                stat('Rata-rata', m.mean, strong: true),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              note,
              style: TextStyle(fontSize: 12, color: t.mutedForeground),
            ),
          ],
        ),
      ),
    );
  }

  Widget _editor(BuildContext context) {
    final img = _image!;
    final view = _view!;
    return Semantics(
      label:
          'Editor area tetesan, garis dasar dan elips. Seret kotak, ujung '
          'garis atau titik elips.',
      child: AspectRatio(
        aspectRatio: CalibrationScreen.editorAspect,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(SurfTokens.radiusCard),
          child: ColoredBox(
            color: context.surf.surface,
            child: LayoutBuilder(
              builder: (context, c) {
                final s = c.maxWidth / view.width;
                return GestureDetector(
                  key: const ValueKey('calibration-editor'),
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onPanStart: (d) {
                    _drag = _hit(d.localPosition, s);
                    if (_drag == _Target.drawArea ||
                        _drag == _Target.drawLine) {
                      _drawStart = _toImage(d.localPosition, s);
                      _beforeDraw = _setup;
                    } else if (_drag == _Target.p1 || _drag == _Target.p2) {
                      setState(
                        () => _loupeAt = _toScreen(
                          _drag == _Target.p1 ? _setup!.p1 : _setup!.p2,
                          s,
                        ),
                      );
                    } else {
                      setState(() {}); // highlight the grabbed handle
                    }
                  },
                  onPanUpdate: (d) {
                    if (_drag == _Target.drawArea ||
                        _drag == _Target.drawLine) {
                      _draw(d.localPosition, s);
                    } else if (_isEllipseTarget(_drag)) {
                      _dragEllipse(d.localPosition, d.delta, s);
                    } else {
                      _move(d.delta, s);
                    }
                  },
                  onPanEnd: (_) => _endDrag(),
                  onPanCancel: _endDrag,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left: -view.left * s,
                        top: -view.top * s,
                        width: img.width * s,
                        height: img.height * s,
                        child: CapturedImage(path: _path!, fit: BoxFit.fill),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _SetupPainter(
                            setup: _setup!,
                            view: view,
                            scale: s,
                            active: _drag,
                            ellipse: _ellipse,
                            contact: _live,
                            editEllipse: _tool == _Tool.ellipse,
                          ),
                        ),
                      ),
                      if (_loupeAt case final at?)
                        Positioned(
                          left: at.dx - 55,
                          top: at.dy - 55 - 90,
                          child: const RawMagnifier(
                            size: Size(110, 110),
                            magnificationScale: 3,
                            focalPointOffset: Offset(0, 90),
                            decoration: MagnifierDecoration(
                              shape: CircleBorder(
                                side: BorderSide(
                                  color: SurfTokens.signal,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SetupPainter extends CustomPainter {
  _SetupPainter({
    required this.setup,
    required this.view,
    required this.scale,
    required this.active,
    this.ellipse,
    this.contact,
    this.editEllipse = false,
  });

  final DropSetup setup;
  final Rect view;
  final double scale;
  final _Target? active;
  final EllipseParams? ellipse;
  final EllipseContact? contact;
  final bool editEllipse;

  Offset _o(Pt p) =>
      Offset((p.x - view.left) * scale, (p.y - view.top) * scale);

  @override
  void paint(Canvas canvas, Size size) {
    final r = setup.roi;
    final rect = Rect.fromPoints(
      _o(Pt(r.left, r.top)),
      _o(Pt(r.right, r.bottom)),
    );
    // dim everything outside the drop area
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRect(rect),
      ),
      Paint()..color = SurfTokens.charcoal.withValues(alpha: 0.35),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = active == _Target.box ? 2.5 : 1.5
        ..color = SurfTokens.water.withValues(alpha: editEllipse ? 0.5 : 1),
    );
    if (!editEllipse) {
      for (final (t, c) in [
        (_Target.tl, rect.topLeft),
        (_Target.tr, rect.topRight),
        (_Target.bl, rect.bottomLeft),
        (_Target.br, rect.bottomRight),
      ]) {
        canvas.drawRect(
          Rect.fromCenter(center: c, width: 14, height: 14),
          Paint()..color = active == t ? SurfTokens.paper : SurfTokens.water,
        );
      }
    }

    if (ellipse case final e?) _paintEllipse(canvas, e);

    // baseline, extended across the view
    final a = _o(setup.p1), b = _o(setup.p2);
    final d = b - a;
    if (d.distance > 1) {
      final u = d / d.distance;
      dashedLine(
        canvas,
        a - u * 2000,
        b + u * 2000,
        Paint()
          ..color = SurfTokens.signal.withValues(alpha: 0.5)
          ..strokeWidth = 1,
        6,
        6,
      );
    }
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = SurfTokens.signal
        ..strokeWidth = 2,
    );
    for (final (t, c) in [(_Target.p1, a), (_Target.p2, b)]) {
      canvas.drawCircle(
        c,
        11,
        Paint()..color = SurfTokens.charcoal.withValues(alpha: 0.4),
      );
      canvas.drawCircle(
        c,
        11,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = active == t ? 3 : 2
          ..color = SurfTokens.signal,
      );
      canvas.drawCircle(c, 2, Paint()..color = SurfTokens.paper);
    }

    // live tangents and angles on top of everything
    if (contact case final m? when d.distance > 1) {
      final u = d / d.distance;
      final n = Offset(u.dy, -u.dx); // up, into the drop
      final arm = (math.min(size.width, size.height) * 0.16).clamp(20.0, 60.0);
      final cl = _o(m.contactL), cr = _o(m.contactR);
      paintAngleMarker(canvas, cl, u, n, -1, m.thetaL, arm);
      paintAngleMarker(canvas, cr, u, n, 1, m.thetaR, arm);
      for (final c in [cl, cr]) {
        canvas.drawCircle(c, 4, Paint()..color = SurfTokens.paper);
        canvas.drawCircle(
          c,
          4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = SurfTokens.charcoal,
        );
      }
    }
  }

  void _paintEllipse(Canvas canvas, EllipseParams e) {
    final c = _o(Pt(e.cx, e.cy));
    final oval = Rect.fromCenter(
      center: Offset.zero,
      width: 2 * e.rx * scale,
      height: 2 * e.ry * scale,
    );
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(e.angle)
      ..drawOval(
        oval,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = SurfTokens.charcoal.withValues(alpha: 0.5),
      )
      ..drawOval(
        oval,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = _isEllipseTarget(active) ? 2.5 : 1.8
          ..color = SurfTokens.paper,
      )
      ..restore();
    if (!editEllipse) return;
    for (final (t, h) in _ellipseHandles(e)) {
      final o = _o(h);
      final color = active == t ? SurfTokens.paper : SurfTokens.water;
      if (t == _Target.eCenter) {
        final p = Paint()
          ..color = color
          ..strokeWidth = 2;
        canvas
          ..drawLine(o - const Offset(8, 0), o + const Offset(8, 0), p)
          ..drawLine(o - const Offset(0, 8), o + const Offset(0, 8), p);
        continue;
      }
      final major = t == _Target.eA1 || t == _Target.eA2;
      canvas
        ..drawCircle(
          o,
          major ? 10 : 8,
          Paint()..color = SurfTokens.charcoal.withValues(alpha: 0.45),
        )
        ..drawCircle(o, major ? 7 : 5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_SetupPainter old) =>
      old.setup != setup ||
      old.view != view ||
      old.scale != scale ||
      old.active != active ||
      old.ellipse != ellipse ||
      old.contact != contact ||
      old.editEllipse != editEllipse;
}
