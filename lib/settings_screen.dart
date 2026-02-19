import 'package:flutter/material.dart';
import 'services/settings_service.dart';
import 'enterprise_settings_screen.dart';
import 'activation_screen.dart';
import 'invoice_prefix_screen.dart';
import 'other_settings_screen.dart';

class SettingsScreen extends StatelessWidget {
  final bool isArabic;
  const SettingsScreen({super.key, this.isArabic = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(isArabic ? "الإعدادات" : "Paramètres", style: const TextStyle(fontSize: 18)),
        backgroundColor: const Color(0xFF1E2329),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          FutureBuilder<bool>(
            future: SettingsService.isActivated(),
            builder: (context, snapshot) {
              if (snapshot.hasData && snapshot.data == true) {
                return const SizedBox(); // Hide if activated
              }
              return Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: Center(
                  child: Text(
                    isArabic ? "نسخة تجريبية" : "Version d'essai",
                    style: const TextStyle(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              );
            }
          ),
        ],
      ),
      body: Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
              const SizedBox(height: 20),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 1.0, // Square tiles
                children: [
                  _buildSettingsCard(isArabic ? "الملف الشخصي" : "Profile", "assets/images/Profile.png"),
                  _buildSettingsCard(
                    isArabic ? "الشبكات" : "Réseaux", 
                    "assets/images/Réseaux.png",
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (c) => const InvoicePrefixScreen())),
                  ),
                  _buildSettingsCard(
                    isArabic ? "التفعيل" : "Activation", 
                    "assets/images/Activation.png",
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (c) => const ActivationScreen())),
                  ),
                  _buildSettingsCard(
                    isArabic ? "المؤسسة" : "Entreprise", 
                    "assets/images/Entreprise.png",
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (c) => EnterpriseSettingsScreen(isArabic: isArabic))),
                  ),
                  _buildSettingsCard(
                    isArabic ? "الطباعة" : "Impression", 
                    "assets/images/Impression.png",
                    onTap: () => _showPrintSettingsDialog(context),
                  ),
                  _buildSettingsCard(
                    isArabic ? "أخرى" : "Autres", 
                    "assets/images/Autres parametres.png",
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (c) => const OtherSettingsScreen())),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  }
  void _showPrintSettingsDialog(BuildContext context) {
    // We use a StatefulWidget builder inside dialog to handle local state change (Ticket vs A4) 
    // without needing to make the whole screen stateful or reload it.
    showDialog(
      context: context,
      builder: (context) {
        return FutureBuilder<String>(
          future: SettingsService.getPrintFormat(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            
            String selectedFormat = snapshot.data!;
            
            return StatefulBuilder(
              builder: (context, setState) {
                return AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  title: Text(isArabic ? "تنسيق الطباعة" : "Format d'impression", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Option A4
                      _buildRadioOption(
                        isArabic ? "تنسيق A4" : "Format A4", 
                        Icons.description, 
                        SettingsService.formatA4, 
                        selectedFormat, 
                        (val) => setState(() => selectedFormat = val)
                      ),
                      const SizedBox(height: 10),
                      // Option Ticket
                      _buildRadioOption(
                        isArabic ? "تنسيق تذكرة" : "Format Ticket", 
                        Icons.receipt_long, 
                        SettingsService.formatTicket, 
                        selectedFormat, 
                        (val) => setState(() => selectedFormat = val)
                      ),
                    ],
                  ),
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8.0, right: 8.0, left: 8.0),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue[800],
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          onPressed: () async {
                            await SettingsService.setPrintFormat(selectedFormat);
                            if (context.mounted) Navigator.pop(context);
                          },
                          child: Text(isArabic ? "تأكيد" : "Valider", style: const TextStyle(color: Colors.white, fontSize: 16)),
                        ),
                      ),
                    )
                  ],
                );
              }
            );
          }
        );
      },
    );
  }

  Widget _buildRadioOption(String label, IconData icon, String value, String groupValue, Function(String) onTap) {
    final bool isSelected = value == groupValue;
    return InkWell(
      onTap: () => onTap(value),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue.withOpacity(0.1) : Colors.transparent,
          border: Border.all(color: isSelected ? Colors.blue : Colors.grey.shade300),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? Colors.blue : Colors.grey, size: 28),
            const SizedBox(width: 15),
            Text(label, style: TextStyle(fontSize: 16, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal, color: Colors.black87)),
            const Spacer(),
            if (isSelected) 
               const Icon(Icons.check_circle, color: Colors.blue, size: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsCard(String title, String imagePath, {VoidCallback? onTap}) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      // Using Material elevation effectively replaces the simplified BoxShadow
      elevation: 2, 
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          // Width/height removed to let GridView control size
          padding: const EdgeInsets.all(16),
          // Removed decoration (color and shadow) to let Material handle it
          child: FittedBox( // Scales content down if card gets too small
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Image Icon
                SizedBox(
                  width: 60,
                  height: 60,
                  child: Image.asset(imagePath, fit: BoxFit.contain),
                ),
                const SizedBox(height: 15),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16, 
                    fontWeight: FontWeight.bold, 
                    color: Colors.black87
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
