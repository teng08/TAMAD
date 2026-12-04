import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/imaging/image_engine.dart';
import '../../core/theme/tamad_theme.dart';

class EnhancementResult {
  const EnhancementResult({
    required this.preset,
    required this.adjustments,
    required this.applyToAll,
  });

  final EnhancementPreset preset;
  final ImageAdjustments adjustments;
  final bool applyToAll;
}

/// Interactive non-destructive document enhancement studio with 10 real presets,
/// fine-tuning sliders, Scan Quality Inspector, and Before/After split slider.
class EnhancePageScreen extends StatefulWidget {
  const EnhancePageScreen({
    required this.pagePath,
    required this.pageCount,
    super.key,
  });

  final String pagePath;
  final int pageCount;

  @override
  State<EnhancePageScreen> createState() => _EnhancePageScreenState();
}

class _EnhancePageScreenState extends State<EnhancePageScreen> {
  Uint8List? _originalPreview;
  Uint8List? _enhancedPreview;
  ScanQualityReport? _quality;
  EnhancementPreset _preset = EnhancementPreset.autoEnhance;
  ImageAdjustments _adjustments = ImageAdjustments.identity;
  double _splitFraction = 0.5;
  bool _showBeforeAfter = false;
  bool _rendering = false;
  bool _applyToAll = false;
  int _renderToken = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadBase();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadBase() async {
    final origFile = File('${widget.pagePath}.original');
    final srcFile = await origFile.exists() ? origFile : File(widget.pagePath);
    final raw = await srcFile.readAsBytes();
    final previewBase = await TamadImageEngine.enhance(
      raw,
      preset: EnhancementPreset.original,
      maxPreviewDimension: 900,
    );
    final quality = await TamadImageEngine.inspectQuality(raw);
    if (!mounted) return;
    setState(() {
      _originalPreview = previewBase;
      _quality = quality;
    });
    _scheduleRender();
  }

  void _scheduleRender() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 90), _renderPreview);
  }

  Future<void> _renderPreview() async {
    final base = _originalPreview;
    if (base == null) return;
    final token = ++_renderToken;
    setState(() => _rendering = true);
    try {
      final rendered = await TamadImageEngine.enhance(
        base,
        preset: _preset,
        adjustments: _adjustments,
      );
      if (!mounted || token != _renderToken) return;
      setState(() {
        _enhancedPreview = rendered;
        _rendering = false;
      });
    } catch (_) {
      if (mounted && token == _renderToken) {
        setState(() => _rendering = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final orig = _originalPreview;
    final enhanced = _enhancedPreview ?? orig;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Enhance studio'),
        actions: [
          IconButton(
            tooltip: _showBeforeAfter
                ? 'Hide before/after slider'
                : 'Compare before & after',
            onPressed: orig == null
                ? null
                : () => setState(() => _showBeforeAfter = !_showBeforeAfter),
            icon: Icon(
              _showBeforeAfter
                  ? Icons.compare_rounded
                  : Icons.compare_outlined,
              color: _showBeforeAfter ? palette.accent : null,
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _preset = EnhancementPreset.original;
                _adjustments = ImageAdjustments.identity;
              });
              _scheduleRender();
            },
            child: const Text('Reset'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_quality != null && !_quality!.isGood)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.warning.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: palette.warning.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.tips_and_updates_rounded,
                      color: palette.warning,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _quality!.warnings.first,
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.primaryText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: orig == null || enhanced == null
                    ? const Center(child: CircularProgressIndicator())
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: _showBeforeAfter
                                    ? GestureDetector(
                                        onHorizontalDragUpdate: (details) {
                                          setState(() {
                                            _splitFraction =
                                                (details.localPosition.dx /
                                                        constraints.maxWidth)
                                                    .clamp(0.05, 0.95);
                                          });
                                        },
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            Image.memory(
                                              enhanced,
                                              fit: BoxFit.contain,
                                              gaplessPlayback: true,
                                            ),
                                            ClipRect(
                                              clipper: _SplitClipper(
                                                _splitFraction,
                                              ),
                                              child: Image.memory(
                                                orig,
                                                fit: BoxFit.contain,
                                                gaplessPlayback: true,
                                              ),
                                            ),
                                            Positioned(
                                              left:
                                                  constraints.maxWidth *
                                                      _splitFraction -
                                                  1.5,
                                              top: 0,
                                              bottom: 0,
                                              child: Container(
                                                width: 3,
                                                color: palette.accent,
                                              ),
                                            ),
                                            Positioned(
                                              top: 10,
                                              left: 12,
                                              child: _BadgeLabel('Original'),
                                            ),
                                            Positioned(
                                              top: 10,
                                              right: 12,
                                              child: _BadgeLabel(_preset.label),
                                            ),
                                          ],
                                        ),
                                      )
                                    : Image.memory(
                                        enhanced,
                                        fit: BoxFit.contain,
                                        gaplessPlayback: true,
                                      ),
                              ),
                              if (_rendering)
                                Positioned(
                                  bottom: 12,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          'Updating preview…',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: EnhancementPreset.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final p = EnhancementPreset.values[index];
                  return ChoiceChip(
                    label: Text(p.label),
                    selected: p == _preset,
                    onSelected: (_) {
                      setState(() => _preset = p);
                      _scheduleRender();
                    },
                  );
                },
              ),
            ),
            SizedBox(
              height: 196,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                children: [
                  _SliderRow(
                    label: 'Intensity',
                    value: _adjustments.intensity,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) {
                      setState(
                        () => _adjustments = _adjustments.copyWith(intensity: v),
                      );
                      _scheduleRender();
                    },
                  ),
                  _SliderRow(
                    label: 'Shadow cleanup',
                    value: _adjustments.shadowCleanup,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) {
                      setState(
                        () => _adjustments = _adjustments.copyWith(
                          shadowCleanup: v,
                        ),
                      );
                      _scheduleRender();
                    },
                  ),
                  _SliderRow(
                    label: 'Brightness',
                    value: _adjustments.brightness,
                    min: -0.4,
                    max: 0.4,
                    onChanged: (v) {
                      setState(
                        () =>
                            _adjustments = _adjustments.copyWith(brightness: v),
                      );
                      _scheduleRender();
                    },
                  ),
                  _SliderRow(
                    label: 'Contrast',
                    value: _adjustments.contrast,
                    min: 0.6,
                    max: 1.8,
                    onChanged: (v) {
                      setState(
                        () => _adjustments = _adjustments.copyWith(contrast: v),
                      );
                      _scheduleRender();
                    },
                  ),
                  _SliderRow(
                    label: 'Sharpness',
                    value: _adjustments.sharpness,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (v) {
                      setState(
                        () =>
                            _adjustments = _adjustments.copyWith(sharpness: v),
                      );
                      _scheduleRender();
                    },
                  ),
                ],
              ),
            ),
            if (widget.pageCount > 1)
              CheckboxListTile(
                dense: true,
                value: _applyToAll,
                onChanged: (v) => setState(() => _applyToAll = v ?? false),
                title: Text('Apply to all ${widget.pageCount} pages'),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(
                    EnhancementResult(
                      preset: _preset,
                      adjustments: _adjustments,
                      applyToAll: _applyToAll,
                    ),
                  ),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(
                    _applyToAll ? 'Apply to all pages' : 'Apply enhancement',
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

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 108,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _BadgeLabel extends StatelessWidget {
  const _BadgeLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SplitClipper extends CustomClipper<Rect> {
  const _SplitClipper(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_SplitClipper oldClipper) =>
      oldClipper.fraction != fraction;
}
