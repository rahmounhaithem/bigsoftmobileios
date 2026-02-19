import 'package:cloud_firestore/cloud_firestore.dart';

/// Service to manage Store ID verification and user slot allocation.
class StoreService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Checks if a Store ID exists and finds an available user slot.
  /// Returns: 
  ///   - `null` if store not found or no available slot.
  ///   - The slot key (e.g., 'user1', 'user2') if available.
  static Future<String?> findAvailableSlot(String storeId) async {
    try {
      print('StoreService: Checking Store ID: $storeId');
      final docRef = _firestore.collection('stores').doc(storeId);
      final docSnapshot = await docRef.get();

      print('StoreService: Document exists: ${docSnapshot.exists}');

      if (!docSnapshot.exists) {
        // Store ID does not exist
        print('StoreService: Store ID NOT FOUND - returning null');
        return null;
      }

      final data = docSnapshot.data();
      print('StoreService: Document data: $data');
      if (data == null) {
        print('StoreService: Document data is null - returning null');
        return null;
      }

      // Find the first 'userX' field with value 'UNUSED'
      // We support user1, user2, ..., user10 for now
      for (int i = 1; i <= 10; i++) {
        final slotKey = 'user$i';
        if (data.containsKey(slotKey) && data[slotKey] == 'UNUSED') {
          print('StoreService: Found available slot: $slotKey');
          return slotKey;
        }
      }

      // No available slot found
      print('StoreService: No available slot found - returning null');
      return null; 
    } catch (e) {
      print('StoreService.findAvailableSlot error: $e');
      return null;
    }
  }

  /// Checks if the user already has a slot assigned in this store.
  /// Returns the slot key if assigned, otherwise null.
  static Future<String?> checkUserSlot(String storeId, String userUid, {String? userIdentifier}) async {
    try {
      print('StoreService: checkUserSlot for userUid: $userUid, identifier: $userIdentifier');
      final docRef = _firestore.collection('stores').doc(storeId);
      final docSnapshot = await docRef.get();

      if (!docSnapshot.exists) {
        print('StoreService: Store document does not exist.');
        return null;
      }

      final data = docSnapshot.data();
      if (data == null) return null;

      for (int i = 1; i <= 10; i++) {
        final slotKey = 'user$i';
        final val = data[slotKey];
        // Check if the slot contains the UID or the username
        if (val == userUid || (userIdentifier != null && val == userIdentifier)) {
          print('StoreService: User already has slot: $slotKey (value: $val)');
          return slotKey;
        }
      }
      print('StoreService: User has no existing slot.');
      return null;
    } catch (e) {
      print('StoreService.checkUserSlot error: $e');
      return null;
    }
  }

  /// Claims a slot for a user by updating the slot value.
  /// userIdentifier can be the username or UID.
  static Future<bool> claimSlot(String storeId, String slotKey, String userIdentifier) async {
    try {
      print('StoreService: Attempting to claim slot $slotKey for $userIdentifier');
      final docRef = _firestore.collection('stores').doc(storeId);

      // Use a transaction to ensure atomicity
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(docRef);
        
        if (!snapshot.exists) {
          throw Exception('Store not found');
        }
        
        final currentValue = snapshot.data()?[slotKey];
        if (currentValue != 'UNUSED') {
          print('StoreService: Transaction failed - slot $slotKey is $currentValue, not UNUSED');
          throw Exception('Slot already taken');
        }

        transaction.update(docRef, {slotKey: userIdentifier});
      });

      print('StoreService: Slot $slotKey claimed successfully for $userIdentifier');
      return true;
    } catch (e) {
      print('StoreService.claimSlot error: $e');
      return false;
    }
  }

  /// Validates the store ID format (optional - can add custom rules).
  static bool isValidStoreIdFormat(String storeId) {
    // Basic validation: not empty, reasonable length
    return storeId.isNotEmpty && storeId.length >= 3 && storeId.length <= 50;
  }
}
