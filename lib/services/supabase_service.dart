import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'settings_service.dart';

/// SupabaseService - Manages connection to Supabase backend for multi-user sync
class SupabaseService {
  static const String _supabaseUrl = 'https://vuqgkdnuqprxrhkabkie.supabase.co';
  static const String _supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZ1cWdrZG51cXByeHJoa2Fia2llIiwicm9sZSI6ImFub24iLCJpYXQiOjE3Njk4MTEzNzUsImV4cCI6MjA4NTM4NzM3NX0.jIXMwaWd2Z4cCs_A1K-GmNDw_ttdwbbblKm12xhWxvY';
  
  static bool _isInitialized = false;
  static SupabaseClient? _client;
  
  /// Initialize Supabase - call once at app startup
  static Future<void> initialize() async {
    if (_isInitialized) return;
    
    try {
      await Supabase.initialize(
        url: _supabaseUrl,
        anonKey: _supabaseAnonKey,
      );
      _client = Supabase.instance.client;
      _isInitialized = true;
      debugPrint('✅ Supabase initialized successfully');
    } catch (e) {
      debugPrint('❌ Supabase initialization failed: $e');
      rethrow;
    }
  }
  
  /// Get Supabase client instance
  static SupabaseClient get client {
    if (!_isInitialized || _client == null) {
      throw Exception('Supabase not initialized. Call initialize() first.');
    }
    return _client!;
  }
  
  /// Check if Supabase is initialized
  static bool get isInitialized => _isInitialized;
  
  /// Get current Store ID from settings
  static Future<String> getStoreId() async {
    return await SettingsService.getStoreId();
  }
  
  /// Set Store ID and verify connection
  static Future<bool> connectToStore(String storeId) async {
    if (storeId.isEmpty) return false;
    
    try {
      // Save Store ID locally
      await SettingsService.setStoreId(storeId);
      
      // Verify store exists or create it
      final store = await client
          .from('stores')
          .select()
          .eq('store_id', storeId)
          .maybeSingle();
      
      if (store == null) {
        // Create new store entry in Supabase (safe since we validated with Firestore first)
        await client.from('stores').insert({
          'store_id': storeId,
          'created_at': DateTime.now().toIso8601String(),
        });
        debugPrint('✅ Created new store in Supabase: $storeId');
      } else {
        debugPrint('✅ Connected to existing store: $storeId');
      }
      
      return true;
    } catch (e) {
      debugPrint('❌ Failed to connect to store: $e');
      return false;
    }
  }
  
  /// Check if currently connected to a store
  static Future<bool> isConnected() async {
    final storeId = await getStoreId();
    return storeId.isNotEmpty;
  }
  
  /// Disconnect from store (clear Store ID)
  static Future<void> disconnect() async {
    await SettingsService.setStoreId('');
  }
}
