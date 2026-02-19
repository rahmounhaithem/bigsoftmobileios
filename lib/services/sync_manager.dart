import 'dart:async';
import 'package:flutter/foundation.dart';
import 'sync_service.dart';
import 'settings_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

class SyncManager {
  static final SyncManager _instance = SyncManager._internal();
  factory SyncManager() => _instance;
  SyncManager._internal();

  Timer? _syncTimer;
  bool _isSyncing = false;
  final ValueNotifier<bool> isSyncingNotifier = ValueNotifier<bool>(false);

  /// Initialize and start if enabled
  Future<void> init() async {
    final enabled = await SettingsService.isAutoSyncEnabled();
    if (enabled) {
      startAutoSync();
    }
  }

  /// Start the periodic timer
  Future<void> startAutoSync() async {
    _syncTimer?.cancel();
    final interval = await SettingsService.getAutoSyncInterval();
    
    _syncTimer = Timer.periodic(Duration(seconds: interval), (timer) {
      _performAutoSync();
    });
    debugPrint('Auto-Sync started (Interval: ${interval}s)');
  }

  /// Stop the timer
  void stopAutoSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
    debugPrint('Auto-Sync stopped');
  }

  /// Execute the sync logic
  Future<void> _performAutoSync() async {
    if (_isSyncing) return;

    // Check connectivity before starting
    final connectivityResult = await Connectivity().checkConnectivity();
    if (connectivityResult.contains(ConnectivityResult.none)) {
      debugPrint('Auto-Sync skipped: No internet connection');
      return;
    }

    _isSyncing = true;
    isSyncingNotifier.value = true;

    try {
      debugPrint('Auto-Sync: Starting syncAll...');
      final result = await SyncService.syncAll();
      debugPrint('Auto-Sync finished: Uploaded ${result.uploaded}, Downloaded ${result.downloaded}');
    } catch (e) {
      debugPrint('Auto-Sync Error: $e');
    } finally {
      _isSyncing = false;
      isSyncingNotifier.value = false;
    }
  }

  /// Manual trigger that respects the lock
  Future<void> triggerManualSync() async {
    await _performAutoSync();
  }
}
