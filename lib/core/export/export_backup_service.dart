import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import '../../document_record.dart';

class ReceiptExtraction {
  const ReceiptExtraction({
    required this.merchant,
    required this.date,
    required this.currency,
    required this.total,
    required this.uncertainFields,
  });

  final String merchant;
  final String date;
  final String currency;
  final String total;
  final List<String> uncertainFields;
}

class BusinessCardExtraction {
  const BusinessCardExtraction({
    required this.name,
    required this.organization,
    required this.phone,
    required this.email,
    required this.website,
  });

  final String name;
  final String organization;
  final String phone;
  final String email;
  final String website;
}

class BackupPreview {
  const BackupPreview({
    required this.documentCount,
    required this.createdAtIso,
    required this.totalFiles,
    required this.checksumsVerified,
  });

  final int documentCount;
  final String createdAtIso;
  final int totalFiles;
  final bool checksumsVerified;
}

enum BackupConflictMode { skip, keepBoth, replace }

/// Zero-cost local conversion, structured extraction, and backup/restore engine.
class LocalExportAndBackupService {
  static String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

  static String _escapeXml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  /// Builds a valid Office Open XML (.docx) file locally with zero remote APIs.
  static Uint8List buildDocxBytes({
    required String title,
    required String bodyText,
  }) {
    final paragraphs = bodyText
        .split('\n')
        .map((line) {
          final clean = _escapeXml(line);
          return '<w:p><w:r><w:t xml:space="preserve">$clean</w:t></w:r></w:p>';
        })
        .join();
    final titlePara = title.trim().isEmpty
        ? ''
        : '<w:p><w:r><w:rPr><w:b/><w:sz w:val="32"/></w:rPr>'
              '<w:t>${_escapeXml(title.trim())}</w:t></w:r></w:p>';

    final contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>';

    final rels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
        'Target="word/document.xml"/>'
        '</Relationships>';

    final documentXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:body>$titlePara$paragraphs<w:sectPr/></w:body>'
        '</w:document>';

    final archive = Archive()
      ..addFile(_utf8File('[Content_Types].xml', contentTypes))
      ..addFile(_utf8File('_rels/.rels', rels))
      ..addFile(_utf8File('word/document.xml', documentXml));
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Converts structured or tabular OCR lines into an RFC-4180 CSV file.
  static Uint8List buildCsvBytes(String text) {
    final buffer = StringBuffer();
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      final cells = line.split(RegExp(r'\t+|\s{2,}|\|'));
      final escaped = cells.map((cell) {
        final c = cell.trim().replaceAll('"', '""');
        return '"$c"';
      });
      buffer.writeln(escaped.join(','));
    }
    return Uint8List.fromList(utf8.encode(buffer.toString()));
  }

  /// Packages all document page images into a single ZIP download.
  static Future<Uint8List> buildPagesZipBytes(List<String> pagePaths) async {
    final archive = Archive();
    for (var i = 0; i < pagePaths.length; i++) {
      final file = File(pagePaths[i]);
      if (!await file.exists()) continue;
      final bytes = await file.readAsBytes();
      final ext = path.extension(file.path).isEmpty
          ? '.jpg'
          : path.extension(file.path);
      final name = 'page_${(i + 1).toString().padLeft(3, '0')}$ext';
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Heuristic local receipt parser. Flags uncertain fields explicitly for user review.
  static ReceiptExtraction parseReceipt(String ocrText) {
    final lines = ocrText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final uncertain = <String>[];

    final merchant = lines.isNotEmpty ? lines.first : '';
    if (merchant.isEmpty || merchant.length < 3) {
      uncertain.add('Merchant');
    }

    final dateMatch = RegExp(
      r'\b(\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{2,4}|'
      r'(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2},?\s+\d{2,4})\b',
      caseSensitive: false,
    ).firstMatch(ocrText);
    final date = dateMatch?.group(0) ?? '';
    if (date.isEmpty) uncertain.add('Date');

    var currency = 'PHP';
    if (ocrText.contains('₱') || RegExp(r'\bPHP\b', caseSensitive: false).hasMatch(ocrText)) {
      currency = 'PHP (₱)';
    } else if (ocrText.contains('\$') || RegExp(r'\bUSD\b', caseSensitive: false).hasMatch(ocrText)) {
      currency = 'USD (\$)';
    } else if (ocrText.contains('€')) {
      currency = 'EUR (€)';
    }

    var total = '';
    for (final line in lines.reversed) {
      if (RegExp(r'\b(total|amount due|grand total|net total)\b', caseSensitive: false)
          .hasMatch(line)) {
        final numMatch = RegExp(r'(\d{1,3}(?:,\d{3})*(?:\.\d{2})|\d+\.\d{2})')
            .allMatches(line)
            .lastOrNull;
        if (numMatch != null) {
          total = numMatch.group(0)!;
          break;
        }
      }
    }
    if (total.isEmpty) {
      final allAmounts = RegExp(r'\b(\d{1,3}(?:,\d{3})*\.\d{2})\b')
          .allMatches(ocrText)
          .map((m) => m.group(1)!)
          .toList();
      if (allAmounts.isNotEmpty) {
        total = allAmounts.last;
      }
      uncertain.add('Total amount');
    }

    return ReceiptExtraction(
      merchant: merchant,
      date: date,
      currency: currency,
      total: total,
      uncertainFields: uncertain,
    );
  }

  /// Heuristic local business-card parser with VCF 3.0 export.
  static BusinessCardExtraction parseBusinessCard(String ocrText) {
    final lines = ocrText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+').firstMatch(ocrText)?.group(0) ?? '';
    final phone = RegExp(r'(?:\+?\d[\d\s\-()]{7,}\d)').firstMatch(ocrText)?.group(0)?.trim() ?? '';
    final website = RegExp(r'(?:https?://|www\.)[^\s]+', caseSensitive: false)
            .firstMatch(ocrText)
            ?.group(0) ??
        '';
    final name = lines.firstWhere(
      (l) => !l.contains('@') && !RegExp(r'\d{5,}').hasMatch(l),
      orElse: () => '',
    );
    final org = lines.firstWhere(
      (l) => l != name && !l.contains('@') && !RegExp(r'\d{5,}').hasMatch(l) && !l.toLowerCase().contains('www.'),
      orElse: () => '',
    );
    return BusinessCardExtraction(
      name: name,
      organization: org,
      phone: phone,
      email: email,
      website: website,
    );
  }

  static Uint8List buildVcfBytes(BusinessCardExtraction card) {
    final buffer = StringBuffer()
      ..writeln('BEGIN:VCARD')
      ..writeln('VERSION:3.0')
      ..writeln('FN:${card.name.replaceAll('\n', ' ')}')
      ..writeln('ORG:${card.organization.replaceAll('\n', ' ')}');
    if (card.phone.isNotEmpty) buffer.writeln('TEL;TYPE=CELL:${card.phone}');
    if (card.email.isNotEmpty) buffer.writeln('EMAIL:${card.email}');
    if (card.website.isNotEmpty) buffer.writeln('URL:${card.website}');
    buffer.writeln('END:VCARD');
    return Uint8List.fromList(utf8.encode(buffer.toString()));
  }

  /// Exports all documents, original page backups, PDFs, and SHA-256 checksums into a local ZIP backup.
  static Future<File> exportLibraryBackupZip({
    required Directory documentsRoot,
    required List<DocumentRecord> records,
    required File destinationFile,
  }) async {
    final archive = Archive();
    final checksums = <String, String>{};
    final portableDocs = <Map<String, Object?>>[];

    for (final doc in records) {
      final docPrefix = 'documents/${doc.id}';
      final pdfFile = File(doc.pdfPath);
      String? relPdf;
      if (await pdfFile.exists()) {
        final bytes = await pdfFile.readAsBytes();
        relPdf = '$docPrefix/${path.basename(pdfFile.path)}';
        archive.addFile(ArchiveFile(relPdf, bytes.length, bytes));
        checksums[relPdf] = sha256Hex(bytes);
      }

      final relPages = <String>[];
      for (final pagePath in doc.pages) {
        final pageFile = File(pagePath);
        if (!await pageFile.exists()) continue;
        final bytes = await pageFile.readAsBytes();
        final relPath = '$docPrefix/${path.basename(pageFile.path)}';
        archive.addFile(ArchiveFile(relPath, bytes.length, bytes));
        checksums[relPath] = sha256Hex(bytes);
        relPages.add(relPath);

        final origFile = File('$pagePath.original');
        if (await origFile.exists()) {
          final origBytes = await origFile.readAsBytes();
          final relOrig = '$docPrefix/${path.basename(origFile.path)}';
          archive.addFile(ArchiveFile(relOrig, origBytes.length, origBytes));
          checksums[relOrig] = sha256Hex(origBytes);
        }
      }

      if (relPdf != null) {
        portableDocs.add({
          ...doc.toJson(),
          'pdfPath': relPdf,
          'pages': relPages,
        });
      }
    }

    final manifest = {
      'format': 'tamad-local-backup',
      'version': 1,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'documents': portableDocs,
      'checksums': checksums,
    };
    archive.addFile(_utf8File('manifest.json', jsonEncode(manifest)));
    final zipBytes = ZipEncoder().encode(archive);
    await destinationFile.writeAsBytes(zipBytes, flush: true);
    return destinationFile;
  }

  /// Validates a backup ZIP (format, path-traversal guard, and SHA-256 checksums) before restoring.
  static Future<BackupPreview> inspectBackupZip(File zipFile) async {
    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    final manifestEntry = archive.findFile('manifest.json');
    if (manifestEntry == null) {
      throw const FormatException('Not a valid TAMAD backup archive (missing manifest.json).');
    }
    final manifest = Map<String, dynamic>.from(
      jsonDecode(utf8.decode(manifestEntry.content as List<int>)) as Map,
    );
    if (manifest['format'] != 'tamad-local-backup') {
      throw const FormatException('Unsupported backup archive format.');
    }
    final docs = manifest['documents'] as List? ?? const [];
    final checksums = Map<String, dynamic>.from(
      manifest['checksums'] as Map? ?? const {},
    );

    var valid = true;
    for (final entry in archive) {
      if (!entry.isFile) continue;
      if (entry.name.contains('..') || path.isAbsolute(entry.name)) {
        throw const FormatException('Unsafe file path detected inside backup archive.');
      }
      if (checksums.containsKey(entry.name)) {
        final actual = sha256Hex(entry.content as List<int>);
        if (actual != checksums[entry.name]) {
          valid = false;
        }
      }
    }

    return BackupPreview(
      documentCount: docs.length,
      createdAtIso: manifest['createdAt'] as String? ?? '',
      totalFiles: checksums.length,
      checksumsVerified: valid,
    );
  }

  /// Restores documents from a verified local backup ZIP into [documentsRoot]/TAMAD.
  static Future<List<DocumentRecord>> restoreBackupZip({
    required File zipFile,
    required Directory documentsRoot,
    required List<DocumentRecord> existing,
    required BackupConflictMode conflictMode,
  }) async {
    final preview = await inspectBackupZip(zipFile);
    if (!preview.checksumsVerified) {
      throw const FormatException('Backup checksum verification failed. File may be corrupted.');
    }
    final archive = ZipDecoder().decodeBytes(await zipFile.readAsBytes());
    final manifest = Map<String, dynamic>.from(
      jsonDecode(utf8.decode(archive.findFile('manifest.json')!.content as List<int>))
          as Map,
    );
    final docsJson = List<Map<String, dynamic>>.from(
      (manifest['documents'] as List).map((e) => Map<String, dynamic>.from(e as Map)),
    );

    final byId = {for (final d in existing) d.id: d};
    final result = [...existing];
    final tamadRoot = Directory(path.join(documentsRoot.path, 'TAMAD'));
    await tamadRoot.create(recursive: true);

    for (final raw in docsJson) {
      var id = raw['id'] as String;
      final hasConflict = byId.containsKey(id);
      if (hasConflict && conflictMode == BackupConflictMode.skip) {
        continue;
      }
      if (hasConflict && conflictMode == BackupConflictMode.keepBoth) {
        id = '${id}_restored_${DateTime.now().millisecondsSinceEpoch}';
      }

      final destDir = Directory(path.join(tamadRoot.path, id));
      await destDir.create(recursive: true);

      final relPdf = raw['pdfPath'] as String;
      final pdfEntry = archive.findFile(relPdf);
      if (pdfEntry == null) continue;
      final localPdfPath = path.join(destDir.path, path.basename(relPdf));
      await File(localPdfPath).writeAsBytes(
        pdfEntry.content as List<int>,
        flush: true,
      );

      final localPages = <String>[];
      for (final relPage in List<String>.from(raw['pages'] as List)) {
        final pageEntry = archive.findFile(relPage);
        if (pageEntry == null) continue;
        final localPagePath = path.join(destDir.path, path.basename(relPage));
        await File(localPagePath).writeAsBytes(
          pageEntry.content as List<int>,
          flush: true,
        );
        localPages.add(localPagePath);

        final origEntry = archive.findFile('$relPage.original');
        if (origEntry != null) {
          await File('$localPagePath.original').writeAsBytes(
            origEntry.content as List<int>,
            flush: true,
          );
        }
      }

      final restored = DocumentRecord.fromJson({
        ...raw,
        'id': id,
        'pdfPath': localPdfPath,
        'pages': localPages,
      });

      if (hasConflict && conflictMode == BackupConflictMode.replace) {
        final idx = result.indexWhere((d) => d.id == id);
        if (idx >= 0) {
          result[idx] = restored;
        } else {
          result.add(restored);
        }
      } else {
        result.add(restored);
      }
    }

    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  static ArchiveFile _utf8File(String name, String text) {
    final bytes = utf8.encode(text);
    return ArchiveFile(name, bytes.length, bytes);
  }
}
