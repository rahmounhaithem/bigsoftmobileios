import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const String _keyPrintFormat = 'print_format';
  static const String formatA4 = 'A4';
  static const String formatTicket = 'Ticket';

  // Enterprise Keys
  static const String _keyEntName = 'ent_name';
  static const String _keyEntActivity = 'ent_activity';
  static const String _keyEntPhone1 = 'ent_phone1';
  static const String _keyEntPhone2 = 'ent_phone2';
  static const String _keyEntLocation = 'ent_location';
  static const String _keyEntRC = 'ent_rc';
  static const String _keyEntNIF = 'ent_nif';
  static const String _keyEntAI = 'ent_ai';
  static const String _keyEntNIS = 'ent_nis';
  static const String _keyEntRIB = 'ent_rib';
  static const String _keyEntLogo = 'ent_logo';

  // Get saved format (default to A4)
  static Future<String> getPrintFormat() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyPrintFormat) ?? formatA4;
  }

  // Save format
  static Future<void> setPrintFormat(String format) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPrintFormat, format);
  }

  // Enterprise Data Methods
  static Future<Map<String, String>> getEnterpriseInfo() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'name': prefs.getString(_keyEntName) ?? '',
      'activity': prefs.getString(_keyEntActivity) ?? '',
      'phone1': prefs.getString(_keyEntPhone1) ?? '',
      'phone2': prefs.getString(_keyEntPhone2) ?? '',
      'location': prefs.getString(_keyEntLocation) ?? '',
      'rc': prefs.getString(_keyEntRC) ?? '',
      'nif': prefs.getString(_keyEntNIF) ?? '',
      'ai': prefs.getString(_keyEntAI) ?? '',
      'nis': prefs.getString(_keyEntNIS) ?? '',
      'rib': prefs.getString(_keyEntRIB) ?? '',
      'logo': prefs.getString(_keyEntLogo) ?? '',
    };
  }

  static Future<void> saveEnterpriseInfo(Map<String, String> info) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyEntName, info['name'] ?? '');
    await prefs.setString(_keyEntActivity, info['activity'] ?? '');
    await prefs.setString(_keyEntPhone1, info['phone1'] ?? '');
    await prefs.setString(_keyEntPhone2, info['phone2'] ?? '');
    await prefs.setString(_keyEntLocation, info['location'] ?? '');
    await prefs.setString(_keyEntRC, info['rc'] ?? '');
    await prefs.setString(_keyEntNIF, info['nif'] ?? '');
    await prefs.setString(_keyEntAI, info['ai'] ?? '');
    await prefs.setString(_keyEntNIS, info['nis'] ?? '');
    await prefs.setString(_keyEntRIB, info['rib'] ?? '');
    await prefs.setString(_keyEntLogo, info['logo'] ?? '');
  }

  // Invoice Prefix Settings
  static const String _keyInvoicePrefix = 'invoice_prefix';
  static const String _keyInvoicePrefixConfigured = 'invoice_prefix_configured';

  // Get invoice prefix (returns empty string if not set)
  static Future<String> getInvoicePrefix() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyInvoicePrefix) ?? '';
  }

  // Set invoice prefix
  static Future<void> setInvoicePrefix(String prefix) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyInvoicePrefix, prefix);
    await prefs.setBool(_keyInvoicePrefixConfigured, true);
  }

  // Check if invoice prefix has been configured
  static Future<bool> isInvoicePrefixConfigured() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyInvoicePrefixConfigured) ?? false;
  }

  // Store ID Settings (for Supabase sync)
  static const String _keyStoreId = 'store_id';
  static const String _keyLastSyncTime = 'last_sync_time';

  // Get Store ID (returns empty string if not set)
  static Future<String> getStoreId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyStoreId) ?? '';
  }

  // Set Store ID
  static Future<void> setStoreId(String storeId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStoreId, storeId);
  }

  // Get last sync time
  static Future<DateTime?> getLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getString(_keyLastSyncTime);
    if (timestamp == null) return null;
    return DateTime.tryParse(timestamp);
  }

  // Set last sync time
  static Future<void> setLastSyncTime(DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLastSyncTime, time.toIso8601String());
  }

  // ============ ACTIVATION KEYS ============
  static const String _keyIsActivated = 'is_activated';
  static const String _keyActivationKey = 'activation_key';

  // Check if app is activated
  static Future<bool> isActivated() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyIsActivated) ?? false;
  }

  // Set activation status
  static Future<void> setActivated(bool activated) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyIsActivated, activated);
  }

  // Get stored activation key
  static Future<String?> getActivationKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyActivationKey);
  }

  // Save activation key
  static Future<void> setActivationKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyActivationKey, key);
  }

  // ============ AUTO SYNC SETTINGS ============
  static const String _keyAutoSyncEnabled = 'auto_sync_enabled';
  static const String _keyAutoSyncInterval = 'auto_sync_interval'; // In seconds

  static Future<bool> isAutoSyncEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyAutoSyncEnabled) ?? false;
  }

  static Future<void> setAutoSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoSyncEnabled, enabled);
  }

  static Future<int> getAutoSyncInterval() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyAutoSyncInterval) ?? 10; // Default 10 seconds
  }

  static Future<void> setAutoSyncInterval(int interval) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyAutoSyncInterval, interval);
  }

  // ============ OTHER SETTINGS ============
  static const String _keyVenteRapide = 'vente_rapide';

  static Future<bool> isVenteRapideEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyVenteRapide) ?? false;
  }

  static Future<void> setVenteRapideEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyVenteRapide, enabled);
  }
}

