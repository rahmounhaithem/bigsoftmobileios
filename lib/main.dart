import 'package:flutter/material.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'firebase_options.dart';
import 'stock_screen.dart';
import 'profile_screen.dart';
import 'client_screen.dart';
import 'client_list_screen.dart';
import 'supplier_list_screen.dart';
import 'sales_entry_screen.dart';
import 'purchase_list_screen.dart';
import 'sales_list_screen.dart';
import 'client_payment_list_screen.dart';
import 'supplier_payment_list_screen.dart';
import 'statistics_screen.dart';
import 'caisse_list_screen.dart';
import 'settings_screen.dart';
import 'login_screen.dart';
import 'database/database.dart';
import 'services/supabase_service.dart';
import 'services/sync_service.dart';
import 'services/settings_service.dart';
import 'services/sync_manager.dart';
import 'services/trial_service.dart';

import 'database/clients_database.dart';
import 'database/suppliers_database.dart';
import 'database/sales_database.dart';
import 'database/purchases_database.dart';
import 'database/client_payments_database.dart';
import 'database/supplier_payments_database.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Firebase (handles case where it's already initialized by native plugin)
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    // Firebase already initialized, continue
  }

  // Initialize Supabase
  try {
    await SupabaseService.initialize();
  } catch (e) {
    // Supabase initialization failed, continue without sync
    debugPrint('Supabase init failed: $e');
  }
  
  database = AppDatabase();
  clientsDatabase = ClientsDatabase();
  suppliersDatabase = SuppliersDatabase();
  salesDatabase = SalesDatabase();
  purchasesDatabase = PurchasesDatabase();
  clientPaymentsDatabase = ClientPaymentsDatabase();
  supplierPaymentsDatabase = SupplierPaymentsDatabase();

  // Initialize Trial Version
  await TrialService.initializeTrial();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Total Com Mobile',
      theme: ThemeData(
        primarySwatch: Colors.indigo,
        useMaterial3: true,
      ),
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          // Show loading while checking auth state
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          // If user is logged in, go to Dashboard
          if (snapshot.hasData && snapshot.data != null) {
            return const DashboardScreen();
          }
          // Otherwise, show Login
          return const LoginScreen();
        },
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  bool _isSyncing = false;
  bool _isActivated = false;
  int _remainingDays = 3;
  String _remainingTime = "";
  bool _isTrialActive = true;
  Timer? _trialTimer;
  bool _isDialogShowing = false;
  
  // Language State - Default to Arabic as requested implies intent, but user can toggle
  bool _isArabic = true; 

  @override
  void initState() {
    super.initState();
    _checkActivationAndTrial();
    SyncManager().init(); // Initialize Auto-Sync
    
    // Start real-time trial countdown timer (updates every second)
    _trialTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _checkActivationAndTrial();
    });
  }

  @override
  void dispose() {
    _trialTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkActivationAndTrial() async {
    final activated = await SettingsService.isActivated();
    final trialActive = await TrialService.isTrialActive();
    final remaining = await TrialService.getRemainingDays();
    
    if (mounted) {
      setState(() {
        _isActivated = activated;
        _isTrialActive = trialActive;
        _remainingDays = remaining;
      });
      // Update formatted time
      _remainingTime = await TrialService.getRemainingTimeFormatted();
      if (mounted) setState(() {});
    }

    // If trial expired and not activated, show dialog
    if (!activated && !trialActive && !_isDialogShowing) {
      _isDialogShowing = true;
      _trialTimer?.cancel(); // Stop the timer since we are expired
      WidgetsBinding.instance.addPostFrameCallback((_) {
        TrialService.showTrialExpiredDialog(context);
      });
    }
  }

  Future<void> _syncData() async {
    try {
      if (!SupabaseService.isInitialized) {
        await SupabaseService.initialize();
      }

      await SyncManager().triggerManualSync();
      
      // We don't need to manually show results here for auto-sync, 
      // but for manual clicks it's nice. 
      // However, SyncManager handles the syncAll call.
      // For simplicity, let's just let it run.
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Erreur: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _toggleLanguage() {
    setState(() {
      _isArabic = !_isArabic;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5), // Light grey background

      appBar: AppBar(
        backgroundColor: const Color(0xFF1E2329), // Dark background like the image
        elevation: 0,
        centerTitle: true,
        leadingWidth: 100,
        leading: (!_isActivated) 
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8.0),
                  child: Text(
                    _isTrialActive ? _remainingTime : "EXPIRED",
                    style: const TextStyle(
                      color: Color(0xFFFFD700), // Gold
                      fontWeight: FontWeight.bold,
                      fontSize: 16, // Slightly enlarged
                    ),
                  ),
                ),
              )
            : null,
        title: RichText(
          text: const TextSpan(
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            children: [
              TextSpan(text: "BIG ", style: TextStyle(color: Colors.white)),
              TextSpan(text: "SOFT ", style: TextStyle(color: Color(0xFFFFD700))), // Gold color
              TextSpan(text: "Mobile", style: TextStyle(color: Colors.white, fontSize: 16)),
            ],
          ),
        ),
        actions: [
          // Language Toggle Button
          TextButton(
            onPressed: _toggleLanguage,
            child: Text(
              _isArabic ? "FR" : "AR",
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          if (_isActivated)
            ValueListenableBuilder<bool>(
              valueListenable: SyncManager().isSyncingNotifier,
              builder: (context, isSyncing, child) {
                return IconButton(
                  onPressed: isSyncing ? null : _syncData,
                  icon: isSyncing 
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.sync, color: Colors.white),
                  tooltip: _isArabic ? "مزامنة" : "Synchroniser",
                );
              },
            ),
          if (!_isActivated)
            Padding(
              padding: const EdgeInsets.only(right: 12.0, left: 8.0),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _isArabic ? "نسخة تجريبية" : "Version d'essai",
                      style: const TextStyle(
                        color: Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [


          // 3. Grid Buttons Section
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Directionality(
                textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Calculate Item Width and Height
                    // 3 columns, 2 spaces of 10
                    double itemWidth = (constraints.maxWidth - 20) / 3;
                    // 4 rows, 3 spaces of 10
                    double itemHeight = (constraints.maxHeight - 30) / 4;
                    double aspectRatio = itemWidth / itemHeight;
  
                    return GridView.count(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: aspectRatio,
                      physics: const NeverScrollableScrollPhysics(), // Disable scrolling
                      children: [
                        DashboardButton(
                          label: _isArabic ? "العملاء" : "Clients", 
                          imagePath: "assets/images/client.png",
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => ClientListScreen(isArabic: _isArabic))),
                        ),
                        DashboardButton(
                          label: _isArabic ? "الموردين" : "Fournisseurs", 
                          imagePath: "assets/images/supliers.png",
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => SupplierListScreen(isArabic: _isArabic))),
                        ),
                        DashboardButton(
                          label: _isArabic ? "المخزون" : "Stock", 
                          imagePath: "assets/images/stock.png",
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => StockScreen(isArabic: _isArabic))),
                        ),
                        DashboardButton(
                          label: _isArabic ? "المشتريات" : "Achats", 
                          imagePath: "assets/images/achats.png",
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => PurchaseListScreen(isArabic: _isArabic))),
                        ),
                        DashboardButton(
                          label: _isArabic ? "المبيعات" : "Ventes", 
                          imagePath: "assets/images/sales.png",
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => SalesListScreen(isArabic: _isArabic))),
                        ),
                        DashboardButton(
                          label: _isArabic ? "التقارير" : "Rapports", 
                          imagePath: "assets/images/rapport.png",
                          // No action hooked up in original code for Reports
                          onTap: () {}, 
                        ),
                        DashboardButton(
                          label: _isArabic ? "المصاريف" : "Charges", 
                          imagePath: "assets/images/charges.png",
                          // No action hooked up in original code for Charges
                          onTap: () {},
                        ),
                        DashboardButton(
                          label: _isArabic ? "الدفوعات" : "Versements", 
                          imagePath: "assets/images/versements.png",
                          onTap: () => _showVersementsDialog(context),
                        ),
                        DashboardButton(
                          label: _isArabic ? "الخزينة" : "Caisse", 
                          imagePath: "assets/images/caisse.png",
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => CaisseListScreen(isArabic: _isArabic))),
                        ),
                        DashboardButton(
                          label: _isArabic ? "الإعدادات" : "Paramètres", 
                          imagePath: "assets/images/parametres.png",
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => SettingsScreen(isArabic: _isArabic))),
                        ),
                        DashboardButton(
                          label: _isArabic ? "الإحصائيات" : "Statistiques", 
                          imagePath: "assets/images/statistiques.png",
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => StatisticsScreen(isArabic: _isArabic))),
                        ),
                        DashboardButton(
                          label: _isArabic ? "أخرى" : "Autres", 
                          imagePath: "assets/images/autres.png",
                          // No action hooked up in original code for Others
                          onTap: () {},
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
      
      // 4. Bottom Navigation Bar
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          if (index == 2) {
             Navigator.push(
               context,
               MaterialPageRoute(builder: (context) => SalesEntryScreen(isArabic: _isArabic)),
             );
          } else if (index == 4) {
             // Profile button
             Navigator.push(
               context,
               MaterialPageRoute(builder: (context) => const ProfileScreen()),
             );
          } else {
            setState(() {
              _selectedIndex = index;
            });
          }
        },
        type: BottomNavigationBarType.fixed,
        backgroundColor: const Color(0xFF1E2329), // Dark background matching AppBar
        selectedItemColor: const Color(0xFFFFD700), // Gold for selected
        unselectedItemColor: Colors.white70, // White for unselected
        showSelectedLabels: true, // Show labels to see translation
        showUnselectedLabels: true,
        items: [
          BottomNavigationBarItem(
            icon: Icon(Icons.home, size: 28),
            label: _isArabic ? 'الرئيسية' : 'Home',
          ),
          BottomNavigationBarItem(
            icon: BadgeIcon(icon: Icons.notifications, badgeCount: 1),
            label: _isArabic ? 'التنبيهات' : 'Notifications',
          ),
          BottomNavigationBarItem(
             // Center Scan Button Placeholder - typically larger or custom
            icon: Image.asset('assets/images/scanner.png', height: 40), 
            label: _isArabic ? 'مسح' : 'Scan',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.description, size: 26),
            label: _isArabic ? 'المستندات' : 'Docs',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person, size: 28),
            label: _isArabic ? 'حسابي' : 'Profile',
          ),
        ],
      ),
    );
  }

  void _showVersementsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return Directionality(
          textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: Dialog(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5.0)), // Less rounded as per image
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F2F5), // Very light grey/white background
                borderRadius: BorderRadius.circular(5.0),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _isArabic ? "نوع الدفعة" : "Type Versement",
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.black,
                        ),
                      ),
                      GestureDetector(
                          onTap: () => Navigator.of(context).pop(),
                          child: Image.asset('assets/images/exit.png', width: 35, height: 35)
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  
                  // Client Payment Button
                  _buildPaymentButton(
                    context, 
                    _isArabic ? "دفوعات العملاء" : "Versement Clients", 
                    "assets/images/client.png",
                    () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => ClientPaymentListScreen(isArabic: _isArabic)));
                    }
                  ),
                  
                  const SizedBox(height: 10),
                  
                  // Supplier Payment Button
                  _buildPaymentButton(
                    context, 
                    _isArabic ? "دفوعات الموردين" : "Versement Fournisseurs", 
                    "assets/images/supliers.png",
                    () {
                      Navigator.push(context, MaterialPageRoute(builder: (context) => SupplierPaymentListScreen(isArabic: _isArabic)));
                    }
                  ),
                   const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPaymentButton(BuildContext context, String label, String iconPath, VoidCallback onTap) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade400),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 15),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(iconPath, height: 40, width: 40),
                const SizedBox(height: 10),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


// Widget for the Grid Buttons
class DashboardButton extends StatelessWidget {
  final String label;
  final String imagePath;
  final VoidCallback onTap; // Added onTap callback

  const DashboardButton({
    super.key, 
    required this.label, 
    required this.imagePath,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Image Icon
            SizedBox(
              width: 50,
              height: 50,
              child: Image.asset(imagePath, fit: BoxFit.contain),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Color(0xFF5C6BC0), // Text color matching theme roughly
              ),
            ),
          ],
        ),
      ),
    );
  }
}


// Helper for Notification Badge
class BadgeIcon extends StatelessWidget {
  final IconData icon;
  final int badgeCount;

  const BadgeIcon({super.key, required this.icon, required this.badgeCount});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Icon(icon, size: 28),
        if (badgeCount > 0)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.all(1),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(6),
              ),
              constraints: const BoxConstraints(
                minWidth: 12,
                minHeight: 12,
              ),
              child: Text(
                '$badgeCount',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 8,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          )
      ],
    );
  }
}
