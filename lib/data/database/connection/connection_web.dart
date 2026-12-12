import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

const String kDatabaseFileName = 'simple_financial_planner.sqlite';

QueryExecutor openAppDatabaseConnection() {
  return LazyDatabase(() async {
    final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
    try {
      final fs = await IndexedDbFileSystem.open(dbName: 'sfp_web_preview');
      sqlite3.registerVirtualFileSystem(fs, makeDefault: true);
      return WasmDatabase(
        sqlite3: sqlite3,
        path: '/sfp_web_preview.db',
        fileSystem: fs,
      );
    } catch (_) {
      // Fallback aman ke InMemoryFileSystem jika browser / iframe membatasi IndexedDB
      sqlite3.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
      return WasmDatabase.inMemory(sqlite3);
    }
  });
}

Future<void> deleteFileIfExists(String path) async {
  // Tidak dipakai di web preview
}
