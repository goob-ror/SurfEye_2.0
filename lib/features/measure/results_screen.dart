import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/surf_tokens.dart';
import '../../data/app_data.dart';
import '../../data/format.dart';
import '../../data/models.dart';
import '../../engine/sfe.dart';
import '../../ui/angle_gauge.dart';
import '../../ui/class_chip.dart';
import '../../ui/measurement_image.dart';
import '../../ui/screen_header.dart';
import '../../ui/surf_card.dart';
import '../samples/sample_editor.dart';
import 'capture.dart';
import 'export_image.dart';

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key, required this.measurementId});

  /// A stored id, or [newMeasurementId] for the unsaved pending photo.
  final String measurementId;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  bool _saving = false;
  bool _exporting = false;

  Future<void> _saveToDevice(Measurement m) async {
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final where = await saveToDevice(
        m.imagePath!,
        m.id,
        analysis: m.analysis,
      );
      showSurfSnack(messenger, 'Gambar disimpan ke $where');
    } catch (_) {
      showSurfSnack(
        messenger,
        'Gagal menyimpan gambar ke perangkat.',
        success: false,
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  bool get _isNew => widget.measurementId == newMeasurementId;

  Future<void> _save(PendingCapture capture) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final data = context.appData;
    final repo = data.measurements;
    final m = capture.draft(id: repo.nextId())!;
    try {
      await repo.add(m, imagePath: m.imagePath);
      if (m.sampleId.isNotEmpty) await data.rememberSample(m.sampleId);
      await data.rememberLiquid(m.liquidId);
      pendingCapture.value = null;
      router.go(Routes.history);
      showSurfSnack(messenger, '${m.id} disimpan ke riwayat');
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      showSurfSnack(messenger, 'Gagal menyimpan. Coba lagi.', success: false);
    }
  }

  void _setSample(Measurement m, String sampleId) {
    if (_isNew) {
      final c = pendingCapture.value;
      if (c != null) pendingCapture.value = c.copyWith(sampleId: sampleId);
    } else {
      context.appData.measurements.update(m.copyWith(sampleId: sampleId));
    }
  }

  void _setLiquid(Measurement m, String liquidId) {
    if (_isNew) {
      final c = pendingCapture.value;
      if (c != null) pendingCapture.value = c.copyWith(liquidId: liquidId);
    } else {
      context.appData.measurements.update(m.copyWith(liquidId: liquidId));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isNew) {
      final m = context.repo.byId(widget.measurementId);
      return m == null ? const _MissingResult() : _body(context, m);
    }
    return ValueListenableBuilder(
      valueListenable: pendingCapture,
      builder: (context, capture, _) {
        final m = capture?.draft();
        return m == null ? const _MissingResult() : _body(context, m, capture);
      },
    );
  }

  Widget _body(BuildContext context, Measurement m, [PendingCapture? capture]) {
    final t = context.surf;
    final sample = context.samples.byId(m.sampleId);
    // classes and reference ranges describe water drops
    final ref = m.isWater ? sample?.reference : null;
    final a = m.analysis;
    String size(double mm, double? px) => px != null
        ? '${px.toStringAsFixed(0)} px'
        : '${mm.toStringAsFixed(2)} mm';

    return Scaffold(
      body: ScreenBody(
        children: [
          ScreenHeader(
            eyebrow: _isNew
                ? 'Belum disimpan · ${formatCapturedAt(m.capturedAt)}'
                : '${m.id} · ${formatCapturedAt(m.capturedAt)}'
                      '${m.isDemo ? ' · contoh' : ''}',
            title: 'Hasil pengukuran',
            onBack: () =>
                context.canPop() ? context.pop() : context.go(Routes.history),
          ),
          MeasurementImage(measurement: m, aspectRatio: 4 / 3),
          if (!m.isDemo)
            Semantics(
              label: 'Pilih sampel',
              container: true,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: [
                    for (final s in context.samples.items) ...[
                      FilterPill(
                        label: s.name,
                        selected: s.id == m.sampleId,
                        onTap: () => _setSample(m, s.id),
                      ),
                      const SizedBox(width: 8),
                    ],
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: const Text('Sampel baru'),
                      onPressed: () async {
                        final s = await showSampleEditor(context);
                        if (s != null && context.mounted) _setSample(m, s.id);
                      },
                    ),
                  ],
                ),
              ),
            ),
          if (!m.isDemo)
            Semantics(
              label: 'Pilih cairan uji',
              container: true,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: [
                    Icon(
                      Icons.water_drop_outlined,
                      size: 18,
                      color: t.mutedForeground,
                    ),
                    const SizedBox(width: 8),
                    for (final l in probeLiquids) ...[
                      FilterPill(
                        label: l.name,
                        selected: l.id == m.liquidId,
                        onTap: () => _setLiquid(m, l.id),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.isWater
                          ? sample?.name ?? noSampleName
                          : '${sample?.name ?? noSampleName} · ${m.liquid.name}',
                      style: TextStyle(fontSize: 14, color: t.mutedForeground),
                    ),
                    Text(
                      deg(m.angle),
                      style: SurfFonts.monoStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.w600,
                        color: t.foreground,
                      ),
                    ),
                    Text(
                      '±\u00A0${deg(m.uncertainty)} · kiri\u00A0${deg(m.angleL)} · kanan\u00A0${deg(m.angleR)}',
                      style: SurfFonts.monoStyle(
                        fontSize: 12,
                        color: t.mutedForeground,
                      ),
                    ),
                  ],
                ),
              ),
              if (m.isWater) ...[
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: ClassChip(m.classification),
                ),
              ],
            ],
          ),
          AngleGauge(value: m.angle),
          SpecGrid(
            children: [
              SpecTile(
                label: 'Bond number',
                value: m.bondNumber.toStringAsFixed(2),
              ),
              if (a != null) ...[
                SpecTile(
                  label: 'Sudut Y–L',
                  value: a.thetaYL == null ? '—' : deg(a.thetaYL!),
                ),
                SpecTile(
                  label: 'Sudut elips',
                  value: deg((a.ellipseL + a.ellipseR) / 2),
                ),
              ],
              SpecTile(
                label: 'RMS fit',
                value: '${m.fitRms.toStringAsFixed(2)} px',
              ),
              SpecTile(label: 'Kemiringan', value: deg(m.tiltDeg)),
              SpecTile(label: 'Lebar', value: size(m.widthMm, a?.widthPx)),
              SpecTile(label: 'Tinggi', value: size(m.heightMm, a?.heightPx)),
              SpecTile(label: 'Cairan', value: m.liquid.name),
              SpecTile(
                label: 'Referensi',
                value: ref?.label ?? '—',
                valueColor: ref == null
                    ? null
                    : ref.contains(m.angle)
                    ? t.successText
                    : t.warningText,
              ),
            ],
          ),
          if (m.needsReview)
            Semantics(
              liveRegion: true,
              child: SurfCard(
                color: SurfTokens.signal.withValues(alpha: 0.10),
                borderColor: SurfTokens.signal.withValues(alpha: 0.60),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 20,
                        color: SurfTokens.signal,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Perlu ditinjau',
                            style: TextStyle(fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            m.reviewReason!,
                            style: TextStyle(
                              fontSize: 14,
                              color: t.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Column(
            children: [
              if (_isNew && capture != null) ...[
                BigButton(
                  label: _saving ? 'Menyimpan…' : 'Simpan ke riwayat',
                  icon: Icons.save_outlined,
                  onPressed: _saving ? null : () => _save(capture),
                ),
                const SizedBox(height: 8),
              ],
              if (!m.isDemo && m.imagePath != null) ...[
                BigButton(
                  label: _exporting
                      ? 'Menyimpan gambar…'
                      : 'Simpan ke perangkat',
                  icon: Icons.download_outlined,
                  outlined: true,
                  onPressed: _exporting ? null : () => _saveToDevice(m),
                ),
                const SizedBox(height: 8),
              ],
              if (!m.isDemo) ...[
                BigButton(
                  label: 'Atur area & garis dasar',
                  icon: Icons.tune,
                  outlined: !m.needsReview || _isNew,
                  onPressed: () =>
                      context.push(Routes.calibrate(m.id, fromResults: true)),
                ),
                const SizedBox(height: 8),
              ],
              BigButton(
                label: 'Ukur ulang',
                outlined: true,
                onPressed: () => context.pushReplacement(Routes.camera),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MissingResult extends StatelessWidget {
  const _MissingResult();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: ScreenBody(
        children: [
          ScreenHeader(
            eyebrow: 'Hasil',
            title: 'Tidak ditemukan',
            showBack: true,
          ),
          EmptyState(
            icon: Icons.search_off,
            title: 'Data tidak ditemukan',
            message: 'Pengukuran ini mungkin sudah dihapus.',
          ),
        ],
      ),
    );
  }
}
