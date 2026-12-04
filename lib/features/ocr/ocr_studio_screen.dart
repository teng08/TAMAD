import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/export/export_backup_service.dart';
import '../../core/theme/tamad_theme.dart';
import '../../document_record.dart';
import '../../document_services.dart';
import '../../document_state.dart';

/// Complete local OCR review, editing, structured extraction (Receipt & Business Card),
/// and TXT / DOCX / CSV / VCF export studio.
class OcrStudioScreen extends ConsumerStatefulWidget {
  const OcrStudioScreen({required this.documentId, super.key});
  final String documentId;

  @override
  ConsumerState<OcrStudioScreen> createState() => _OcrStudioScreenState();
}

class _OcrStudioScreenState extends ConsumerState<OcrStudioScreen> {
  final _textController = TextEditingController();
  bool _initialized = false;
  bool _working = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  DocumentRecord? _currentDoc() {
    final items =
        ref.watch(documentsProvider).value ?? const <DocumentRecord>[];
    return items.where((d) => d.id == widget.documentId).firstOrNull;
  }

  Future<void> _runOcr(DocumentRecord doc) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await ref.read(documentsProvider.notifier).recognizeText(doc.id);
      if (!mounted) return;
      final refreshed = (ref.read(documentsProvider).value ?? const [])
          .where((d) => d.id == doc.id)
          .firstOrNull;
      if (refreshed != null) {
        _textController.text = refreshed.ocrText;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (refreshed?.ocrText.trim().isEmpty ?? true)
                ? 'No readable text was detected. Try Enhance or Document HD first.'
                : 'On-device OCR complete and embedded into searchable PDF.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('OCR failed: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _saveEdits(DocumentRecord doc) async {
    setState(() => _working = true);
    try {
      await ref
          .read(documentsProvider.notifier)
          .updateOcrText(doc.id, _textController.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('OCR text saved, indexed, and embedded in PDF.'),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save OCR text: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _shareExportFile(
    BuildContext buttonContext,
    String fileName,
    List<int> bytes,
    String label,
  ) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final size = MediaQuery.sizeOf(context);
    final origin = (box != null && box.hasSize && !box.size.isEmpty)
        ? box.localToGlobal(Offset.zero) & box.size
        : Rect.fromLTWH(size.width / 2, size.height / 2, 1, 1);
    try {
      final tmp = await getTemporaryDirectory();
      final file = File(path.join(tmp.path, 'tamad_$fileName'));
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          text: label,
          files: [XFile(file.path)],
          sharePositionOrigin: origin,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not export $label: $error')),
        );
      }
    }
  }

  Future<void> _showReceiptDialog() async {
    final parsed = LocalExportAndBackupService.parseReceipt(
      _textController.text,
    );
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Receipt extraction (Review)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Merchant: ${parsed.merchant.isEmpty ? '(Uncertain)' : parsed.merchant}'),
            const SizedBox(height: 6),
            Text('Date: ${parsed.date.isEmpty ? '(Uncertain)' : parsed.date}'),
            const SizedBox(height: 6),
            Text('Currency: ${parsed.currency}'),
            const SizedBox(height: 6),
            Text(
              'Total: ${parsed.total.isEmpty ? '(Uncertain)' : parsed.total}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            if (parsed.uncertainFields.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Verify uncertain fields: ${parsed.uncertainFields.join(', ')}. Machine extraction may contain errors.',
                style: TextStyle(
                  fontSize: 12,
                  color: context.tamad.warning,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              final csv = LocalExportAndBackupService.buildCsvBytes(
                'Field\tValue\n'
                'Merchant\t${parsed.merchant}\n'
                'Date\t${parsed.date}\n'
                'Currency\t${parsed.currency}\n'
                'Total\t${parsed.total}',
              );
              Navigator.pop(context);
              _shareExportFile(context, 'receipt.csv', csv, 'Receipt CSV');
            },
            child: const Text('Export CSV'),
          ),
        ],
      ),
    );
  }

  Future<void> _showBusinessCardDialog() async {
    final parsed = LocalExportAndBackupService.parseBusinessCard(
      _textController.text,
    );
    final nameCtrl = TextEditingController(text: parsed.name);
    final orgCtrl = TextEditingController(text: parsed.organization);
    final phoneCtrl = TextEditingController(text: parsed.phone);
    final emailCtrl = TextEditingController(text: parsed.email);
    final webCtrl = TextEditingController(text: parsed.website);
    final shouldExport = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Business card → VCF'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: orgCtrl,
                decoration: const InputDecoration(labelText: 'Organization'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: emailCtrl,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: webCtrl,
                decoration: const InputDecoration(labelText: 'Website'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Export .vcf'),
          ),
        ],
      ),
    );
    final card = BusinessCardExtraction(
      name: nameCtrl.text.trim(),
      organization: orgCtrl.text.trim(),
      phone: phoneCtrl.text.trim(),
      email: emailCtrl.text.trim(),
      website: webCtrl.text.trim(),
    );
    nameCtrl.dispose();
    orgCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    webCtrl.dispose();
    if (shouldExport == true && mounted) {
      final vcf = LocalExportAndBackupService.buildVcfBytes(card);
      final safe = DocumentRepository.sanitizeFileName(
        card.name.isEmpty ? 'contact' : card.name,
      );
      await _shareExportFile(context, '$safe.vcf', vcf, 'Business Card VCF');
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _currentDoc();
    if (doc == null) {
      return const Scaffold(
        body: Center(child: Text('This document is no longer available.')),
      );
    }
    if (!_initialized) {
      _textController.text = doc.ocrText;
      _initialized = true;
    }
    final palette = context.tamad;
    final text = _textController.text;
    final words = text.trim().isEmpty
        ? 0
        : text.trim().split(RegExp(r'\s+')).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('OCR Studio'),
        actions: [
          IconButton(
            tooltip: 'Copy all text',
            onPressed: text.trim().isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: text));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Copied recognized text.')),
                    );
                  },
            icon: const Icon(Icons.copy_all_rounded),
          ),
          TextButton(
            onPressed: _working ? null : () => _saveEdits(doc),
            child: const Text('Save'),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!doc.isImportedPdf)
                  FilledButton.icon(
                    onPressed: _working ? null : () => _runOcr(doc),
                    icon: _working
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.document_scanner_rounded),
                    label: Text(
                      doc.ocrText.isEmpty ? 'Run local OCR' : 'Re-run OCR',
                    ),
                  ),
                Builder(
                  builder: (btnCtx) => OutlinedButton.icon(
                    onPressed: text.trim().isEmpty
                        ? null
                        : () => _shareExportFile(
                            btnCtx,
                            '${DocumentRepository.sanitizeFileName(doc.name)}.txt',
                            utf8.encode(text),
                            '${doc.name}.txt',
                          ),
                    icon: const Icon(Icons.text_fields_rounded),
                    label: const Text('TXT'),
                  ),
                ),
                Builder(
                  builder: (btnCtx) => OutlinedButton.icon(
                    onPressed: text.trim().isEmpty
                        ? null
                        : () => _shareExportFile(
                            btnCtx,
                            '${DocumentRepository.sanitizeFileName(doc.name)}.docx',
                            LocalExportAndBackupService.buildDocxBytes(
                              title: doc.name,
                              bodyText: text,
                            ),
                            '${doc.name}.docx',
                          ),
                    icon: const Icon(Icons.article_rounded),
                    label: const Text('DOCX'),
                  ),
                ),
                Builder(
                  builder: (btnCtx) => OutlinedButton.icon(
                    onPressed: text.trim().isEmpty
                        ? null
                        : () => _shareExportFile(
                            btnCtx,
                            '${DocumentRepository.sanitizeFileName(doc.name)}.csv',
                            LocalExportAndBackupService.buildCsvBytes(text),
                            '${doc.name}.csv',
                          ),
                    icon: const Icon(Icons.table_chart_rounded),
                    label: const Text('CSV'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.receipt_long_rounded, size: 16),
                  label: const Text('Receipt parser'),
                  onPressed: text.trim().isEmpty ? null : _showReceiptDialog,
                ),
                ActionChip(
                  avatar: const Icon(Icons.contact_mail_rounded, size: 16),
                  label: const Text('Business card (.vcf)'),
                  onPressed: text.trim().isEmpty
                      ? null
                      : _showBusinessCardDialog,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Recognized text (editable)',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: palette.primaryText,
                  ),
                ),
                Text(
                  '$words words · ${text.length} chars',
                  style: TextStyle(fontSize: 12, color: palette.secondaryText),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _textController,
              onChanged: (_) => setState(() {}),
              minLines: 12,
              maxLines: 30,
              decoration: const InputDecoration(
                hintText:
                    'Run local OCR above to extract text on-device, or type/correct recognized text here. Saving updates search and embeds the searchable PDF text layer.',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Note: OCR runs 100% locally (bundled Tesseract English model on Android; Apple Vision on iOS). Review machine-recognized text before official use.',
              style: TextStyle(fontSize: 12, color: palette.mutedText),
            ),
          ],
        ),
      ),
    );
  }
}
