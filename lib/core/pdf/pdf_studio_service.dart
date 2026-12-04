import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Standard and Philippine paper sizes (explicitly distinguishing PH Long Bond from US Legal).
enum TamadPaperSize {
  a4('a4', 'A4', '210 × 297 mm', 210 * PdfPageFormat.mm, 297 * PdfPageFormat.mm),
  letter(
    'letter',
    'Letter (Short Bond)',
    '8.5 × 11 in',
    8.5 * PdfPageFormat.inch,
    11.0 * PdfPageFormat.inch,
  ),
  phLongBond(
    'ph_long',
    'Philippine Long Bond',
    '8.5 × 13 in',
    8.5 * PdfPageFormat.inch,
    13.0 * PdfPageFormat.inch,
  ),
  legal(
    'legal',
    'US Legal',
    '8.5 × 14 in',
    8.5 * PdfPageFormat.inch,
    14.0 * PdfPageFormat.inch,
  ),
  a3('a3', 'A3', '297 × 420 mm', 297 * PdfPageFormat.mm, 420 * PdfPageFormat.mm),
  a5('a5', 'A5', '148 × 210 mm', 148 * PdfPageFormat.mm, 210 * PdfPageFormat.mm);

  const TamadPaperSize(
    this.id,
    this.label,
    this.dimensionsLabel,
    this.widthPt,
    this.heightPt,
  );

  final String id;
  final String label;
  final String dimensionsLabel;
  final double widthPt;
  final double heightPt;

  PdfPageFormat get format => PdfPageFormat(widthPt, heightPt);

  static TamadPaperSize fromId(String id) {
    return TamadPaperSize.values.firstWhere(
      (item) => item.id == id,
      orElse: () => TamadPaperSize.a4,
    );
  }
}

enum PdfOrientationMode { auto, portrait, landscape }

enum IdPhotoSize {
  oneByOne('1×1 inch', 1.0 * PdfPageFormat.inch, 1.0 * PdfPageFormat.inch),
  twoByTwo('2×2 inch', 2.0 * PdfPageFormat.inch, 2.0 * PdfPageFormat.inch),
  passport35x45(
    '35 × 45 mm',
    35.0 * PdfPageFormat.mm,
    45.0 * PdfPageFormat.mm,
  );

  const IdPhotoSize(this.label, this.widthPt, this.heightPt);
  final String label;
  final double widthPt;
  final double heightPt;
}

class SignaturePlacement {
  const SignaturePlacement({
    required this.pngBytes,
    required this.pageIndex,
    this.xFraction = 0.62,
    this.yFraction = 0.78,
    this.widthFraction = 0.28,
  });

  final Uint8List pngBytes;
  final int pageIndex;
  final double xFraction;
  final double yFraction;
  final double widthFraction;
}

class StampOverlay {
  const StampOverlay({
    required this.label,
    required this.pageIndex,
    this.colorHex = 0xFFC62828,
    this.xFraction = 0.65,
    this.yFraction = 0.12,
  });

  final String label;
  final int pageIndex;
  final int colorHex;
  final double xFraction;
  final double yFraction;
}

class PdfBuildOptions {
  const PdfBuildOptions({
    this.title = 'TAMAD Document',
    this.paperSize = TamadPaperSize.a4,
    this.orientation = PdfOrientationMode.auto,
    this.marginPt = 18.0,
    this.showPageNumbers = false,
    this.headerText = '',
    this.footerText = '',
    this.watermarkText = '',
    this.watermarkOpacity = 0.16,
    this.watermarkTiled = true,
    this.embedSearchableOcr = false,
    this.ocrText = '',
    this.signature,
    this.stamp,
    this.maxImageDimension,
    this.jpegQuality,
  });

  final String title;
  final TamadPaperSize paperSize;
  final PdfOrientationMode orientation;
  final double marginPt;
  final bool showPageNumbers;
  final String headerText;
  final String footerText;
  final String watermarkText;
  final double watermarkOpacity;
  final bool watermarkTiled;
  final bool embedSearchableOcr;
  final String ocrText;
  final SignaturePlacement? signature;
  final StampOverlay? stamp;
  final int? maxImageDimension;
  final int? jpegQuality;
}

class CompressionPreset {
  const CompressionPreset({
    required this.id,
    required this.label,
    required this.description,
    required this.maxDimension,
    required this.jpegQuality,
    this.readabilityWarning = false,
  });

  final String id;
  final String label;
  final String description;
  final int maxDimension;
  final int jpegQuality;
  final bool readabilityWarning;

  static const presets = <CompressionPreset>[
    CompressionPreset(
      id: 'max',
      label: 'Maximum Quality',
      description: 'Up to 2600px · 90% JPEG',
      maxDimension: 2600,
      jpegQuality: 90,
    ),
    CompressionPreset(
      id: 'balanced',
      label: 'Balanced',
      description: 'Up to 1800px · 74% JPEG',
      maxDimension: 1800,
      jpegQuality: 74,
    ),
    CompressionPreset(
      id: 'small',
      label: 'Small File',
      description: 'Up to 1300px · 56% JPEG',
      maxDimension: 1300,
      jpegQuality: 56,
    ),
    CompressionPreset(
      id: 'compact',
      label: 'Compact Email',
      description: 'Up to 960px · 40% JPEG (may soften small print)',
      maxDimension: 960,
      jpegQuality: 40,
      readabilityWarning: true,
    ),
  ];
}

/// Off-UI-thread PDF builder supporting paper sizes, searchable OCR layers,
/// compression, signatures, stamps, voluntary watermarks, ID cards, ID photos, and text PDFs.
class PdfStudioService {
  static Future<Uint8List> buildFromPagePaths(
    List<String> pagePaths, {
    PdfBuildOptions options = const PdfBuildOptions(),
  }) async {
    final pageBytes = <Uint8List>[];
    for (final p in pagePaths) {
      pageBytes.add(await File(p).readAsBytes());
    }
    return buildFromPageBytes(pageBytes, options: options);
  }

  static Future<Uint8List> buildFromPageBytes(
    List<Uint8List> pages, {
    PdfBuildOptions options = const PdfBuildOptions(),
  }) => Isolate.run(() => _buildPdfSync(pages, options));

  static Future<Uint8List> buildTextPdf({
    required String title,
    required String body,
    TamadPaperSize paperSize = TamadPaperSize.a4,
    bool showPageNumbers = true,
  }) => Isolate.run(() => _buildTextPdfSync(title, body, paperSize, showPageNumbers));

  /// Combines front and back ID images at actual ISO/IEC 7810 ID-1 card proportions
  /// (85.6 × 53.98 mm) centered vertically on one page.
  static Future<Uint8List> buildIdCardSheet({
    required Uint8List frontBytes,
    Uint8List? backBytes,
    TamadPaperSize paperSize = TamadPaperSize.a4,
    String watermarkText = '',
  }) => Isolate.run(
    () => _buildIdCardSheetSync(frontBytes, backBytes, paperSize, watermarkText),
  );

  /// Generates an actual-size multi-copy ID photo print sheet.
  static Future<Uint8List> buildIdPhotoSheet({
    required Uint8List photoBytes,
    required IdPhotoSize photoSize,
    required int copies,
    TamadPaperSize paperSize = TamadPaperSize.a4,
  }) => Isolate.run(
    () => _buildIdPhotoSheetSync(photoBytes, photoSize, copies, paperSize),
  );
}

List<String> _splitOcrByPage(String ocrText, int pageCount) {
  if (ocrText.trim().isEmpty || pageCount <= 0) {
    return List.filled(pageCount, '');
  }
  final parts = ocrText.split(RegExp(r'\n— Page \d+ —\n'));
  if (parts.length == pageCount) {
    return parts.map((e) => e.trim()).toList();
  }
  final result = List.filled(pageCount, '');
  result[0] = ocrText.trim();
  return result;
}

String _sanitizePdfText(String text) {
  // Built-in Helvetica supports basic Latin / WinAnsi characters; strip unsupported control glyphs safely.
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    if (rune == 10 || rune == 13 || rune == 9 || (rune >= 32 && rune <= 255)) {
      buffer.writeCharCode(rune);
    } else {
      buffer.write(' ');
    }
  }
  return buffer.toString();
}

Future<Uint8List> _buildPdfSync(
  List<Uint8List> pages,
  PdfBuildOptions options,
) async {
  final doc = pw.Document(
    title: _sanitizePdfText(options.title),
    author: 'TAMAD',
    creator: 'TAMAD Document Studio',
  );

  final ocrPerPage = options.embedSearchableOcr
      ? _splitOcrByPage(options.ocrText, pages.length)
      : List<String>.filled(pages.length, '');

  for (var i = 0; i < pages.length; i++) {
    var rawBytes = pages[i];
    int? decodedW;
    int? decodedH;

    if (options.maxImageDimension != null || options.jpegQuality != null) {
      final decoded = img.decodeImage(rawBytes);
      if (decoded != null) {
        final maxDim = options.maxImageDimension ?? 4096;
        final currentMax = math.max(decoded.width, decoded.height);
        final resized = currentMax > maxDim
            ? img.copyResize(
                decoded,
                width: math.max(1, (decoded.width * maxDim / currentMax).round()),
                height: math.max(1, (decoded.height * maxDim / currentMax).round()),
                interpolation: img.Interpolation.linear,
              )
            : decoded;
        decodedW = resized.width;
        decodedH = resized.height;
        rawBytes = Uint8List.fromList(
          img.encodeJpg(resized, quality: (options.jpegQuality ?? 85).clamp(20, 95)),
        );
      }
    }

    final memImage = pw.MemoryImage(rawBytes);
    final imgW = decodedW ?? memImage.width ?? 1;
    final imgH = decodedH ?? memImage.height ?? 1;

    var format = options.paperSize.format;
    final isLandscapeImage = imgW > imgH * 1.05;
    if (options.orientation == PdfOrientationMode.landscape ||
        (options.orientation == PdfOrientationMode.auto && isLandscapeImage)) {
      format = format.landscape;
    }

    final pageOcr = _sanitizePdfText(ocrPerPage[i]);
    final sig = options.signature != null && options.signature!.pageIndex == i
        ? options.signature!
        : null;
    final stamp = options.stamp != null && options.stamp!.pageIndex == i
        ? options.stamp!
        : null;

    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.all(options.marginPt),
        build: (context) {
          final availW = format.width - options.marginPt * 2;
          final availH = format.height - options.marginPt * 2;
          final children = <pw.Widget>[];

          // Searchable invisible text layer behind scanned page image so PDF readers can search & copy text.
          if (options.embedSearchableOcr && pageOcr.trim().isNotEmpty) {
            children.add(
              pw.Positioned.fill(
                child: pw.Opacity(
                  opacity: 0.01,
                  child: pw.Padding(
                    padding: const pw.EdgeInsets.all(10),
                    child: pw.Text(
                      pageOcr,
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                  ),
                ),
              ),
            );
          }

          // Main scanned page image
          children.add(
            pw.Positioned.fill(
              child: pw.Center(
                child: pw.Image(memImage, fit: pw.BoxFit.contain),
              ),
            ),
          );

          // Optional voluntary user watermark
          if (options.watermarkText.trim().isNotEmpty) {
            final cleanWm = _sanitizePdfText(options.watermarkText.trim());
            final wmOpacity = options.watermarkOpacity.clamp(0.05, 0.7);
            if (options.watermarkTiled) {
              children.add(
                pw.Positioned.fill(
                  child: pw.Opacity(
                    opacity: wmOpacity,
                    child: pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                      children: List.generate(
                        3,
                        (_) => pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                          children: List.generate(
                            2,
                            (_) => pw.Transform.rotate(
                              angle: -0.45,
                              child: pw.Text(
                                cleanWm,
                                style: pw.TextStyle(
                                  fontSize: 28,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColors.grey700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            } else {
              children.add(
                pw.Positioned.fill(
                  child: pw.Center(
                    child: pw.Opacity(
                      opacity: wmOpacity,
                      child: pw.Transform.rotate(
                        angle: -0.45,
                        child: pw.Text(
                          cleanWm,
                          style: pw.TextStyle(
                            fontSize: 44,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }
          }

          // Optional visual electronic signature
          if (sig != null) {
            final sigW = availW * sig.widthFraction.clamp(0.1, 0.6);
            children.add(
              pw.Positioned(
                left: (availW * sig.xFraction).clamp(0, math.max(0, availW - sigW)),
                top: (availH * sig.yFraction).clamp(0, math.max(0, availH - 60)),
                child: pw.Image(
                  pw.MemoryImage(sig.pngBytes),
                  width: sigW,
                  fit: pw.BoxFit.contain,
                ),
              ),
            );
          }

          // Optional document stamp
          if (stamp != null) {
            final stampColor = PdfColor.fromInt(stamp.colorHex);
            children.add(
              pw.Positioned(
                left: (availW * stamp.xFraction).clamp(0, math.max(0, availW - 140)),
                top: (availH * stamp.yFraction).clamp(0, math.max(0, availH - 48)),
                child: pw.Transform.rotate(
                  angle: -0.14,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: stampColor, width: 2),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      _sanitizePdfText(stamp.label.toUpperCase()),
                      style: pw.TextStyle(
                        color: stampColor,
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          // Optional Header
          if (options.headerText.trim().isNotEmpty) {
            children.add(
              pw.Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: pw.Text(
                  _sanitizePdfText(options.headerText.trim()),
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ),
            );
          }

          // Optional Footer / Page Numbers
          if (options.footerText.trim().isNotEmpty || options.showPageNumbers) {
            final parts = <String>[
              if (options.footerText.trim().isNotEmpty)
                _sanitizePdfText(options.footerText.trim()),
              if (options.showPageNumbers) 'Page ${i + 1} of ${pages.length}',
            ];
            children.add(
              pw.Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: pw.Text(
                  parts.join('  ·  '),
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ),
            );
          }

          return pw.Stack(children: children);
        },
      ),
    );
  }

  return doc.save();
}

Future<Uint8List> _buildTextPdfSync(
  String title,
  String body,
  TamadPaperSize paperSize,
  bool showPageNumbers,
) async {
  final doc = pw.Document(
    title: _sanitizePdfText(title),
    author: 'TAMAD',
    creator: 'TAMAD Document Studio',
  );
  final cleanTitle = _sanitizePdfText(title.trim());
  final paragraphs = _sanitizePdfText(body)
      .split('\n')
      .map((line) => line.trimRight())
      .toList();

  doc.addPage(
    pw.MultiPage(
      pageFormat: paperSize.format,
      margin: const pw.EdgeInsets.all(42),
      footer: showPageNumbers
          ? (context) => pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
              ),
            )
          : null,
      build: (context) => [
        if (cleanTitle.isNotEmpty) ...[
          pw.Text(
            cleanTitle,
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 14),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 12),
        ],
        ...paragraphs.map(
          (line) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Text(
              line.isEmpty ? ' ' : line,
              style: const pw.TextStyle(fontSize: 11.5, lineSpacing: 3.5),
            ),
          ),
        ),
      ],
    ),
  );
  return doc.save();
}

Future<Uint8List> _buildIdCardSheetSync(
  Uint8List frontBytes,
  Uint8List? backBytes,
  TamadPaperSize paperSize,
  String watermarkText,
) async {
  final doc = pw.Document(
    title: 'ID Card',
    author: 'TAMAD',
    creator: 'TAMAD Document Studio',
  );
  // ISO/IEC 7810 ID-1 standard card size: 85.60 × 53.98 mm
  const cardW = 85.6 * PdfPageFormat.mm;
  const cardH = 53.98 * PdfPageFormat.mm;
  final frontImg = pw.MemoryImage(frontBytes);
  final backImg = backBytes == null ? null : pw.MemoryImage(backBytes);

  doc.addPage(
    pw.Page(
      pageFormat: paperSize.format,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Stack(
        children: [
          pw.Center(
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Container(
                  width: cardW,
                  height: cardH,
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                  ),
                  child: pw.Image(frontImg, fit: pw.BoxFit.contain),
                ),
                if (backImg != null) ...[
                  pw.SizedBox(height: 24 * PdfPageFormat.mm),
                  pw.Container(
                    width: cardW,
                    height: cardH,
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                    ),
                    child: pw.Image(backImg, fit: pw.BoxFit.contain),
                  ),
                ],
              ],
            ),
          ),
          if (watermarkText.trim().isNotEmpty)
            pw.Center(
              child: pw.Opacity(
                opacity: 0.22,
                child: pw.Transform.rotate(
                  angle: -0.4,
                  child: pw.Text(
                    _sanitizePdfText(watermarkText.trim()),
                    style: pw.TextStyle(
                      fontSize: 30,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey700,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
  return doc.save();
}

Future<Uint8List> _buildIdPhotoSheetSync(
  Uint8List photoBytes,
  IdPhotoSize photoSize,
  int copies,
  TamadPaperSize paperSize,
) async {
  final doc = pw.Document(
    title: 'ID Photo Sheet (${photoSize.label})',
    author: 'TAMAD',
    creator: 'TAMAD Document Studio',
  );
  final photoImg = pw.MemoryImage(photoBytes);
  final count = copies.clamp(1, 24);
  const gap = 4 * PdfPageFormat.mm;
  const margin = 14 * PdfPageFormat.mm;

  doc.addPage(
    pw.Page(
      pageFormat: paperSize.format,
      margin: const pw.EdgeInsets.all(margin),
      build: (_) => pw.Wrap(
        spacing: gap,
        runSpacing: gap,
        children: List.generate(
          count,
          (_) => pw.Container(
            width: photoSize.widthPt,
            height: photoSize.heightPt,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 0.4),
            ),
            child: pw.Image(photoImg, fit: pw.BoxFit.cover),
          ),
        ),
      ),
    ),
  );
  return doc.save();
}
