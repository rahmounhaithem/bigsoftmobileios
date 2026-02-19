import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'services/settings_service.dart';
import 'services/device_security_service.dart';

class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final TextEditingController _keyController = TextEditingController();
  bool _isLoading = false;
  bool _isActivated = false;

  @override
  void initState() {
    super.initState();
    _requestPermissions();
    _checkActivationStatus();
  }

  Future<void> _requestPermissions() async {
    await DeviceSecurityService.requestStoragePermission();
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _checkActivationStatus() async {
    // 1. Check standard local storage
    bool activated = await SettingsService.isActivated();
    
    // 2. If not activated locally, check secure hidden storage (Anti-Uninstall protection)
    if (!activated) {
      final secureKey = await DeviceSecurityService.getEncryptedActivationKey();
      if (secureKey != null && secureKey.isNotEmpty) {
        // Found a valid key from previous installation!
        await SettingsService.setActivated(true);
        await SettingsService.setActivationKey(secureKey);
        activated = true;
        _showSuccess("Licence restaurée avec succès!");
      }
    }

    if (mounted) {
      setState(() => _isActivated = activated);
    }
  }

  Future<void> _activateKey() async {
    final key = _keyController.text.trim().toUpperCase();

    if (key.isEmpty) {
      _showError("Veuillez saisir votre clé d'activation");
      return;
    }

    setState(() => _isLoading = true);

    try {
      // 1. Try to find by document ID directly (more efficient)
      final docRef = FirebaseFirestore.instance.collection('activation_keys').doc(key);
      var docSnapshot = await docRef.get();
      
      DocumentSnapshot? foundDoc;
      
      if (docSnapshot.exists) {
        foundDoc = docSnapshot;
      } else {
        // 2. Fallback: Query by field 'license_key' if ID doesn't match
        final querySnapshot = await FirebaseFirestore.instance
            .collection('activation_keys')
            .where('license_key', isEqualTo: key)
            .limit(1)
            .get();
            
        if (querySnapshot.docs.isNotEmpty) {
          foundDoc = querySnapshot.docs.first;
        }
      }

      if (foundDoc == null) {
        // Key doesn't exist
        _showError("Clé d'activation invalide");
        setState(() => _isLoading = false);
        return;
      }

      final status = (foundDoc.get('status') as String? ?? '').toUpperCase();

      if (status == 'USED') {
        // Key already used
        _showError("Cette clé a déjà été utilisée");
        setState(() => _isLoading = false);
        return;
      }

      // Key is valid and UNUSED - activate it
      final currentUser = FirebaseAuth.instance.currentUser;
      final userId = currentUser?.uid ?? 'unknown';
      final userEmail = currentUser?.email ?? 'unknown';

      // Update the key status (use the reference from the found document)
      await foundDoc.reference.update({
        'status': 'USED',
        'activated_at': FieldValue.serverTimestamp(),
        'activated_by': userId,
        'activated_email': userEmail,
        'device_id': await DeviceSecurityService.getUniqueDeviceId(),
      });

      // Save activation status locally
      await SettingsService.setActivated(true);
      await SettingsService.setActivationKey(key);

      // Save securely (Anti-Uninstall)
      await DeviceSecurityService.saveActivationKeySecurely(key);

      setState(() {
        _isLoading = false;
        _isActivated = true;
      });

      _showSuccess("Activation réussie! Bienvenue!");

      // Return to previous screen after success
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) {
        Navigator.pop(context, true); // Return true to indicate success
      }
    } catch (e) {
      setState(() => _isLoading = false);
      _showError("Erreur: $e");
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text("Activation", style: TextStyle(fontSize: 18)),
        backgroundColor: const Color(0xFF1E2329),
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: Center(
              child: Text(
                _isActivated ? "Activé ✓" : "Version d'essai",
                style: TextStyle(
                  color: _isActivated ? Colors.green : Colors.red,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            children: [
              const Spacer(flex: 2),
              
              // Activation GIF
              SizedBox(
                width: 180,
                height: 180,
                child: _isActivated
                    ? const Icon(Icons.check_circle, size: 100, color: Colors.green)
                    : Image.asset(
                        'assets/images/cle activation.gif',
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) => 
                            const Icon(Icons.lock_outline, size: 80, color: Colors.grey),
                      ),
              ),
              
              const SizedBox(height: 40),
              
              Text(
                _isActivated ? "Logiciel activé!" : "Activation du logiciel",
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E2329),
                ),
              ),
              
              const SizedBox(height: 10),
              
              Text(
                _isActivated 
                    ? "Votre logiciel est déjà activé"
                    : "Veuillez saisir votre clé d'activation pour continuer",
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Colors.grey),
              ),
              
              const SizedBox(height: 40),
              
              // Key Input (hidden if already activated)
              if (!_isActivated) ...[
                TextField(
                  controller: _keyController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: "Clé d'Activation",
                    hintText: "Ex: BIGSOFT-XXXX-XXXX",
                    prefixIcon: const Icon(Icons.vpn_key, color: Colors.grey),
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
                
                const SizedBox(height: 30),
                
                // Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          side: BorderSide(color: Colors.grey.shade300),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text("Annuler", style: TextStyle(color: Colors.black87)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E88E5),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        onPressed: _isLoading ? null : _activateKey,
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Text("Valider", style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
              
              const Spacer(flex: 2),
              
              // Support Info
              const Text(
                "Contact Support : Activation & Infos :",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 5),
              const Text(
                "+213793916579",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E88E5),
                ),
              ),
              
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}

