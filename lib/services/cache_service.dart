import 'dart:collection';

class DataCacheService {
  static final DataCacheService _instance = DataCacheService._internal();
  factory DataCacheService() => _instance;
  DataCacheService._internal();

  final Map<String, dynamic> _cache = HashMap<String, dynamic>();

  // Generic Get/Set
  void set(String key, dynamic value) {
    _cache[key] = value;
  }

  dynamic get(String key) {
    return _cache[key];
  }

  bool has(String key) {
    return _cache.containsKey(key);
  }

  void invalidate(String key) {
    _cache.remove(key);
  }

  void clear() {
    _cache.clear();
  }

  // Specialized helpers
  String getSalesCountKey(String? query, DateTime? start, DateTime? end) {
    return "sales_count_${query ?? ''}_${start?.toIso8601String() ?? 'all'}_${end?.toIso8601String() ?? 'all'}";
  }
}

final cacheService = DataCacheService();
