import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image_lib;
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:tamad/document_services.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('bundled OCR reads a local image', (tester) async {
    final image = image_lib.Image(width: 900, height: 220);
    image_lib.fill(image, color: image_lib.ColorRgb8(255, 255, 255));
    image_lib.drawString(
      image,
      'TAMAD TEST 123',
      font: image_lib.arial48,
      x: 45,
      y: 75,
      color: image_lib.ColorRgb8(0, 0, 0),
    );
    final directory = await getTemporaryDirectory();
    final file = File(path.join(directory.path, 'tamad_offline_ocr.png'));
    await file.writeAsBytes(image_lib.encodePng(image), flush: true);

    final recognized = await OcrService().recognize([file.path]);

    expect(recognized.toUpperCase(), contains('TAMAD'));
    expect(recognized, contains('123'));
  });
}
