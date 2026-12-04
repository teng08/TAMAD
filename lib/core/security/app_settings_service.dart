import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedSignature {
  const SavedSignature({
    required this.id,
    required this.label,
    required this.filePath,
    required this.createdAt,
  });

  final String id;
  final String label;
  final String filePath;
  final DateTime createdAt;

  Map<String, Object> toJson() => {
    'id': id,
    'label': label,
    'filePath': filePath,
    'createdAt': createdAt.toIso8601String(),
  };

  factory SavedSignature.fromJson(Map<String, dynamic> json) => SavedSignature(
    id: json['id'] as String,
    label: json['label'] as String,
    filePath: json['filePath'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

class TamadAppSettings {
  const TamadAppSettings({
    this.themeMode = ThemeMode.system,
    this.pinHash = '',
    this.pinSalt = '',
    this.defaultPaperSizeId = 'a4',
    this.lastBackupIso = '',
    this.signatures = const [],
  });

  final ThemeMode themeMode;
  final String pinHash;
  final String pinSalt;
  final String defaultPaperSizeId;
  final String lastBackupIso;
  final List<SavedSignature> signatures;

  bool get hasPinLock => pinHash.isNotEmpty && pinSalt.isNotEmpty;

  TamadAppSettings copyWith({
    ThemeMode? themeMode,
    String? pinHash,
    String? pinSalt,
    String? defaultPaperSizeId,
    String? lastBackupIso,
    List<SavedSignature>? signatures,
  }) {
    return TamadAppSettings(
      themeMode: themeMode ?? this.themeMode,
      pinHash: pinHash ?? this.pinHash,
      pinSalt: pinSalt ?? this.pinSalt,
      defaultPaperSizeId: defaultPaperSizeId ?? this.defaultPaperSizeId,
      lastBackupIso: lastBackupIso ?? this.lastBackupIso,
      signatures: signatures ?? this.signatures,
    );
  }
}

class StorageUsageSummary {
  const StorageUsageSummary({
    required this.documentBytes,
    required this.originalsBytes,
    required this.signatureBytes,
    required this.tempBytes,
    required this.documentCount,
    required this.trashCount,
  });

  final int documentBytes;
  final int originalsBytes;
  final int signatureBytes;
  final int tempBytes;
  final int documentCount;
  final int trashCount;

  int get totalBytes =>
      documentBytes + originalsBytes + signatureBytes + tempBytes;
}

final appSettingsProvider =
    AsyncNotifierProvider<AppSettingsController, TamadAppSettings>(
      AppSettingsController.new,
    );

class AppSettingsController extends AsyncNotifier<TamadAppSettings> {
  static const _themeKey = 'tamad.settings.theme_mode';
  static const _pinHashKey = 'tamad.settings.pin_hash';
  static const _pinSaltKey = 'tamad.settings.pin_salt';
  static const _paperKey = 'tamad.settings.paper_size';
  static const _backupKey = 'tamad.settings.last_backup';
  static const _signaturesKey = 'tamad.settings.signatures';

  @override
  Future<TamadAppSettings> build() async {
    final prefs = await SharedPreferences.getInstance();
    final modeName = prefs.getString(_themeKey) ?? 'system';
    final themeMode = switch (modeName) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final rawSigs = prefs.getString(_signaturesKey);
    final signatures = <SavedSignature>[];
    var migratedSigs = false;
    if (rawSigs != null && rawSigs.isNotEmpty) {
      Directory? docsRoot;
      try {
        for (final item in jsonDecode(rawSigs) as List) {
          var sig = SavedSignature.fromJson(
            Map<String, dynamic>.from(item as Map),
          );
          if (!File(sig.filePath).existsSync()) {
            try {
              docsRoot ??= await getApplicationDocumentsDirectory();
              final relocated = path.join(
                docsRoot.path,
                'TAMAD_signatures',
                path.basename(sig.filePath),
              );
              if (File(relocated).existsSync()) {
                sig = SavedSignature(
                  id: sig.id,
                  label: sig.label,
                  filePath: relocated,
                  createdAt: sig.createdAt,
                );
                migratedSigs = true;
              }
            } catch (_) {}
          }
          if (File(sig.filePath).existsSync()) {
            signatures.add(sig);
          }
        }
      } catch (_) {}
      if (migratedSigs) {
        await prefs.setString(
          _signaturesKey,
          jsonEncode(signatures.map((s) => s.toJson()).toList()),
        );
      }
    }
    return TamadAppSettings(
      themeMode: themeMode,
      pinHash: prefs.getString(_pinHashKey) ?? '',
      pinSalt: prefs.getString(_pinSaltKey) ?? '',
      defaultPaperSizeId: prefs.getString(_paperKey) ?? 'a4',
      lastBackupIso: prefs.getString(_backupKey) ?? '',
      signatures: signatures,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode.name);
    final current = state.value ?? const TamadAppSettings();
    state = AsyncData(current.copyWith(themeMode: mode));
  }

  Future<void> setDefaultPaperSize(String paperId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_paperKey, paperId);
    final current = state.value ?? const TamadAppSettings();
    state = AsyncData(current.copyWith(defaultPaperSizeId: paperId));
  }

  Future<void> recordBackupNow() async {
    final now = DateTime.now().toIso8601String();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_backupKey, now);
    final current = state.value ?? const TamadAppSettings();
    state = AsyncData(current.copyWith(lastBackupIso: now));
  }

  static String _hashPin(String pin, String salt) {
    // Iterative salted SHA-256 stretching (10,000 rounds) for local PIN verification.
    List<int> digest = utf8.encode('$salt:$pin');
    for (var i = 0; i < 10000; i++) {
      digest = sha256.convert(digest).bytes;
    }
    return base64Encode(digest);
  }

  Future<void> setPin(String pin) async {
    if (pin.length < 4 || pin.length > 6 || !RegExp(r'^\d+$').hasMatch(pin)) {
      throw ArgumentError('PIN must be 4 to 6 digits.');
    }
    final rng = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final salt = base64Encode(saltBytes);
    final hash = _hashPin(pin, salt);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinSaltKey, salt);
    await prefs.setString(_pinHashKey, hash);
    final current = state.value ?? const TamadAppSettings();
    state = AsyncData(current.copyWith(pinHash: hash, pinSalt: salt));
  }

  Future<void> clearPin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pinSaltKey);
    await prefs.remove(_pinHashKey);
    final current = state.value ?? const TamadAppSettings();
    state = AsyncData(current.copyWith(pinHash: '', pinSalt: ''));
  }

  bool verifyPin(String pin) {
    final current = state.value;
    if (current == null || !current.hasPinLock) return true;
    return _hashPin(pin, current.pinSalt) == current.pinHash;
  }

  Future<SavedSignature> saveSignature(String label, List<int> pngBytes) async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory(path.join(root.path, 'TAMAD_signatures'));
    await dir.create(recursive: true);
    final id = 'sig_${DateTime.now().millisecondsSinceEpoch}';
    final file = File(path.join(dir.path, '$id.png'));
    await file.writeAsBytes(pngBytes, flush: true);
    final saved = SavedSignature(
      id: id,
      label: label.trim().isEmpty ? 'Signature' : label.trim(),
      filePath: file.path,
      createdAt: DateTime.now(),
    );
    final current = state.value ?? const TamadAppSettings();
    final updated = [saved, ...current.signatures];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _signaturesKey,
      jsonEncode(updated.map((s) => s.toJson()).toList()),
    );
    state = AsyncData(current.copyWith(signatures: updated));
    return saved;
  }

  Future<void> deleteSignature(String id) async {
    final current = state.value ?? const TamadAppSettings();
    final target = current.signatures.where((s) => s.id == id).firstOrNull;
    if (target != null) {
      final f = File(target.filePath);
      if (await f.exists()) await f.delete();
    }
    final updated = current.signatures.where((s) => s.id != id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _signaturesKey,
      jsonEncode(updated.map((s) => s.toJson()).toList()),
    );
    state = AsyncData(current.copyWith(signatures: updated));
  }

  static Future<StorageUsageSummary> inspectStorage({
    required int activeCount,
    required int trashCount,
  }) async {
    var docBytes = 0;
    var origBytes = 0;
    var sigBytes = 0;
    var tempBytes = 0;

    try {
      final root = await getApplicationDocumentsDirectory();
      final tamadDir = Directory(path.join(root.path, 'TAMAD'));
      if (await tamadDir.exists()) {
        await for (final entity in tamadDir.list(recursive: true)) {
          if (entity is File) {
            final len = await entity.length();
            if (entity.path.endsWith('.original') ||
                entity.path.endsWith('.raw')) {
              origBytes += len;
            } else {
              docBytes += len;
            }
          }
        }
      }
      final sigDir = Directory(path.join(root.path, 'TAMAD_signatures'));
      if (await sigDir.exists()) {
        await for (final entity in sigDir.list(recursive: true)) {
          if (entity is File) sigBytes += await entity.length();
        }
      }
      final tmp = await getTemporaryDirectory();
      if (await tmp.exists()) {
        await for (final entity in tmp.list()) {
          if (path.basename(entity.path).startsWith('tamad')) {
            if (entity is File) {
              tempBytes += await entity.length();
            } else if (entity is Directory) {
              await for (final f in entity.list(recursive: true)) {
                if (f is File) tempBytes += await f.length();
              }
            }
          }
        }
      }
    } catch (_) {}

    return StorageUsageSummary(
      documentBytes: docBytes,
      originalsBytes: origBytes,
      signatureBytes: sigBytes,
      tempBytes: tempBytes,
      documentCount: activeCount,
      trashCount: trashCount,
    );
  }

  static Future<int> clearTemporaryFiles() async {
    var freed = 0;
    try {
      final tmp = await getTemporaryDirectory();
      if (!await tmp.exists()) return 0;
      await for (final entity in tmp.list()) {
        if (!path.basename(entity.path).startsWith('tamad')) continue;
        try {
          if (entity is File) {
            freed += await entity.length();
            await entity.delete();
          } else if (entity is Directory) {
            await for (final f in entity.list(recursive: true)) {
              if (f is File) freed += await f.length();
            }
            await entity.delete(recursive: true);
          }
        } catch (_) {}
      }
    } catch (_) {}
    return freed;
  }
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}
