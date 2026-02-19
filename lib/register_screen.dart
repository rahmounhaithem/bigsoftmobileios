import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'services/store_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _storeIdController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isSuccess = false;

  @override
  void dispose() {
    _storeIdController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final storeId = _storeIdController.text.trim();
    final username = _usernameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final phone = _phoneController.text.trim();

    // Validate required fields including Store ID
    if (storeId.isEmpty) {
      _showError("Veuillez entrer l'identifiant du magasin (Store ID).");
      return;
    }

    if (!StoreService.isValidStoreIdFormat(storeId)) {
      _showError("L'identifiant du magasin doit contenir entre 3 et 50 caractères.");
      return;
    }

    if (email.isEmpty || password.isEmpty || username.isEmpty) {
      _showError("Veuillez remplir les champs obligatoires (Nom, E-mail, Mot de passe).");
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Step 1: Check if Store ID exists and find available slot
      final availableSlot = await StoreService.findAvailableSlot(storeId);
      
      if (availableSlot == null) {
        setState(() => _isLoading = false);
        _showError("Identifiant du magasin invalide ou aucune place disponible. Contactez l'administrateur.");
        return;
      }

      // Step 2: Create user in Firebase Auth
      final userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      // Save display name
      await userCredential.user?.updateDisplayName(username);
      
      // Step 3: Claim the slot with username
      if (userCredential.user != null) {
        final claimed = await StoreService.claimSlot(storeId, availableSlot, username);
        
        if (!claimed) {
          // Slot was taken by someone else, delete the created user
          await userCredential.user?.delete();
          setState(() => _isLoading = false);
          _showError("La place a été prise par un autre utilisateur. Réessayez.");
          return;
        }

        // Step 4: Save user data to Firestore (with storeId reference)
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userCredential.user!.uid)
            .set({
          'username': username,
          'email': email,
          'phone': phone,
          'storeId': storeId,
          'slotKey': availableSlot,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      
      // Sign out after registration (user must login manually)
      await FirebaseAuth.instance.signOut();
      
      setState(() {
        _isLoading = false;
        _isSuccess = true;
      });

      _showSuccess("Compte créé avec succès! Veuillez vous connecter.");
      
      // Wait for the GIF to play (e.g., 3 seconds)
      await Future.delayed(const Duration(seconds: 3));

      if (mounted) {
        // Go back to login screen
        Navigator.pop(context);
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _isLoading = false);
      String message = "Erreur de création";
      if (e.code == 'weak-password') {
        message = "Le mot de passe est trop court (au moins 6 caractères).";
      } else if (e.code == 'email-already-in-use') {
        message = "Cet e-mail est déjà utilisé.";
      } else if (e.code == 'invalid-email') {
        message = "Adresse e-mail invalide.";
      }
      _showError(message);
    } catch (e) {
      setState(() => _isLoading = false);
      _showError("Une erreur est survenue: $e");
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
        backgroundColor: const Color(0xFF1E2329),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "Créer un compte",
          style: TextStyle(fontSize: 18),
        ),
        actions: [
          const Padding(
            padding: EdgeInsets.only(right: 12.0),
            child: Center(
              child: Text(
                "Version d'essai",
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            children: [
              const SizedBox(height: 20),
              
              // Success GIF area (Empty initially)
              SizedBox(
                height: 150,
                child: _isSuccess
                    ? Image.asset(
                        'assets/images/Completed Successfully.gif',
                        fit: BoxFit.contain,
                      )
                    : const SizedBox.shrink(),
              ),
              
              const SizedBox(height: 20),
              
              // Store ID Field (Required - must be provided by admin)
              TextField(
                controller: _storeIdController,
                decoration: InputDecoration(
                  labelText: "Identifiant du magasin (Store ID)",
                  hintText: "Entrez l'identifiant fourni",
                  prefixIcon: const Icon(Icons.store_outlined, color: Colors.grey),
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
              
              const SizedBox(height: 20),
              
              // Username Field
              TextField(
                controller: _usernameController,
                decoration: InputDecoration(
                  labelText: "Nom d'utilisateur",
                  hintText: "Entrez votre nom d'utilisateur",
                  prefixIcon: const Icon(Icons.person_outline, color: Colors.grey),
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
              
              const SizedBox(height: 20),
              
              // Email Field
              TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: "E-mail",
                  hintText: "Entrez votre e-mail",
                  prefixIcon: const Icon(Icons.email_outlined, color: Colors.grey),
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
              
              const SizedBox(height: 20),
              
              // Password Field
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: "Mot de passe",
                  hintText: "Entrez votre mot de passe",
                  prefixIcon: const Icon(Icons.lock_outline, color: Colors.grey),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_off : Icons.visibility,
                      color: Colors.grey,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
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
              
              const SizedBox(height: 20),
              
              // Phone Number Field (Optional)
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: "Numéro de téléphone (Optionnel)",
                  hintText: "Entrez votre numéro de téléphone",
                  prefixIcon: const Icon(Icons.phone_outlined, color: Colors.grey),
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
              
              // Register Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E88E5),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 2,
                  ),
                  onPressed: _isLoading ? null : _register,
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text(
                          "Créer le compte",
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
              
              const SizedBox(height: 20),
              
              // Back to Login
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  "Retour à la connexion",
                  style: TextStyle(color: Color(0xFF1E88E5), fontSize: 14),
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
