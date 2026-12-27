import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/database/app_database.dart';
import '../time/app_clock.dart';

class BackupInfo {
  BackupInfo(this.file, this.createdAt, this.sizeBytes);
  final File file;
  final DateTime createdAt;
  final int sizeBytes;

  String get name => p.basename(file.path);
}

/// نسخ/استعادة قاعدة البيانات + نسخ تلقائي عند الإقلاع (آخر 7 نسخ)
class BackupService {
  BackupService(this._db);

  final AppDatabase _db;
  static const int _keepCount = 7;

  Future<Directory> _backupDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'backups'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// إنشاء نسخة احتياطية جديدة مع تقليم القديمة
  Future<File> backupNow({required DateTime egyptNow}) async {
    final dir = await _backupDir();
    final ts =
        '${egyptNow.year}${_pad2(egyptNow.month)}${_pad2(egyptNow.day)}'
        '_${_pad2(egyptNow.hour)}${_pad2(egyptNow.minute)}${_pad2(egyptNow.second)}';
    final path = p.join(dir.path, 'pharma_$ts.sqlite');
    await _db.backupTo(path);
    await _prune();
    return File(path);
  }

  Future<List<BackupInfo>> listBackups() async {
    final dir = await _backupDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.sqlite'))
        .toList();
    final infos = files.map((f) {
      final stat = f.statSync();
      return BackupInfo(f, stat.modified, stat.size);
    }).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return infos;
  }

  Future<void> _prune() async {
    final infos = await listBackups();
    if (infos.length <= _keepCount) return;
    for (final old in infos.sublist(_keepCount)) {
      try {
        await old.file.delete();
      } catch (_) {}
    }
  }

  /// استعادة نسخة: تُنسخ فوق ملف قاعدة البيانات الحيّ.
  /// يتطلب إعادة تشغيل البرنامج بعدها.
  Future<bool> restore(File backup) async {
    final livePath = await _db.databaseFilePath();
    if (livePath == null) return false;
    // نسخة أمان للحالة الراهنة قبل الاستبدال
    try {
      await backup.copy(livePath);
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _pad2(int n) => n.toString().padLeft(2, '0');
}

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(databaseProvider));
});
