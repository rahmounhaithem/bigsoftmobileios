import 'dart:io';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';

class BackupService {
  // All database file names used by the app
  static const List<String> _dbFileNames = [
    'db.sqlite',
    'sales.db',
    'purchases.db',
    'customers.db',
    'suppliers.db',
    'client_payments.db',
    'supplier_payments.db',
  ];

  /// Creates a ZIP backup of all database files and saves it to the Downloads folder.
  /// Returns the path of the created backup file on success, or null on failure.
  static Future<String?> backupDatabases() async {
    try {
      // Request storage permission on Android
      if (Platform.isAndroid) {
        final status = await Permission.manageExternalStorage.request();
        if (!status.isGranted) {
          final storageStatus = await Permission.storage.request();
          if (!storageStatus.isGranted) {
            return null;
          }
        }
      }

      final dbFolder = await getApplicationDocumentsDirectory();

      // Build ZIP in memory
      final archive = Archive();
      for (final fileName in _dbFileNames) {
        final file = File(p.join(dbFolder.path, fileName));
        if (file.existsSync()) {
          final bytes = file.readAsBytesSync();
          final archiveFile = ArchiveFile(fileName, bytes.length, bytes);
          archive.addFile(archiveFile);
        }
      }

      final zipData = ZipEncoder().encode(archive);
      if (zipData == null) return null;

      // Save to Downloads folder
      final now = DateTime.now();
      final timestamp = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
      final backupFileName = 'BigSoft_Backup_$timestamp.zip';

      String savePath;
      if (Platform.isAndroid) {
        savePath = '/storage/emulated/0/Download/$backupFileName';
      } else {
        final docsDir = await getApplicationDocumentsDirectory();
        savePath = p.join(docsDir.path, backupFileName);
      }

      final backupFile = File(savePath);
      await backupFile.writeAsBytes(zipData);

      return savePath;
    } catch (e) {
      print('Backup error: $e');
      return null;
    }
  }

  /// Restores all database files from a ZIP backup file.
  /// Returns true on success, false on failure.
  static Future<bool> restoreDatabases(String zipFilePath) async {
    try {
      final zipFile = File(zipFilePath);
      if (!zipFile.existsSync()) return false;

      final bytes = zipFile.readAsBytesSync();
      final archive = ZipDecoder().decodeBytes(bytes);

      final dbFolder = await getApplicationDocumentsDirectory();

      for (final file in archive) {
        if (file.isFile && _dbFileNames.contains(file.name)) {
          final outFile = File(p.join(dbFolder.path, file.name));
          outFile.writeAsBytesSync(file.content as List<int>);
        }
      }

      return true;
    } catch (e) {
      print('Restore error: $e');
      return false;
    }
  }
}
