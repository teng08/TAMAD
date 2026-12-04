import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as image_lib;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'core/export/export_backup_service.dart';
import 'core/imaging/image_engine.dart';
import 'core/pdf/pdf_studio_service.dart';
import 'core/storage/document_database.dart';
import 'document_record.dart';

enum PageFilter { original, enhance, grayscale, blackWhite }

class CropBounds {
  const CropBounds(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  bool get isValid =>
      left.isFinite &&
      top.isFinite &&
      right.isFinite &&
      bottom.isFinite &&
      left >= 0 &&
      top >= 0 &&
      right <= 1 &&
      bottom <= 1 &&
      left < right &&
      top < bottom;
}

class ScannerService {
  ScannerService({this.isIOSOverride});

  static const _scannerChannel = MethodChannel('com.tamad.tamad/scanner');
  static const _pdfRenderChannel = MethodChannel('com.tamad.tamad/pdf_render');

  final bool? isIOSOverride;

  Future<PlatformFile?> pickDocumentFile() => FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    dialogTitle: 'Add a PDF or image',
  );

  Future<PlatformFile?> pickBackupZip() => FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: const ['zip'],
    dialogTitle: 'Select a TAMAD backup archive (.zip)',
  );

  Future<List<String>> scan({int pageLimit = 30}) async {
    if (isIOSOverride ?? Platform.isIOS) {
      final rawPaths =
          await _scannerChannel.invokeListMethod<String>('scan') ??
          const <String>[];
      if (rawPaths.length > pageLimit) {
        throw StateError(
          'This scan has ${rawPaths.length} pages. The limit is $pageLimit. Please scan fewer pages.',
        );
      }
      return rawPaths;
    }
    throw UnsupportedError('Use the bundled camera screen on Android.');
  }

  Future<List<String>> importFromGallery({int pageLimit = 30}) async {
    final images = await ImagePicker().pickMultiImage(
      limit: pageLimit,
      imageQuality: 90,
    );
    return images.map((file) => file.path).toList();
  }

  Future<List<String>> renderPdfPages(String pdfPath, {int maxPages = 30}) async {
    final paths =
        await _pdfRenderChannel.invokeListMethod<String>('renderPages', {
          'pdfPath': pdfPath,
          'maxPages': maxPages,
        }) ??
        const <String>[];
    if (paths.isEmpty) {
      throw StateError('No pages could be rendered from this PDF.');
    }
    return paths;
  }
}

class OcrService {
  static const _channel = MethodChannel('com.tamad.tamad/ocr');

  Future<String> recognize(List<String> pages) async {
    final output = StringBuffer();
    for (var index = 0; index < pages.length; index++) {
      final recognized =
          await _channel.invokeMethod<String>('recognize', {
            'imagePath': pages[index],
          }) ??
          '';
      if (recognized.trim().isNotEmpty) {
        if (output.isNotEmpty) output.writeln('\n— Page ${index + 1} —\n');
        output.write(recognized.trim());
      }
    }
    return output.toString();
  }
}

class CompressionOutcome {
  const CompressionOutcome({
    required this.document,
    required this.originalBytes,
    required this.compressedBytes,
  });

  final DocumentRecord document;
  final int originalBytes;
  final int compressedBytes;

  double get reductionPercent => originalBytes <= 0
      ? 0
      : ((originalBytes - compressedBytes) * 100.0 / originalBytes);
}

class DocumentRepository {
  static const _metadataKey = 'tamad.documents.v1';
  static const _migratedKey = 'tamad.documents.sqlite_migrated';
  static const _uuid = Uuid();

  DocumentRepository({Future<Directory> Function()? documentsDirectory})
    : _documentsDirectory =
          documentsDirectory ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _documentsDirectory;
  Future<DocumentDatabase>? _databaseFuture;
  Future<void>? _migrationFuture;

  Future<Directory> getDocumentsRoot() => _documentsDirectory();

  Future<DocumentDatabase> _database() => _databaseFuture ??= () async {
    final root = await _documentsDirectory();
    await Directory(path.join(root.path, 'TAMAD')).create(recursive: true);
    return DocumentDatabase(root);
  }();

  Future<void> _migrateLegacyLibrary() => _migrationFuture ??= () async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_migratedKey) == true) return;
    final database = await _database();
    if ((await database.allPayloads()).isEmpty) {
      final raw = preferences.getString(_metadataKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final values = jsonDecode(raw);
          if (values is List) {
            final records = <DocumentRecord>[];
            for (final value in values) {
              try {
                records.add(
                  DocumentRecord.fromJson(
                    Map<String, dynamic>.from(value as Map),
                  ),
                );
              } catch (_) {}
            }
            await database.replaceRecords(records);
          }
        } on FormatException {
          // Old metadata damaged; start with empty index.
        }
      }
    }
    if (!await preferences.setBool(_migratedKey, true)) {
      throw StateError('The document library migration could not be saved.');
    }
  }();

  static String _reRootTamadPath(String storedPath, String tamadRoot) {
    if (File(storedPath).existsSync()) return storedPath;
    final normalized = storedPath.replaceAll('\\', '/');
    const marker = '/TAMAD/';
    final markerIndex = normalized.lastIndexOf(marker);
    if (markerIndex < 0) return storedPath;
    final tail = normalized.substring(markerIndex + marker.length);
    final segments = tail
        .split('/')
        .where((segment) => segment.isNotEmpty && segment != '.' && segment != '..')
        .toList();
    if (segments.isEmpty) return storedPath;
    final candidate = path.joinAll([tamadRoot, ...segments]);
    return File(candidate).existsSync() ? candidate : storedPath;
  }

  Future<List<DocumentRecord>> load() async {
    await _migrateLegacyLibrary();
    final root = await _documentsDirectory();
    final tamadRoot = path.join(root.path, 'TAMAD');
    final records = <DocumentRecord>[];
    var reRootedAny = false;
    for (final payload in await (await _database()).allPayloads()) {
      try {
        var item = DocumentRecord.fromJson(
          Map<String, dynamic>.from(jsonDecode(payload) as Map),
        );
        final resolvedPdf = _reRootTamadPath(item.pdfPath, tamadRoot);
        final resolvedPages = item.pages
            .map((page) => _reRootTamadPath(page, tamadRoot))
            .toList();
        if (resolvedPdf != item.pdfPath ||
            !_listEquals(resolvedPages, item.pages)) {
          item = item.copyWith(pdfPath: resolvedPdf, pages: resolvedPages);
          reRootedAny = true;
        }
        if (File(item.pdfPath).existsSync() &&
            item.pages.every((page) => File(page).existsSync())) {
          records.add(item);
        }
      } catch (_) {}
    }
    records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (reRootedAny) {
      await (await _database()).replaceRecords(records);
    }
    return records;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> save(List<DocumentRecord> records) async {
    await _migrateLegacyLibrary();
    await (await _database()).replaceRecords(records);
  }

  Future<Set<String>> searchIds(String query) async {
    await _migrateLegacyLibrary();
    return (await _database()).searchIds(query);
  }

  Future<void> close() async {
    final database = await _databaseFuture;
    await database?.close();
  }

  Future<DocumentRecord> renamePdf(DocumentRecord document, String name) async {
    final requestedName = name.trim().replaceFirst(
      RegExp(r'\.pdf$', caseSensitive: false),
      '',
    );
    final safeName = sanitizeFileName(requestedName);
    final nextPath = path.join(path.dirname(document.pdfPath), '$safeName.pdf');
    if (nextPath == document.pdfPath) {
      return document.copyWith(name: safeName, updatedAt: DateTime.now());
    }
    final isCaseOnlyRename =
        nextPath.toLowerCase() == document.pdfPath.toLowerCase();
    if (!isCaseOnlyRename && await File(nextPath).exists()) {
      throw FileSystemException(
        'A PDF with this name already exists.',
        nextPath,
      );
    }
    if (isCaseOnlyRename) {
      // Safe two-step rename for case-insensitive filesystems (iOS APFS / Windows NTFS).
      final tempPath = path.join(
        path.dirname(document.pdfPath),
        '.rename_${_uuid.v4()}.pdf',
      );
      await File(document.pdfPath).rename(tempPath);
      try {
        await File(tempPath).rename(nextPath);
      } catch (_) {
        await File(tempPath).rename(document.pdfPath);
        rethrow;
      }
    } else {
      await File(document.pdfPath).rename(nextPath);
    }
    return document.copyWith(
      name: safeName,
      pdfPath: nextPath,
      updatedAt: DateTime.now(),
    );
  }

  Future<DocumentRecord> importScan(
    List<String> sourcePaths, {
    String? name,
    String paperSizeId = 'a4',
    String folder = '',
    List<String> tags = const [],
  }) async {
    if (sourcePaths.isEmpty) {
      throw ArgumentError('At least one scanned page is required.');
    }
    final id = _uuid.v4();
    final root = await _documentsDirectory();
    final directory = Directory(path.join(root.path, 'TAMAD', id));
    await directory.create(recursive: true);
    try {
      final storedPages = <String>[];
      for (var index = 0; index < sourcePaths.length; index++) {
        final source = File(normalizeFilePath(sourcePaths[index]));
        final extension = path.extension(source.path).toLowerCase();
        final preserveFormat = const [
          '.jpg',
          '.jpeg',
          '.png',
        ].contains(extension);
        final destination = path.join(
          directory.path,
          'page_${(index + 1).toString().padLeft(3, '0')}${preserveFormat ? extension : '.jpg'}',
        );
        if (preserveFormat) {
          await source.copy(destination);
        } else {
          final rawBytes = await source.readAsBytes();
          final encoded = await Isolate.run(() {
            final decoded = image_lib.decodeImage(rawBytes);
            return decoded == null
                ? null
                : image_lib.encodeJpg(decoded, quality: 92);
          });
          if (encoded == null) {
            throw const FormatException(
              'This photo format could not be imported. Choose a JPG or PNG instead.',
            );
          }
          await File(destination).writeAsBytes(encoded, flush: true);
        }
        storedPages.add(destination);
      }
      final createdAt = DateTime.now();
      final safeName = sanitizeFileName(
        name?.trim().isNotEmpty == true
            ? name!.trim()
            : 'Scan ${DateFormat('yyyy-MM-dd HH.mm').format(createdAt)}',
      );
      final pdfPath = path.join(directory.path, '$safeName.pdf');
      final pdfBytes = await PdfStudioService.buildFromPagePaths(
        storedPages,
        options: PdfBuildOptions(
          title: safeName,
          paperSize: TamadPaperSize.fromId(paperSizeId),
        ),
      );
      await File(pdfPath).writeAsBytes(pdfBytes, flush: true);
      return DocumentRecord(
        id: id,
        name: safeName,
        createdAt: createdAt,
        updatedAt: createdAt,
        pages: storedPages,
        pdfPath: pdfPath,
        paperSizeId: paperSizeId,
        folder: folder,
        tags: tags,
        fileHash: LocalExportAndBackupService.sha256Hex(pdfBytes),
      );
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<DocumentRecord> importPickedFile(
    PlatformFile picked, {
    String paperSizeId = 'a4',
  }) => importFileStream(
    picked.name,
    picked.readAsByteStream(),
    paperSizeId: paperSizeId,
  );

  Future<DocumentRecord> importFileStream(
    String fileName,
    Stream<List<int>> bytes, {
    String paperSizeId = 'a4',
  }) async {
    final extension = path
        .extension(fileName)
        .replaceFirst('.', '')
        .toLowerCase();
    if (!const ['pdf', 'jpg', 'jpeg', 'png'].contains(extension)) {
      throw const FormatException('Choose a PDF, JPG, or PNG file.');
    }
    final id = _uuid.v4();
    final root = await _documentsDirectory();
    final directory = Directory(path.join(root.path, 'TAMAD', id));
    await directory.create(recursive: true);
    try {
      final name = sanitizeFileName(path.basenameWithoutExtension(fileName));
      final inputPath = path.join(directory.path, 'original.$extension');
      final input = File(inputPath);
      final sink = input.openWrite();
      try {
        await sink.addStream(bytes);
      } finally {
        await sink.close();
      }
      if (await input.length() == 0) {
        throw const FormatException('The selected file is empty.');
      }
      final pdfPath = path.join(directory.path, '$name.pdf');
      final now = DateTime.now();
      if (extension == 'pdf') {
        final header = await input
            .openRead(0, 5)
            .expand((bytes) => bytes)
            .toList();
        if (ascii.decode(header, allowInvalid: true) != '%PDF-') {
          throw const FormatException('This is not a readable PDF file.');
        }
        if (input.path != pdfPath) await input.rename(pdfPath);
        final pdfBytes = await File(pdfPath).readAsBytes();
        return DocumentRecord(
          id: id,
          name: name,
          createdAt: now,
          updatedAt: now,
          pages: const [],
          pdfPath: pdfPath,
          fileHash: LocalExportAndBackupService.sha256Hex(pdfBytes),
        );
      }
      final imageBytes = await input.readAsBytes();
      final decoded = image_lib.decodeImage(imageBytes);
      if (decoded == null) {
        throw const FormatException('This is not a readable image file.');
      }
      final pdfBytes = await PdfStudioService.buildFromPageBytes(
        [imageBytes],
        options: PdfBuildOptions(
          title: name,
          paperSize: TamadPaperSize.fromId(paperSizeId),
        ),
      );
      await File(pdfPath).writeAsBytes(pdfBytes, flush: true);
      return DocumentRecord(
        id: id,
        name: name,
        createdAt: now,
        updatedAt: now,
        pages: [inputPath],
        pdfPath: pdfPath,
        paperSizeId: paperSizeId,
        fileHash: LocalExportAndBackupService.sha256Hex(pdfBytes),
      );
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<DocumentRecord> createFromPdfBytes({
    required String name,
    required Uint8List pdfBytes,
    List<Uint8List> pageImages = const [],
    String paperSizeId = 'a4',
    String ocrText = '',
    String folder = '',
    List<String> tags = const [],
  }) async {
    final id = _uuid.v4();
    final root = await _documentsDirectory();
    final directory = Directory(path.join(root.path, 'TAMAD', id));
    await directory.create(recursive: true);
    try {
      final safeName = sanitizeFileName(name);
      final storedPages = <String>[];
      for (var i = 0; i < pageImages.length; i++) {
        final pagePath = path.join(
          directory.path,
          'page_${(i + 1).toString().padLeft(3, '0')}.jpg',
        );
        await File(pagePath).writeAsBytes(pageImages[i], flush: true);
        storedPages.add(pagePath);
      }
      final pdfPath = path.join(directory.path, '$safeName.pdf');
      await File(pdfPath).writeAsBytes(pdfBytes, flush: true);
      final now = DateTime.now();
      return DocumentRecord(
        id: id,
        name: safeName,
        createdAt: now,
        updatedAt: now,
        pages: storedPages,
        pdfPath: pdfPath,
        ocrText: ocrText,
        folder: folder,
        tags: tags,
        paperSizeId: paperSizeId,
        fileHash: LocalExportAndBackupService.sha256Hex(pdfBytes),
      );
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<DocumentRecord> duplicateDocument(DocumentRecord source) async {
    final id = _uuid.v4();
    final root = await _documentsDirectory();
    final directory = Directory(path.join(root.path, 'TAMAD', id));
    await directory.create(recursive: true);
    try {
      final safeName = sanitizeFileName('${source.name} Copy');
      final copiedPages = <String>[];
      for (final p in source.pages) {
        final srcFile = File(p);
        final destPath = path.join(directory.path, path.basename(p));
        await srcFile.copy(destPath);
        copiedPages.add(destPath);
        for (final suffix in const ['.original', '.raw']) {
          final aux = File('$p$suffix');
          if (await aux.exists()) await aux.copy('$destPath$suffix');
        }
      }
      final pdfPath = path.join(directory.path, '$safeName.pdf');
      await File(source.pdfPath).copy(pdfPath);
      final now = DateTime.now();
      return DocumentRecord(
        id: id,
        name: safeName,
        createdAt: now,
        updatedAt: now,
        pages: copiedPages,
        pdfPath: pdfPath,
        ocrText: source.ocrText,
        tags: [...source.tags],
        folder: source.folder,
        paperSizeId: source.paperSizeId,
        fileHash: source.fileHash,
      );
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<DocumentRecord> rebuild(
    DocumentRecord document, {
    List<String>? pages,
    PdfBuildOptions? options,
  }) async {
    final nextPages = pages ?? document.pages;
    final effectiveOptions =
        options ??
        PdfBuildOptions(
          title: document.name,
          paperSize: TamadPaperSize.fromId(document.paperSizeId),
          embedSearchableOcr: document.ocrText.trim().isNotEmpty,
          ocrText: document.ocrText,
        );
    final pdfBytes = await PdfStudioService.buildFromPagePaths(
      nextPages,
      options: effectiveOptions,
    );
    await File(document.pdfPath).writeAsBytes(pdfBytes, flush: true);
    return document.copyWith(
      pages: nextPages,
      paperSizeId: effectiveOptions.paperSize.id,
      updatedAt: DateTime.now(),
      editRevision: document.editRevision + 1,
      fileHash: LocalExportAndBackupService.sha256Hex(pdfBytes),
    );
  }

  /// Saves an untouched `.raw` snapshot before the very first destructive or geometric edit
  /// so users can always restore the original capture non-destructively.
  Future<void> _ensureRawSnapshot(File page) async {
    final raw = File('${page.path}.raw');
    if (!await raw.exists() && await page.exists()) {
      await page.copy(raw.path);
    }
  }

  Future<DocumentRecord> rotate(
    DocumentRecord document,
    int pageIndex, {
    int quarterTurns = 1,
  }) async {
    final page = File(document.pages[pageIndex]);
    await _ensureRawSnapshot(page);
    final pageBytes = await page.readAsBytes();
    final original = File('${page.path}.original');
    final originalBytes = await original.exists()
        ? await original.readAsBytes()
        : null;
    final extension = path.extension(page.path).toLowerCase();

    final rotatedPage = await TamadImageEngine.rotate90(
      pageBytes,
      extension,
      quarterTurns: quarterTurns,
    );
    final rotatedOriginal = originalBytes == null
        ? null
        : await TamadImageEngine.rotate90(
            originalBytes,
            extension,
            quarterTurns: quarterTurns,
          );
    try {
      if (rotatedOriginal != null) {
        await original.writeAsBytes(rotatedOriginal, flush: true);
      }
      await page.writeAsBytes(rotatedPage, flush: true);
      return await rebuild(document);
    } catch (_) {
      await page.writeAsBytes(pageBytes, flush: true);
      if (originalBytes != null) {
        await original.writeAsBytes(originalBytes, flush: true);
      }
      rethrow;
    }
  }

  Future<DocumentRecord> applyFilter(
    DocumentRecord document,
    int pageIndex,
    PageFilter filter,
  ) async {
    final preset = switch (filter) {
      PageFilter.original => EnhancementPreset.original,
      PageFilter.enhance => EnhancementPreset.autoEnhance,
      PageFilter.grayscale => EnhancementPreset.grayscale,
      PageFilter.blackWhite => EnhancementPreset.blackWhite,
    };
    return applyEnhancement(
      document,
      pageIndex,
      preset: preset,
      adjustments: ImageAdjustments.identity,
    );
  }

  Future<DocumentRecord> applyEnhancement(
    DocumentRecord document,
    int pageIndex, {
    required EnhancementPreset preset,
    ImageAdjustments adjustments = ImageAdjustments.identity,
    bool applyToAll = false,
  }) async {
    final indices = applyToAll
        ? List<int>.generate(document.pages.length, (i) => i)
        : <int>[pageIndex];
    for (final idx in indices) {
      final page = File(document.pages[idx]);
      await _ensureRawSnapshot(page);
      final original = File('${page.path}.original');
      final hasOriginal = await original.exists();
      if (preset == EnhancementPreset.original &&
          adjustments.isIdentity &&
          !hasOriginal) {
        continue;
      }
      final previousBytes = await page.readAsBytes();
      final sourceBytes = hasOriginal
          ? await original.readAsBytes()
          : previousBytes;
      final extension = path.extension(page.path).toLowerCase();
      final nextBytes =
          (preset == EnhancementPreset.original && adjustments.isIdentity)
          ? sourceBytes
          : await TamadImageEngine.enhance(
              sourceBytes,
              preset: preset,
              adjustments: adjustments,
              extension: extension,
            );
      if (!hasOriginal &&
          (preset != EnhancementPreset.original || !adjustments.isIdentity)) {
        await original.writeAsBytes(sourceBytes, flush: true);
      }
      try {
        await page.writeAsBytes(nextBytes, flush: true);
      } catch (_) {
        await page.writeAsBytes(previousBytes, flush: true);
        rethrow;
      }
    }
    return rebuild(document);
  }

  Future<DocumentRecord> crop(
    DocumentRecord document,
    int pageIndex,
    CropBounds bounds,
  ) async {
    if (!bounds.isValid) {
      throw ArgumentError('Choose a valid crop area inside the page.');
    }
    final page = File(document.pages[pageIndex]);
    await _ensureRawSnapshot(page);
    final original = File('${page.path}.original');
    final previousBytes = await page.readAsBytes();
    final originalBytes = await original.exists()
        ? await original.readAsBytes()
        : null;
    final extension = path.extension(page.path).toLowerCase();
    final croppedPage = await Isolate.run(
      () => _cropPageBytes(previousBytes, bounds, extension),
    );
    final croppedOriginal = originalBytes == null
        ? null
        : await Isolate.run(
            () => _cropPageBytes(originalBytes, bounds, extension),
          );
    try {
      if (croppedOriginal != null) {
        await original.writeAsBytes(croppedOriginal, flush: true);
      }
      await page.writeAsBytes(croppedPage, flush: true);
      return await rebuild(document.copyWith(ocrText: ''));
    } catch (_) {
      await page.writeAsBytes(previousBytes, flush: true);
      if (originalBytes != null) {
        await original.writeAsBytes(originalBytes, flush: true);
      }
      rethrow;
    }
  }

  Future<DocumentRecord> perspectiveCrop(
    DocumentRecord document,
    int pageIndex,
    PerspectiveQuad quad,
  ) async {
    if (!quad.isValidConvex) {
      throw ArgumentError('Choose a valid 4-corner document boundary.');
    }
    final page = File(document.pages[pageIndex]);
    await _ensureRawSnapshot(page);
    final original = File('${page.path}.original');
    final previousBytes = await page.readAsBytes();
    final originalBytes = await original.exists()
        ? await original.readAsBytes()
        : null;
    final extension = path.extension(page.path).toLowerCase();
    final warpedPage = await TamadImageEngine.warpPerspective(
      previousBytes,
      quad,
      extension,
    );
    final warpedOriginal = originalBytes == null
        ? null
        : await TamadImageEngine.warpPerspective(
            originalBytes,
            quad,
            extension,
          );
    try {
      if (warpedOriginal != null) {
        await original.writeAsBytes(warpedOriginal, flush: true);
      }
      await page.writeAsBytes(warpedPage, flush: true);
      return await rebuild(document.copyWith(ocrText: ''));
    } catch (_) {
      await page.writeAsBytes(previousBytes, flush: true);
      if (originalBytes != null) {
        await original.writeAsBytes(originalBytes, flush: true);
      }
      rethrow;
    }
  }

  Future<DocumentRecord> restoreRawOriginal(
    DocumentRecord document,
    int pageIndex,
  ) async {
    final page = File(document.pages[pageIndex]);
    final raw = File('${page.path}.raw');
    final original = File('${page.path}.original');
    if (await raw.exists()) {
      await raw.copy(page.path);
      if (await original.exists()) await original.delete();
      return rebuild(document);
    }
    if (await original.exists()) {
      await original.copy(page.path);
      await original.delete();
      return rebuild(document);
    }
    return document;
  }

  Future<DocumentRecord> splitBookPage(
    DocumentRecord document,
    int pageIndex, {
    bool rightToLeft = false,
  }) async {
    final page = File(document.pages[pageIndex]);
    final bytes = await page.readAsBytes();
    final ext = path.extension(page.path).toLowerCase();
    final split = await TamadImageEngine.splitBookSpread(
      bytes,
      ext,
      rightToLeft: rightToLeft,
    );
    final dir = path.dirname(page.path);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final firstPath = path.join(dir, 'page_${stamp}_a$ext');
    final secondPath = path.join(dir, 'page_${stamp}_b$ext');
    await File(firstPath).writeAsBytes(split[0], flush: true);
    await File(secondPath).writeAsBytes(split[1], flush: true);
    final nextPages = [...document.pages];
    nextPages.replaceRange(pageIndex, pageIndex + 1, [firstPath, secondPath]);
    return rebuild(document.copyWith(ocrText: ''), pages: nextPages);
  }

  Future<DocumentRecord> appendPages(
    DocumentRecord document,
    List<String> sourcePaths,
  ) async {
    if (sourcePaths.isEmpty) return document;
    final dir = path.dirname(document.pdfPath);
    final nextPages = [...document.pages];
    for (final src in sourcePaths) {
      final source = File(normalizeFilePath(src));
      final ext = path.extension(source.path).toLowerCase();
      final okExt = const ['.jpg', '.jpeg', '.png'].contains(ext) ? ext : '.jpg';
      final dest = path.join(
        dir,
        'page_${DateTime.now().microsecondsSinceEpoch}_${nextPages.length + 1}$okExt',
      );
      if (const ['.jpg', '.jpeg', '.png'].contains(ext)) {
        await source.copy(dest);
      } else {
        final srcBytes = await source.readAsBytes();
        final encoded = await Isolate.run(() {
          final decoded = image_lib.decodeImage(srcBytes);
          return decoded == null ? null : image_lib.encodeJpg(decoded, quality: 92);
        });
        if (encoded == null) continue;
        await File(dest).writeAsBytes(encoded, flush: true);
      }
      nextPages.add(dest);
    }
    return rebuild(document, pages: nextPages);
  }

  Future<DocumentRecord> removePage(
    DocumentRecord document,
    int pageIndex,
  ) async {
    if (document.pages.length <= 1) {
      throw StateError('A document must keep at least one page.');
    }
    final nextPages = [...document.pages];
    final removed = nextPages.removeAt(pageIndex);
    final rebuilt = await rebuild(
      document.copyWith(ocrText: ''),
      pages: nextPages,
    );
    for (final p in [removed, '$removed.original', '$removed.raw']) {
      final f = File(p);
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    return rebuilt;
  }

  Future<DocumentRecord> duplicatePage(
    DocumentRecord document,
    int pageIndex,
  ) async {
    final srcPath = document.pages[pageIndex];
    final ext = path.extension(srcPath).isEmpty ? '.jpg' : path.extension(srcPath);
    final destPath = path.join(
      path.dirname(srcPath),
      'page_dup_${DateTime.now().microsecondsSinceEpoch}$ext',
    );
    await File(srcPath).copy(destPath);
    final nextPages = [...document.pages]..insert(pageIndex + 1, destPath);
    return rebuild(document, pages: nextPages);
  }

  Future<CompressionOutcome> compressDocument(
    DocumentRecord document, {
    required int maxDimension,
    required int jpegQuality,
    required bool saveAsCopy,
  }) async {
    if (document.isImportedPdf) {
      throw StateError(
        'Convert this imported PDF to pages first to run image-based compression.',
      );
    }
    final origSize = await File(document.pdfPath).length();
    final compressedPdf = await PdfStudioService.buildFromPagePaths(
      document.pages,
      options: PdfBuildOptions(
        title: document.name,
        paperSize: TamadPaperSize.fromId(document.paperSizeId),
        embedSearchableOcr: document.ocrText.trim().isNotEmpty,
        ocrText: document.ocrText,
        maxImageDimension: maxDimension,
        jpegQuality: jpegQuality,
      ),
    );
    if (saveAsCopy) {
      final copyPages = <Uint8List>[];
      for (final p in document.pages) {
        copyPages.add(
          await TamadImageEngine.compressImage(
            await File(p).readAsBytes(),
            maxDimension: maxDimension,
            jpegQuality: jpegQuality,
          ),
        );
      }
      final created = await createFromPdfBytes(
        name: '${document.name} (Compressed)',
        pdfBytes: compressedPdf,
        pageImages: copyPages,
        paperSizeId: document.paperSizeId,
        ocrText: document.ocrText,
        folder: document.folder,
        tags: document.tags,
      );
      return CompressionOutcome(
        document: created,
        originalBytes: origSize,
        compressedBytes: compressedPdf.length,
      );
    }
    await File(document.pdfPath).writeAsBytes(compressedPdf, flush: true);
    final updated = document.copyWith(
      updatedAt: DateTime.now(),
      editRevision: document.editRevision + 1,
      fileHash: LocalExportAndBackupService.sha256Hex(compressedPdf),
    );
    return CompressionOutcome(
      document: updated,
      originalBytes: origSize,
      compressedBytes: compressedPdf.length,
    );
  }

  Future<DocumentRecord> mergeDocuments(
    List<DocumentRecord> sources, {
    required String name,
    String paperSizeId = 'a4',
  }) async {
    final allPages = <String>[];
    final combinedOcr = StringBuffer();
    for (final doc in sources) {
      if (doc.pages.isEmpty) {
        throw StateError(
          '"${doc.name}" is an imported PDF. Open it and tap "Convert PDF to editable pages" before merging.',
        );
      }
      allPages.addAll(doc.pages);
      if (doc.ocrText.trim().isNotEmpty) {
        if (combinedOcr.isNotEmpty) combinedOcr.writeln('\n');
        combinedOcr.write(doc.ocrText.trim());
      }
    }
    final created = await importScan(
      allPages,
      name: name,
      paperSizeId: paperSizeId,
    );
    return combinedOcr.isEmpty
        ? created
        : rebuild(created.copyWith(ocrText: combinedOcr.toString()));
  }

  Future<DocumentRecord> splitDocument(
    DocumentRecord source,
    List<int> pageIndices, {
    required String name,
  }) async {
    final picked = <String>[];
    for (final idx in pageIndices) {
      if (idx >= 0 && idx < source.pages.length) {
        picked.add(source.pages[idx]);
      }
    }
    if (picked.isEmpty) {
      throw ArgumentError('Select at least one valid page to extract.');
    }
    return importScan(
      picked,
      name: name,
      paperSizeId: source.paperSizeId,
      folder: source.folder,
      tags: source.tags,
    );
  }

  Future<void> deleteFiles(DocumentRecord document) async {
    final directory = Directory(path.dirname(document.pdfPath));
    if (await directory.exists()) await directory.delete(recursive: true);
  }

  static String normalizeFilePath(String value) {
    final uri = Uri.tryParse(value);
    if (uri != null && uri.scheme == 'file') return uri.toFilePath();
    return value;
  }

  static String sanitizeFileName(String value) {
    final cleaned = value
        .replaceAll(RegExp(r'[<>:"/\\|?*\u0000-\u001F]'), '_')
        .trim();
    return cleaned.isEmpty ? 'TAMAD scan' : cleaned;
  }
}

List<int> _encodePage(image_lib.Image image, String extension) =>
    extension == '.png'
    ? image_lib.encodePng(image)
    : image_lib.encodeJpg(image, quality: 92);

List<int> _cropPageBytes(
  Uint8List sourceBytes,
  CropBounds bounds,
  String extension,
) {
  final image = image_lib.decodeImage(sourceBytes);
  if (image == null) {
    throw const FormatException('This page is not a readable image.');
  }
  final x = (bounds.left * image.width).floor().clamp(0, image.width - 1);
  final y = (bounds.top * image.height).floor().clamp(0, image.height - 1);
  final right = (bounds.right * image.width).ceil().clamp(x + 1, image.width);
  final bottom = (bounds.bottom * image.height).ceil().clamp(
    y + 1,
    image.height,
  );
  return _encodePage(
    image_lib.copyCrop(image, x: x, y: y, width: right - x, height: bottom - y),
    extension,
  );
}
