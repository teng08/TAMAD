import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class QuadPoint {
  const QuadPoint(this.x, this.y);
  final double x;
  final double y;

  Map<String, double> toJson() => {'x': x, 'y': y};
  factory QuadPoint.fromJson(Map<String, dynamic> json) => QuadPoint(
    (json['x'] as num).toDouble(),
    (json['y'] as num).toDouble(),
  );
}

class PerspectiveQuad {
  const PerspectiveQuad({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  static const full = PerspectiveQuad(
    topLeft: QuadPoint(0, 0),
    topRight: QuadPoint(1, 0),
    bottomRight: QuadPoint(1, 1),
    bottomLeft: QuadPoint(0, 1),
  );

  static const insetDefault = PerspectiveQuad(
    topLeft: QuadPoint(0.06, 0.06),
    topRight: QuadPoint(0.94, 0.06),
    bottomRight: QuadPoint(0.94, 0.94),
    bottomLeft: QuadPoint(0.06, 0.94),
  );

  final QuadPoint topLeft;
  final QuadPoint topRight;
  final QuadPoint bottomRight;
  final QuadPoint bottomLeft;

  List<QuadPoint> get points => [topLeft, topRight, bottomRight, bottomLeft];

  bool get isValidConvex {
    final pts = points;
    for (final p in pts) {
      if (!p.x.isFinite || !p.y.isFinite) return false;
      if (p.x < 0 || p.x > 1 || p.y < 0 || p.y > 1) return false;
    }
    // Check all 4 cross products have the same positive winding (clockwise in image coords).
    var positive = 0;
    var negative = 0;
    for (var i = 0; i < 4; i++) {
      final a = pts[i];
      final b = pts[(i + 1) % 4];
      final c = pts[(i + 2) % 4];
      final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
      if (cross.abs() < 1e-4) return false;
      if (cross > 0) {
        positive++;
      } else {
        negative++;
      }
    }
    if (positive != 4 && negative != 4) return false;
    // Minimum area check (at least 1% of image area).
    final area =
        0.5 *
        ((pts[0].x * pts[1].y - pts[1].x * pts[0].y) +
                (pts[1].x * pts[2].y - pts[2].x * pts[1].y) +
                (pts[2].x * pts[3].y - pts[3].x * pts[2].y) +
                (pts[3].x * pts[0].y - pts[0].x * pts[3].y))
            .abs();
    return area >= 0.01;
  }
}

class DetectedBoundary {
  const DetectedBoundary({required this.quad, required this.confidence});
  final PerspectiveQuad quad;
  final double confidence;
}

enum EnhancementPreset {
  original('Original'),
  autoEnhance('Auto Enhance'),
  documentHd('Document HD'),
  magicColor('Magic Color'),
  cleanPaper('Clean Paper'),
  lowLight('Low Light'),
  receipt('Receipt'),
  whiteboard('Whiteboard'),
  grayscale('Grayscale'),
  blackWhite('B&W Crisp');

  const EnhancementPreset(this.label);
  final String label;
}

class ImageAdjustments {
  const ImageAdjustments({
    this.brightness = 0.0, // -0.5 to 0.5
    this.contrast = 1.0, // 0.5 to 2.0
    this.saturation = 1.0, // 0.0 to 2.0
    this.sharpness = 0.0, // 0.0 to 1.0
    this.shadowCleanup = 0.0, // 0.0 to 1.0
    this.intensity = 1.0, // 0.0 to 1.0
  });

  static const identity = ImageAdjustments();

  final double brightness;
  final double contrast;
  final double saturation;
  final double sharpness;
  final double shadowCleanup;
  final double intensity;

  bool get isIdentity =>
      brightness == 0.0 &&
      contrast == 1.0 &&
      saturation == 1.0 &&
      sharpness == 0.0 &&
      shadowCleanup == 0.0;

  ImageAdjustments copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? sharpness,
    double? shadowCleanup,
    double? intensity,
  }) {
    return ImageAdjustments(
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      sharpness: sharpness ?? this.sharpness,
      shadowCleanup: shadowCleanup ?? this.shadowCleanup,
      intensity: intensity ?? this.intensity,
    );
  }
}

class ScanQualityReport {
  const ScanQualityReport({
    required this.blurScore,
    required this.meanBrightness,
    required this.width,
    required this.height,
    required this.warnings,
  });

  final double blurScore;
  final double meanBrightness;
  final int width;
  final int height;
  final List<String> warnings;

  bool get isGood => warnings.isEmpty;
}

/// Pure-Dart computer vision and image enhancement engine.
/// Every heavy operation executes in a background Isolate so the UI never blocks.
class TamadImageEngine {
  static Future<DetectedBoundary> detectDocumentBoundary(Uint8List bytes) =>
      Isolate.run(() => _detectDocumentBoundarySync(bytes));

  static Future<Uint8List> warpPerspective(
    Uint8List bytes,
    PerspectiveQuad quad,
    String extension,
  ) => Isolate.run(() => _warpPerspectiveSync(bytes, quad, extension));

  static Future<Uint8List> enhance(
    Uint8List bytes, {
    required EnhancementPreset preset,
    ImageAdjustments adjustments = ImageAdjustments.identity,
    String extension = '.jpg',
    int? maxPreviewDimension,
  }) => Isolate.run(
    () => _enhanceSync(
      bytes,
      preset,
      adjustments,
      extension,
      maxPreviewDimension,
    ),
  );

  static Future<Uint8List> rotate90(
    Uint8List bytes,
    String extension, {
    int quarterTurns = 1,
  }) => Isolate.run(() => _rotateSync(bytes, extension, quarterTurns));

  static Future<ScanQualityReport> inspectQuality(Uint8List bytes) =>
      Isolate.run(() => _inspectQualitySync(bytes));

  static Future<List<Uint8List>> splitBookSpread(
    Uint8List bytes,
    String extension, {
    bool rightToLeft = false,
  }) => Isolate.run(() => _splitBookSpreadSync(bytes, extension, rightToLeft));

  static Future<Uint8List> stitchLongImage(
    List<Uint8List> pages, {
    int maxWidth = 1400,
    int spacing = 0,
  }) => Isolate.run(() => _stitchLongImageSync(pages, maxWidth, spacing));

  static Future<Uint8List> composeCollage(
    List<Uint8List> pages, {
    int columns = 2,
    int spacing = 24,
    int canvasWidth = 1600,
  }) => Isolate.run(() => _composeCollageSync(pages, columns, spacing, canvasWidth));

  static Future<Uint8List> compressImage(
    Uint8List bytes, {
    required int maxDimension,
    required int jpegQuality,
  }) => Isolate.run(
    () => _compressImageSync(bytes, maxDimension, jpegQuality),
  );
}

Uint8List _encode(img.Image image, String extension, {int quality = 92}) {
  final encoded = extension.toLowerCase() == '.png'
      ? img.encodePng(image)
      : img.encodeJpg(image, quality: quality);
  return Uint8List.fromList(encoded);
}

Uint8List _rotateSync(Uint8List bytes, String extension, int quarterTurns) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('This page is not a readable image.');
  }
  final angle = ((quarterTurns % 4) + 4) % 4 * 90;
  final rotated = angle == 0 ? decoded : img.copyRotate(decoded, angle: angle);
  return _encode(rotated, extension);
}

DetectedBoundary _detectDocumentBoundarySync(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    return const DetectedBoundary(
      quad: PerspectiveQuad.insetDefault,
      confidence: 0,
    );
  }
  final maxDim = math.max(decoded.width, decoded.height);
  final scale = maxDim > 240 ? 240.0 / maxDim : 1.0;
  final small = scale < 1.0
      ? img.copyResize(
          decoded,
          width: math.max(32, (decoded.width * scale).round()),
          height: math.max(32, (decoded.height * scale).round()),
          interpolation: img.Interpolation.average,
        )
      : decoded;

  final w = small.width;
  final h = small.height;
  final gray = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = small.getPixel(x, y);
      gray[y * w + x] = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
    }
  }

  // 3x3 box blur to suppress paper texture noise before Sobel gradients.
  final blurred = Float32List(w * h);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      var sum = 0.0;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          sum += gray[(y + dy) * w + (x + dx)];
        }
      }
      blurred[y * w + x] = sum / 9.0;
    }
  }

  // Sobel gradient magnitudes.
  final grad = Float32List(w * h);
  var gradSum = 0.0;
  var gradCount = 0;
  for (var y = 2; y < h - 2; y++) {
    for (var x = 2; x < w - 2; x++) {
      final gx =
          -blurred[(y - 1) * w + (x - 1)] +
          blurred[(y - 1) * w + (x + 1)] -
          2 * blurred[y * w + (x - 1)] +
          2 * blurred[y * w + (x + 1)] -
          blurred[(y + 1) * w + (x - 1)] +
          blurred[(y + 1) * w + (x + 1)];
      final gy =
          -blurred[(y - 1) * w + (x - 1)] -
          2 * blurred[(y - 1) * w + x] -
          blurred[(y - 1) * w + (x + 1)] +
          blurred[(y + 1) * w + (x - 1)] +
          2 * blurred[(y + 1) * w + x] +
          blurred[(y + 1) * w + (x + 1)];
      final mag = math.sqrt(gx * gx + gy * gy);
      grad[y * w + x] = mag;
      gradSum += mag;
      gradCount++;
    }
  }

  final meanGrad = gradCount == 0 ? 0.0 : gradSum / gradCount;
  final threshold = math.max(38.0, meanGrad * 2.2);

  // Also test bright-paper region relative to border pixels for reliable paper segmentation.
  var borderSum = 0.0;
  var borderCount = 0;
  for (var x = 0; x < w; x++) {
    borderSum += gray[x] + gray[(h - 1) * w + x];
    borderCount += 2;
  }
  for (var y = 0; y < h; y++) {
    borderSum += gray[y * w] + gray[y * w + (w - 1)];
    borderCount += 2;
  }
  final borderMean = borderCount == 0 ? 128.0 : borderSum / borderCount;

  // Collect strong candidate edge points (ignore outer 2px border artifact).
  double minSum = double.infinity;
  double maxSum = -double.infinity;
  double minDiff = double.infinity;
  double maxDiff = -double.infinity;
  QuadPoint? tl, tr, br, bl;
  var edgeHits = 0;

  for (var y = 3; y < h - 3; y++) {
    for (var x = 3; x < w - 3; x++) {
      final isStrongEdge = grad[y * w + x] >= threshold;
      final isBrightContrast =
          (blurred[y * w + x] - borderMean).abs() > 38.0 &&
          grad[y * w + x] >= threshold * 0.65;
      if (!isStrongEdge && !isBrightContrast) continue;
      edgeHits++;
      final nx = x / (w - 1);
      final ny = y / (h - 1);
      final s = nx + ny;
      final d = nx - ny;
      if (s < minSum) {
        minSum = s;
        tl = QuadPoint(nx, ny);
      }
      if (s > maxSum) {
        maxSum = s;
        br = QuadPoint(nx, ny);
      }
      if (d > maxDiff) {
        maxDiff = d;
        tr = QuadPoint(nx, ny);
      }
      if (d < minDiff) {
        minDiff = d;
        bl = QuadPoint(nx, ny);
      }
    }
  }

  if (tl == null || tr == null || br == null || bl == null || edgeHits < 40) {
    return const DetectedBoundary(
      quad: PerspectiveQuad.insetDefault,
      confidence: 0.15,
    );
  }

  final quad = PerspectiveQuad(
    topLeft: tl,
    topRight: tr,
    bottomRight: br,
    bottomLeft: bl,
  );
  if (!quad.isValidConvex) {
    return const DetectedBoundary(
      quad: PerspectiveQuad.insetDefault,
      confidence: 0.2,
    );
  }

  // Compute area ratio for confidence estimation.
  final pts = quad.points;
  final area =
      0.5 *
      ((pts[0].x * pts[1].y - pts[1].x * pts[0].y) +
              (pts[1].x * pts[2].y - pts[2].x * pts[1].y) +
              (pts[2].x * pts[3].y - pts[3].x * pts[2].y) +
              (pts[3].x * pts[0].y - pts[0].x * pts[3].y))
          .abs();

  if (area < 0.10) {
    return const DetectedBoundary(
      quad: PerspectiveQuad.insetDefault,
      confidence: 0.25,
    );
  }

  final confidence = (0.45 + math.min(0.50, area * 0.65)).clamp(0.0, 0.95);
  return DetectedBoundary(quad: quad, confidence: confidence);
}

/// Real projective homography warp mapping [quad] to a crisp straightened rectangle.
Uint8List _warpPerspectiveSync(
  Uint8List bytes,
  PerspectiveQuad quad,
  String extension,
) {
  if (!quad.isValidConvex) {
    throw ArgumentError('Choose a valid non-intersecting 4-corner boundary.');
  }
  final src = img.decodeImage(bytes);
  if (src == null) {
    throw const FormatException('This page is not a readable image.');
  }

  final sw = (src.width - 1).toDouble();
  final sh = (src.height - 1).toDouble();
  final sTL = (quad.topLeft.x * sw, quad.topLeft.y * sh);
  final sTR = (quad.topRight.x * sw, quad.topRight.y * sh);
  final sBR = (quad.bottomRight.x * sw, quad.bottomRight.y * sh);
  final sBL = (quad.bottomLeft.x * sw, quad.bottomLeft.y * sh);

  double dist((double, double) a, (double, double) b) {
    final dx = a.$1 - b.$1;
    final dy = a.$2 - b.$2;
    return math.sqrt(dx * dx + dy * dy);
  }

  final outW = math
      .max(dist(sTL, sTR), dist(sBL, sBR))
      .round()
      .clamp(16, 4200);
  final outH = math
      .max(dist(sTL, sBL), dist(sTR, sBR))
      .round()
      .clamp(16, 4200);

  // Solve 3x3 homography mapping destination (u,v) -> source (x,y).
  final dstPts = [
    (0.0, 0.0),
    ((outW - 1).toDouble(), 0.0),
    ((outW - 1).toDouble(), (outH - 1).toDouble()),
    (0.0, (outH - 1).toDouble()),
  ];
  final srcPts = [sTL, sTR, sBR, sBL];
  final h = _solveHomography(dstPts, srcPts);

  final dst = img.Image(width: outW, height: outH);
  final maxX = src.width - 1;
  final maxY = src.height - 1;

  for (var v = 0; v < outH; v++) {
    final dv = v.toDouble();
    final h1v = h[1] * dv + h[2];
    final h4v = h[4] * dv + h[5];
    final h7v = h[7] * dv + 1.0;
    for (var u = 0; u < outW; u++) {
      final du = u.toDouble();
      final denom = h[6] * du + h7v;
      if (denom.abs() < 1e-9) continue;
      final sx = (h[0] * du + h1v) / denom;
      final sy = (h[3] * du + h4v) / denom;

      // Bilinear interpolation for smooth straightened output.
      final x0 = sx.floor().clamp(0, maxX);
      final y0 = sy.floor().clamp(0, maxY);
      final x1 = (x0 + 1).clamp(0, maxX);
      final y1 = (y0 + 1).clamp(0, maxY);
      final fx = (sx - x0).clamp(0.0, 1.0);
      final fy = (sy - y0).clamp(0.0, 1.0);

      final p00 = src.getPixel(x0, y0);
      final p10 = src.getPixel(x1, y0);
      final p01 = src.getPixel(x0, y1);
      final p11 = src.getPixel(x1, y1);

      final w00 = (1 - fx) * (1 - fy);
      final w10 = fx * (1 - fy);
      final w01 = (1 - fx) * fy;
      final w11 = fx * fy;

      final r = (p00.r * w00 + p10.r * w10 + p01.r * w01 + p11.r * w11)
          .round()
          .clamp(0, 255);
      final g = (p00.g * w00 + p10.g * w10 + p01.g * w01 + p11.g * w11)
          .round()
          .clamp(0, 255);
      final b = (p00.b * w00 + p10.b * w10 + p01.b * w01 + p11.b * w11)
          .round()
          .clamp(0, 255);
      dst.setPixelRgb(u, v, r, g, b);
    }
  }
  return _encode(dst, extension);
}

List<double> _solveHomography(
  List<(double, double)> from,
  List<(double, double)> to,
) {
  final a = List.generate(8, (_) => List<double>.filled(9, 0));
  for (var i = 0; i < 4; i++) {
    final x = from[i].$1;
    final y = from[i].$2;
    final u = to[i].$1;
    final v = to[i].$2;
    final r1 = i * 2;
    final r2 = r1 + 1;
    a[r1] = [x, y, 1, 0, 0, 0, -u * x, -u * y, u];
    a[r2] = [0, 0, 0, x, y, 1, -v * x, -v * y, v];
  }
  // Gaussian elimination with partial pivoting.
  for (var col = 0; col < 8; col++) {
    var pivot = col;
    for (var row = col + 1; row < 8; row++) {
      if (a[row][col].abs() > a[pivot][col].abs()) pivot = row;
    }
    final tmp = a[col];
    a[col] = a[pivot];
    a[pivot] = tmp;
    final div = a[col][col];
    if (div.abs() < 1e-12) {
      throw StateError('Perspective transform matrix is singular.');
    }
    for (var j = col; j <= 8; j++) {
      a[col][j] /= div;
    }
    for (var row = 0; row < 8; row++) {
      if (row == col) continue;
      final factor = a[row][col];
      for (var j = col; j <= 8; j++) {
        a[row][j] -= factor * a[col][j];
      }
    }
  }
  return List<double>.generate(8, (i) => a[i][8]);
}

/// Computes an O(1)-lookup local mean background integral image for fast shadow removal.
Float64List _buildIntegralLuminance(img.Image image) {
  final w = image.width;
  final h = image.height;
  final integral = Float64List((w + 1) * (h + 1));
  for (var y = 0; y < h; y++) {
    var rowSum = 0.0;
    for (var x = 0; x < w; x++) {
      final p = image.getPixel(x, y);
      final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      rowSum += lum;
      integral[(y + 1) * (w + 1) + (x + 1)] =
          integral[y * (w + 1) + (x + 1)] + rowSum;
    }
  }
  return integral;
}

double _localMean(Float64List integral, int w, int h, int x, int y, int r) {
  final x0 = math.max(0, x - r);
  final y0 = math.max(0, y - r);
  final x1 = math.min(w - 1, x + r);
  final y1 = math.min(h - 1, y + r);
  final stride = w + 1;
  final sum =
      integral[(y1 + 1) * stride + (x1 + 1)] -
      integral[y0 * stride + (x1 + 1)] -
      integral[(y1 + 1) * stride + x0] +
      integral[y0 * stride + x0];
  return sum / ((x1 - x0 + 1) * (y1 - y0 + 1));
}

Uint8List _enhanceSync(
  Uint8List bytes,
  EnhancementPreset preset,
  ImageAdjustments adjustments,
  String extension,
  int? maxPreviewDimension,
) {
  var decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('This page is not a readable image.');
  }
  if (maxPreviewDimension != null) {
    final maxDim = math.max(decoded.width, decoded.height);
    if (maxDim > maxPreviewDimension) {
      final ratio = maxPreviewDimension / maxDim;
      decoded = img.copyResize(
        decoded,
        width: math.max(1, (decoded.width * ratio).round()),
        height: math.max(1, (decoded.height * ratio).round()),
        interpolation: img.Interpolation.linear,
      );
    }
  }
  if (preset == EnhancementPreset.original && adjustments.isIdentity) {
    return _encode(decoded, extension);
  }

  final originalCopy = adjustments.intensity < 0.999 ? decoded.clone() : null;
  var working = decoded.clone();
  final w = working.width;
  final h = working.height;
  final radius = math.max(12, math.min(w, h) ~/ 22);

  // Stage 1: Preset algorithmic pipeline
  switch (preset) {
    case EnhancementPreset.original:
      break;
    case EnhancementPreset.autoEnhance:
      final integral = _buildIntegralLuminance(working);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = working.getPixel(x, y);
          final bg = math.max(40.0, _localMean(integral, w, h, x, y, radius));
          final gain = (242.0 / bg).clamp(0.85, 1.85);
          final nr = ((p.r * gain - 128) * 1.15 + 128).round().clamp(0, 255);
          final ng = ((p.g * gain - 128) * 1.15 + 128).round().clamp(0, 255);
          final nb = ((p.b * gain - 128) * 1.15 + 128).round().clamp(0, 255);
          p.setRgb(nr, ng, nb);
        }
      }
      break;
    case EnhancementPreset.documentHd:
      final integral = _buildIntegralLuminance(working);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = working.getPixel(x, y);
          final bg = math.max(35.0, _localMean(integral, w, h, x, y, radius));
          final gain = (250.0 / bg).clamp(0.9, 2.3);
          var r = (p.r * gain).clamp(0.0, 255.0);
          var g = (p.g * gain).clamp(0.0, 255.0);
          var b = (p.b * gain).clamp(0.0, 255.0);
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          if (lum > 218) {
            r = 255;
            g = 255;
            b = 255;
          } else {
            r = ((r - 128) * 1.32 + 122).clamp(0.0, 255.0);
            g = ((g - 128) * 1.32 + 122).clamp(0.0, 255.0);
            b = ((b - 128) * 1.32 + 122).clamp(0.0, 255.0);
          }
          p.setRgb(r.round(), g.round(), b.round());
        }
      }
      break;
    case EnhancementPreset.magicColor:
      final integral = _buildIntegralLuminance(working);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = working.getPixel(x, y);
          final bg = math.max(38.0, _localMean(integral, w, h, x, y, radius));
          final gain = (248.0 / bg).clamp(0.9, 2.15);
          var r = (p.r * gain).clamp(0.0, 255.0);
          var g = (p.g * gain).clamp(0.0, 255.0);
          var b = (p.b * gain).clamp(0.0, 255.0);
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          // Boost colorful ink/stamps while snapping near-white paper to white.
          final sat = 1.35;
          r = (lum + (r - lum) * sat);
          g = (lum + (g - lum) * sat);
          b = (lum + (b - lum) * sat);
          if (lum > 216 && (r - g).abs() < 18 && (g - b).abs() < 18) {
            p.setRgb(255, 255, 255);
          } else {
            p.setRgb(
              ((r - 128) * 1.25 + 124).round().clamp(0, 255),
              ((g - 128) * 1.25 + 124).round().clamp(0, 255),
              ((b - 128) * 1.25 + 124).round().clamp(0, 255),
            );
          }
        }
      }
      break;
    case EnhancementPreset.cleanPaper:
      final integral = _buildIntegralLuminance(working);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = working.getPixel(x, y);
          final bg = math.max(30.0, _localMean(integral, w, h, x, y, radius));
          final norm = (255.0 / bg).clamp(1.0, 2.6);
          final r = (p.r * norm).round().clamp(0, 255);
          final g = (p.g * norm).round().clamp(0, 255);
          final b = (p.b * norm).round().clamp(0, 255);
          p.setRgb(r, g, b);
        }
      }
      break;
    case EnhancementPreset.lowLight:
      // Gamma lift + contrast recovery for dim rooms.
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = working.getPixel(x, y);
          int lift(num v) =>
              (math.pow((v / 255.0).clamp(0.0, 1.0), 0.62) * 255.0)
                  .round()
                  .clamp(0, 255);
          p.setRgb(lift(p.r), lift(p.g), lift(p.b));
        }
      }
      working = img.contrast(working, contrast: 118);
      break;
    case EnhancementPreset.receipt:
      final integral = _buildIntegralLuminance(working);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = working.getPixel(x, y);
          final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
          final local = _localMean(integral, w, h, x, y, math.max(8, radius ~/ 2));
          final v = lum < local * 0.89
              ? ((lum / math.max(1.0, local)) * 110).round().clamp(0, 120)
              : 255;
          p.setRgb(v, v, v);
        }
      }
      break;
    case EnhancementPreset.whiteboard:
      final integral = _buildIntegralLuminance(working);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = working.getPixel(x, y);
          final bg = math.max(45.0, _localMean(integral, w, h, x, y, radius));
          final gain = (252.0 / bg).clamp(0.95, 2.3);
          var r = (p.r * gain).clamp(0.0, 255.0);
          var g = (p.g * gain).clamp(0.0, 255.0);
          var b = (p.b * gain).clamp(0.0, 255.0);
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          r = lum + (r - lum) * 1.5;
          g = lum + (g - lum) * 1.5;
          b = lum + (b - lum) * 1.5;
          p.setRgb(
            ((r - 128) * 1.25 + 128).round().clamp(0, 255),
            ((g - 128) * 1.25 + 128).round().clamp(0, 255),
            ((b - 128) * 1.25 + 128).round().clamp(0, 255),
          );
        }
      }
      break;
    case EnhancementPreset.grayscale:
      working = img.grayscale(working);
      working = img.contrast(working, contrast: 112);
      break;
    case EnhancementPreset.blackWhite:
      // Local adaptive Bradley-Roth threshold using integral luminance.
      final integral = _buildIntegralLuminance(working);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final p = working.getPixel(x, y);
          final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
          final local = _localMean(integral, w, h, x, y, radius);
          final v = lum < local * 0.87 ? 0 : 255;
          p.setRgb(v, v, v);
        }
      }
      break;
  }

  // Stage 2: Manual shadow cleanup slider
  if (adjustments.shadowCleanup > 0.01) {
    final strength = adjustments.shadowCleanup.clamp(0.0, 1.0);
    final integral = _buildIntegralLuminance(working);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = working.getPixel(x, y);
        final bg = math.max(40.0, _localMean(integral, w, h, x, y, radius));
        final targetGain = (250.0 / bg).clamp(1.0, 2.2);
        final gain = 1.0 + (targetGain - 1.0) * strength;
        p.setRgb(
          (p.r * gain).round().clamp(0, 255),
          (p.g * gain).round().clamp(0, 255),
          (p.b * gain).round().clamp(0, 255),
        );
      }
    }
  }

  // Stage 3: Manual brightness / contrast / saturation
  if (adjustments.brightness != 0.0 ||
      adjustments.contrast != 1.0 ||
      adjustments.saturation != 1.0) {
    final bShift = adjustments.brightness * 120.0;
    final c = adjustments.contrast;
    final s = adjustments.saturation;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = working.getPixel(x, y);
        var r = (p.r - 128.0) * c + 128.0 + bShift;
        var g = (p.g - 128.0) * c + 128.0 + bShift;
        var b = (p.b - 128.0) * c + 128.0 + bShift;
        if (s != 1.0) {
          final lum = 0.299 * r + 0.587 * g + 0.114 * b;
          r = lum + (r - lum) * s;
          g = lum + (g - lum) * s;
          b = lum + (b - lum) * s;
        }
        p.setRgb(
          r.round().clamp(0, 255),
          g.round().clamp(0, 255),
          b.round().clamp(0, 255),
        );
      }
    }
  }

  // Stage 4: Unsharp-mask sharpness slider
  if (adjustments.sharpness > 0.02) {
    final amount = adjustments.sharpness.clamp(0.0, 1.0) * 1.2;
    final ref = working.clone();
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final c = ref.getPixel(x, y);
        final t = ref.getPixel(x, y - 1);
        final b = ref.getPixel(x, y + 1);
        final l = ref.getPixel(x - 1, y);
        final r = ref.getPixel(x + 1, y);
        final nr = (c.r + amount * (c.r - (t.r + b.r + l.r + r.r) * 0.25))
            .round()
            .clamp(0, 255);
        final ng = (c.g + amount * (c.g - (t.g + b.g + l.g + r.g) * 0.25))
            .round()
            .clamp(0, 255);
        final nb = (c.b + amount * (c.b - (t.b + b.b + l.b + r.b) * 0.25))
            .round()
            .clamp(0, 255);
        working.setPixelRgb(x, y, nr, ng, nb);
      }
    }
  }

  // Stage 5: Blend intensity against original
  if (originalCopy != null) {
    final alpha = adjustments.intensity.clamp(0.0, 1.0);
    final inv = 1.0 - alpha;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final o = originalCopy.getPixel(x, y);
        final p = working.getPixel(x, y);
        p.setRgb(
          (o.r * inv + p.r * alpha).round().clamp(0, 255),
          (o.g * inv + p.g * alpha).round().clamp(0, 255),
          (o.b * inv + p.b * alpha).round().clamp(0, 255),
        );
      }
    }
  }

  return _encode(working, extension);
}

ScanQualityReport _inspectQualitySync(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    return const ScanQualityReport(
      blurScore: 0,
      meanBrightness: 0,
      width: 0,
      height: 0,
      warnings: ['Image could not be decoded.'],
    );
  }
  final maxDim = math.max(decoded.width, decoded.height);
  final sample = maxDim > 480
      ? img.copyResize(
          decoded,
          width: math.max(32, (decoded.width * 480 / maxDim).round()),
          height: math.max(32, (decoded.height * 480 / maxDim).round()),
        )
      : decoded;

  final w = sample.width;
  final h = sample.height;
  final lum = Float32List(w * h);
  var sumLum = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = sample.getPixel(x, y);
      final v = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      lum[y * w + x] = v;
      sumLum += v;
    }
  }
  final meanBrightness = sumLum / (w * h);

  // Laplacian variance measures high-frequency focus/sharpness.
  var lapSum = 0.0;
  var lapSqSum = 0.0;
  var count = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final lap =
          -4 * lum[y * w + x] +
          lum[(y - 1) * w + x] +
          lum[(y + 1) * w + x] +
          lum[y * w + (x - 1)] +
          lum[y * w + (x + 1)];
      lapSum += lap;
      lapSqSum += lap * lap;
      count++;
    }
  }
  final meanLap = count == 0 ? 0.0 : lapSum / count;
  final blurScore = count == 0 ? 0.0 : (lapSqSum / count) - meanLap * meanLap;

  final warnings = <String>[];
  if (math.min(decoded.width, decoded.height) < 600) {
    warnings.add('Low resolution (${decoded.width}×${decoded.height}px) — small text may lose clarity.');
  }
  if (blurScore < 65) {
    warnings.add('Image appears soft or blurry — consider retaking or sharpening.');
  }
  if (meanBrightness < 70) {
    warnings.add('Low lighting detected — try the Low Light or Document HD preset.');
  } else if (meanBrightness > 240) {
    warnings.add('Very bright exposure or glare — check that faint text is still readable.');
  }

  return ScanQualityReport(
    blurScore: blurScore,
    meanBrightness: meanBrightness,
    width: decoded.width,
    height: decoded.height,
    warnings: warnings,
  );
}

List<Uint8List> _splitBookSpreadSync(
  Uint8List bytes,
  String extension,
  bool rightToLeft,
) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('This page is not a readable image.');
  }
  final mid = decoded.width ~/ 2;
  if (mid < 16) {
    throw StateError('Image is too narrow to split as a two-page book spread.');
  }
  final left = img.copyCrop(
    decoded,
    x: 0,
    y: 0,
    width: mid,
    height: decoded.height,
  );
  final right = img.copyCrop(
    decoded,
    x: mid,
    y: 0,
    width: decoded.width - mid,
    height: decoded.height,
  );
  final first = rightToLeft ? right : left;
  final second = rightToLeft ? left : right;
  return [_encode(first, extension), _encode(second, extension)];
}

Uint8List _stitchLongImageSync(
  List<Uint8List> pages,
  int maxWidth,
  int spacing,
) {
  if (pages.isEmpty) throw ArgumentError('At least one page is required.');
  final decodedPages = <img.Image>[];
  var targetWidth = maxWidth;
  for (final raw in pages) {
    final im = img.decodeImage(raw);
    if (im == null) {
      throw const FormatException('One of the pages could not be decoded.');
    }
    decodedPages.add(im);
  }
  targetWidth = math.min(
    maxWidth,
    decodedPages.map((e) => e.width).reduce(math.max),
  );
  final resized = decodedPages.map((im) {
    if (im.width == targetWidth) return im;
    final h = math.max(1, (im.height * targetWidth / im.width).round());
    return img.copyResize(
      im,
      width: targetWidth,
      height: h,
      interpolation: img.Interpolation.linear,
    );
  }).toList();

  final totalHeight =
      resized.fold<int>(0, (sum, im) => sum + im.height) +
      spacing * math.max<int>(0, resized.length - 1);
  final canvas = img.Image(width: targetWidth, height: totalHeight);
  img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
  var y = 0;
  for (final im in resized) {
    img.compositeImage(canvas, im, dstX: 0, dstY: y);
    y += im.height + spacing;
  }
  return Uint8List.fromList(img.encodeJpg(canvas, quality: 90));
}

Uint8List _composeCollageSync(
  List<Uint8List> pages,
  int columns,
  int spacing,
  int canvasWidth,
) {
  if (pages.isEmpty) throw ArgumentError('Select at least one image.');
  final decoded = <img.Image>[];
  for (final raw in pages) {
    final im = img.decodeImage(raw);
    if (im != null) decoded.add(im);
  }
  if (decoded.isEmpty) throw const FormatException('No readable images found.');

  final cols = columns.clamp(1, 4);
  final rows = (decoded.length / cols).ceil();
  final cellW = ((canvasWidth - spacing * (cols + 1)) / cols).floor();
  final cellH = (cellW * 1.35).round();
  final canvasH = rows * cellH + spacing * (rows + 1);
  final canvas = img.Image(width: canvasWidth, height: canvasH);
  img.fill(canvas, color: img.ColorRgb8(248, 249, 252));

  for (var i = 0; i < decoded.length; i++) {
    final col = i % cols;
    final row = i ~/ cols;
    final x = spacing + col * (cellW + spacing);
    final y = spacing + row * (cellH + spacing);
    final src = decoded[i];
    final scale = math.min(cellW / src.width, cellH / src.height);
    final w = math.max(1, (src.width * scale).round());
    final h = math.max(1, (src.height * scale).round());
    final fitted = img.copyResize(
      src,
      width: w,
      height: h,
      interpolation: img.Interpolation.linear,
    );
    img.compositeImage(
      canvas,
      fitted,
      dstX: x + (cellW - w) ~/ 2,
      dstY: y + (cellH - h) ~/ 2,
    );
  }
  return Uint8List.fromList(img.encodeJpg(canvas, quality: 92));
}

Uint8List _compressImageSync(
  Uint8List bytes,
  int maxDimension,
  int jpegQuality,
) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Page image could not be decoded.');
  }
  final maxDim = math.max(decoded.width, decoded.height);
  final resized = maxDim > maxDimension
      ? img.copyResize(
          decoded,
          width: math.max(1, (decoded.width * maxDimension / maxDim).round()),
          height: math.max(1, (decoded.height * maxDimension / maxDim).round()),
          interpolation: img.Interpolation.linear,
        )
      : decoded;
  return Uint8List.fromList(
    img.encodeJpg(resized, quality: jpegQuality.clamp(20, 95)),
  );
}
