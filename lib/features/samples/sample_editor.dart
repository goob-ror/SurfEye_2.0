import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/surf_tokens.dart';
import '../../data/app_data.dart';
import '../../data/models.dart';
import '../../ui/surf_card.dart';

/// Add a new sample ([existing] null) or edit one. Returns the saved sample,
/// or null when cancelled.
Future<Sample?> showSampleEditor(BuildContext context, {Sample? existing}) =>
    showDialog<Sample>(
      context: context,
      builder: (_) => _SampleEditor(existing: existing),
    );

class _SampleEditor extends StatefulWidget {
  const _SampleEditor({this.existing});

  final Sample? existing;

  @override
  State<_SampleEditor> createState() => _SampleEditorState();
}

class _SampleEditorState extends State<_SampleEditor> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _notes = TextEditingController(text: widget.existing?.notes);
  late final _min = TextEditingController(
    text: _fmt(widget.existing?.reference?.min),
  );
  late final _max = TextEditingController(
    text: _fmt(widget.existing?.reference?.max),
  );
  final _form = GlobalKey<FormState>();
  bool _saving = false;

  static String _fmt(double? v) => v == null
      ? ''
      : v == v.roundToDouble()
      ? v.round().toString()
      : v.toString();

  static double? _num(String s) =>
      double.tryParse(s.trim().replaceAll(',', '.'));

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final repo = context.appData.samples;
    final min = _num(_min.text), max = _num(_max.text);
    final ref = min != null && max != null ? ReferenceRange(min, max) : null;
    final e = widget.existing;
    final Sample saved;
    if (e == null) {
      saved = await repo.add(
        name: _name.text,
        notes: _notes.text,
        reference: ref,
      );
    } else {
      saved = e.copyWith(
        name: _name.text.trim(),
        notes: _notes.text.trim(),
        reference: () => ref,
      );
      await repo.update(saved);
    }
    if (mounted) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.surf;
    final repo = context.appData.samples;
    final numFormat = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];
    String? range(String? _) {
      final a = _min.text.trim(), b = _max.text.trim();
      if (a.isEmpty && b.isEmpty) return null;
      final min = _num(a), max = _num(b);
      if (min == null || max == null) return 'Isi keduanya atau kosongkan';
      if (min < 0 || max > 180 || min > max) return '0–180°, min ≤ maks';
      return null;
    }

    return AlertDialog(
      backgroundColor: t.surfaceRaised,
      title: Text(widget.existing == null ? 'Sampel baru' : 'Ubah sampel'),
      content: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                autofocus: widget.existing == null,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nama sampel',
                  hintText: 'mis. Aluminium, Akrilik',
                ),
                validator: (v) {
                  final n = v?.trim() ?? '';
                  if (n.isEmpty) return 'Nama wajib diisi';
                  if (n.length > 40) return 'Maksimal 40 karakter';
                  if (repo.nameTaken(n, exceptId: widget.existing?.id)) {
                    return 'Nama sudah dipakai';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Keterangan (opsional)',
                  hintText: 'Material, coating, perlakuan',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Rentang referensi (opsional)',
                style: TextStyle(fontSize: 13, color: t.mutedForeground),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _min,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: numFormat,
                      decoration: const InputDecoration(labelText: 'Min °'),
                      validator: range,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _max,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: numFormat,
                      decoration: const InputDecoration(labelText: 'Maks °'),
                      validator: (_) => null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

/// Confirms and deletes [sample] together with its measurements. Returns
/// true when deleted.
Future<bool> confirmDeleteSample(BuildContext context, Sample sample) async {
  final data = context.appData;
  final n = data.measurements.forSample(sample.id).length;
  final t = context.surf;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: t.surfaceRaised,
      icon: const Icon(Icons.delete_outline, color: SurfTokens.signal),
      title: Text('Hapus sampel ${sample.name}?'),
      content: Text(
        n == 0
            ? 'Sampel ini belum punya pengukuran.'
            : '$n pengukuran sampel ini beserta fotonya ikut dihapus '
                  'permanen. Tindakan ini tidak bisa dibatalkan.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  await data.measurements.deleteForSample(sample.id);
  await data.samples.delete(sample.id);
  showSurfSnack(messenger, 'Sampel ${sample.name} dihapus');
  return true;
}
