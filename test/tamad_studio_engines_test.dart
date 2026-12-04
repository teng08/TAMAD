import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tamad/core/export/export_backup_service.dart';
import 'package:tamad/core/imaging/image_engine.dart';
import 'package:tamad/core/pdf/pdf_studio_service.dart';
import 'package:tamad/document_services.dart';

Uint8List _makeSyntheticDocumentPng({int width = 160, int height = 220}) {
  final image = img.Image(width: width, height: height);
  // Dark wooden desk border
  img.fill(image, color: img.ColorRgb8(35, 32, 30));
  // Bright white document sheet inside with crisp dark text bands
  img.fillRect(
    image,
    x1: 24,
    y1: 28,
    x2: width - 25,
    y2: height - 29,
    color: img.ColorRgb8(245, 245, 245),
  );
  for (var y = 55; y < height - 55; y += 18) {
    img.fillRect(
      image,
      x1: 40,
      y1: y,
      x2: width - 45,
      y2: y + 4,
      color: img.ColorRgb8(25, 25, 30),
    );
  }
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('detectDocumentBoundary finds a high-contrast sheet on dark background', () async {
    final docBytes = _makeSyntheticDocumentPng();
    final detected = await TamadImageEngine.detectDocumentBoundary(docBytes);
    expect(detected.quad.isValidConvex, isTrue);
    expect(detected.confidence, greaterThan(0.4));
    expect(detected.quad.topLeft.x, lessThan(0.3));
    expect(detected.quad.bottomRight.x, greaterThan(0.7));
  });

  test('perspective warp straightens skewed quad without crashing', () async {
    final docBytes = _makeSyntheticDocumentPng(width: 120, height: 160);
    const quad = PerspectiveQuad(
      topLeft: QuadPoint(0.15, 0.12),
      topRight: QuadPoint(0.88, 0.16),
      bottomRight: QuadPoint(0.84, 0.88),
      bottomLeft: QuadPoint(0.12, 0.85),
    );
    expect(quad.isValidConvex, isTrue);
    final warped = await TamadImageEngine.warpPerspective(
      docBytes,
      quad,
      '.png',
    );
    final decoded = img.decodeImage(warped);
    expect(decoded, isNotNull);
    expect(decoded!.width, greaterThan(60));
    expect(decoded.height, greaterThan(80));
  });

  test('PerspectiveQuad rejects self-intersecting polygons', () {
    const bowtie = PerspectiveQuad(
      topLeft: QuadPoint(0.1, 0.1),
      topRight: QuadPoint(0.9, 0.9),
      bottomRight: QuadPoint(0.9, 0.1),
      bottomLeft: QuadPoint(0.1, 0.9),
    );
    expect(bowtie.isValidConvex, isFalse);
  });

  test('all 10 enhancement presets and quality inspector execute cleanly', () async {
    final docBytes = _makeSyntheticDocumentPng(width: 100, height: 120);
    for (final preset in EnhancementPreset.values) {
      final out = await TamadImageEngine.enhance(
        docBytes,
        preset: preset,
        adjustments: const ImageAdjustments(
          brightness: 0.05,
          contrast: 1.1,
          shadowCleanup: 0.3,
          sharpness: 0.25,
        ),
        extension: '.jpg',
      );
      expect(img.decodeImage(out), isNotNull);
    }
    final report = await TamadImageEngine.inspectQuality(docBytes);
    expect(report.width, 100);
    expect(report.height, 120);
    expect(report.warnings, isNotEmpty); // 100x120 triggers low-res warning
  });

  test('book split, long image stitch, and collage produce valid images', () async {
    final wide = _makeSyntheticDocumentPng(width: 160, height: 100);
    final split = await TamadImageEngine.splitBookSpread(wide, '.png');
    expect(split.length, 2);
    expect(img.decodeImage(split[0])!.width, 80);

    final stitched = await TamadImageEngine.stitchLongImage(split);
    final stitchedImg = img.decodeImage(stitched)!;
    expect(stitchedImg.height, greaterThanOrEqualTo(200));

    final collage = await TamadImageEngine.composeCollage(split, columns: 2);
    expect(img.decodeImage(collage), isNotNull);
  });

  test('PDF studio supports Philippine Long Bond (8.5x13"), searchable OCR, watermark, ID sheets, and Text PDF', () async {
    expect(TamadPaperSize.phLongBond.heightPt, lessThan(TamadPaperSize.legal.heightPt));
    expect(TamadPaperSize.phLongBond.heightPt, greaterThan(TamadPaperSize.letter.heightPt));

    final page = _makeSyntheticDocumentPng(width: 100, height: 140);
    final pdf = await PdfStudioService.buildFromPageBytes(
      [page],
      options: const PdfBuildOptions(
        title: 'Long Bond Test',
        paperSize: TamadPaperSize.phLongBond,
        showPageNumbers: true,
        headerText: 'Header',
        footerText: 'Footer',
        watermarkText: 'DRAFT',
        embedSearchableOcr: true,
        ocrText: 'TAMAD SEARCHABLE PHRASE 2026',
        stamp: StampOverlay(label: 'APPROVED', pageIndex: 0),
      ),
    );
    expect(ascii.decode(pdf.take(5).toList()), '%PDF-');

    final textPdf = await PdfStudioService.buildTextPdf(
      title: 'Notes',
      body: 'Line 1\nLine 2',
      paperSize: TamadPaperSize.phLongBond,
    );
    expect(ascii.decode(textPdf.take(5).toList()), '%PDF-');

    final idPdf = await PdfStudioService.buildIdCardSheet(
      frontBytes: page,
      backBytes: page,
      paperSize: TamadPaperSize.a4,
      watermarkText: 'VERIFICATION ONLY',
    );
    expect(ascii.decode(idPdf.take(5).toList()), '%PDF-');

    final idPhotos = await PdfStudioService.buildIdPhotoSheet(
      photoBytes: page,
      photoSize: IdPhotoSize.twoByTwo,
      copies: 6,
    );
    expect(ascii.decode(idPhotos.take(5).toList()), '%PDF-');
  });

  test('local DOCX, CSV, Receipt parser, Business Card VCF, and Backup/Restore ZIP work cleanly', () async {
    final docx = LocalExportAndBackupService.buildDocxBytes(
      title: 'Report <2026> & Notes',
      bodyText: 'Paragraph 1\nParagraph 2',
    );
    final docxArchive = ZipDecoder().decodeBytes(docx);
    expect(docxArchive.findFile('word/document.xml'), isNotNull);
    final xml = utf8.decode(docxArchive.findFile('word/document.xml')!.content as List<int>);
    expect(xml, contains('Report &lt;2026&gt; &amp; Notes'));

    final csv = utf8.decode(
      LocalExportAndBackupService.buildCsvBytes('Item  Price\nCoffee  150.00'),
    );
    expect(csv, contains('"Item","Price"'));
    expect(csv, contains('"Coffee","150.00"'));

    final receipt = LocalExportAndBackupService.parseReceipt(
      'MERCURY DRUG\n2026-12-04\nSubtotal 100.00\nTOTAL PHP 112.00',
    );
    expect(receipt.merchant, 'MERCURY DRUG');
    expect(receipt.date, '2026-12-04');
    expect(receipt.total, '112.00');
    expect(receipt.currency, contains('PHP'));

    final card = LocalExportAndBackupService.parseBusinessCard(
      'Maria Santos\nAcme Corp\n+63 917 555 1234\nmaria@acme.ph\nwww.acme.ph',
    );
    final vcf = utf8.decode(LocalExportAndBackupService.buildVcfBytes(card));
    expect(vcf, contains('BEGIN:VCARD'));
    expect(vcf, contains('maria@acme.ph'));
  });

  test('repository fixes case-only rename, punctuation FTS5 search, raw restore, merge/split, compression, and local ZIP backup/restore', () async {
    SharedPreferences.setMockInitialValues({});
    final tmp = await Directory.systemTemp.createTemp('tamad_v2_test_');
    final repo = DocumentRepository(documentsDirectory: () async => tmp);
    addTearDown(() async {
      await repo.close();
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    final sampleBytes = _makeSyntheticDocumentPng(width: 120, height: 160);
    final doc1 = await repo.importFileStream(
      'receipt.png',
      Stream.value(sampleBytes),
    );
    // Case-only rename must succeed without false "already exists" error on Windows/iOS.
    final renamed = await repo.renamePdf(doc1, 'Receipt');
    expect(renamed.name, 'Receipt');
    expect(await File(renamed.pdfPath).exists(), isTrue);

    // Save with folder + tags and verify FTS5 handles punctuation-only queries without crashing.
    final tagged = renamed.copyWith(
      folder: 'Finance',
      tags: const ['2026'],
      ocrText: 'Total --- 250.00',
    );
    await repo.save([tagged]);
    expect(await repo.searchIds('Finance'), {tagged.id});
    expect(await repo.searchIds('---'), {tagged.id});
    expect(await repo.searchIds('***'), isEmpty);

    // Perspective crop preserves untouched .raw snapshot for non-destructive full restore.
    final cropped = await repo.perspectiveCrop(
      tagged,
      0,
      const PerspectiveQuad(
        topLeft: QuadPoint(0.2, 0.2),
        topRight: QuadPoint(0.8, 0.2),
        bottomRight: QuadPoint(0.8, 0.8),
        bottomLeft: QuadPoint(0.2, 0.8),
      ),
    );
    expect(img.decodeImage(await File(cropped.pages.first).readAsBytes())!.width, lessThan(100));
    final restored = await repo.restoreRawOriginal(cropped, 0);
    expect(img.decodeImage(await File(restored.pages.first).readAsBytes())!.width, 120);

    // Merge & Split & Compress
    final doc2 = await repo.importFileStream(
      'page2.png',
      Stream.value(sampleBytes),
    );
    final merged = await repo.mergeDocuments([restored, doc2], name: 'Combined');
    expect(merged.pageCount, 2);
    final split = await repo.splitDocument(merged, [1], name: 'Page Two Only');
    expect(split.pageCount, 1);
    final compressed = await repo.compressDocument(
      merged,
      maxDimension: 100,
      jpegQuality: 55,
      saveAsCopy: true,
    );
    expect(compressed.compressedBytes, greaterThan(0));
    expect(await File(compressed.document.pdfPath).exists(), isTrue);

    // Local Backup & Checksum-Verified Restore
    final backupZip = File(path.join(tmp.path, 'backup.zip'));
    await LocalExportAndBackupService.exportLibraryBackupZip(
      documentsRoot: tmp,
      records: [merged],
      destinationFile: backupZip,
    );
    final preview = await LocalExportAndBackupService.inspectBackupZip(backupZip);
    expect(preview.documentCount, 1);
    expect(preview.checksumsVerified, isTrue);

    final restoreRoot = await Directory.systemTemp.createTemp('tamad_restore_');
    addTearDown(() async {
      if (await restoreRoot.exists()) await restoreRoot.delete(recursive: true);
    });
    final restoredDocs = await LocalExportAndBackupService.restoreBackupZip(
      zipFile: backupZip,
      documentsRoot: restoreRoot,
      existing: const [],
      conflictMode: BackupConflictMode.replace,
    );
    expect(restoredDocs.length, 1);
    expect(restoredDocs.single.name, 'Combined');
    expect(await File(restoredDocs.single.pdfPath).exists(), isTrue);
  });

  test('DocumentRepository re-roots paths after iOS sandbox container UUID move', () async {
    SharedPreferences.setMockInitialValues({});
    final oldContainer = await Directory.systemTemp.createTemp('tamad_ios_old_');
    final newContainer = await Directory.systemTemp.createTemp('tamad_ios_new_');
    addTearDown(() async {
      if (await oldContainer.exists()) await oldContainer.delete(recursive: true);
      if (await newContainer.exists()) await newContainer.delete(recursive: true);
    });

    final oldRepo = DocumentRepository(documentsDirectory: () async => oldContainer);
    final doc = await oldRepo.importFileStream(
      'Contract.png',
      Stream.value(_makeSyntheticDocumentPng(width: 90, height: 120)),
    );
    await oldRepo.save([doc]);
    await oldRepo.close();

    // Simulate iOS changing the sandbox container UUID while keeping Documents/TAMAD intact.
    final oldTamad = Directory(path.join(oldContainer.path, 'TAMAD'));
    final newTamad = Directory(path.join(newContainer.path, 'TAMAD'));
    await newTamad.create(recursive: true);
    await for (final entity in oldTamad.list(recursive: true)) {
      final rel = path.relative(entity.path, from: oldTamad.path);
      final targetPath = path.join(newTamad.path, rel);
      if (entity is Directory) {
        await Directory(targetPath).create(recursive: true);
      } else if (entity is File) {
        await File(targetPath).parent.create(recursive: true);
        await entity.copy(targetPath);
      }
    }
    await oldContainer.delete(recursive: true);

    final newRepo = DocumentRepository(documentsDirectory: () async => newContainer);
    addTearDown(newRepo.close);
    final loaded = await newRepo.load();
    expect(loaded.length, 1);
    expect(loaded.single.name, 'Contract');
    expect(loaded.single.pdfPath, startsWith(newTamad.path));
    expect(loaded.single.pages.single, startsWith(newTamad.path));
    expect(await File(loaded.single.pdfPath).exists(), isTrue);
  });
}
