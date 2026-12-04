import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'core/export/export_backup_service.dart';
import 'core/imaging/image_engine.dart';
import 'core/pdf/pdf_studio_service.dart';
import 'core/security/app_settings_service.dart';
import 'core/theme/tamad_theme.dart';
import 'core/widgets/tamad_processing_overlay.dart';
import 'crop_page_screen.dart';
import 'document_record.dart';
import 'document_services.dart';
import 'document_state.dart';
import 'features/editor/enhance_page_screen.dart';
import 'features/home/animated_upload_hero.dart';
import 'features/ocr/ocr_studio_screen.dart';
import 'features/pdf/pdf_studio_screens.dart';
import 'features/pdf/signature_stamp_screen.dart';
import 'features/settings/privacy_and_backup_screens.dart';
import 'features/tools/layout_and_conversion_screens.dart';
import 'offline_camera_screen.dart';

enum _PageAction {
  crop,
  enhanceStudio,
  rotate,
  splitBook,
  duplicatePage,
  removePage,
  original,
  enhance,
  grayscale,
  blackWhite,
  restoreRaw,
}

enum _LibrarySort { newest, nameAsc, pagesDesc }

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: TamadApp()));
}

class TamadApp extends ConsumerStatefulWidget {
  const TamadApp({super.key});

  @override
  ConsumerState<TamadApp> createState() => _TamadAppState();
}

class _TamadAppState extends ConsumerState<TamadApp> {
  bool _unlocked = false;

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(appSettingsProvider);
    final settings = settingsAsync.value ?? const TamadAppSettings();
    final isLoadingSettings = settingsAsync.isLoading && !settingsAsync.hasValue;
    final mustLock = settings.hasPinLock && !_unlocked;

    return MaterialApp(
      title: 'TAMAD',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: buildTamadTheme(Brightness.light),
      darkTheme: buildTamadTheme(Brightness.dark),
      home: isLoadingSettings
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : mustLock
          ? PinLockScreen(onUnlocked: () => setState(() => _unlocked = true))
          : const HomeShell(),
    );
  }
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;
  bool _scanning = false;

  String get _defaultPaperId =>
      ref.read(appSettingsProvider).value?.defaultPaperSizeId ?? 'a4';

  Future<void> _scan({
    int pageLimit = 30,
    String? name,
    ScanCaptureMode initialMode = ScanCaptureMode.document,
    String? paperSizeId,
  }) async {
    if (_scanning) return;
    final paperId = paperSizeId ?? _defaultPaperId;
    try {
      final controller = ref.read(documentsProvider.notifier);
      DocumentRecord? document;
      if (Platform.isAndroid) {
        final images = await Navigator.of(context).push<List<String>>(
          MaterialPageRoute(
            builder: (_) => OfflineCameraScreen(
              pageLimit: pageLimit,
              initialMode: initialMode,
            ),
          ),
        );
        if (!mounted) return;
        if (images != null && images.isNotEmpty) {
          setState(() => _scanning = true);
          document = await controller.importCaptured(
            images,
            name: name,
            paperSizeId: paperId,
          );
        }
      } else {
        final scanned = await ref
            .read(scannerProvider)
            .scan(pageLimit: pageLimit);
        if (!mounted) return;
        if (scanned.isNotEmpty) {
          setState(() => _scanning = true);
          document = await controller.importCaptured(
            scanned,
            name: name,
            paperSizeId: paperId,
          );
        }
      }
      if (!mounted) return;
      if (document == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Scan cancelled. No pages were saved.')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${document.pageCount}-page PDF ("${document.name}") saved locally.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not finish the scan: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _importGallery() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final document = await ref
          .read(documentsProvider.notifier)
          .importFromGallery(paperSizeId: _defaultPaperId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            document == null
                ? 'No photos were selected.'
                : '${document.pageCount}-page PDF saved locally.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not import photos: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _addFile() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final document = await ref
          .read(documentsProvider.notifier)
          .addFile(paperSizeId: _defaultPaperId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            document == null
                ? 'No file was selected.'
                : '${document.isImportedPdf ? 'PDF' : 'Image'} added to your library.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not add file: $error')));
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _openRoute(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _openCommandPalette() async {
    final docs = (ref.read(documentsProvider).value ?? const <DocumentRecord>[])
        .where((d) => !d.isTrashed)
        .toList();
    final queryController = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final q = queryController.text.trim().toLowerCase();
          final actions = <(String, IconData, VoidCallback)>[
            (
              'Scan document',
              Icons.document_scanner_rounded,
              () => _scan(pageLimit: 30),
            ),
            (
              'Scan Philippine Long Bond (8.5×13")',
              Icons.description_rounded,
              () => _scan(
                pageLimit: 30,
                paperSizeId: TamadPaperSize.phLongBond.id,
              ),
            ),
            ('Import photos', Icons.photo_library_rounded, _importGallery),
            ('Add PDF or image file', Icons.note_add_rounded, _addFile),
            (
              'Create Text PDF',
              Icons.edit_note_rounded,
              () => _openRoute(const TextToPdfScreen()),
            ),
            (
              'Merge documents',
              Icons.call_merge_rounded,
              () => _openRoute(const MergeDocumentsScreen()),
            ),
            (
              'ID card 1-page sheet',
              Icons.badge_rounded,
              () => _openRoute(const IdCardLayoutScreen()),
            ),
            (
              'ID photo print sheet',
              Icons.grid_view_rounded,
              () => _openRoute(const IdPhotoMakerScreen()),
            ),
            (
              'Collage & long stitch',
              Icons.view_quilt_rounded,
              () => _openRoute(const CollageAndStitchScreen()),
            ),
            (
              'Privacy & local backup',
              Icons.shield_rounded,
              () => _openRoute(const PrivacyAndBackupScreen()),
            ),
            (
              'Trash & recovery',
              Icons.delete_outline_rounded,
              () => _openRoute(const TrashScreen()),
            ),
          ].where((a) => q.isEmpty || a.$1.toLowerCase().contains(q)).toList();

          final matchedDocs = docs
              .where(
                (d) =>
                    q.isEmpty ||
                    d.name.toLowerCase().contains(q) ||
                    d.ocrText.toLowerCase().contains(q) ||
                    d.folder.toLowerCase().contains(q),
              )
              .take(6)
              .toList();

          return AlertDialog(
            title: const Text('Quick command'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: queryController,
                    autofocus: true,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search_rounded),
                      hintText: 'Search tools or documents…',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final action in actions.take(6))
                          ListTile(
                            dense: true,
                            leading: Icon(action.$2),
                            title: Text(action.$1),
                            onTap: () {
                              Navigator.pop(ctx);
                              action.$3();
                            },
                          ),
                        if (matchedDocs.isNotEmpty) ...[
                          const Divider(),
                          for (final doc in matchedDocs)
                            ListTile(
                              dense: true,
                              leading: const Icon(Icons.description_outlined),
                              title: Text(
                                doc.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                doc.folder.isEmpty ? 'Document' : doc.folder,
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _openRoute(
                                  DocumentDetailScreen(documentId: doc.id),
                                );
                              },
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
    queryController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final wideLayout = MediaQuery.sizeOf(context).width >= 900;
    final pages = <Widget>[
      HomeScreen(
        onScan: ({int pageLimit = 30, String? name, String? paperSizeId}) =>
            _scan(pageLimit: pageLimit, name: name, paperSizeId: paperSizeId),
        onImportGallery: _importGallery,
        onAddFile: _addFile,
        onCreateTextPdf: () => _openRoute(const TextToPdfScreen()),
        onOpenCommandPalette: _openCommandPalette,
        onOpenTool: _openRoute,
      ),
      LibraryScreen(onAddFile: _addFile),
      ToolsScreen(
        onIdScan: () => _scan(
          pageLimit: 2,
          name: 'ID card',
          initialMode: ScanCaptureMode.idCard,
        ),
        onBookScan: () => _scan(
          pageLimit: 30,
          name: 'Book scan',
          initialMode: ScanCaptureMode.book,
        ),
        onOpenScreen: _openRoute,
      ),
      const SettingsScreen(),
    ];

    final mainBody = Stack(
      children: [
        IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < pages.length; i++)
              HeroMode(enabled: _index == i, child: pages[i]),
          ],
        ),
        if (_scanning)
          const Positioned.fill(
            child: TamadProcessingOverlay(
              message: 'Preparing your document…',
              detail: 'Detecting pages and building the PDF locally.',
            ),
          ),
      ],
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _openCommandPalette,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _openCommandPalette,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: wideLayout
              ? Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _index,
                      onDestinationSelected: (v) => setState(() => _index = v),
                      labelType: NavigationRailLabelType.all,
                      leading: Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 16),
                        child: FloatingActionButton(
                          heroTag: 'rail_scan_fab',
                          onPressed: () => _scan(),
                          tooltip: 'Scan document',
                          child: const Icon(Icons.document_scanner_rounded),
                        ),
                      ),
                      destinations: const [
                        NavigationRailDestination(
                          icon: Icon(Icons.home_rounded),
                          label: Text('Home'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.folder_copy_rounded),
                          label: Text('Docs'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.auto_awesome_mosaic_rounded),
                          label: Text('Tools'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.settings_rounded),
                          label: Text('Me'),
                        ),
                      ],
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: mainBody),
                  ],
                )
              : mainBody,
          bottomNavigationBar: wideLayout
              ? null
              : BottomAppBar(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      _BottomDestination(
                        icon: Icons.home_rounded,
                        label: 'Home',
                        selected: _index == 0,
                        onTap: () => setState(() => _index = 0),
                      ),
                      _BottomDestination(
                        icon: Icons.folder_copy_rounded,
                        label: 'Docs',
                        selected: _index == 1,
                        onTap: () => setState(() => _index = 1),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () => _scan(),
                          borderRadius: BorderRadius.circular(18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: palette.accent,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.document_scanner_rounded,
                                  color:
                                      Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? const Color(0xFF141122)
                                      : Colors.white,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Scan',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: palette.primaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _BottomDestination(
                        icon: Icons.auto_awesome_mosaic_rounded,
                        label: 'Tools',
                        selected: _index == 2,
                        onTap: () => setState(() => _index = 2),
                      ),
                      _BottomDestination(
                        icon: Icons.settings_rounded,
                        label: 'Me',
                        selected: _index == 3,
                        onTap: () => setState(() => _index = 3),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _BottomDestination extends StatelessWidget {
  const _BottomDestination({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final color = selected ? palette.accent : palette.secondaryText;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 23),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({
    required this.onScan,
    required this.onImportGallery,
    required this.onAddFile,
    required this.onCreateTextPdf,
    required this.onOpenCommandPalette,
    required this.onOpenTool,
    super.key,
  });

  final Future<void> Function({
    int pageLimit,
    String? name,
    String? paperSizeId,
  })
  onScan;
  final VoidCallback onImportGallery;
  final VoidCallback onAddFile;
  final VoidCallback onCreateTextPdf;
  final VoidCallback onOpenCommandPalette;
  final void Function(Widget screen) onOpenTool;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.tamad;
    final documents = ref.watch(documentsProvider);

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(documentsProvider.future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    'assets/branding/tamad-icon.png',
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TAMAD',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.4,
                        ),
                      ),
                      Text(
                        'Less work. More done.',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.secondaryText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Quick command (Ctrl+K)',
                  onPressed: onOpenCommandPalette,
                  icon: const Icon(Icons.search_rounded),
                ),
              ],
            ),
            const SizedBox(height: 18),
            AnimatedDocumentHeroCard(
              onScan: () => onScan(pageLimit: 30),
              onImportGallery: onImportGallery,
              onAddFile: onAddFile,
              onCreateTextPdf: onCreateTextPdf,
            ),
            const SizedBox(height: 20),
            Text(
              'Workflow presets',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.school_rounded, size: 16),
                    label: const Text('PH Long Bond (8.5×13")'),
                    onPressed: () => onScan(
                      pageLimit: 30,
                      name: 'Long Bond Scan',
                      paperSizeId: TamadPaperSize.phLongBond.id,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.badge_rounded, size: 16),
                    label: const Text('ID Card 1-Page'),
                    onPressed: () => onOpenTool(const IdCardLayoutScreen()),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.call_merge_rounded, size: 16),
                    label: const Text('Merge PDFs'),
                    onPressed: () => onOpenTool(const MergeDocumentsScreen()),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.view_quilt_rounded, size: 16),
                    label: const Text('Collage / Stitch'),
                    onPressed: () => onOpenTool(const CollageAndStitchScreen()),
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.grid_view_rounded, size: 16),
                    label: const Text('ID Photos'),
                    onPressed: () => onOpenTool(const IdPhotoMakerScreen()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent documents',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: palette.secondaryAccent,
                ),
              ],
            ),
            const SizedBox(height: 8),
            documents.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _MessageCard(
                icon: Icons.error_outline,
                title: 'Library unavailable',
                message: '$error',
              ),
              data: (items) {
                final active = items.where((d) => !d.isTrashed).toList();
                if (active.isEmpty) {
                  return const _MessageCard(
                    icon: Icons.inbox_rounded,
                    title: 'Your shelf is clear',
                    message: 'Scan a receipt, handout, or form. TAMAD keeps everything private and offline on this device.',
                  );
                }
                return Column(
                  children: active
                      .take(4)
                      .map(
                        (document) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: DocumentTile(document: document),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({required this.onAddFile, super.key});

  final VoidCallback onAddFile;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _favoritesOnly = false;
  String _selectedFolder = '';
  bool _gridView = false;
  _LibrarySort _sort = _LibrarySort.newest;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final documents = ref.watch(documentsProvider);
    final search = _query.isEmpty
        ? null
        : ref.watch(documentSearchProvider(_query));
    final allItems = documents.value ?? const <DocumentRecord>[];
    final trashCount = allItems.where((d) => d.isTrashed).length;
    final folders =
        allItems
            .where((d) => !d.isTrashed && d.folder.isNotEmpty)
            .map((d) => d.folder)
            .toSet()
            .toList()
          ..sort();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'My documents',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      Text(
                        'Stored privately on this device',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'View & sort',
                  icon: const Icon(Icons.tune_rounded),
                  onSelected: (v) {
                    setState(() {
                      switch (v) {
                        case 'toggle_grid':
                          _gridView = !_gridView;
                          break;
                        case 'newest':
                          _sort = _LibrarySort.newest;
                          break;
                        case 'name':
                          _sort = _LibrarySort.nameAsc;
                          break;
                        case 'pages':
                          _sort = _LibrarySort.pagesDesc;
                          break;
                      }
                    });
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'toggle_grid',
                      child: Text(
                        _gridView
                            ? 'Switch to list view'
                            : 'Switch to grid view',
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: 'newest',
                      child: Text('Sort: Newest first'),
                    ),
                    const PopupMenuItem(
                      value: 'name',
                      child: Text('Sort: Name (A–Z)'),
                    ),
                    const PopupMenuItem(
                      value: 'pages',
                      child: Text('Sort: Most pages'),
                    ),
                  ],
                ),
                IconButton(
                  tooltip: 'Trash ($trashCount)',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const TrashScreen()),
                  ),
                  icon: Badge(
                    isLabelVisible: trashCount > 0,
                    label: Text('$trashCount'),
                    child: const Icon(Icons.delete_outline_rounded),
                  ),
                ),
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onAddFile,
                  icon: const Icon(Icons.note_add_rounded),
                  tooltip: 'Add file',
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value.trim()),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search documents, folders, tags, and OCR text',
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: !_favoritesOnly && _selectedFolder.isEmpty,
                    onSelected: (_) => setState(() {
                      _favoritesOnly = false;
                      _selectedFolder = '';
                    }),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    avatar: const Icon(Icons.star_rounded, size: 16),
                    label: const Text('Favorites'),
                    selected: _favoritesOnly,
                    onSelected: (v) => setState(() => _favoritesOnly = v),
                  ),
                  for (final folder in folders) ...[
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: const Icon(Icons.folder_rounded, size: 15),
                      label: Text(folder),
                      selected: _selectedFolder == folder,
                      onSelected: (v) =>
                          setState(() => _selectedFolder = v ? folder : ''),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: documents.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(child: Text('$error')),
                data: (items) {
                  if (search?.isLoading == true) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (search?.hasError == true) {
                    return Center(
                      child: SingleChildScrollView(
                        child: _MessageCard(
                          icon: Icons.search_off_rounded,
                          title: 'Search unavailable',
                          message: 'Try simpler keywords or clear the search.',
                        ),
                      ),
                    );
                  }
                  final ids = search?.value;
                  var visible = items.where((d) => !d.isTrashed).toList();
                  if (_favoritesOnly) {
                    visible = visible.where((d) => d.isFavorite).toList();
                  }
                  if (_selectedFolder.isNotEmpty) {
                    visible = visible
                        .where((d) => d.folder == _selectedFolder)
                        .toList();
                  }
                  if (_query.isNotEmpty) {
                    visible = visible
                        .where((item) => ids?.contains(item.id) == true)
                        .toList();
                  }
                  switch (_sort) {
                    case _LibrarySort.newest:
                      visible.sort(
                        (a, b) => b.modifiedAt.compareTo(a.modifiedAt),
                      );
                      break;
                    case _LibrarySort.nameAsc:
                      visible.sort(
                        (a, b) => a.name.toLowerCase().compareTo(
                          b.name.toLowerCase(),
                        ),
                      );
                      break;
                    case _LibrarySort.pagesDesc:
                      visible.sort(
                        (a, b) => b.pageCount.compareTo(a.pageCount),
                      );
                      break;
                  }
                  if (visible.isEmpty) {
                    // Scrollable & centered so opening the on-screen keyboard never causes overflow.
                    return Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: _MessageCard(
                          icon: _query.isEmpty
                              ? Icons.folder_open_rounded
                              : Icons.search_off_rounded,
                          title: _query.isEmpty
                              ? 'No documents yet'
                              : 'No matches',
                          message: _query.isEmpty
                              ? 'Use Scan or Add file to start your library.'
                              : 'Try a different name, folder, tag, or word from a scan.',
                        ),
                      ),
                    );
                  }
                  if (_gridView) {
                    return GridView.builder(
                      padding: const EdgeInsets.only(bottom: 28),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: 0.78,
                          ),
                      itemCount: visible.length,
                      itemBuilder: (_, index) =>
                          _DocumentGridCard(document: visible[index]),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.only(bottom: 28),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, index) =>
                        DocumentTile(document: visible[index]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocumentGridCard extends StatelessWidget {
  const _DocumentGridCard({required this.document});
  final DocumentRecord document;

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DocumentDetailScreen(documentId: document.id),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Hero(
                tag: 'document-preview:${document.id}',
                transitionOnUserGestures: true,
                child: Material(
                  color: palette.elevatedSurface,
                  child: document.isImportedPdf
                      ? Icon(
                          Icons.picture_as_pdf_rounded,
                          size: 46,
                          color: palette.accent,
                        )
                      : Image.file(
                          File(document.pages.first),
                          key: ValueKey(
                            '${document.pages.first}:${document.editRevision}',
                          ),
                          cacheWidth: 360,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.description_rounded, size: 42),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          document.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (document.isFavorite)
                        Icon(
                          Icons.star_rounded,
                          size: 16,
                          color: palette.warmAccent,
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    document.isImportedPdf
                        ? 'PDF file'
                        : '${document.pageCount} page(s)',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.secondaryText,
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

class DocumentTile extends StatelessWidget {
  const DocumentTile({required this.document, super.key});
  final DocumentRecord document;

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.all(10),
        leading: Hero(
          tag: 'document-preview:${document.id}',
          transitionOnUserGestures: true,
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: document.isImportedPdf
                  ? SizedBox(
                      width: 56,
                      height: 70,
                      child: ColoredBox(
                        color: palette.elevatedSurface,
                        child: Icon(
                          Icons.picture_as_pdf_rounded,
                          size: 32,
                          color: palette.accent,
                        ),
                      ),
                    )
                  : Image.file(
                      File(document.pages.first),
                      key: ValueKey(
                        '${document.pages.first}:${document.editRevision}',
                      ),
                      width: 56,
                      height: 70,
                      cacheWidth: 180,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox(
                        width: 56,
                        height: 70,
                        child: Icon(Icons.description_rounded),
                      ),
                    ),
            ),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                document.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (document.isFavorite)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(
                  Icons.star_rounded,
                  size: 16,
                  color: palette.warmAccent,
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${document.isImportedPdf ? 'PDF file' : '${document.pageCount} page${document.pageCount == 1 ? '' : 's'}'} · '
              '${DateFormat.yMMMd().add_jm().format(document.modifiedAt)}',
            ),
            if (document.folder.isNotEmpty || document.tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  [
                    if (document.folder.isNotEmpty) '📁 ${document.folder}',
                    ...document.tags.take(3).map((t) => '#$t'),
                  ].join('  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: palette.accent),
                ),
              ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DocumentDetailScreen(documentId: document.id),
          ),
        ),
      ),
    );
  }
}

class DocumentDetailScreen extends ConsumerStatefulWidget {
  const DocumentDetailScreen({required this.documentId, super.key});
  final String documentId;

  @override
  ConsumerState<DocumentDetailScreen> createState() =>
      _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends ConsumerState<DocumentDetailScreen> {
  bool _working = false;
  String _workingLabel = 'Processing locally…';

  Future<void> _run(
    Future<void> Function() action, {
    String label = 'Processing locally…',
  }) async {
    setState(() {
      _working = true;
      _workingLabel = label;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openPdf(
    DocumentRecord document,
    BuildContext buttonContext,
  ) async {
    try {
      final result = await OpenFilex.open(document.pdfPath);
      if (!mounted) return;
      if (result.type != ResultType.done) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.message.isNotEmpty
                  ? 'Could not open PDF: ${result.message}'
                  : 'No PDF viewer app found on this device.',
            ),
            action: SnackBarAction(
              label: 'Share',
              onPressed: () => _sharePdf(document, buttonContext),
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not open PDF: $error')));
      }
    }
  }

  Future<void> _rename(DocumentRecord document) async {
    final controller = TextEditingController(text: document.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename document'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name != null && name.isNotEmpty) {
      await _run(
        () => ref.read(documentsProvider.notifier).rename(document.id, name),
      );
    }
  }

  Future<void> _editFolder(DocumentRecord document) async {
    final controller = TextEditingController(text: document.folder);
    final folder = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Folder'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g., School, Receipts, Work (empty for none)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (folder != null) {
      await _run(
        () =>
            ref.read(documentsProvider.notifier).setFolder(document.id, folder),
      );
    }
  }

  Future<void> _editTags(DocumentRecord document) async {
    final controller = TextEditingController(text: document.tags.join(', '));
    final raw = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit tags'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Comma-separated tags (e.g., Finance, School, 2026)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (raw != null) {
      final tags = raw.split(',').map((e) => e.trim()).toList();
      await _run(
        () => ref.read(documentsProvider.notifier).setTags(document.id, tags),
      );
    }
  }

  Rect _shareOriginFor(BuildContext originContext) {
    final box = originContext.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && !box.size.isEmpty) {
      return box.localToGlobal(Offset.zero) & box.size;
    }
    final size = MediaQuery.sizeOf(context);
    return Rect.fromLTWH(size.width / 2, size.height / 2, 1, 1);
  }

  Future<void> _sharePdf(
    DocumentRecord document,
    BuildContext buttonContext,
  ) async {
    final origin = _shareOriginFor(buttonContext);
    await _run(
      () => SharePlus.instance.share(
        ShareParams(
          text: 'Scanned locally with TAMAD',
          files: [XFile(document.pdfPath)],
          sharePositionOrigin: origin,
        ),
      ),
    );
  }

  Future<void> _exportPagesZip(
    DocumentRecord document,
    BuildContext originContext,
  ) async {
    final origin = _shareOriginFor(originContext);
    await _run(() async {
      final zipBytes = await LocalExportAndBackupService.buildPagesZipBytes(
        document.pages,
      );
      final tmp = await getTemporaryDirectory();
      final out = File(
        path.join(
          tmp.path,
          'tamad_${DocumentRepository.sanitizeFileName(document.name)}_pages.zip',
        ),
      );
      await out.writeAsBytes(zipBytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          text: '${document.name} pages (.zip)',
          files: [XFile(out.path)],
          sharePositionOrigin: origin,
        ),
      );
    });
  }

  Future<void> _appendFromGallery(DocumentRecord document) async {
    await _run(() async {
      final imgs = await ref.read(scannerProvider).importFromGallery();
      if (imgs.isEmpty) return;
      await ref.read(documentsProvider.notifier).appendPages(document.id, imgs);
    });
  }

  Future<void> _moveToTrash(DocumentRecord document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Move to Trash?'),
        content: Text(
          '"${document.name}" will be moved to Trash where you can restore or permanently delete it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Move to Trash'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(documentsProvider.notifier).moveToTrash(document.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Moved "${document.name}" to Trash.')),
        );
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _editPage(
    DocumentRecord document,
    int index,
    _PageAction action,
  ) async {
    PerspectiveQuad? quad;
    EnhancementResult? enhanceRes;
    if (action == _PageAction.crop) {
      quad = await Navigator.of(context).push<PerspectiveQuad>(
        MaterialPageRoute(
          builder: (_) => CropPageScreen(pagePath: document.pages[index]),
        ),
      );
      if (!mounted || quad == null) return;
    } else if (action == _PageAction.enhanceStudio) {
      enhanceRes = await Navigator.of(context).push<EnhancementResult>(
        MaterialPageRoute(
          builder: (_) => EnhancePageScreen(
            pagePath: document.pages[index],
            pageCount: document.pages.length,
          ),
        ),
      );
      if (!mounted || enhanceRes == null) return;
    }
    await _run(() async {
      final controller = ref.read(documentsProvider.notifier);
      switch (action) {
        case _PageAction.crop:
          await controller.perspectiveCrop(document.id, index, quad!);
          break;
        case _PageAction.enhanceStudio:
          await controller.applyEnhancement(
            document.id,
            index,
            preset: enhanceRes!.preset,
            adjustments: enhanceRes.adjustments,
            applyToAll: enhanceRes.applyToAll,
          );
          break;
        case _PageAction.rotate:
          await controller.rotate(document.id, index);
          break;
        case _PageAction.splitBook:
          await controller.splitBookPage(document.id, index);
          break;
        case _PageAction.duplicatePage:
          await controller.duplicatePage(document.id, index);
          break;
        case _PageAction.removePage:
          await controller.removePage(document.id, index);
          return;
        case _PageAction.original:
          await controller.applyFilter(document.id, index, PageFilter.original);
          break;
        case _PageAction.enhance:
          await controller.applyFilter(document.id, index, PageFilter.enhance);
          break;
        case _PageAction.grayscale:
          await controller.applyFilter(
            document.id,
            index,
            PageFilter.grayscale,
          );
          break;
        case _PageAction.blackWhite:
          await controller.applyFilter(
            document.id,
            index,
            PageFilter.blackWhite,
          );
          break;
        case _PageAction.restoreRaw:
          await controller.restoreOriginalCapture(document.id, index);
          break;
      }
      // Evict all page images in this document so Home/Library/Detail thumbnails update immediately.
      for (final p in document.pages) {
        await FileImage(File(p)).evict();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final items =
        ref.watch(documentsProvider).value ?? const <DocumentRecord>[];
    final matches = items.where((item) => item.id == widget.documentId);
    if (matches.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('This document is no longer available.')),
      );
    }
    final document = matches.first;
    final paperLabel = TamadPaperSize.fromId(document.paperSizeId).label;

    return Scaffold(
      appBar: AppBar(
        title: Text(document.name),
        actions: [
          IconButton(
            tooltip: document.isFavorite ? 'Remove favorite' : 'Favorite',
            onPressed: _working
                ? null
                : () => ref
                      .read(documentsProvider.notifier)
                      .toggleFavorite(document.id),
            icon: Icon(
              document.isFavorite
                  ? Icons.star_rounded
                  : Icons.star_outline_rounded,
              color: document.isFavorite ? palette.warmAccent : null,
            ),
          ),
          IconButton(
            tooltip: 'Rename document',
            onPressed: _working ? null : () => _rename(document),
            icon: const Icon(Icons.edit_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'More document actions',
            enabled: !_working,
            onSelected: (value) async {
              switch (value) {
                case 'folder':
                  await _editFolder(document);
                  break;
                case 'tags':
                  await _editTags(document);
                  break;
                case 'duplicate':
                  await _run(
                    () => ref
                        .read(documentsProvider.notifier)
                        .duplicate(document.id),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Document duplicated.')),
                    );
                  }
                  break;
                case 'zip':
                  await _exportPagesZip(document, context);
                  break;
                case 'stitch':
                  if (!context.mounted) return;
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          CollageAndStitchScreen(initialPaths: document.pages),
                    ),
                  );
                  break;
                case 'trash':
                  await _moveToTrash(document);
                  break;
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'folder', child: Text('Set folder')),
              const PopupMenuItem(value: 'tags', child: Text('Edit tags')),
              const PopupMenuItem(
                value: 'duplicate',
                child: Text('Duplicate document'),
              ),
              if (!document.isImportedPdf) ...[
                const PopupMenuItem(
                  value: 'zip',
                  child: Text('Export page images (.zip)'),
                ),
                const PopupMenuItem(
                  value: 'stitch',
                  child: Text('Collage / Long stitch'),
                ),
              ],
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'trash',
                child: Text(
                  'Move to Trash',
                  style: TextStyle(color: palette.error),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Builder(
                    builder: (btnCtx) => FilledButton.icon(
                      onPressed: _working
                          ? null
                          : () => _openPdf(document, btnCtx),
                      icon: const Icon(Icons.picture_as_pdf_rounded),
                      label: const Text('Open PDF'),
                    ),
                  ),
                  Builder(
                    builder: (buttonContext) => OutlinedButton.icon(
                      onPressed: _working
                          ? null
                          : () => _sharePdf(document, buttonContext),
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('Share'),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _working
                        ? null
                        : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  OcrStudioScreen(documentId: document.id),
                            ),
                          ),
                    icon: const Icon(Icons.text_snippet_rounded),
                    label: Text(
                      document.ocrText.isEmpty ? 'OCR Studio' : 'OCR & Export',
                    ),
                  ),
                ],
              ),
              if (!document.isImportedPdf) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.aspect_ratio_rounded, size: 16),
                      label: Text('Layout · $paperLabel'),
                      onPressed: _working
                          ? null
                          : () async {
                              final opts = await Navigator.of(context)
                                  .push<PdfBuildOptions>(
                                    MaterialPageRoute(
                                      builder: (_) => PdfLayoutSettingsScreen(
                                        document: document,
                                      ),
                                    ),
                                  );
                              if (opts != null && mounted) {
                                await _run(
                                  () => ref
                                      .read(documentsProvider.notifier)
                                      .rebuildWithOptions(document.id, opts),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'PDF rebuilt (${opts.paperSize.label}).',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.draw_rounded, size: 16),
                      label: const Text('Sign & stamp'),
                      onPressed: _working
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    SignatureAndStampScreen(document: document),
                              ),
                            ),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.compress_rounded, size: 16),
                      label: const Text('Compress'),
                      onPressed: _working
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    CompressPdfScreen(document: document),
                              ),
                            ),
                    ),
                    if (document.pages.length > 1)
                      ActionChip(
                        avatar: const Icon(Icons.call_split_rounded, size: 16),
                        label: const Text('Split'),
                        onPressed: _working
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      SplitDocumentScreen(document: document),
                                ),
                              ),
                      ),
                  ],
                ),
              ],
              if (document.ocrText.isNotEmpty) ...[
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Recognized text (embedded)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Copy all text',
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: document.ocrText),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Copied all recognized text.',
                                              ),
                                            ),
                                          );
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 18,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => OcrStudioScreen(
                                        documentId: document.id,
                                      ),
                                    ),
                                  ),
                                  child: const Text('Edit / Export'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 220),
                          child: SingleChildScrollView(
                            child: SelectableText(document.ocrText),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (document.isImportedPdf) ...[
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Imported PDF file',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Original bytes are preserved untouched. Convert pages to editable images locally to run OCR, crop, enhance, merge, sign, or compress.',
                          style: TextStyle(
                            color: palette.secondaryText,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: _working
                              ? null
                              : () async {
                                  await _run(() async {
                                    final converted = await ref
                                        .read(documentsProvider.notifier)
                                        .convertImportedPdfToEditablePages(
                                          document.id,
                                        );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Rendered ${converted.pageCount} editable page(s) locally.',
                                          ),
                                        ),
                                      );
                                      Navigator.of(context).pushReplacement(
                                        MaterialPageRoute(
                                          builder: (_) => DocumentDetailScreen(
                                            documentId: converted.id,
                                          ),
                                        ),
                                      );
                                    }
                                  });
                                },
                          icon: const Icon(Icons.layers_rounded),
                          label: const Text('Convert PDF to editable pages'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (!document.isImportedPdf) ...[
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Pages (${document.pages.length})',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    TextButton.icon(
                      onPressed: _working
                          ? null
                          : () => _appendFromGallery(document),
                      icon: const Icon(Icons.add_photo_alternate_rounded),
                      label: const Text('Add pages'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: document.pages.length,
                  onReorderItem: _working
                      ? (_, _) {}
                      : (oldIndex, newIndex) => _run(
                          () => ref
                              .read(documentsProvider.notifier)
                              .reorder(document.id, oldIndex, newIndex),
                        ),
                  itemBuilder: (context, index) => Card(
                    key: ValueKey(document.pages[index]),
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          if (index == 0)
                            Hero(
                              tag: 'document-preview:${document.id}',
                              transitionOnUserGestures: true,
                              child: Material(
                                color: Colors.transparent,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.file(
                                    File(document.pages[index]),
                                    key: ValueKey(
                                      '${document.pages[index]}:${document.editRevision}',
                                    ),
                                    width: 80,
                                    height: 102,
                                    cacheWidth: 240,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const SizedBox(
                                      width: 80,
                                      height: 102,
                                      child: Icon(Icons.broken_image_outlined),
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.file(
                                File(document.pages[index]),
                                key: ValueKey(
                                  '${document.pages[index]}:${document.editRevision}',
                                ),
                                width: 80,
                                height: 102,
                                cacheWidth: 240,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const SizedBox(
                                  width: 80,
                                  height: 102,
                                  child: Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Page ${index + 1}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Drag handle to reorder · Tap tune to crop or enhance',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: palette.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<_PageAction>(
                            tooltip: 'Edit page',
                            enabled: !_working,
                            icon: const Icon(Icons.tune_rounded),
                            onSelected: (action) =>
                                _editPage(document, index, action),
                            itemBuilder: (_) => [
                              const PopupMenuItem(
                                value: _PageAction.crop,
                                child: Text('Crop page'),
                              ),
                              const PopupMenuItem(
                                value: _PageAction.enhanceStudio,
                                child: Text('Enhance studio (10 presets)'),
                              ),
                              const PopupMenuItem(
                                value: _PageAction.rotate,
                                child: Text('Rotate clockwise'),
                              ),
                              const PopupMenuItem(
                                value: _PageAction.splitBook,
                                child: Text('Split 2-page book spread'),
                              ),
                              const PopupMenuItem(
                                value: _PageAction.duplicatePage,
                                child: Text('Duplicate page'),
                              ),
                              if (document.pages.length > 1)
                                const PopupMenuItem(
                                  value: _PageAction.removePage,
                                  child: Text('Remove page'),
                                ),
                              const PopupMenuDivider(),
                              const PopupMenuItem(
                                value: _PageAction.original,
                                child: Text('Original color'),
                              ),
                              const PopupMenuItem(
                                value: _PageAction.enhance,
                                child: Text('Enhance contrast'),
                              ),
                              const PopupMenuItem(
                                value: _PageAction.grayscale,
                                child: Text('Grayscale'),
                              ),
                              const PopupMenuItem(
                                value: _PageAction.blackWhite,
                                child: Text('Black and white'),
                              ),
                              const PopupMenuDivider(),
                              const PopupMenuItem(
                                value: _PageAction.restoreRaw,
                                child: Text('Restore untouched capture'),
                              ),
                            ],
                          ),
                          const Icon(Icons.drag_handle_rounded),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (_working)
            Positioned.fill(
              child: TamadProcessingOverlay(
                message: _workingLabel,
                detail: 'Your original pages stay on this device.',
              ),
            ),
        ],
      ),
    );
  }
}

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({
    required this.onIdScan,
    required this.onBookScan,
    required this.onOpenScreen,
    super.key,
  });
  final VoidCallback onIdScan;
  final VoidCallback onBookScan;
  final void Function(Widget screen) onOpenScreen;

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text(
            'Tools',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            'Every tool below runs 100% locally on your device at ₱0 cost.',
            style: TextStyle(color: palette.secondaryText),
          ),
          const SizedBox(height: 18),
          _ToolCard(
            icon: Icons.badge_rounded,
            title: 'ID card 1-page printable sheet',
            subtitle: 'Place front and back ID photos at actual ID-1 dimensions on A4, Letter, or Philippine Long Bond.',
            actionLabel: 'Open',
            onTap: () => onOpenScreen(const IdCardLayoutScreen()),
          ),
          _ToolCard(
            icon: Icons.camera_alt_rounded,
            title: 'ID card quick camera scan',
            subtitle: 'Capture front and back directly into a 2-page PDF.',
            actionLabel: 'Scan',
            onTap: onIdScan,
          ),
          _ToolCard(
            icon: Icons.menu_book_rounded,
            title: 'Book spread scan',
            subtitle: 'Capture two facing pages with spine guide, then split cleanly into individual pages.',
            actionLabel: 'Scan',
            onTap: onBookScan,
          ),
          _ToolCard(
            icon: Icons.call_merge_rounded,
            title: 'Merge documents',
            subtitle: 'Combine 2 or more scanned documents into a single ordered PDF.',
            actionLabel: 'Merge',
            onTap: () => onOpenScreen(const MergeDocumentsScreen()),
          ),
          _ToolCard(
            icon: Icons.edit_note_rounded,
            title: 'Text to PDF (PH Long Bond / A4)',
            subtitle: 'Turn typed or pasted notes into a clean formatted PDF with page numbers.',
            actionLabel: 'Create',
            onTap: () => onOpenScreen(const TextToPdfScreen()),
          ),
          _ToolCard(
            icon: Icons.grid_view_rounded,
            title: 'ID photo print sheet',
            subtitle: 'Prepare actual-size 1×1", 2×2", or 35×45 mm multi-copy print sheets.',
            actionLabel: 'Open',
            onTap: () => onOpenScreen(const IdPhotoMakerScreen()),
          ),
          _ToolCard(
            icon: Icons.view_quilt_rounded,
            title: 'Collage & long image stitcher',
            subtitle: 'Arrange images into grids or stitch screenshots into one vertical JPG/PDF.',
            actionLabel: 'Open',
            onTap: () => onOpenScreen(const CollageAndStitchScreen()),
          ),
          _ToolCard(
            icon: Icons.shield_rounded,
            title: 'Privacy, duplicates & local backup',
            subtitle: 'Inspect storage, check SHA-256 duplicates, and export/restore verified local ZIP backups.',
            actionLabel: 'Open',
            onTap: () => onOpenScreen(const PrivacyAndBackupScreen()),
          ),
          _ToolCard(
            icon: Icons.delete_outline_rounded,
            title: 'Trash & recovery',
            subtitle: 'Restore recently deleted documents or permanently clear space.',
            actionLabel: 'Open',
            onTap: () => onOpenScreen(const TrashScreen()),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: palette.elevatedSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              'Per-document tools (4-corner perspective crop, 10-preset Enhance Studio, Searchable OCR + TXT/DOCX/CSV/Receipt/VCF exports, Split, Compress, Sign & Stamp, Watermark, and Paper Size) are available directly inside any opened document. Cloud sync, remote AI, and PDF password encryption are intentionally excluded under TAMAD’s strict zero-cost offline policy.',
              style: TextStyle(fontSize: 12, color: palette.secondaryText),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: palette.accent.withValues(alpha: 0.16),
                foregroundColor: palette.accent,
                child: Icon(icon),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: onTap, child: Text(actionLabel)),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _configurePin(BuildContext context, WidgetRef ref) async {
    final settings =
        ref.read(appSettingsProvider).value ?? const TamadAppSettings();
    if (settings.hasPinLock) {
      final disable = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Remove local PIN lock?'),
          content: const Text(
            'TAMAD will open without asking for a PIN on this device.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove PIN'),
            ),
          ],
        ),
      );
      if (disable == true) {
        await ref.read(appSettingsProvider.notifier).clearPin();
      }
      return;
    }

    final controller = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Set 4–6 digit local PIN'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(hintText: 'Enter 4 to 6 digits'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save PIN'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (pin != null && pin.isNotEmpty) {
      try {
        await ref.read(appSettingsProvider.notifier).setPin(pin);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Local PIN lock enabled.')),
          );
        }
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$error')));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.tamad;
    final settings =
        ref.watch(appSettingsProvider).value ?? const TamadAppSettings();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text(
            'Settings',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 18),
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Appearance',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                      ),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (v) => ref
                        .read(appSettingsProvider.notifier)
                        .setThemeMode(v.first),
                  ),
                ],
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Default paper size',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children:
                        [
                          TamadPaperSize.a4,
                          TamadPaperSize.letter,
                          TamadPaperSize.phLongBond,
                          TamadPaperSize.legal,
                        ].map((size) {
                          return ChoiceChip(
                            label: Text(size.label),
                            selected: settings.defaultPaperSizeId == size.id,
                            onSelected: (_) => ref
                                .read(appSettingsProvider.notifier)
                                .setDefaultPaperSize(size.id),
                          );
                        }).toList(),
                  ),
                ],
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: Icon(
                settings.hasPinLock
                    ? Icons.lock_rounded
                    : Icons.lock_open_rounded,
                color: palette.accent,
              ),
              title: const Text(
                'Local App PIN Lock',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                settings.hasPinLock
                    ? 'Enabled (salted SHA-256 stored locally). Tap to disable.'
                    : 'Optional 4–6 digit PIN to protect documents on launch.',
              ),
              trailing: TextButton(
                onPressed: () => _configurePin(context, ref),
                child: Text(settings.hasPinLock ? 'Remove' : 'Set PIN'),
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: Icon(
                Icons.shield_rounded,
                color: palette.secondaryAccent,
              ),
              title: const Text(
                'Privacy dashboard & local backup',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: const Text(
                'Storage breakdown, cache cleanup, duplicate check, and ZIP backup/restore.',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const PrivacyAndBackupScreen(),
                ),
              ),
            ),
          ),
          const _InfoRow(
            icon: Icons.cloud_off_rounded,
            title: 'Zero-cost offline guarantee',
            subtitle: 'TAMAD has no sign-in, ads, subscription, telemetry, cloud uploads, or forced watermark. Android declares zero internet permission.',
          ),
          const _InfoRow(
            icon: Icons.info_outline_rounded,
            title: 'Local engines',
            subtitle: 'Android: CameraX + EXIF-corrected bundled Tesseract OCR + native PdfRenderer. iOS: VisionKit + Apple Vision OCR + PDFKit. Shared pure-Dart projective homography, enhancement studio, and searchable PDF builder.',
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'TAMAD 2.0.0 (5000) · Less work. More done.',
              style: TextStyle(color: palette.mutedText, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: ListTile(
      contentPadding: const EdgeInsets.all(16),
      leading: Icon(icon),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Text(subtitle),
      ),
    ),
  );
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: context.tamad.accent),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}
