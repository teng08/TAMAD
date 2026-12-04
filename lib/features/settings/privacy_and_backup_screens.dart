import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/export/export_backup_service.dart';
import '../../core/security/app_settings_service.dart';
import '../../core/theme/tamad_theme.dart';
import '../../document_record.dart';
import '../../document_state.dart';

/// Optional local PIN lock screen (salted SHA-256 hash stored on-device only).
class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({required this.onUnlocked, super.key});
  final VoidCallback onUnlocked;

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  final _pinController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _attemptUnlock() {
    final ok = ref
        .read(appSettingsProvider.notifier)
        .verifyPin(_pinController.text.trim());
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Incorrect PIN. Please try again.');
      _pinController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_rounded, size: 42, color: palette.accent),
                      const SizedBox(height: 12),
                      const Text(
                        'TAMAD is locked',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Enter your local 4–6 digit PIN to open your documents.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.secondaryText,
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: _pinController,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        onSubmitted: (_) => _attemptUnlock(),
                        decoration: InputDecoration(
                          labelText: 'PIN',
                          errorText: _error,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _attemptUnlock,
                          child: const Text('Unlock'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Trash & Recovery screen (soft-deleted documents with Restore and Permanent Delete).
class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.tamad;
    final trashed =
        (ref.watch(documentsProvider).value ?? const <DocumentRecord>[])
            .where((d) => d.isTrashed)
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trash & recovery'),
        actions: [
          if (trashed.isNotEmpty)
            TextButton(
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Empty trash permanently?'),
                    content: Text(
                      'This permanently removes ${trashed.length} document(s) from TAMAD storage and cannot be undone.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: palette.error,
                        ),
                        child: const Text('Delete all'),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await ref.read(documentsProvider.notifier).emptyTrash();
                }
              },
              child: Text(
                'Empty',
                style: TextStyle(color: palette.error),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: trashed.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.delete_outline_rounded,
                        size: 48,
                        color: palette.mutedText,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Trash is empty',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Deleted documents stay here until you restore or permanently remove them.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: palette.secondaryText),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                itemCount: trashed.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final doc = trashed[index];
                  return Card(
                    child: ListTile(
                      title: Text(
                        doc.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Deleted ${doc.trashedAt == null ? '' : DateFormat.yMMMd().format(doc.trashedAt!)}',
                      ),
                      trailing: Wrap(
                        spacing: 4,
                        children: [
                          IconButton(
                            tooltip: 'Restore',
                            onPressed: () async {
                              await ref
                                  .read(documentsProvider.notifier)
                                  .restoreFromTrash(doc.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Restored "${doc.name}".'),
                                  ),
                                );
                              }
                            },
                            icon: Icon(
                              Icons.restore_rounded,
                              color: palette.secondaryAccent,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete permanently',
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Delete permanently?'),
                                  content: Text(
                                    'Remove "${doc.name}" permanently from this device?',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: palette.error,
                                      ),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true) {
                                await ref
                                    .read(documentsProvider.notifier)
                                    .delete(doc.id);
                              }
                            },
                            icon: Icon(
                              Icons.delete_forever_rounded,
                              color: palette.error,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Privacy Dashboard, Local Storage Inspector, Duplicate Finder, and Backup/Restore Studio.
class PrivacyAndBackupScreen extends ConsumerStatefulWidget {
  const PrivacyAndBackupScreen({super.key});

  @override
  ConsumerState<PrivacyAndBackupScreen> createState() =>
      _PrivacyAndBackupScreenState();
}

class _PrivacyAndBackupScreenState
    extends ConsumerState<PrivacyAndBackupScreen> {
  StorageUsageSummary? _storage;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _refreshStorage();
  }

  Future<void> _refreshStorage() async {
    final all = ref.read(documentsProvider).value ?? const <DocumentRecord>[];
    final active = all.where((d) => !d.isTrashed).length;
    final trash = all.where((d) => d.isTrashed).length;
    final summary = await AppSettingsController.inspectStorage(
      activeCount: active,
      trashCount: trash,
    );
    if (mounted) setState(() => _storage = summary);
  }

  Future<void> _exportBackup(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final size = MediaQuery.sizeOf(context);
    final origin = (box != null && box.hasSize && !box.size.isEmpty)
        ? box.localToGlobal(Offset.zero) & box.size
        : Rect.fromLTWH(size.width / 2, size.height / 2, 1, 1);
    setState(() => _working = true);
    try {
      final zipFile = await ref
          .read(documentsProvider.notifier)
          .exportLocalBackup();
      await ref.read(appSettingsProvider.notifier).recordBackupNow();
      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          text: 'TAMAD local library backup archive',
          files: [XFile(zipFile.path)],
          sharePositionOrigin: origin,
        ),
      );
      await _refreshStorage();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup export failed: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _restoreBackup() async {
    setState(() => _working = true);
    try {
      final picked = await ref.read(scannerProvider).pickBackupZip();
      if (picked == null || picked.path == null) return;
      final zipFile = File(picked.path!);
      final preview = await LocalExportAndBackupService.inspectBackupZip(
        zipFile,
      );
      if (!mounted) return;
      if (!preview.checksumsVerified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Backup checksum verification failed. Archive may be damaged.',
            ),
          ),
        );
        return;
      }
      final mode = await showDialog<BackupConflictMode>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore local backup'),
          content: Text(
            'Verified ${preview.documentCount} document(s) and ${preview.totalFiles} file checksum(s).\n'
            'How should existing matching documents be handled?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, BackupConflictMode.skip),
              child: const Text('Skip existing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, BackupConflictMode.keepBoth),
              child: const Text('Keep both'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, BackupConflictMode.replace),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (mode == null || !mounted) return;
      final total = await ref
          .read(documentsProvider.notifier)
          .restoreLocalBackup(zipFile, mode);
      await _refreshStorage();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Library now has $total document(s).')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restore failed: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _showDuplicateChecker() async {
    final all = (ref.read(documentsProvider).value ?? const <DocumentRecord>[])
        .where((d) => !d.isTrashed)
        .toList();
    final byHash = <String, List<DocumentRecord>>{};
    for (final doc in all) {
      var hash = doc.fileHash;
      if (hash.isEmpty && File(doc.pdfPath).existsSync()) {
        hash = LocalExportAndBackupService.sha256Hex(
          await File(doc.pdfPath).readAsBytes(),
        );
      }
      if (hash.isNotEmpty) {
        byHash.putIfAbsent(hash, () => []).add(doc);
      }
    }
    final duplicateGroups = byHash.values.where((g) => g.length > 1).toList();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Exact duplicate scan (SHA-256)'),
        content: duplicateGroups.isEmpty
            ? const Text('No exact duplicate PDF files were found.')
            : SizedBox(
                width: 320,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final group in duplicateGroups)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          'Duplicate group (${group.length}):\n'
                          '${group.map((d) => '• ${d.name}').join('\n')}',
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.tamad;
    final settings =
        ref.watch(appSettingsProvider).value ?? const TamadAppSettings();
    final s = _storage;

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & local backup')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.shield_rounded, color: palette.secondaryAccent),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Zero-cost & offline guarantee',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'All scanning, OCR, PDF creation, signing, compression, and backup run strictly on your device. No accounts, cloud sync, telemetry, ads, or billing.',
                      style: TextStyle(color: palette.secondaryText, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Local storage dashboard',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: s == null
                    ? const Center(child: CircularProgressIndicator())
                    : Column(
                        children: [
                          _StatRow(
                            'Active documents',
                            '${s.documentCount} (${formatBytes(s.documentBytes)})',
                          ),
                          _StatRow(
                            'Non-destructive originals',
                            formatBytes(s.originalsBytes),
                          ),
                          _StatRow(
                            'Saved local signatures',
                            formatBytes(s.signatureBytes),
                          ),
                          _StatRow(
                            'Temporary export cache',
                            formatBytes(s.tempBytes),
                          ),
                          _StatRow('In trash', '${s.trashCount} document(s)'),
                          const Divider(height: 20),
                          _StatRow(
                            'Total TAMAD local storage',
                            formatBytes(s.totalBytes),
                            bold: true,
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _working
                      ? null
                      : () async {
                          final freed =
                              await AppSettingsController.clearTemporaryFiles();
                          await _refreshStorage();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Cleared ${formatBytes(freed)} of temporary files.',
                                ),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.cleaning_services_rounded),
                  label: const Text('Clear temp cache'),
                ),
                OutlinedButton.icon(
                  onPressed: _working ? null : _showDuplicateChecker,
                  icon: const Icon(Icons.content_copy_rounded),
                  label: const Text('Find duplicates'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'Local backup & device transfer',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              settings.lastBackupIso.isEmpty
                  ? 'No local backup exported yet. Export a verified ZIP archive with SHA-256 checksums to keep a safe manual copy.'
                  : 'Last local backup: ${DateFormat.yMMMd().add_jm().format(DateTime.parse(settings.lastBackupIso))}',
              style: TextStyle(color: palette.secondaryText, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (btnCtx) => FilledButton.icon(
                onPressed: _working ? null : () => _exportBackup(btnCtx),
                icon: const Icon(Icons.archive_rounded),
                label: Text(
                  _working ? 'Preparing archive…' : 'Export full backup (.zip)',
                ),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _working ? null : _restoreBackup,
              icon: const Icon(Icons.unarchive_rounded),
              label: const Text('Restore from backup (.zip)'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow(this.label, this.value, {this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
