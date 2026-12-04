import 'package:material_ui/material_ui.dart';

import '../../core/theme/tamad_theme.dart';

/// Signature animated layered-document hero card for TAMAD.
/// Automatically respects `MediaQuery.disableAnimations` (reduced motion).
class AnimatedDocumentHeroCard extends StatefulWidget {
  const AnimatedDocumentHeroCard({
    required this.onScan,
    required this.onImportGallery,
    required this.onAddFile,
    required this.onCreateTextPdf,
    super.key,
  });

  final VoidCallback onScan;
  final VoidCallback onImportGallery;
  final VoidCallback onAddFile;
  final VoidCallback onCreateTextPdf;

  @override
  State<AnimatedDocumentHeroCard> createState() =>
      _AnimatedDocumentHeroCardState();
}

class _AnimatedDocumentHeroCardState extends State<AnimatedDocumentHeroCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  late final Animation<double> _curved = CurvedAnimation(
    parent: _floatController,
    curve: TamadMotion.emphasized,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disable = MediaQuery.of(context).disableAnimations;
    if (disable) {
      _floatController.value = 1.0;
    } else if (_floatController.status == AnimationStatus.dismissed) {
      _floatController.forward();
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: palette.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: palette.accent.withValues(
                            alpha: isDark ? 0.16 : 0.10,
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '100% LOCAL · ZERO COST',
                          style: TextStyle(
                            color: palette.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Less work.\nMore done.',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: palette.primaryText,
                              height: 1.12,
                              letterSpacing: -0.4,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Scan, organize, recognize, and transform documents privately on this device.',
                        style: TextStyle(
                          color: palette.secondaryText,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 94,
                  height: 108,
                  child: AnimatedBuilder(
                    animation: _curved,
                    builder: (context, _) {
                      final t = _curved.value;
                      final settle = (1.0 - t);
                      final offsetA = settle * 12.0;
                      final offsetB = settle * 18.0;
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.translate(
                            offset: Offset(-12 - settle * 6, 8 + offsetB),
                            child: Transform.rotate(
                              angle: -0.14 * t,
                              child: _MiniSheet(
                                label: 'JPG',
                                color: palette.warmAccent,
                                surface: palette.elevatedSurface,
                                border: palette.border,
                              ),
                            ),
                          ),
                          Transform.translate(
                            offset: Offset(14 + settle * 6, 10 + offsetB * 0.8),
                            child: Transform.rotate(
                              angle: 0.14 * t,
                              child: _MiniSheet(
                                label: 'PNG',
                                color: palette.secondaryAccent,
                                surface: palette.elevatedSurface,
                                border: palette.border,
                              ),
                            ),
                          ),
                          Transform.translate(
                            offset: Offset(0, offsetA),
                            child: _MiniSheet(
                              label: 'PDF',
                              color: palette.accent,
                              surface: palette.surface,
                              border: palette.accent.withValues(alpha: 0.65),
                              elevated: true,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: widget.onScan,
                  icon: const Icon(Icons.document_scanner_rounded),
                  label: const Text('Scan document'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onImportGallery,
                  icon: const Icon(Icons.photo_library_rounded, size: 18),
                  label: const Text('Photos'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onAddFile,
                  icon: const Icon(Icons.note_add_rounded, size: 18),
                  label: const Text('Add file'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onCreateTextPdf,
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Text PDF'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Supported: PDF, JPG, PNG · Exports: Searchable PDF, JPG, ZIP, TXT, DOCX, CSV, VCF',
              style: TextStyle(fontSize: 11, color: palette.mutedText),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniSheet extends StatelessWidget {
  const _MiniSheet({
    required this.label,
    required this.color,
    required this.surface,
    required this.border,
    this.elevated = false,
  });

  final String label;
  final Color color;
  final Color surface;
  final Color border;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 56,
        height: 74,
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border, width: elevated ? 1.5 : 1),
          boxShadow: elevated
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(5),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    color: color,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 4,
              width: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              height: 4,
              width: 24,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Spacer(),
            Align(
              alignment: Alignment.bottomRight,
              child: Icon(Icons.description_rounded, size: 14, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
