import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'services/settings_service.dart';
import 'services/supabase_service.dart';
import 'services/sync_service.dart';
import 'services/sync_manager.dart';
import 'services/store_service.dart';

class InvoicePrefixScreen extends StatefulWidget {
  const InvoicePrefixScreen({super.key});

  @override
  State<InvoicePrefixScreen> createState() => _InvoicePrefixScreenState();
}

class _InvoicePrefixScreenState extends State<InvoicePrefixScreen> {
  final TextEditingController _prefixController = TextEditingController();
  final TextEditingController _storeIdController = TextEditingController();
  bool _isLoading = false;
  bool _isSyncing = false;
  bool _isConnected = false;
  DateTime? _lastSyncTime;
  bool _isActivated = false;
  bool _autoSyncEnabled = false;
  int _syncInterval = 3600; // Default to 1 hour if not set

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefix = await SettingsService.getInvoicePrefix();
    final storeId = await SettingsService.getStoreId();
    final lastSync = await SettingsService.getLastSyncTime();
    final activated = await SettingsService.isActivated();
    final autoSync = await SettingsService.isAutoSyncEnabled();
    final interval = await SettingsService.getAutoSyncInterval();
    
    if (prefix.isNotEmpty) {
      _prefixController.text = prefix;
    }
    if (storeId.isNotEmpty) {
      _storeIdController.text = storeId;
      _isConnected = true;
    }
    
    if (mounted) {
      setState(() {
        _lastSyncTime = lastSync;
        _isActivated = activated;
        _autoSyncEnabled = autoSync;
        _syncInterval = interval;
      });
    }
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _storeIdController.dispose();
    super.dispose();
  }

  Future<void> _savePrefix() async {
    final prefix = _prefixController.text.trim().toUpperCase();
    
    setState(() => _isLoading = true);

    try {
      await SettingsService.setInvoicePrefix(prefix);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Identifiant enregistré avec succès"),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Erreur: $e"), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _connectToStore() async {
    final storeId = _storeIdController.text.trim();
    
    if (storeId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Veuillez entrer un Store ID"), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw Exception("Utilisateur non connecté au service d'authentification.");
      }

      final username = user.displayName ?? user.email ?? user.uid;

      // Step 1: Check if user already has a slot in this store
      String? slot = await StoreService.checkUserSlot(storeId, user.uid, userIdentifier: username);
      
      if (slot == null) {
        // Step 2: If not, try to find an available slot
        slot = await StoreService.findAvailableSlot(storeId);
        
        if (slot == null) {
          throw Exception("Identifiant du magasin invalide أو لا توجد أماكن شاغرة.");
        }

        // Step 3: Claim the slot
        final claimed = await StoreService.claimSlot(storeId, slot, username);
        if (!claimed) {
          throw Exception("Échec de la réservation de la place. Réessayez.");
        }
      }

      // Step 4: Initialize Supabase and connect
      if (!SupabaseService.isInitialized) {
        await SupabaseService.initialize();
      }
      
      final success = await SupabaseService.connectToStore(storeId);
      
      if (success && mounted) {
        // Step 5: Save state locally immediately
        await SettingsService.setStoreId(storeId);
        await SettingsService.setActivated(true); // Ensure app is activated
        
        // Use set with merge: true to avoid "document not found" error
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({
          'storeId': storeId,
          'slotKey': slot,
          'username': username,
        }, SetOptions(merge: true));

        // Start sync manager immediately
        if (_autoSyncEnabled) {
          SyncManager().startAutoSync();
        }

        setState(() {
          _isConnected = true;
          _isActivated = true; // Update local activation state
          _isLoading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Connecté مع المتجر بنجاح!"), backgroundColor: Colors.green),
        );
      } else if (mounted) {
        throw Exception("Échec de la connexion au serveur de synchronisation. Vérifiez que le magasin existe dans Supabase.");
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Erreur: ${e.toString().replaceAll('Exception: ', '')}"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _syncData() async {
    setState(() => _isSyncing = true);

    try {
      final result = await SyncService.syncAll();
      
      if (result.success) {
        final lastSync = await SettingsService.getLastSyncTime();
        if (mounted) {
          setState(() => _lastSyncTime = lastSync);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("${result.message} (↑${result.uploaded} ↓${result.downloaded})"),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Erreur: $e"), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _disconnect() async {
    await SupabaseService.disconnect();
    setState(() {
      _isConnected = false;
      _storeIdController.clear();
      _lastSyncTime = null;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Déconnecté"), backgroundColor: Colors.grey),
      );
    }
  }

  Future<void> _updateSyncSettings(bool enabled, int? interval) async {
    setState(() {
      _autoSyncEnabled = enabled;
      if (interval != null) _syncInterval = interval;
    });

    await SettingsService.setAutoSyncEnabled(enabled);
    if (interval != null) await SettingsService.setAutoSyncInterval(interval);

    if (enabled) {
      SyncManager().startAutoSync();
    } else {
      SyncManager().stopAutoSync();
    }
  }

  String _getIntervalLabel(int seconds) {
    if (seconds < 3600) return "${seconds ~/ 60} minutes";
    if (seconds < 86400) return "${seconds ~/ 3600} heure(s)";
    return "${seconds ~/ 86400} jour";
  }

  String _formatLastSync() {
    if (_lastSyncTime == null) return "Jamais";
    final diff = DateTime.now().difference(_lastSyncTime!);
    if (diff.inMinutes < 1) return "À l'instant";
    if (diff.inMinutes < 60) return "Il y a ${diff.inMinutes} min";
    if (diff.inHours < 24) return "Il y a ${diff.inHours}h";
    return "${_lastSyncTime!.day}/${_lastSyncTime!.month}/${_lastSyncTime!.year}";
  }

  @override
  Widget build(BuildContext context) {
    if (!_isActivated) {
      return Scaffold(
        backgroundColor: const Color(0xFFF5F5F5),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E2329),
          foregroundColor: Colors.white,
          elevation: 0,
          title: const Text("Réseaux", style: TextStyle(fontSize: 18)),
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset('assets/images/Warning.gif', height: 150),
              const SizedBox(height: 24),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 32.0),
                child: Text(
                  "Pour ajouter des utilisateurs et travailler via internet, veuillez activer le logiciel.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16, 
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E2329),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text("Réseaux", style: TextStyle(fontSize: 18)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Invoice Prefix Section
              const Text(
                "Identifiant Facture",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _prefixController,
                textCapitalization: TextCapitalization.characters,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 4,
                ),
                decoration: InputDecoration(
                  hintText: "A",
                  hintStyle: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade300,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade200),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF1E88E5), width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E88E5),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isLoading ? null : _savePrefix,
                  child: const Text("Enregistrer", style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),

              const SizedBox(height: 40),
              const Divider(),
              const SizedBox(height: 20),

              // Store ID Section
              const Text(
                "Synchronisation Cloud",
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              const Text(
                "Connectez-vous avec le même Store ID sur plusieurs appareils pour partager les données.",
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              
              TextField(
                controller: _storeIdController,
                enabled: !_isConnected,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
                decoration: InputDecoration(
                  labelText: "Store ID",
                  hintText: "Ex: STORE123",
                  filled: true,
                  fillColor: _isConnected ? Colors.grey.shade100 : Colors.white,
                  prefixIcon: Icon(
                    _isConnected ? Icons.cloud_done : Icons.cloud_off,
                    color: _isConnected ? Colors.green : Colors.grey,
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: _isConnected ? Colors.green : Colors.grey.shade300),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Connection Status & Actions
              if (!_isConnected) ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _isLoading ? null : _connectToStore,
                    icon: _isLoading 
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.link),
                    label: Text(_isLoading ? "Connexion..." : "Connecter", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ),
              ] else ...[
                // Connected State
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle, color: Colors.green.shade600, size: 20),
                          const SizedBox(width: 8),
                          Text("Connecté", style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "Dernière sync: ${_formatLastSync()}",
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E88E5),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _isSyncing ? null : _syncData,
                        icon: _isSyncing 
                            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.sync),
                        label: Text(_isSyncing ? "Sync..." : "Synchroniser", style: const TextStyle(fontSize: 16)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey.shade300,
                        foregroundColor: Colors.black87,
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _disconnect,
                      child: const Icon(Icons.link_off),
                    ),
                  ],
                ),
                
                const SizedBox(height: 32),
                const Divider(),
                const SizedBox(height: 20),
                
                // Auto Sync Settings Section
                const Text(
                  "Mise à jour automatique",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                const Text(
                  "Le logiciel synchronise vos données automatiquement en arrière-plan.",
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: const Text("Activer l'Auto-Sync", style: TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(_autoSyncEnabled ? "Activé" : "Désactivé"),
                        value: _autoSyncEnabled,
                        onChanged: (val) => _updateSyncSettings(val, null),
                        contentPadding: EdgeInsets.zero,
                        activeColor: const Color(0xFF1E88E5),
                      ),
                      if (_autoSyncEnabled) ...[
                        const Divider(),
                        Row(
                          children: [
                            const Expanded(child: Text("Fréquence de mise à jour", style: TextStyle(fontSize: 14))),
                            DropdownButton<int>(
                              value: [60, 300, 600, 1800, 3600, 14400, 43200, 86400].contains(_syncInterval) ? _syncInterval : 3600,
                              underline: const SizedBox(),
                              borderRadius: BorderRadius.circular(12),
                              items: const [
                                DropdownMenuItem(value: 60, child: Text("1 min")),
                                DropdownMenuItem(value: 300, child: Text("5 min")),
                                DropdownMenuItem(value: 600, child: Text("10 min")),
                                DropdownMenuItem(value: 1800, child: Text("30 min")),
                                DropdownMenuItem(value: 3600, child: Text("1 heure")),
                                DropdownMenuItem(value: 14400, child: Text("4 heures")),
                                DropdownMenuItem(value: 43200, child: Text("12 heures")),
                                DropdownMenuItem(value: 86400, child: Text("1 jour")),
                              ],
                              onChanged: (val) {
                                if (val != null) _updateSyncSettings(true, val);
                              },
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
