import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqlite3/sqlite3.dart';

import '../core/utils/formatters.dart';
import '../data/database/app_database.dart';
import '../data/database/connection/connection_native.dart';
import '../providers/app_providers.dart';

class BackupService {
  BackupService._();

  static const int _minSqliteBytes = 4096;
  static const int _maxSqliteBytes = 250 * 1024 * 1024; // 250 MB batas aman

  static const _requiredTables = {
    'payment_methods',
    'categories',
    'saving_goals',
    'transactions',
    'saving_entries',
    'budgets',
  };

  static Future<void> backupDatabase(AppDatabase db) async {
    final tempDir = await getTemporaryDirectory();
    await _cleanupOldTempBackups(tempDir);

    final stamp = Formatters.isoDate(DateTime.now());
    final filename = 'SimpleFinancialPlanner_Backup_$stamp.sqlite';
    final backupPath = p.join(tempDir.path, filename);

    await db.exportBackupTo(backupPath);
    final file = File(backupPath);

    await Share.shareXFiles(
      [XFile(file.path)],
      subject: 'Backup Database Simple Financial Planner ($stamp)',
    );
  }

  static Future<void> _cleanupOldTempBackups(Directory tempDir) async {
    try {
      await for (final entity in tempDir.list(followLinks: false)) {
        if (entity is File) {
          final base = p.basename(entity.path);
          if (base.startsWith('SimpleFinancialPlanner_Backup_') &&
              base.endsWith('.sqlite')) {
            await entity.delete();
          }
        }
      }
    } catch (_) {
      // Abaikan jika file temp sedang dikunci OS
    }
  }

  static Future<bool> restoreDatabase(WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: false,
    );
    if (result == null || result.files.isEmpty) return false;
    final pickedPath = result.files.single.path;
    if (pickedPath == null) {
      throw Exception('Lokasi file backup tidak dapat dibaca.');
    }

    final sourceFile = File(pickedPath);
    if (!await sourceFile.exists()) {
      throw Exception('File backup tidak ditemukan.');
    }

    await _validateSqliteBackupFile(sourceFile);

    final targetFile = await getDatabaseFile();
    final rollbackFile = File('${targetFile.path}.bak');
    final stagingFile = File('${targetFile.path}.tmp');
    final walFile = File('${targetFile.path}-wal');
    final shmFile = File('${targetFile.path}-shm');

    // Siapkan file staging terlebih dahulu sebelum menutup DB aktif
    if (await stagingFile.exists()) await stagingFile.delete();
    await sourceFile.copy(stagingFile.path);

    final currentDb = ref.read(databaseProvider);
    await currentDb.close();

    var hadOriginal = false;
    try {
      if (await targetFile.exists()) {
        hadOriginal = true;
        if (await rollbackFile.exists()) await rollbackFile.delete();
        await targetFile.copy(rollbackFile.path);
      }
      if (await walFile.exists()) await walFile.delete();
      if (await shmFile.exists()) await shmFile.delete();

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await stagingFile.rename(targetFile.path);

      if (await rollbackFile.exists()) {
        await rollbackFile.delete();
      }
    } catch (e) {
      // Atomic rollback: kembalikan database asli jika proses salin gagal
      try {
        if (hadOriginal && await rollbackFile.exists()) {
          if (await targetFile.exists()) await targetFile.delete();
          await rollbackFile.rename(targetFile.path);
        }
        if (await stagingFile.exists()) await stagingFile.delete();
      } catch (_) {}
      ref.invalidate(databaseProvider);
      notifyDataChanged(ref);
      throw Exception('Gagal memulihkan database (data lama tetap aman): $e');
    }

    ref.invalidate(databaseProvider);
    notifyDataChanged(ref);
    return true;
  }

  static Future<void> _validateSqliteBackupFile(File file) async {
    final size = await file.length();
    if (size < _minSqliteBytes) {
      throw Exception('File backup terlalu kecil atau rusak.');
    }
    if (size > _maxSqliteBytes) {
      throw Exception('Ukuran file backup melebihi batas aman (250 MB).');
    }

    final raf = file.openSync(mode: FileMode.read);
    try {
      final header = raf.readSync(16);
      const expected = 'SQLite format 3\x00';
      if (header.length < 16 || String.fromCharCodes(header) != expected) {
        throw Exception(
          'File yang dipilih bukan file database SQLite yang valid.',
        );
      }
    } finally {
      raf.closeSync();
    }

    final testDb = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      // Cek integritas halaman SQLite agar file korup tidak merusak aplikasi
      final integrity = testDb.select('PRAGMA quick_check(1)');
      final status = integrity.isNotEmpty
          ? (integrity.first.values.first?.toString().toLowerCase() ?? '')
          : '';
      if (status != 'ok') {
        throw Exception('File database SQLite rusak atau korup ($status).');
      }

      final rows = testDb.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final existingTables = rows.map((r) => r['name'] as String).toSet();
      final missing = _requiredTables.difference(existingTables);
      if (missing.isNotEmpty) {
        throw Exception(
          'File backup tidak cocok dengan struktur Simple Financial Planner.',
        );
      }
    } finally {
      testDb.close();
    }
  }
}
