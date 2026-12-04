import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/imaging/image_engine.dart';
import '../../core/pdf/pdf_studio_service.dart';
import '../../core/theme/tamad_theme.dart';
import '../../document_state.dart';

/// Combines Front & Back ID card captures into a single actual-size ISO ID-1 PDF sheet.
class IdCardLayoutScreen extends ConsumerStatefulWidget {
  const IdCardLayoutScreen({super.key});

  @override
  ConsumerState<IdCardLayoutScreen> createState() => _IdCardLayoutScreenState();
}

class _IdCardLayoutScreenState extends ConsumerState<IdCardLayoutScreen> {
  String? _frontPath;
  String? _backPath;
  TamadPaperSize _paperSize = TamadPaperSize.a4;
  final _watermarkController = TextEditingController();
  bool _building = false;

  @override
  void dispose() {
    _watermarkController.dispose();
    super.dispose();
  }

  Future<void> _pickSide(bool isFront) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 92,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFront) {
        _frontPath = picked.path;
      } else {
        _backPath = picked.path;
      }
    });
  }

  Future<void> _generate() async {
    if (_frontPath == null || _building) return;
    setState(() => _building = true);
    try {
      final frontBytes = await File(_frontPath!).readAsBytes();
      final backBytes = _backPath == null
          ? null
          : await File(_backPath!).readAsBytes();
      final pdfBytes = await PdfStudioService.buildIdCardSheet(
        frontBytes: frontBytes,
        backBytes: backBytes,
        paperSize: _paperSize,
        watermarkText: _watermarkController.text,
      );
      final doc = await ref
          .read(documentsProvider.notifier)
          .createFromPdfBytes(
            name: 'ID Card Sheet',
            pdfBytes: pdfBytes,
            pageImages: [frontBytes, ?backBytes],
            paperSizeId: _paperSize.id,
            tags: const ['ID Card'],
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved 1-page ID Card PDF ("${doc.name}") locally.'),
        ),
      );
      Navigator.of(context).pop(doc);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create ID layout: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _building = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Scaffold(
      appBar: AppBar(title: const Text('ID card 1-page sheet')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Text(
              'Places front and back at standard ID-1 dimensions (85.6 × 53.98 mm) on a single printable sheet. Processed 100% locally.',
              style: TextStyle(color: palette.secondaryText, fontSize: 13),
            ),
            const SizedBox(height: 16),
            _SidePickerCard(
              title: 'Front of ID',
              path: _frontPath,
              onPick: () => _pickSide(true),
            ),
            const SizedBox(height: 12),
            _SidePickerCard(
              title: 'Back of ID (optional)',
              path: _backPath,
              onPick: () => _pickSide(false),
            ),
            const SizedBox(height: 16),
            Text(
              'Paper size · ${_paperSize.dimensionsLabel}',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                TamadPaperSize.a4,
                TamadPaperSize.letter,
                TamadPaperSize.phLongBond,
              ].map((size) {
                return ChoiceChip(
                  label: Text(size.label),
                  selected: _paperSize == size,
                  onSelected: (_) => setState(() => _paperSize = size),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _watermarkController,
              decoration: const InputDecoration(
                labelText: 'Optional verification watermark',
                hintText: 'e.g., FOR VERIFICATION ONLY',
              ),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _frontPath == null || _building ? null : _generate,
              icon: const Icon(Icons.badge_rounded),
              label: Text(
                _building ? 'Generating PDF…' : 'Create 1-page ID PDF',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidePickerCard extends StatelessWidget {
  const _SidePickerCard({
    required this.title,
    required this.path,
    required this.onPick,
  });
  final String title;
  final String? path;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(12),
        leading: path == null
            ? const Icon(Icons.add_photo_alternate_rounded, size: 36)
            : ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(path!),
                  width: 64,
                  height: 44,
                  cacheWidth: 180,
                  fit: BoxFit.cover,
                ),
              ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(path == null ? 'Tap to pick photo' : 'Ready'),
        trailing: OutlinedButton(onPressed: onPick, child: const Text('Choose')),
      ),
    );
  }
}

/// Actual-size multi-copy ID photo print sheet generator (1×1", 2×2", 35×45 mm).
class IdPhotoMakerScreen extends ConsumerStatefulWidget {
  const IdPhotoMakerScreen({super.key});

  @override
  ConsumerState<IdPhotoMakerScreen> createState() => _IdPhotoMakerScreenState();
}

class _IdPhotoMakerScreenState extends ConsumerState<IdPhotoMakerScreen> {
  String? _photoPath;
  IdPhotoSize _size = IdPhotoSize.twoByTwo;
  TamadPaperSize _paperSize = TamadPaperSize.a4;
  int _copies = 6;
  bool _building = false;

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 95,
    );
    if (picked != null && mounted) {
      setState(() => _photoPath = picked.path);
    }
  }

  Future<void> _generate() async {
    if (_photoPath == null || _building) return;
    setState(() => _building = true);
    try {
      final bytes = await File(_photoPath!).readAsBytes();
      final pdfBytes = await PdfStudioService.buildIdPhotoSheet(
        photoBytes: bytes,
        photoSize: _size,
        copies: _copies,
        paperSize: _paperSize,
      );
      final doc = await ref
          .read(documentsProvider.notifier)
          .createFromPdfBytes(
            name: 'ID Photos (${_size.label})',
            pdfBytes: pdfBytes,
            paperSizeId: _paperSize.id,
            tags: const ['ID Photo'],
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Created printable ${_size.label} sheet ("${doc.name}").',
          ),
        ),
      );
      Navigator.of(context).pop(doc);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create ID photo sheet: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _building = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Scaffold(
      appBar: AppBar(title: const Text('ID photo print sheet')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Text(
              'Creates an actual-size printable PDF grid. Verify official passport/agency rules before printing.',
              style: TextStyle(color: palette.secondaryText, fontSize: 12),
            ),
            const SizedBox(height: 14),
            _SidePickerCard(
              title: 'Portrait photo',
              path: _photoPath,
              onPick: _pickPhoto,
            ),
            const SizedBox(height: 16),
            Text(
              'Photo size',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: IdPhotoSize.values.map((s) {
                return ChoiceChip(
                  label: Text(s.label),
                  selected: _size == s,
                  onSelected: (_) => setState(() => _size = s),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              'Copies on sheet: $_copies',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            Wrap(
              spacing: 8,
              children: [4, 6, 8, 12, 16].map((c) {
                return ChoiceChip(
                  label: Text('$c copies'),
                  selected: _copies == c,
                  onSelected: (_) => setState(() => _copies = c),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                TamadPaperSize.a4,
                TamadPaperSize.letter,
                TamadPaperSize.phLongBond,
              ].map((size) {
                return ChoiceChip(
                  label: Text(size.label),
                  selected: _paperSize == size,
                  onSelected: (_) => setState(() => _paperSize = size),
                );
              }).toList(),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _photoPath == null || _building ? null : _generate,
              icon: const Icon(Icons.grid_view_rounded),
              label: Text(
                _building ? 'Generating sheet…' : 'Create ID photo PDF',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Multi-image Collage & Long Vertical Image Stitcher (for screenshots & multi-page sharing).
class CollageAndStitchScreen extends ConsumerStatefulWidget {
  const CollageAndStitchScreen({this.initialPaths = const [], super.key});
  final List<String> initialPaths;

  @override
  ConsumerState<CollageAndStitchScreen> createState() =>
      _CollageAndStitchScreenState();
}

class _CollageAndStitchScreenState
    extends ConsumerState<CollageAndStitchScreen> {
  late final List<String> _paths = [...widget.initialPaths];
  bool _longStitchMode = false;
  int _columns = 2;
  bool _working = false;

  Future<void> _pickImages() async {
    final images = await ImagePicker().pickMultiImage(imageQuality: 90);
    if (images.isEmpty || !mounted) return;
    setState(() => _paths.addAll(images.map((e) => e.path)));
  }

  Future<void> _export({
    required bool saveToLibrary,
    BuildContext? shareButtonContext,
  }) async {
    if (_paths.isEmpty || _working) return;
    Rect? shareOrigin;
    if (!saveToLibrary) {
      final box = shareButtonContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && !box.size.isEmpty) {
        shareOrigin = box.localToGlobal(Offset.zero) & box.size;
      } else {
        final size = MediaQuery.sizeOf(context);
        shareOrigin = Rect.fromLTWH(size.width / 2, size.height / 2, 1, 1);
      }
    }
    setState(() => _working = true);
    try {
      final rawPages = <Uint8List>[];
      for (final p in _paths) {
        rawPages.add(await File(p).readAsBytes());
      }
      final resultBytes = _longStitchMode
          ? await TamadImageEngine.stitchLongImage(rawPages)
          : await TamadImageEngine.composeCollage(rawPages, columns: _columns);
      final title = _longStitchMode ? 'Long Stitched Image' : 'Image Collage';

      if (saveToLibrary) {
        final pdfBytes = await PdfStudioService.buildFromPageBytes([
          resultBytes,
        ], options: PdfBuildOptions(title: title));
        final doc = await ref
            .read(documentsProvider.notifier)
            .createFromPdfBytes(
              name: title,
              pdfBytes: pdfBytes,
              pageImages: [resultBytes],
              tags: [_longStitchMode ? 'Long Image' : 'Collage'],
            );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved "$title" (${doc.name}) to Library.')),
        );
        Navigator.of(context).pop(doc);
      } else {
        final tmp = await getTemporaryDirectory();
        final outFile = File(
          path.join(
            tmp.path,
            'tamad_${_longStitchMode ? 'long' : 'collage'}_${DateTime.now().millisecondsSinceEpoch}.jpg',
          ),
        );
        await outFile.writeAsBytes(resultBytes, flush: true);
        if (!mounted) return;
        await SharePlus.instance.share(
          ShareParams(
            text: title,
            files: [XFile(outFile.path)],
            sharePositionOrigin: shareOrigin,
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not build output: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Collage & long image')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text(
                    'Grid',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(
                    'Long Stitch',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              selected: {_longStitchMode},
              onSelectionChanged: (v) =>
                  setState(() => _longStitchMode = v.first),
            ),
            const SizedBox(height: 14),
            if (!_longStitchMode) ...[
              Wrap(
                spacing: 8,
                children: [2, 3, 4].map((cols) {
                  return ChoiceChip(
                    label: Text('$cols columns'),
                    selected: _columns == cols,
                    onSelected: (_) => setState(() => _columns = cols),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
            ],
            OutlinedButton.icon(
              onPressed: _working ? null : _pickImages,
              icon: const Icon(Icons.add_photo_alternate_rounded),
              label: Text(
                _paths.isEmpty
                    ? 'Select images'
                    : 'Add more images (${_paths.length} selected)',
              ),
            ),
            if (_paths.isNotEmpty) ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 110,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _paths.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) => Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          File(_paths[index]),
                          width: 82,
                          height: 106,
                          cacheWidth: 240,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 2,
                        right: 2,
                        child: GestureDetector(
                          onTap: () => setState(() => _paths.removeAt(index)),
                          child: const CircleAvatar(
                            radius: 11,
                            backgroundColor: Colors.black54,
                            child: Icon(
                              Icons.close_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _paths.isEmpty || _working
                  ? null
                  : () => _export(saveToLibrary: true),
              icon: const Icon(Icons.save_alt_rounded),
              label: Text(
                _working ? 'Building…' : 'Save to library (PDF + image)',
              ),
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (btnCtx) => OutlinedButton.icon(
                onPressed: _paths.isEmpty || _working
                    ? null
                    : () => _export(
                        saveToLibrary: false,
                        shareButtonContext: btnCtx,
                      ),
                icon: const Icon(Icons.share_rounded),
                label: const Text('Share JPG directly'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
