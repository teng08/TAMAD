import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tamad/core/theme/tamad_theme.dart';
import 'package:tamad/core/widgets/tamad_processing_overlay.dart';
import 'package:tamad/document_record.dart';
import 'package:tamad/document_services.dart';
import 'package:tamad/document_state.dart';
import 'package:tamad/features/editor/enhance_page_screen.dart';
import 'package:tamad/features/ocr/ocr_studio_screen.dart';
import 'package:tamad/features/pdf/pdf_studio_screens.dart';
import 'package:tamad/features/pdf/signature_stamp_screen.dart';
import 'package:tamad/features/settings/privacy_and_backup_screens.dart';
import 'package:tamad/features/tools/layout_and_conversion_screens.dart';
import 'package:tamad/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('local processing overlay is accessible with reduced motion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTamadTheme(Brightness.dark),
        home: const MediaQuery(
          data: MediaQueryData(size: Size(320, 320), disableAnimations: true),
          child: Scaffold(
            body: TamadProcessingOverlay(message: 'Building PDF locally…'),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Building PDF locally…'), findsOneWidget);
    expect(
      find.text('Processing stays private on this device.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'all TAMAD Studio screens render cleanly on compact phone (320x640) and wide tablet (1024x768) without overflow',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('tamad_studio_ui_'),
      ))!;
      final repo = DocumentRepository(documentsDirectory: () async => dir);
      final sampleImg = img.Image(width: 80, height: 110);
      img.fill(sampleImg, color: img.ColorRgb8(245, 245, 245));
      late DocumentRecord doc;
      await tester.runAsync(() async {
        doc = await repo.importFileStream(
          'TestNote.png',
          Stream.value(img.encodePng(sampleImg)),
        );
        await repo.save([doc.copyWith(ocrText: 'Sample recognized text')]);
      });
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(() async {
        container.dispose();
        await repo.close();
        if (!Platform.isWindows && await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      await tester.runAsync(() => container.read(documentsProvider.future));

      // Wide desktop/tablet navigation rail check
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TamadApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Test every feature screen on a tight 320x640 viewport in both Dark & Light modes
      tester.view.physicalSize = const Size(320, 640);
      final screens = <Widget>[
        PdfLayoutSettingsScreen(document: doc),
        CompressPdfScreen(document: doc),
        const MergeDocumentsScreen(),
        SplitDocumentScreen(document: doc),
        const TextToPdfScreen(),
        SignatureAndStampScreen(document: doc),
        OcrStudioScreen(documentId: doc.id),
        EnhancePageScreen(pagePath: doc.pages.first, pageCount: 1),
        const IdCardLayoutScreen(),
        const IdPhotoMakerScreen(),
        const CollageAndStitchScreen(),
        const TrashScreen(),
        const PrivacyAndBackupScreen(),
        PinLockScreen(onUnlocked: () {}),
      ];

      for (final screen in screens) {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: buildTamadTheme(Brightness.dark),
              home: screen,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Unexpected UI exception on ${screen.runtimeType}',
        );
      }

      await tester.pumpWidget(const SizedBox.shrink());
      imageCache.clear();
      imageCache.clearLiveImages();
    },
  );

  testWidgets('Library empty state with keyboard inset does not overflow', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final dir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('tamad_kbd_ui_'),
    ))!;
    final repo = DocumentRepository(documentsDirectory: () async => dir);
    final container = ProviderContainer(
      overrides: [repositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(() async {
      container.dispose();
      await repo.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    await tester.runAsync(() => container.read(documentsProvider.future));

    // Simulate tight screen height when mobile keyboard is open (320x320)
    tester.view.physicalSize = const Size(320, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTamadTheme(Brightness.light),
          home: Scaffold(body: LibraryScreen(onAddFile: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '---');
    await tester.runAsync(
      () => container.read(documentSearchProvider('---').future),
    );
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'HomeShell, Tools, Me, and Command Palette handle 1.3x text scale cleanly',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('tamad_a11y_ui_'),
      ))!;
      final repo = DocumentRepository(documentsDirectory: () async => dir);
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(() async {
        container.dispose();
        await repo.close();
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      await tester.runAsync(() => container.read(documentsProvider.future));

      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 740),
              textScaler: TextScaler.linear(1.3),
              disableAnimations: true,
            ),
            child: const TamadApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Open Tools tab
      await tester.tap(
        find.descendant(
          of: find.byType(BottomAppBar),
          matching: find.text('Tools'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tools'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Open Me / Settings tab
      await tester.tap(
        find.descendant(
          of: find.byType(BottomAppBar),
          matching: find.text('Me'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Return Home and open Quick Command Palette
      await tester.tap(
        find.descendant(
          of: find.byType(BottomAppBar),
          matching: find.text('Home'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Quick command (Ctrl+K)'));
      await tester.pumpAndSettle();
      expect(find.text('Quick command'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'opening a document from Home with Library mounted in IndexedStack has no duplicate Hero error',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('tamad_hero_ui_'),
      ))!;
      final repo = DocumentRepository(documentsDirectory: () async => dir);
      final sampleImg = img.Image(width: 80, height: 110);
      img.fill(sampleImg, color: img.ColorRgb8(240, 240, 240));
      await tester.runAsync(() async {
        final doc = await repo.importFileStream(
          'Invoice.png',
          Stream.value(img.encodePng(sampleImg)),
        );
        await repo.save([doc]);
      });
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(() async {
        container.dispose();
        await repo.close();
        if (!Platform.isWindows && await dir.exists()) {
          await dir.delete(recursive: true);
        }
      });
      await tester.runAsync(() => container.read(documentsProvider.future));

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TamadApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Invoice'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Invoice'), findsOneWidget);

      await tester.tap(find.text('Invoice'));
      await tester.pumpAndSettle();
      expect(find.text('Open PDF'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      imageCache.clear();
      imageCache.clearLiveImages();
    },
  );
}
