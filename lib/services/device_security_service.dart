import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class DeviceSecurityService {
  static const String _hiddenFileName = '.sys_config_bsm'; // Hidden file for Activation Key
  static const String _trialFileName = '.sys_trial_bsm'; // Hidden file for Trial Start Date
  static const String _timeFileName = '.sys_time_bsm';  // Hidden file for Last Run Time (Anti-Tamper)

  /// Gets a unique ID for this device (Android ID)
  static Future<String> getUniqueDeviceId() async {
    final deviceInfo = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final androidInfo = await deviceInfo.androidInfo;
      return androidInfo.id; // Unique ID for the device
    } else if (Platform.isWindows) {
      // Fallback for Windows development
      final windowsInfo = await deviceInfo.windowsInfo;
      return windowsInfo.deviceId;
    }
    return 'unknown_device_id';
  }

  /// encrypts and saves the activation key to a hidden public file
  static Future<void> saveActivationKeySecurely(String activationKey) async {
    await _saveDataToHiddenFile(_hiddenFileName, activationKey);
  }

  /// Reads and decrypts the activation key from the hidden file
  static Future<String?> getEncryptedActivationKey() async {
    return await _readDataFromHiddenFile(_hiddenFileName);
  }

  /// Saves the trial start date securely
  static Future<void> saveTrialStartDateSecurely(DateTime date) async {
    await _saveDataToHiddenFile(_trialFileName, date.toIso8601String());
  }

  /// Reads the trial start date securely
  static Future<DateTime?> getTrialStartDateSecurely() async {
    final dateStr = await _readDataFromHiddenFile(_trialFileName);
    if (dateStr == null) return null;
    return DateTime.tryParse(dateStr);
  }

  /// Saves the last run time securely to detect time tampering
  static Future<void> saveLastRunTimeSecurely(DateTime date) async {
    await _saveDataToHiddenFile(_timeFileName, date.toIso8601String());
  }

  /// Reads the last run time securely
  static Future<DateTime?> getLastRunTimeSecurely() async {
    final dateStr = await _readDataFromHiddenFile(_timeFileName);
    if (dateStr == null) return null;
    return DateTime.tryParse(dateStr);
  }

  // --- Core: Save/Read logic ---

  static Future<void> _saveDataToHiddenFile(String fileName, String data) async {
    try {
      final deviceId = await getUniqueDeviceId();
      if (deviceId == 'unknown_device_id') return;

      final encryptedData = _encryptData(data, deviceId);
      final directory = await _getPublicStorageDirectory();
      if (directory != null) {
        final file = File('${directory.path}/$fileName');
        await file.writeAsString(encryptedData);
        print("Secure Storage: $fileName saved.");
      }
    } catch (e) {
      print("Secure Storage Error (Save $fileName): $e");
    }
  }

  static Future<String?> _readDataFromHiddenFile(String fileName) async {
    try {
      final directory = await _getPublicStorageDirectory();
      if (directory == null) return null;

      final file = File('${directory.path}/$fileName');
      if (!await file.exists()) return null;

      final encryptedContent = await file.readAsString();
      if (encryptedContent.isEmpty) return null;

      final deviceId = await getUniqueDeviceId();
      return _decryptData(encryptedContent, deviceId);
    } catch (e) {
      print("Secure Storage Error (Read $fileName): $e");
      return null;
    }
  }

  /// Request storage permissions
  static Future<bool> requestStoragePermission() async {
    if (!Platform.isAndroid) return true;

    // For Android 11+ (API 30+)
    if (await Permission.manageExternalStorage.request().isGranted) {
      return true;
    }

    // For older Android versions
    if (await Permission.storage.request().isGranted) {
      return true;
    }
    
    return false;
  }

  // --- Helper: Encryption ---
  static String _encryptData(String plainText, String keyString) {
    // Pad key to 32 chars (256 bits)
    final key = encrypt.Key.fromUtf8(_padKey(keyString));
    final iv = encrypt.IV.fromLength(16); // Fixed IV for simplicity or generate random and prepend
    final encrypter = encrypt.Encrypter(encrypt.AES(key));
    
    final encrypted = encrypter.encrypt(plainText, iv: iv);
    // Format: IV_Base64:Encrypted_Base64
    return '${iv.base64}:${encrypted.base64}'; 
  }

  static String? _decryptData(String encryptedFull, String keyString) {
    try {
      final parts = encryptedFull.split(':');
      if (parts.length != 2) return null;

      final iv = encrypt.IV.fromBase64(parts[0]);
      final encrypted = encrypt.Encrypted.fromBase64(parts[1]);
      
      final key = encrypt.Key.fromUtf8(_padKey(keyString));
      final encrypter = encrypt.Encrypter(encrypt.AES(key));

      return encrypter.decrypt(encrypted, iv: iv);
    } catch (e) {
      print("Decryption failed (likely wrong device): $e");
      return null;
    }
  }

  static String _padKey(String input) {
    if (input.length >= 32) return input.substring(0, 32);
    return input.padRight(32, '#');
  }

  // --- Helper: Get Public Directory ---
  static Future<Directory?> _getPublicStorageDirectory() async {
    if (Platform.isAndroid) {
      // Use external storage directory (e.g., /storage/emulated/0/Documents)
      Directory? dir = Directory('/storage/emulated/0/Documents');
      if (!await dir.exists()) {
        dir = await getExternalStorageDirectory(); // Fallback to app-specific if general fails
      }
      return dir;
    }
    return getApplicationDocumentsDirectory();
  }
}
