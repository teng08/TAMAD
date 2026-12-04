import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pdf/pdf_studio_service.dart';
import '../../core/security/app_settings_service.dart';
import '../../core/theme/tamad_theme.dart';
import '../../document_record.dart';
import '../../document_state.dart';

/// Visual electronic signature pad & document stamp studio.
/// Clearly distinguishes visual electronic signatures from CA cryptographic certificates.
class SignatureAndStampScreen extends ConsumerStatefulWidget {
  const SignatureAndStampScreen({required this.document, super.key});
  final DocumentRecord document;

  @override
  ConsumerState<SignatureAndStampScreen> createState() =>
      _SignatureAndStampScreenState();
}

class _SignatureAndStampScreenState
    extends ConsumerState<SignatureAndStampScreen> {
  final List<List<Offset>> _strokes = [];
  Color _inkColor = const Color(0xFF141824);
  int _targetPage = 0;
  String _placement = 'Bottom Right';
  String _selectedStamp = '';
  final _customStampController = TextEditingController();
  bool _saveForReuse = false;
  bool _applying = false;
  Uint8List? _selectedSavedSigBytes;
  String? _selectedSavedSigId;

  static const _placements = <(String, double, double)>[
    ('Bottom Right', 0.62, 0.80),
    ('Bottom Left', 0.08, 0.80),
    ('Bottom Center', 0.35, 0.80),
    ('Top Right', 0.62, 0.08),
    ('Center', 0.35, 0.45),
  ];

  @override
  void dispose() {
    _customStampController.dispose();
    super.dispose();
  }

  Future<Uint8List?> _renderDrawnSignaturePng() async {
    if (_strokes.isEmpty) return null;
    const width = 640.0;
    const height = 240.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, height));
    final paint = Paint()
      ..color = _inkColor
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 5.5
      ..style = PaintingStyle.stroke;

    // Normalize strokes from pad coordinates (approx 320x160) to crisp 640x240 PNG.
    double minX = double.infinity,
        minY = double.infinity,
        maxX = -double.infinity,
        maxY = -double.infinity;
    for (final stroke in _strokes) {
      for (final p in stroke) {
        if (p.dx < minX) minX = p.dx;
        if (p.dy < minY) minY = p.dy;
        if (p.dx > maxX) maxX = p.dx;
        if (p.dy > maxY) maxY = p.dy;
      }
    }
    final bw = (maxX - minX).clamp(10.0, double.infinity);
    final bh = (maxY - minY).clamp(10.0, double.infinity);
    final scale = ((width - 48) / bw).clamp(0.1, (height - 48) / bh);
    final ox = (width - bw * scale) / 2 - minX * scale;
    final oy = (height - bh * scale) / 2 - minY * scale;

    for (final stroke in _strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(
          Offset(stroke.first.dx * scale + ox, stroke.first.dy * scale + oy),
          3,
          Paint()..color = _inkColor,
        );
        continue;
      }
      final path = Path()
        ..moveTo(stroke.first.dx * scale + ox, stroke.first.dy * scale + oy);
      for (var i = 1; i < stroke.length; i++) {
        final prev = stroke[i - 1];
        final curr = stroke[i];
        final midX = ((prev.dx + curr.dx) / 2) * scale + ox;
        final midY = ((prev.dy + curr.dy) / 2) * scale + oy;
        path.quadraticBezierTo(
          prev.dx * scale + ox,
          prev.dy * scale + oy,
          midX,
          midY,
        );
      }
      canvas.drawPath(path, paint);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return byteData?.buffer.asUint8List();
  }

  Future<void> _applyToPdf() async {
    setState(() => _applying = true);
    try {
      Uint8List? sigBytes = _selectedSavedSigBytes;
      if (sigBytes == null && _strokes.isNotEmpty) {
        sigBytes = await _renderDrawnSignaturePng();
        if (sigBytes != null && _saveForReuse) {
          await ref
              .read(appSettingsProvider.notifier)
              .saveSignature(
                'Signature ${DateFormat.MMMd().format(DateTime.now())}',
                sigBytes,
              );
        }
      }

      final stampLabel = _selectedStamp == 'CUSTOM'
          ? _customStampController.text.trim()
          : _selectedStamp;
      if (sigBytes == null && stampLabel.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Draw/select a signature or choose a stamp first.'),
          ),
        );
        return;
      }

      final pos = _placements.firstWhere((e) => e.$1 == _placement);
      final stampColor = switch (_selectedStamp) {
        'APPROVED' => 0xFF1B5E20,
        'REVIEWED' => 0xFF1565C0,
        'DRAFT' => 0xFF6A1B9A,
        _ => 0xFFC62828,
      };

      await ref
          .read(documentsProvider.notifier)
          .rebuildWithOptions(
            widget.document.id,
            PdfBuildOptions(
              title: widget.document.name,
              paperSize: TamadPaperSize.fromId(widget.document.paperSizeId),
              embedSearchableOcr: widget.document.ocrText.trim().isNotEmpty,
              ocrText: widget.document.ocrText,
              signature: sigBytes == null
                  ? null
                  : SignaturePlacement(
                      pngBytes: sigBytes,
                      pageIndex: _targetPage,
                      xFraction: pos.$2,
                      yFraction: pos.$3,
                    ),
              stamp: stampLabel.isEmpty
                  ? null
                  : StampOverlay(
                      label: stampLabel,
                      pageIndex: _targetPage,
                      colorHex: stampColor,
                    ),
            ),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Applied to Page ${_targetPage + 1} and updated "${widget.document.name}.pdf".',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not apply signature/stamp: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final savedSigs = ref.watch(appSettingsProvider).value?.signatures ?? const [];
    final todayStamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final stampChoices = <String>[
      '',
      'APPROVED',
      'REVIEWED',
      'DRAFT',
      'CONFIDENTIAL',
      todayStamp,
      'CUSTOM',
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Sign & stamp PDF')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.elevatedSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                'Visual electronic signature only (stored locally on this device). Not a certificate-based cryptographic CA digital signature.',
                style: TextStyle(fontSize: 12, color: palette.secondaryText),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Draw signature',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _strokes.clear();
                    _selectedSavedSigBytes = null;
                    _selectedSavedSigId = null;
                  }),
                  child: const Text('Clear'),
                ),
              ],
            ),
            Container(
              height: 170,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: palette.border, width: 1.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: GestureDetector(
                  onPanStart: (d) => setState(() {
                    _selectedSavedSigBytes = null;
                    _selectedSavedSigId = null;
                    _strokes.add([d.localPosition]);
                  }),
                  onPanUpdate: (d) {
                    if (_strokes.isEmpty) return;
                    setState(() => _strokes.last.add(d.localPosition));
                  },
                  child: CustomPaint(
                    painter: _SignaturePadPainter(_strokes, _inkColor),
                    child: _strokes.isEmpty
                        ? Center(
                            child: Text(
                              'Sign here with finger or stylus',
                              style: TextStyle(color: Colors.grey.shade500),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Ink:', style: TextStyle(fontWeight: FontWeight.w600)),
                for (final color in const [
                  Color(0xFF141824),
                  Color(0xFF1D4ED8),
                  Color(0xFFC62828),
                ])
                  GestureDetector(
                    onTap: () => setState(() => _inkColor = color),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _inkColor == color
                              ? palette.accent
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Checkbox(
                      value: _saveForReuse,
                      onChanged: (v) =>
                          setState(() => _saveForReuse = v ?? false),
                    ),
                    const Text('Save locally', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ],
            ),
            if (savedSigs.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                'Saved local signatures',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: savedSigs.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final sig = savedSigs[index];
                    final selected = _selectedSavedSigId == sig.id;
                    return GestureDetector(
                      onTap: () async {
                        final bytes = await File(sig.filePath).readAsBytes();
                        if (!mounted) return;
                        setState(() {
                          _strokes.clear();
                          _selectedSavedSigId = sig.id;
                          _selectedSavedSigBytes = bytes;
                        });
                      },
                      child: Container(
                        width: 132,
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? palette.accent : palette.border,
                            width: selected ? 2.5 : 1,
                          ),
                        ),
                        child: Stack(
                          children: [
                            Center(
                              child: Image.file(
                                File(sig.filePath),
                                fit: BoxFit.contain,
                              ),
                            ),
                            Positioned(
                              top: -4,
                              right: -4,
                              child: IconButton(
                                iconSize: 16,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                tooltip: 'Delete saved signature',
                                onPressed: () => ref
                                    .read(appSettingsProvider.notifier)
                                    .deleteSignature(sig.id),
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.black54,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'Document stamp (optional)',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: stampChoices.map((s) {
                final label = s.isEmpty
                    ? 'None'
                    : (s == 'CUSTOM' ? 'Custom text' : s);
                return ChoiceChip(
                  label: Text(label),
                  selected: _selectedStamp == s,
                  onSelected: (_) => setState(() => _selectedStamp = s),
                );
              }).toList(),
            ),
            if (_selectedStamp == 'CUSTOM') ...[
              const SizedBox(height: 10),
              TextField(
                controller: _customStampController,
                decoration: const InputDecoration(
                  labelText: 'Custom stamp text',
                  hintText: 'e.g., RECEIVED · PAID',
                ),
              ),
            ],
            const SizedBox(height: 18),
            if (widget.document.pages.length > 1) ...[
              Text(
                'Target page',
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: List.generate(widget.document.pages.length, (i) {
                  return ChoiceChip(
                    label: Text('Page ${i + 1}'),
                    selected: _targetPage == i,
                    onSelected: (_) => setState(() => _targetPage = i),
                  );
                }),
              ),
              const SizedBox(height: 14),
            ],
            Text(
              'Signature position',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _placements.map((p) {
                return ChoiceChip(
                  label: Text(p.$1),
                  selected: _placement == p.$1,
                  onSelected: (_) => setState(() => _placement = p.$1),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _applying ? null : _applyToPdf,
              icon: const Icon(Icons.draw_rounded),
              label: Text(
                _applying ? 'Updating PDF…' : 'Place on PDF & save',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignaturePadPainter extends CustomPainter {
  const _SignaturePadPainter(this.strokes, this.color);
  final List<List<Offset>> strokes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3.2
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 2, Paint()..color = color);
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SignaturePadPainter oldDelegate) => true;
}
