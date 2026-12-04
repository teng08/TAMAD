import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pdf/pdf_studio_service.dart';
import '../../core/security/app_settings_service.dart';
import '../../core/theme/tamad_theme.dart';
import '../../document_record.dart';
import '../../document_services.dart';
import '../../document_state.dart';

/// Full PDF layout, paper-size (including Philippine Long Bond), headers/footers,
/// voluntary watermark, and searchable OCR text-layer configuration screen.
class PdfLayoutSettingsScreen extends StatefulWidget {
  const PdfLayoutSettingsScreen({required this.document, super.key});
  final DocumentRecord document;

  @override
  State<PdfLayoutSettingsScreen> createState() =>
      _PdfLayoutSettingsScreenState();
}

class _PdfLayoutSettingsScreenState extends State<PdfLayoutSettingsScreen> {
  late TamadPaperSize _paperSize = TamadPaperSize.fromId(
    widget.document.paperSizeId,
  );
  PdfOrientationMode _orientation = PdfOrientationMode.auto;
  double _marginPt = 18.0;
  bool _showPageNumbers = false;
  late bool _embedSearchableOcr = widget.document.ocrText.trim().isNotEmpty;
  final _headerController = TextEditingController();
  final _footerController = TextEditingController();
  final _watermarkController = TextEditingController();
  double _watermarkOpacity = 0.16;
  bool _watermarkTiled = true;

  @override
  void dispose() {
    _headerController.dispose();
    _footerController.dispose();
    _watermarkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Scaffold(
      appBar: AppBar(title: const Text('PDF layout & export options')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Text(
              'Paper size · ${_paperSize.dimensionsLabel}',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: TamadPaperSize.values.map((size) {
                return ChoiceChip(
                  label: Text(size.label),
                  selected: _paperSize == size,
                  onSelected: (_) => setState(() => _paperSize = size),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Text(
              'Orientation',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            SegmentedButton<PdfOrientationMode>(
              segments: const [
                ButtonSegment(
                  value: PdfOrientationMode.auto,
                  label: Text('Auto'),
                ),
                ButtonSegment(
                  value: PdfOrientationMode.portrait,
                  label: Text('Portrait'),
                ),
                ButtonSegment(
                  value: PdfOrientationMode.landscape,
                  label: Text('Landscape'),
                ),
              ],
              selected: {_orientation},
              onSelectionChanged: (v) => setState(() => _orientation = v.first),
            ),
            const SizedBox(height: 20),
            Text(
              'Page margins',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final (label, pt) in const [
                  ('Borderless', 0.0),
                  ('Compact', 10.0),
                  ('Standard', 18.0),
                  ('Wide', 36.0),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _marginPt == pt,
                    onSelected: (_) => setState(() => _marginPt = pt),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _showPageNumbers,
              onChanged: (v) => setState(() => _showPageNumbers = v),
              title: const Text('Show page numbers'),
              subtitle: const Text('Adds "Page X of Y" at the bottom.'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _embedSearchableOcr,
              onChanged: widget.document.ocrText.trim().isEmpty
                  ? null
                  : (v) => setState(() => _embedSearchableOcr = v),
              title: const Text('Embed searchable OCR text layer'),
              subtitle: Text(
                widget.document.ocrText.trim().isEmpty
                    ? 'Run OCR first to embed selectable text inside the PDF.'
                    : 'Embeds invisible selectable text behind scanned pages.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _headerController,
              decoration: const InputDecoration(
                labelText: 'Optional header text',
                hintText: 'e.g., Course Name · Assignment 1',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _footerController,
              decoration: const InputDecoration(
                labelText: 'Optional footer text',
                hintText: 'e.g., Prepared locally with TAMAD',
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Voluntary watermark (optional)',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'TAMAD never adds forced watermarks. Leave blank for a clean PDF.',
              style: TextStyle(color: palette.secondaryText, fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _watermarkController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Custom watermark label',
                hintText: 'e.g., CONFIDENTIAL or DRAFT',
              ),
            ),
            if (_watermarkController.text.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _watermarkTiled,
                onChanged: (v) => setState(() => _watermarkTiled = v),
                title: const Text('Repeat watermark across page'),
              ),
              Row(
                children: [
                  const Text('Opacity', style: TextStyle(fontSize: 13)),
                  Expanded(
                    child: Slider(
                      value: _watermarkOpacity,
                      min: 0.08,
                      max: 0.45,
                      onChanged: (v) => setState(() => _watermarkOpacity = v),
                    ),
                  ),
                  Text('${(_watermarkOpacity * 100).round()}%'),
                ],
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(context).pop(
                  PdfBuildOptions(
                    title: widget.document.name,
                    paperSize: _paperSize,
                    orientation: _orientation,
                    marginPt: _marginPt,
                    showPageNumbers: _showPageNumbers,
                    headerText: _headerController.text,
                    footerText: _footerController.text,
                    watermarkText: _watermarkController.text,
                    watermarkOpacity: _watermarkOpacity,
                    watermarkTiled: _watermarkTiled,
                    embedSearchableOcr: _embedSearchableOcr,
                    ocrText: widget.document.ocrText,
                  ),
                );
              },
              icon: const Icon(Icons.picture_as_pdf_rounded),
              label: const Text('Rebuild PDF with these settings'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Real local PDF compression studio showing exact original and compressed sizes.
class CompressPdfScreen extends ConsumerStatefulWidget {
  const CompressPdfScreen({required this.document, super.key});
  final DocumentRecord document;

  @override
  ConsumerState<CompressPdfScreen> createState() => _CompressPdfScreenState();
}

class _CompressPdfScreenState extends ConsumerState<CompressPdfScreen> {
  CompressionPreset _selected = CompressionPreset.presets[1];
  bool _saveAsCopy = true;
  bool _working = false;
  int _originalSize = 0;
  CompressionOutcome? _outcome;

  @override
  void initState() {
    super.initState();
    _loadSize();
  }

  Future<void> _loadSize() async {
    final file = File(widget.document.pdfPath);
    if (await file.exists()) {
      final len = await file.length();
      if (mounted) setState(() => _originalSize = len);
    }
  }

  Future<void> _runCompression() async {
    setState(() {
      _working = true;
      _outcome = null;
    });
    try {
      final result = await ref
          .read(documentsProvider.notifier)
          .compress(
            widget.document.id,
            maxDimension: _selected.maxDimension,
            jpegQuality: _selected.jpegQuality,
            saveAsCopy: _saveAsCopy,
          );
      if (!mounted) return;
      setState(() => _outcome = result);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Compressed from ${formatBytes(result.originalBytes)} to ${formatBytes(result.compressedBytes)} '
            '(${result.reductionPercent.toStringAsFixed(1)}% smaller).',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Compression failed: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Scaffold(
      appBar: AppBar(title: const Text('Compress PDF')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Card(
              child: ListTile(
                leading: Icon(Icons.description_rounded, color: palette.accent),
                title: Text(
                  widget.document.name,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  'Current PDF size: ${_originalSize == 0 ? 'Calculating…' : formatBytes(_originalSize)} · '
                  '${widget.document.pageCount} page(s)',
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Compression level',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final preset in CompressionPreset.presets)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: Icon(
                    _selected.id == preset.id
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: _selected.id == preset.id
                        ? palette.accent
                        : palette.mutedText,
                  ),
                  title: Text(
                    preset.label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(preset.description),
                  onTap: _working
                      ? null
                      : () => setState(() => _selected = preset),
                ),
              ),
            if (_selected.readabilityWarning)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Warning: Compact Email mode heavily downsamples pages and may soften small text. Keep "Save as a new copy" enabled to protect your original.',
                  style: TextStyle(color: palette.warning, fontSize: 12),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _saveAsCopy,
              onChanged: _working
                  ? null
                  : (v) => setState(() => _saveAsCopy = v),
              title: const Text('Save as a new copy'),
              subtitle: const Text('Preserves your original PDF untouched.'),
            ),
            if (_outcome != null) ...[
              const SizedBox(height: 12),
              Card(
                color: palette.secondaryAccent.withValues(alpha: 0.14),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Actual compression result',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Original: ${formatBytes(_outcome!.originalBytes)}\n'
                        'Compressed: ${formatBytes(_outcome!.compressedBytes)}\n'
                        'Change: ${_outcome!.reductionPercent >= 0 ? '-${_outcome!.reductionPercent.toStringAsFixed(1)}%' : '+${_outcome!.reductionPercent.abs().toStringAsFixed(1)}%'}',
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _working ? null : _runCompression,
              icon: _working
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.compress_rounded),
              label: Text(_working ? 'Compressing…' : 'Compress PDF locally'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Merge 2 or more scanned documents in custom order into one PDF.
class MergeDocumentsScreen extends ConsumerStatefulWidget {
  const MergeDocumentsScreen({super.key});

  @override
  ConsumerState<MergeDocumentsScreen> createState() =>
      _MergeDocumentsScreenState();
}

class _MergeDocumentsScreenState extends ConsumerState<MergeDocumentsScreen> {
  final List<String> _selectedIds = [];
  final _nameController = TextEditingController(text: 'Merged Document');
  TamadPaperSize _paperSize = TamadPaperSize.a4;
  bool _merging = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _merge() async {
    if (_selectedIds.length < 2 || _merging) return;
    setState(() => _merging = true);
    try {
      final merged = await ref
          .read(documentsProvider.notifier)
          .merge(
            _selectedIds,
            name: _nameController.text.trim().isEmpty
                ? 'Merged Document'
                : _nameController.text.trim(),
            paperSizeId: _paperSize.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Merged ${merged.pageCount} pages into "${merged.name}".',
          ),
        ),
      );
      Navigator.of(context).pop(merged);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not merge: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _merging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = (ref.watch(documentsProvider).value ?? const <DocumentRecord>[])
        .where((d) => !d.isTrashed && !d.isImportedPdf)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Merge documents')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Merged PDF name',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: TamadPaperSize.values.map((size) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(size.label),
                            selected: _paperSize == size,
                            onSelected: (_) =>
                                setState(() => _paperSize = size),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: all.length < 2
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Scan or import at least 2 multi-page image documents to merge them. (Imported PDFs can be converted to editable pages from their detail screen first.)',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: all.length,
                      itemBuilder: (context, index) {
                        final doc = all[index];
                        final orderIndex = _selectedIds.indexOf(doc.id);
                        final selected = orderIndex >= 0;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: CheckboxListTile(
                            value: selected,
                            onChanged: _merging
                                ? null
                                : (checked) {
                                    setState(() {
                                      if (checked == true) {
                                        _selectedIds.add(doc.id);
                                      } else {
                                        _selectedIds.remove(doc.id);
                                      }
                                    });
                                  },
                            title: Text(
                              doc.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text('${doc.pageCount} page(s)'),
                            secondary: selected
                                ? CircleAvatar(
                                    radius: 14,
                                    child: Text('${orderIndex + 1}'),
                                  )
                                : const Icon(Icons.description_outlined),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _selectedIds.length < 2 || _merging
                      ? null
                      : _merge,
                  icon: const Icon(Icons.call_merge_rounded),
                  label: Text(
                    _merging
                        ? 'Merging…'
                        : 'Merge ${_selectedIds.length} selected',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Extract selected pages from a multi-page document into a new PDF.
class SplitDocumentScreen extends ConsumerStatefulWidget {
  const SplitDocumentScreen({required this.document, super.key});
  final DocumentRecord document;

  @override
  ConsumerState<SplitDocumentScreen> createState() =>
      _SplitDocumentScreenState();
}

class _SplitDocumentScreenState extends ConsumerState<SplitDocumentScreen> {
  final Set<int> _selectedPages = {};
  late final _nameController = TextEditingController(
    text: '${widget.document.name} (Extract)',
  );
  bool _working = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _extract() async {
    if (_selectedPages.isEmpty || _working) return;
    setState(() => _working = true);
    try {
      final sorted = _selectedPages.toList()..sort();
      final created = await ref
          .read(documentsProvider.notifier)
          .split(
            widget.document.id,
            sorted,
            name: _nameController.text.trim().isEmpty
                ? '${widget.document.name} (Extract)'
                : _nameController.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Extracted ${created.pageCount} page(s) to "${created.name}".',
          ),
        ),
      );
      Navigator.of(context).pop(created);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Split failed: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Scaffold(
      appBar: AppBar(title: const Text('Split / Extract pages')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Column(
                children: [
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'New document name',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ActionChip(
                        label: const Text('Odd pages'),
                        onPressed: () => setState(() {
                          _selectedPages
                            ..clear()
                            ..addAll([
                              for (var i = 0;
                                  i < widget.document.pages.length;
                                  i += 2)
                                i,
                            ]);
                        }),
                      ),
                      ActionChip(
                        label: const Text('Even pages'),
                        onPressed: () => setState(() {
                          _selectedPages
                            ..clear()
                            ..addAll([
                              for (var i = 1;
                                  i < widget.document.pages.length;
                                  i += 2)
                                i,
                            ]);
                        }),
                      ),
                      ActionChip(
                        label: const Text('Clear'),
                        onPressed: () => setState(_selectedPages.clear),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.72,
                ),
                itemCount: widget.document.pages.length,
                itemBuilder: (context, index) {
                  final selected = _selectedPages.contains(index);
                  return GestureDetector(
                    onTap: () => setState(() {
                      if (selected) {
                        _selectedPages.remove(index);
                      } else {
                        _selectedPages.add(index);
                      }
                    }),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected ? palette.accent : palette.border,
                          width: selected ? 3 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.file(
                              File(widget.document.pages[index]),
                              cacheWidth: 260,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Center(
                                child: Icon(Icons.broken_image_outlined),
                              ),
                            ),
                            Positioned(
                              bottom: 6,
                              left: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'P${index + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            if (selected)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: CircleAvatar(
                                  radius: 12,
                                  backgroundColor: palette.accent,
                                  child: const Icon(
                                    Icons.check_rounded,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _selectedPages.isEmpty || _working
                      ? null
                      : _extract,
                  icon: const Icon(Icons.call_split_rounded),
                  label: Text(
                    _working
                        ? 'Extracting…'
                        : 'Extract ${_selectedPages.length} page(s)',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Create a formatted PDF locally from typed or pasted text.
class TextToPdfScreen extends ConsumerStatefulWidget {
  const TextToPdfScreen({super.key});

  @override
  ConsumerState<TextToPdfScreen> createState() => _TextToPdfScreenState();
}

class _TextToPdfScreenState extends ConsumerState<TextToPdfScreen> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  TamadPaperSize _paperSize = TamadPaperSize.a4;
  bool _creating = false;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_bodyController.text.trim().isEmpty &&
        _titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a title or text first.')),
      );
      return;
    }
    setState(() => _creating = true);
    try {
      final doc = await ref
          .read(documentsProvider.notifier)
          .createTextPdf(
            title: _titleController.text.trim().isEmpty
                ? 'Text Note'
                : _titleController.text.trim(),
            body: _bodyController.text,
            paperSize: _paperSize,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Created "${doc.name}.pdf" locally.')),
      );
      Navigator.of(context).pop(doc);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create PDF: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Text to PDF')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Document title',
                hintText: 'e.g., Lecture Notes · Week 4',
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: TamadPaperSize.values.map((size) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('${size.label} (${size.dimensionsLabel})'),
                      selected: _paperSize == size,
                      onSelected: (_) => setState(() => _paperSize = size),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bodyController,
              minLines: 10,
              maxLines: 18,
              decoration: const InputDecoration(
                labelText: 'Document content',
                hintText: 'Type or paste your notes here…',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _creating ? null : _create,
              icon: const Icon(Icons.picture_as_pdf_rounded),
              label: Text(_creating ? 'Creating PDF…' : 'Create PDF locally'),
            ),
          ],
        ),
      ),
    );
  }
}
