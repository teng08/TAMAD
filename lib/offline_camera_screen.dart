import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

enum ScanCaptureMode {
  document('Document', 'Standard paper & forms'),
  batch('Batch', 'Rapid multi-page capture'),
  idCard('ID Card', 'Capture front, then back'),
  book('Book', 'Two-page spread guide'),
  receipt('Receipt', 'Long narrow receipt'),
  whiteboard('Whiteboard', 'Board & slides'),
  photo('Photo', 'Keep original colors');

  const ScanCaptureMode(this.label, this.hint);
  final String label;
  final String hint;
}

class CameraCaptureResult {
  const CameraCaptureResult({required this.paths, required this.mode});
  final List<String> paths;
  final ScanCaptureMode mode;
}

/// Offline CameraX document capture screen with flash, camera switching, zoom,
/// mode guides, thumbnail preview, and clean temp-file cleanup on undo/cancel.
class OfflineCameraScreen extends StatefulWidget {
  const OfflineCameraScreen({
    super.key,
    required this.pageLimit,
    this.initialMode = ScanCaptureMode.document,
  });

  final int pageLimit;
  final ScanCaptureMode initialMode;

  @override
  State<OfflineCameraScreen> createState() => _OfflineCameraScreenState();
}

class _OfflineCameraScreenState extends State<OfflineCameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  int _cameraIndex = 0;
  CameraController? _camera;
  final List<String> _photos = [];
  late ScanCaptureMode _mode = widget.initialMode;
  FlashMode _flashMode = FlashMode.off;
  double _zoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  String? _error;
  bool _capturing = false;
  bool _showShutterPulse = false;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _openCamera();
  }

  Future<void> _openCamera({int? cameraIndex}) async {
    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) {
        throw CameraException(
          'NoCamera',
          'This device has no available camera. You can import photos or files instead.',
        );
      }
      if (cameraIndex != null) {
        _cameraIndex = cameraIndex % _cameras.length;
      } else {
        final backIdx = _cameras.indexWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
        );
        _cameraIndex = backIdx >= 0 ? backIdx : 0;
      }
      final old = _camera;
      _camera = null;
      await old?.dispose();

      final controller = CameraController(
        _cameras[_cameraIndex],
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      double minZ = 1.0;
      double maxZ = 1.0;
      try {
        minZ = await controller.getMinZoomLevel();
        maxZ = await controller.getMaxZoomLevel();
      } catch (_) {}
      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {
        _flashMode = FlashMode.off;
      }

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _minZoom = minZ;
        _maxZoom = maxZ;
        _zoom = minZ.clamp(1.0, maxZ);
        _error = null;
      });
    } on CameraException catch (error) {
      if (mounted) {
        setState(() => _error = error.description ?? error.code);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'The camera could not open. Try again or import photos.',
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final camera = _camera;
    if (state == AppLifecycleState.inactive && camera != null) {
      _camera = null;
      camera.dispose();
    } else if (state == AppLifecycleState.resumed && _camera == null) {
      _openCamera(cameraIndex: _cameraIndex);
    }
  }

  Future<void> _toggleFlash() async {
    final camera = _camera;
    if (camera == null) return;
    final next = switch (_flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.torch,
      _ => FlashMode.off,
    };
    try {
      await camera.setFlashMode(next);
      if (mounted) setState(() => _flashMode = next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Flash is not supported on this lens.')),
        );
      }
    }
  }

  Future<void> _cycleZoom() async {
    final camera = _camera;
    if (camera == null || _maxZoom <= _minZoom + 0.1) return;
    final targets = [1.0, 1.5, 2.0].where((z) => z >= _minZoom && z <= _maxZoom).toList();
    if (targets.isEmpty) return;
    final next = targets.firstWhere((z) => z > _zoom + 0.1, orElse: () => targets.first);
    try {
      await camera.setZoomLevel(next);
      if (mounted) setState(() => _zoom = next);
    } catch (_) {}
  }

  Future<void> _capture() async {
    final camera = _camera;
    if (_capturing || camera == null || _photos.length >= widget.pageLimit) {
      return;
    }
    setState(() => _capturing = true);
    try {
      final photo = await camera.takePicture();
      if (!mounted) return;
      final reduceMotion = MediaQuery.of(context).disableAnimations;
      setState(() {
        _photos.add(photo.path);
        if (!reduceMotion) _showShutterPulse = true;
      });
      if (!reduceMotion) {
        Future<void>.delayed(const Duration(milliseconds: 120), () {
          if (mounted) setState(() => _showShutterPulse = false);
        });
      }
    } on CameraException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.description ?? 'Could not take the photo.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  void _undoLast() {
    if (_photos.isEmpty) return;
    final removed = _photos.removeLast();
    setState(() {});
    try {
      final file = File(removed);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  void _finish() {
    if (_photos.isEmpty) return;
    _submitted = true;
    Navigator.of(context).pop(List<String>.of(_photos));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    // Clean up temporary captured files if user cancelled without saving.
    if (!_submitted) {
      for (final p in _photos) {
        try {
          final f = File(p);
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = _camera;
    final flashIcon = switch (_flashMode) {
      FlashMode.auto => Icons.flash_auto_rounded,
      FlashMode.torch => Icons.flashlight_on_rounded,
      _ => Icons.flash_off_rounded,
    };

    return Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0B10),
        foregroundColor: Colors.white,
        title: Text(_mode.label, style: const TextStyle(color: Colors.white)),
        actions: [
          if (_maxZoom > _minZoom + 0.1)
            TextButton(
              onPressed: _cycleZoom,
              child: Text(
                '${_zoom.toStringAsFixed(1)}×',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          IconButton(
            tooltip: 'Toggle flash',
            onPressed: camera == null ? null : _toggleFlash,
            icon: Icon(flashIcon),
          ),
          if (_cameras.length > 1)
            IconButton(
              tooltip: 'Switch camera',
              onPressed: () => _openCamera(cameraIndex: _cameraIndex + 1),
              icon: const Icon(Icons.cameraswitch_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: camera != null && camera.value.isInitialized
                        // CameraPreview handles portrait/landscape aspect ratio internally.
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: CameraPreview(camera),
                          )
                        : Padding(
                            padding: const EdgeInsets.all(24),
                            child: _error == null
                                ? const CircularProgressIndicator(
                                    color: Color(0xFFC2ADFF),
                                  )
                                : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _error!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      FilledButton(
                                        onPressed: _openCamera,
                                        child: const Text('Try again'),
                                      ),
                                    ],
                                  ),
                          ),
                  ),
                  if (camera != null && camera.value.isInitialized)
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _CameraModeGuidePainter(_mode),
                      ),
                    ),
                  if (_showShutterPulse)
                    IgnorePointer(
                      child: Container(
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                    ),
                  Positioned(
                    top: 12,
                    left: 16,
                    right: 16,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _mode == ScanCaptureMode.idCard
                              ? (_photos.isEmpty
                                    ? 'Align front of ID inside the frame'
                                    : 'Now align back of ID (${_photos.length}/${widget.pageLimit})')
                              : '${_mode.hint} · ${_photos.length}/${widget.pageLimit}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: ScanCaptureMode.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final mode = ScanCaptureMode.values[index];
                  final selected = mode == _mode;
                  return ChoiceChip(
                    label: Text(mode.label),
                    selected: selected,
                    onSelected: (_) => setState(() => _mode = mode),
                    backgroundColor: const Color(0xFF191923),
                    selectedColor: const Color(0xFFC2ADFF),
                    labelStyle: TextStyle(
                      color: selected ? const Color(0xFF141122) : Colors.white70,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    side: BorderSide.none,
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        if (_photos.isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.file(
                              File(_photos.last),
                              width: 40,
                              height: 50,
                              cacheWidth: 140,
                              fit: BoxFit.cover,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Remove last photo',
                          onPressed: _photos.isEmpty ? null : _undoLast,
                          color: Colors.white,
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.undo_rounded),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap:
                        camera == null ||
                            _capturing ||
                            _photos.length >= widget.pageLimit
                        ? null
                        : _capture,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                        color: _capturing
                            ? Colors.white38
                            : const Color(0xFFC2ADFF),
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        color: Color(0xFF141122),
                        size: 30,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: _photos.isEmpty ? null : _finish,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFA7E6D4),
                          foregroundColor: const Color(0xFF101118),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                        ),
                        child: Text(
                          _photos.isEmpty ? 'Done' : 'Use (${_photos.length})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CameraModeGuidePainter extends CustomPainter {
  const _CameraModeGuidePainter(this.mode);
  final ScanCaptureMode mode;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFC2ADFF).withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    switch (mode) {
      case ScanCaptureMode.idCard:
        final w = size.width * 0.84;
        final h = w / 1.585; // ISO ID-1 aspect ratio
        final rect = Rect.fromCenter(
          center: Offset(size.width / 2, size.height / 2),
          width: w,
          height: math.min(size.height * 0.7, math.max(80.0, h)),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(14)),
          paint,
        );
        break;
      case ScanCaptureMode.book:
        final rect = Rect.fromLTWH(
          size.width * 0.06,
          size.height * 0.12,
          size.width * 0.88,
          size.height * 0.76,
        );
        canvas.drawRect(rect, paint);
        canvas.drawLine(
          Offset(size.width / 2, rect.top),
          Offset(size.width / 2, rect.bottom),
          paint..strokeWidth = 1.5,
        );
        break;
      case ScanCaptureMode.receipt:
        final rect = Rect.fromCenter(
          center: Offset(size.width / 2, size.height / 2),
          width: size.width * 0.56,
          height: size.height * 0.82,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(10)),
          paint,
        );
        break;
      default:
        // Subtle corner brackets for general document framing.
        final insetX = size.width * 0.08;
        final insetY = size.height * 0.1;
        const arm = 26.0;
        final l = insetX;
        final t = insetY;
        final r = size.width - insetX;
        final b = size.height - insetY;
        canvas.drawPath(
          Path()
            ..moveTo(l, t + arm)
            ..lineTo(l, t)
            ..lineTo(l + arm, t)
            ..moveTo(r - arm, t)
            ..lineTo(r, t)
            ..lineTo(r, t + arm)
            ..moveTo(l, b - arm)
            ..lineTo(l, b)
            ..lineTo(l + arm, b)
            ..moveTo(r - arm, b)
            ..lineTo(r, b)
            ..lineTo(r, b - arm),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(_CameraModeGuidePainter oldDelegate) =>
      oldDelegate.mode != mode;
}
