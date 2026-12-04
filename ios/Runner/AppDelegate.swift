import Flutter
import PDFKit
import UIKit
import Vision
import VisionKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var ocrChannel: FlutterMethodChannel?
  private var scannerChannel: FlutterMethodChannel?
  private var pdfRenderChannel: FlutterMethodChannel?
  private lazy var documentScanner = NativeDocumentScanner()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()

    let ocr = FlutterMethodChannel(
      name: "com.tamad.tamad/ocr",
      binaryMessenger: messenger
    )
    ocrChannel = ocr
    ocr.setMethodCallHandler { call, result in
      guard call.method == "recognize" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any],
            let imagePath = arguments["imagePath"] as? String,
            FileManager.default.fileExists(atPath: imagePath) else {
        result(FlutterError(code: "invalid_image", message: "Image file is missing.", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let request = VNRecognizeTextRequest()
          request.recognitionLevel = .accurate
          request.usesLanguageCorrection = true
          let handler = VNImageRequestHandler(url: URL(fileURLWithPath: imagePath))
          try handler.perform([request])
          let text = (request.results ?? [])
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
          DispatchQueue.main.async { result(text) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "ocr_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
    }

    let scanner = FlutterMethodChannel(
      name: "com.tamad.tamad/scanner",
      binaryMessenger: messenger
    )
    scannerChannel = scanner
    scanner.setMethodCallHandler { [weak self] call, result in
      guard call.method == "scan" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let self = self else {
        result(FlutterError(code: "scanner_unavailable", message: "Scanner delegate is unavailable.", details: nil))
        return
      }
      self.documentScanner.startScan(result: result)
    }

    let pdfRender = FlutterMethodChannel(
      name: "com.tamad.tamad/pdf_render",
      binaryMessenger: messenger
    )
    pdfRenderChannel = pdfRender
    pdfRender.setMethodCallHandler { call, result in
      guard call.method == "renderPages" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any],
            let pdfPath = arguments["pdfPath"] as? String,
            FileManager.default.fileExists(atPath: pdfPath) else {
        result(FlutterError(code: "invalid_pdf", message: "PDF file is missing.", details: nil))
        return
      }
      let maxPages = (arguments["maxPages"] as? Int) ?? 30
      DispatchQueue.global(qos: .userInitiated).async {
        let url = URL(fileURLWithPath: pdfPath)
        guard let document = PDFDocument(url: url) else {
          DispatchQueue.main.async {
            result(FlutterError(code: "render_failed", message: "Could not open PDF document.", details: nil))
          }
          return
        }
        let batchDir = FileManager.default.temporaryDirectory
          .appendingPathComponent("tamad-pdf-\(UUID().uuidString)", isDirectory: true)
        do {
          try FileManager.default.createDirectory(at: batchDir, withIntermediateDirectories: true)
          let count = min(document.pageCount, max(1, maxPages))
          var paths: [String] = []
          for i in 0..<count {
            try autoreleasepool {
              guard let page = document.page(at: i) else { return }
              let rawBounds = page.bounds(for: .cropBox)
              let normalizedRotation = ((page.rotation % 360) + 360) % 360
              let isRotated90 = normalizedRotation == 90 || normalizedRotation == 270
              let pageWidth = max(1, isRotated90 ? rawBounds.height : rawBounds.width)
              let pageHeight = max(1, isRotated90 ? rawBounds.width : rawBounds.height)
              let fitScale = min(2.0, min(2400.0 / pageWidth, 3400.0 / pageHeight))
              let targetSize = CGSize(
                width: max(300, (pageWidth * fitScale).rounded()),
                height: max(300, (pageHeight * fitScale).rounded())
              )
              let renderedPage = page.thumbnail(of: targetSize, for: .cropBox)
              let format = UIGraphicsImageRendererFormat()
              format.scale = 1.0
              format.opaque = true
              let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
              let image = renderer.image { ctx in
                UIColor.white.setFill()
                ctx.fill(CGRect(origin: .zero, size: targetSize))
                let drawW = renderedPage.size.width
                let drawH = renderedPage.size.height
                let originX = (targetSize.width - drawW) / 2.0
                let originY = (targetSize.height - drawH) / 2.0
                renderedPage.draw(in: CGRect(x: originX, y: originY, width: drawW, height: drawH))
              }
              if let data = image.jpegData(compressionQuality: 0.9) {
                let outURL = batchDir.appendingPathComponent(String(format: "page_%03d.jpg", i + 1))
                try data.write(to: outURL, options: .atomic)
                paths.append(outURL.path)
              }
            }
          }
          DispatchQueue.main.async { result(paths) }
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "render_failed", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }
}

private final class NativeDocumentScanner: NSObject, VNDocumentCameraViewControllerDelegate {
  private var pendingResult: FlutterResult?

  func startScan(result: @escaping FlutterResult) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self else {
        result(FlutterError(code: "scanner_unavailable", message: "Scanner is unavailable.", details: nil))
        return
      }
      guard self.pendingResult == nil else {
        result(FlutterError(code: "scan_in_progress", message: "A scan is already open.", details: nil))
        return
      }
      #if targetEnvironment(simulator)
      result(FlutterError(
        code: "simulator_not_supported",
        message: "Document camera scanning requires a physical iPhone or iPad. You can import photos or files instead.",
        details: nil
      ))
      #else
      guard VNDocumentCameraViewController.isSupported else {
        result(FlutterError(
          code: "unsupported",
          message: "Document camera scanning is not supported on this device.",
          details: nil
        ))
        return
      }
      guard let presenter = self.topViewController() else {
        result(FlutterError(
          code: "no_view_controller",
          message: "Could not find an active screen to present the document scanner.",
          details: nil
        ))
        return
      }
      let controller = VNDocumentCameraViewController()
      controller.delegate = self
      controller.modalPresentationStyle = .fullScreen
      controller.isModalInPresentation = true
      self.pendingResult = result
      presenter.present(controller, animated: true)
      #endif
    }
  }

  #if !targetEnvironment(simulator)
  private func topViewController() -> UIViewController? {
    let windowScenes = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
    let activeScene = windowScenes.first { $0.activationState == .foregroundActive }
      ?? windowScenes.first
    let keyWindow = activeScene?.windows.first { $0.isKeyWindow }
      ?? activeScene?.windows.first
    var top = keyWindow?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
  #endif

  func documentCameraViewController(
    _ controller: VNDocumentCameraViewController,
    didFinishWith scan: VNDocumentCameraScan
  ) {
    let pageCount = scan.pageCount
    let callback = pendingResult
    pendingResult = nil
    controller.dismiss(animated: true) {
      DispatchQueue.global(qos: .userInitiated).async {
        let batchDir = FileManager.default.temporaryDirectory
          .appendingPathComponent("tamad-scan-\(UUID().uuidString)", isDirectory: true)
        do {
          try FileManager.default.createDirectory(at: batchDir, withIntermediateDirectories: true)
          var paths: [String] = []
          paths.reserveCapacity(pageCount)
          for index in 0..<pageCount {
            try autoreleasepool {
              let image = scan.imageOfPage(at: index)
              guard let data = image.jpegData(compressionQuality: 0.92) else {
                throw NSError(
                  domain: "com.tamad.tamad.scanner",
                  code: 1,
                  userInfo: [NSLocalizedDescriptionKey: "Could not encode scanned page \(index + 1)."]
                )
              }
              let fileURL = batchDir.appendingPathComponent(String(format: "page_%03d.jpg", index + 1))
              try data.write(to: fileURL, options: .atomic)
              paths.append(fileURL.path)
            }
          }
          DispatchQueue.main.async {
            callback?(paths)
          }
        } catch {
          DispatchQueue.main.async {
            callback?(FlutterError(
              code: "scan_save_failed",
              message: error.localizedDescription,
              details: nil
            ))
          }
        }
      }
    }
  }

  func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
    let callback = pendingResult
    pendingResult = nil
    controller.dismiss(animated: true) {
      callback?([String]())
    }
  }

  func documentCameraViewController(
    _ controller: VNDocumentCameraViewController,
    didFailWithError error: Error
  ) {
    let callback = pendingResult
    pendingResult = nil
    controller.dismiss(animated: true) {
      callback?(FlutterError(
        code: "scan_failed",
        message: error.localizedDescription,
        details: nil
      ))
    }
  }
}
