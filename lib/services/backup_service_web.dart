import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database/app_database.dart';
import 'backup_models.dart';
import 'local_file_saver.dart';

class BackupService {
  BackupService._();

  static Future<SavedLocalFile> backupDatabase(AppDatabase db) async {
    throw Exception(
      'Backup file .sqlite tersedia saat dijalankan di APK Android / iOS.',
    );
  }

  static Future<RestoreDatabaseResult> restoreDatabase(
    WidgetRef ref, {
    RestoreDatabaseMode mode = RestoreDatabaseMode.replace,
  }) async {
    throw Exception(
      'Restore file .sqlite tersedia saat dijalankan di APK Android / iOS.',
    );
  }
}
