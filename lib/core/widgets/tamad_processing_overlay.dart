import 'package:material_ui/material_ui.dart';

import '../theme/tamad_theme.dart';

/// An accessible, reduced-motion-aware processing state for local operations.
class TamadProcessingOverlay extends StatefulWidget {
  const TamadProcessingOverlay({
    required this.message,
    this.detail = 'Processing stays private on this device.',
    super.key,
  });

  final String message;
  final String detail;

  @override
  State<TamadProcessingOverlay> createState() => _TamadProcessingOverlayState();
}

class _TamadProcessingOverlayState extends State<TamadProcessingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (next == _reduceMotion && (_controller.isAnimating || next)) return;
    _reduceMotion = next;
    if (_reduceMotion) {
      _controller.stop();
      _controller.value = 0;
    } else {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final pulse = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.96, end: 1.04), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.04, end: 0.96), weight: 50),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

    return Semantics(
      container: true,
      liveRegion: true,
      label: '${widget.message} ${widget.detail}',
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.48),
        child: Center(
          child: Card(
            elevation: 12,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 330),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 22,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 58,
                      height: 58,
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, child) => Transform.scale(
                          scale: _reduceMotion ? 1 : pulse.value,
                          child: Transform.rotate(
                            angle: _reduceMotion
                                ? 0
                                : _controller.value * 6.283185307,
                            child: child,
                          ),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: 0.72,
                              strokeWidth: 3,
                              color: palette.accent,
                              backgroundColor: palette.border,
                            ),
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: palette.accent.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                size: 19,
                                color: palette.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.message,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            widget.detail,
                            style: TextStyle(
                              color: palette.secondaryText,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
