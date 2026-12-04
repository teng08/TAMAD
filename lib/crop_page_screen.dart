import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'core/imaging/image_engine.dart';
import 'core/theme/tamad_theme.dart';

enum _QuadHandle { topLeft, topRight, bottomRight, bottomLeft }

/// 4-corner perspective crop editor with real Sobel document boundary auto-detection,
/// convexity validation, and a live magnified corner loupe while dragging.
class CropPageScreen extends StatefulWidget {
  const CropPageScreen({required this.pagePath, super.key});

  final String pagePath;

  @override
  State<CropPageScreen> createState() => _CropPageScreenState();
}

class _CropPageScreenState extends State<CropPageScreen> {
  PerspectiveQuad _quad = PerspectiveQuad.insetDefault;
  Size? _imageSize;
  ui.Image? _decodedUiImage;
  String? _error;
  _QuadHandle? _activeHandle;
  bool _detecting = false;
  double? _confidence;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void dispose() {
    _decodedUiImage?.dispose();
    super.dispose();
  }

  Future<void> _loadImage() async {
    try {
      final bytes = await File(widget.pagePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      codec.dispose();
      final size = Size(image.width.toDouble(), image.height.toDouble());
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _decodedUiImage = image;
        _imageSize = size;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'This page could not be opened for cropping.');
      }
    }
  }

  Future<void> _autoDetect() async {
    if (_detecting) return;
    setState(() => _detecting = true);
    try {
      final bytes = await File(widget.pagePath).readAsBytes();
      final detected = await TamadImageEngine.detectDocumentBoundary(bytes);
      if (!mounted) return;
      setState(() {
        _quad = detected.quad;
        _confidence = detected.confidence;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            detected.confidence >= 0.45
                ? 'Detected document edges (${(detected.confidence * 100).round()}% confidence).'
                : 'Low edge contrast — adjust the 4 corners manually.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not auto-detect edges: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  void _startDrag(Offset local, Size size) {
    final pts = <_QuadHandle, Offset>{
      _QuadHandle.topLeft: Offset(
        _quad.topLeft.x * size.width,
        _quad.topLeft.y * size.height,
      ),
      _QuadHandle.topRight: Offset(
        _quad.topRight.x * size.width,
        _quad.topRight.y * size.height,
      ),
      _QuadHandle.bottomRight: Offset(
        _quad.bottomRight.x * size.width,
        _quad.bottomRight.y * size.height,
      ),
      _QuadHandle.bottomLeft: Offset(
        _quad.bottomLeft.x * size.width,
        _quad.bottomLeft.y * size.height,
      ),
    };
    final closest = pts.entries.reduce(
      (a, b) =>
          (a.value - local).distance <= (b.value - local).distance ? a : b,
    );
    setState(() => _activeHandle = closest.key);
  }

  void _updateDrag(DragUpdateDetails details, Size size) {
    final handle = _activeHandle;
    if (handle == null) return;
    final nx = (details.localPosition.dx / size.width).clamp(0.0, 1.0);
    final ny = (details.localPosition.dy / size.height).clamp(0.0, 1.0);
    final pt = QuadPoint(nx, ny);
    final candidate = switch (handle) {
      _QuadHandle.topLeft => PerspectiveQuad(
        topLeft: pt,
        topRight: _quad.topRight,
        bottomRight: _quad.bottomRight,
        bottomLeft: _quad.bottomLeft,
      ),
      _QuadHandle.topRight => PerspectiveQuad(
        topLeft: _quad.topLeft,
        topRight: pt,
        bottomRight: _quad.bottomRight,
        bottomLeft: _quad.bottomLeft,
      ),
      _QuadHandle.bottomRight => PerspectiveQuad(
        topLeft: _quad.topLeft,
        topRight: _quad.topRight,
        bottomRight: pt,
        bottomLeft: _quad.bottomLeft,
      ),
      _QuadHandle.bottomLeft => PerspectiveQuad(
        topLeft: _quad.topLeft,
        topRight: _quad.topRight,
        bottomRight: _quad.bottomRight,
        bottomLeft: pt,
      ),
    };
    if (candidate.isValidConvex) {
      setState(() => _quad = candidate);
    }
  }

  QuadPoint? get _activePoint => switch (_activeHandle) {
    _QuadHandle.topLeft => _quad.topLeft,
    _QuadHandle.topRight => _quad.topRight,
    _QuadHandle.bottomRight => _quad.bottomRight,
    _QuadHandle.bottomLeft => _quad.bottomLeft,
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final activePt = _activePoint;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Crop & straighten'),
        actions: [
          TextButton.icon(
            onPressed: _imageSize == null || _detecting ? null : _autoDetect,
            icon: _detecting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_fix_high_rounded, size: 18),
            label: const Text('Auto detect'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
              child: Text(
                _confidence != null
                    ? 'Drag the corners to choose the part to keep. (${(_confidence! * 100).round()}% auto-fit)'
                    : 'Drag the corners to choose the part to keep.',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.secondaryText, fontSize: 13),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _error != null
                    ? Center(child: Text(_error!))
                    : _imageSize == null
                    ? const Center(child: CircularProgressIndicator())
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final imageSize = _imageSize!;
                          final ratio = imageSize.width / imageSize.height;
                          final width = math.min(
                            constraints.maxWidth,
                            constraints.maxHeight * ratio,
                          );
                          final size = Size(width, width / ratio);
                          return Center(
                            child: SizedBox(
                              width: size.width,
                              height: size.height,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanStart: (details) =>
                                    _startDrag(details.localPosition, size),
                                onPanUpdate: (details) =>
                                    _updateDrag(details, size),
                                onPanEnd: (_) =>
                                    setState(() => _activeHandle = null),
                                onPanCancel: () =>
                                    setState(() => _activeHandle = null),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(
                                      File(widget.pagePath),
                                      fit: BoxFit.fill,
                                    ),
                                    CustomPaint(
                                      painter: _PerspectiveOverlayPainter(
                                        _quad,
                                        accent: palette.accent,
                                        active: _activeHandle,
                                      ),
                                    ),
                                    if (activePt != null &&
                                        _decodedUiImage != null)
                                      Positioned(
                                        left: (activePt.x * size.width - 48)
                                            .clamp(0.0, math.max(0.0, size.width - 96)),
                                        top: (activePt.y * size.height - 118)
                                            .clamp(0.0, math.max(0.0, size.height - 96)),
                                        child: IgnorePointer(
                                          child: Container(
                                            width: 96,
                                            height: 96,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: palette.accent,
                                                width: 3,
                                              ),
                                              boxShadow: const [
                                                BoxShadow(
                                                  color: Colors.black45,
                                                  blurRadius: 12,
                                                ),
                                              ],
                                            ),
                                            child: ClipOval(
                                              child: CustomPaint(
                                                painter: _CornerLoupePainter(
                                                  image: _decodedUiImage!,
                                                  normalizedPoint: activePt,
                                                  accent: palette.accent,
                                                ),
                                              ),
                                            ),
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
            ),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: _imageSize == null
                      ? null
                      : () => setState(() => _quad = PerspectiveQuad.full),
                  icon: const Icon(Icons.crop_free_rounded),
                  label: const Text('Select full page'),
                ),
                TextButton.icon(
                  onPressed: _imageSize == null
                      ? null
                      : () => setState(
                          () => _quad = PerspectiveQuad.insetDefault,
                        ),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Reset corners'),
                ),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _imageSize == null
                ? null
                : () => Navigator.of(context).pop(_quad),
            icon: const Icon(Icons.crop_rounded),
            label: const Text('Save crop'),
          ),
        ),
      ),
    );
  }
}

class _PerspectiveOverlayPainter extends CustomPainter {
  const _PerspectiveOverlayPainter(
    this.quad, {
    required this.accent,
    required this.active,
  });

  final PerspectiveQuad quad;
  final Color accent;
  final _QuadHandle? active;

  @override
  void paint(Canvas canvas, Size size) {
    final tl = Offset(quad.topLeft.x * size.width, quad.topLeft.y * size.height);
    final tr = Offset(
      quad.topRight.x * size.width,
      quad.topRight.y * size.height,
    );
    final br = Offset(
      quad.bottomRight.x * size.width,
      quad.bottomRight.y * size.height,
    );
    final bl = Offset(
      quad.bottomLeft.x * size.width,
      quad.bottomLeft.y * size.height,
    );

    final quadPath = Path()
      ..moveTo(tl.dx, tl.dy)
      ..lineTo(tr.dx, tr.dy)
      ..lineTo(br.dx, br.dy)
      ..lineTo(bl.dx, bl.dy)
      ..close();

    // Shade everything outside the 4-corner polygon using evenOdd fill rule.
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(quadPath, Offset.zero);
    canvas.drawPath(
      outside,
      Paint()..color = Colors.black.withValues(alpha: 0.50),
    );

    // Subtle 3x3 alignment grid inside the quad.
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    for (final t in const [1 / 3, 2 / 3]) {
      final top = Offset.lerp(tl, tr, t)!;
      final bot = Offset.lerp(bl, br, t)!;
      final left = Offset.lerp(tl, bl, t)!;
      final right = Offset.lerp(tr, br, t)!;
      canvas.drawLine(top, bot, gridPaint);
      canvas.drawLine(left, right, gridPaint);
    }

    canvas.drawPath(
      quadPath,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final handles = [
      (_QuadHandle.topLeft, tl),
      (_QuadHandle.topRight, tr),
      (_QuadHandle.bottomRight, br),
      (_QuadHandle.bottomLeft, bl),
    ];
    for (final (id, pt) in handles) {
      final isSelected = id == active;
      final r = isSelected ? 12.0 : 9.0;
      canvas.drawCircle(pt, r, Paint()..color = Colors.white);
      canvas.drawCircle(
        pt,
        r,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 3.5 : 2.5,
      );
    }
  }

  @override
  bool shouldRepaint(_PerspectiveOverlayPainter oldDelegate) =>
      oldDelegate.quad != quad || oldDelegate.active != active;
}

class _CornerLoupePainter extends CustomPainter {
  const _CornerLoupePainter({
    required this.image,
    required this.normalizedPoint,
    required this.accent,
  });

  final ui.Image image;
  final QuadPoint normalizedPoint;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = normalizedPoint.x * image.width;
    final cy = normalizedPoint.y * image.height;
    final sampleRadius = math.max(24.0, math.min(image.width, image.height) * 0.08);
    final src = Rect.fromCenter(
      center: Offset(cx, cy),
      width: sampleRadius * 2,
      height: sampleRadius * 2,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF101118),
    );
    canvas.drawImageRect(
      image,
      src,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final cross = Paint()
      ..color = accent
      ..strokeWidth = 1.6;
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      cross,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      cross,
    );
  }

  @override
  bool shouldRepaint(_CornerLoupePainter oldDelegate) =>
      oldDelegate.normalizedPoint.x != normalizedPoint.x ||
      oldDelegate.normalizedPoint.y != normalizedPoint.y;
}
