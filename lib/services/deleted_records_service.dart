import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

/// Service to track deleted records for sync
/// When a record is deleted locally, it's added here.
/// During sync, these records are deleted from the server.
class DeletedRecordsService {
  static const String _key = 'deleted_records';
  
  /// Add a deleted record to tracking
  static Future<void> trackDeletion({
    required String tableName,
    required String invoicePrefix,
    required int localId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final records = await getDeletedRecords();
    
    records.add({
      'table': tableName,
      'invoice_prefix': invoicePrefix,
      'local_id': localId,
      'deleted_at': DateTime.now().toIso8601String(),
    });
    
    await prefs.setString(_key, jsonEncode(records));
  }
  
  /// Get all deleted records pending sync
  static Future<List<Map<String, dynamic>>> getDeletedRecords() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_key);
    if (json == null) return [];
    
    final List<dynamic> decoded = jsonDecode(json);
    return decoded.cast<Map<String, dynamic>>();
  }
  
  /// Clear all tracked deletions after successful sync
  static Future<void> clearDeletedRecords() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
  
  /// Remove specific records after they're synced
  static Future<void> removeRecords(List<Map<String, dynamic>> synced) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await getDeletedRecords();
    
    // Keep only records not in synced list
    all.removeWhere((record) => synced.any((s) =>
      s['table'] == record['table'] &&
      s['invoice_prefix'] == record['invoice_prefix'] &&
      s['local_id'] == record['local_id']
    ));
    
    await prefs.setString(_key, jsonEncode(all));
  }
}
