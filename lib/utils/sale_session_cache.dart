import '../database/database.dart';

class SaleSessionCache {
  // Products Cache
  static List<Product>? products;
  static int? productsCount;
  static bool productsLoaded = false;
  
  // Clients Cache
  static List<dynamic>? clients;
  static int? clientsCount;
  static bool clientsLoaded = false;

  static void clear() {
    products = null;
    productsCount = null;
    productsLoaded = false;
    clients = null;
    clientsCount = null;
    clientsLoaded = false;
  }
}
