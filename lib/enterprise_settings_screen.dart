import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'services/settings_service.dart';

class EnterpriseSettingsScreen extends StatefulWidget {
  final bool isArabic;
  const EnterpriseSettingsScreen({super.key, this.isArabic = false});

  @override
  State<EnterpriseSettingsScreen> createState() => _EnterpriseSettingsScreenState();
}

class _EnterpriseSettingsScreenState extends State<EnterpriseSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  
  // Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _activityController = TextEditingController();
  final TextEditingController _phone1Controller = TextEditingController();
  final TextEditingController _phone2Controller = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _rcController = TextEditingController();
  final TextEditingController _nifController = TextEditingController();
  final TextEditingController _aiController = TextEditingController();
  final TextEditingController _nisController = TextEditingController();
  final TextEditingController _ribController = TextEditingController();

  String? _logoPath;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final info = await SettingsService.getEnterpriseInfo();
    setState(() {
      _nameController.text = info['name'] ?? '';
      _activityController.text = info['activity'] ?? '';
      _phone1Controller.text = info['phone1'] ?? '';
      _phone2Controller.text = info['phone2'] ?? '';
      _locationController.text = info['location'] ?? '';
      _rcController.text = info['rc'] ?? '';
      _nifController.text = info['nif'] ?? '';
      _aiController.text = info['ai'] ?? '';
      _nisController.text = info['nis'] ?? '';
      _ribController.text = info['rib'] ?? '';
      _logoPath = info['logo'] != '' ? info['logo'] : null;
      _isLoading = false;
    });
  }

  Future<void> _pickLogo() async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      setState(() {
        _logoPath = pickedFile.path;
      });
    }
  }

  Future<void> _saveData() async {
    if (_formKey.currentState!.validate()) {
      setState(() => _isLoading = true);
      final info = {
        'name': _nameController.text,
        'activity': _activityController.text,
        'phone1': _phone1Controller.text,
        'phone2': _phone2Controller.text,
        'location': _locationController.text,
        'rc': _rcController.text,
        'nif': _nifController.text,
        'ai': _aiController.text,
        'nis': _nisController.text,
        'rib': _ribController.text,
        'logo': _logoPath ?? '',
      };
      await SettingsService.saveEnterpriseInfo(info);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isArabic ? "تم حفظ البيانات بنجاح" : "Données enregistrées avec succès")),
        );
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text(widget.isArabic ? "معلومات المؤسسة" : "Informations Entreprise", style: const TextStyle(fontSize: 18, color: Colors.white)),
        backgroundColor: const Color(0xFF1E2329),
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _isLoading 
          ? const Center(child: CircularProgressIndicator()) 
          : Directionality(
              textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
              child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    // Logo Picker
                    GestureDetector(
                      onTap: _pickLogo,
                      child: Center(
                        child: Stack(
                          children: [
                            Container(
                              width: 120,
                              height: 120,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(60),
                                border: Border.all(color: Colors.blue.shade200, width: 2),
                                boxShadow: [
                                  BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 5))
                                ],
                              ),
                              child: _logoPath != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(60),
                                      child: Image.file(File(_logoPath!), fit: BoxFit.cover),
                                    )
                                  : Icon(Icons.business, size: 60, color: Colors.grey.shade400),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: const BoxDecoration(color: Colors.blue, shape: BoxShape.circle),
                                child: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                              ),
                            )
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(widget.isArabic ? "اختر الشعار" : "Choisir le logo", style: const TextStyle(color: Colors.grey, fontSize: 13)),
                    const SizedBox(height: 30),

                    // Info Section
                    _buildSectionTitle(widget.isArabic ? "تفاصيل المؤسسة" : "Détails de l'entreprise"),
                    _buildTextField(_nameController, widget.isArabic ? "اسم المؤسسة" : "Nom de l'entreprise", Icons.business, required: true),
                    _buildTextField(_activityController, widget.isArabic ? "النشاط" : "Activité", Icons.work_outline),
                    _buildTextField(_phone1Controller, widget.isArabic ? "رقم الهاتف 1" : "Téléphone 1", Icons.phone),
                    _buildTextField(_phone2Controller, widget.isArabic ? "رقم الهاتف 2" : "Téléphone 2", Icons.phone_android),
                    _buildTextField(_locationController, widget.isArabic ? "العنوان" : "Lieu / Adresse", Icons.location_on),

                    const SizedBox(height: 20),
                    _buildSectionTitle(widget.isArabic ? "المعرفات الضريبية" : "Identifiants fiscaux"),
                    Row(
                      children: [
                        Expanded(child: _buildTextField(_rcController, "RC", null)),
                        const SizedBox(width: 10),
                        Expanded(child: _buildTextField(_nifController, "NIF", null)),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(child: _buildTextField(_aiController, "AI", null)),
                        const SizedBox(width: 10),
                        Expanded(child: _buildTextField(_nisController, "NIS", null)),
                      ],
                    ),
                    _buildTextField(_ribController, widget.isArabic ? "رقم الحساب البنكي / RIB" : "RIB / Compte Bancaire", Icons.account_balance),

                    const SizedBox(height: 40),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _saveData,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue.shade800,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 2,
                        ),
                        child: Text(widget.isArabic ? "تأكيد" : "VALIDER", style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
              ),
            ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, left: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title.toUpperCase(),
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blue.shade900, letterSpacing: 1),
        ),
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, IconData? icon, {bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: icon != null ? Icon(icon, color: Colors.blue.shade300) : null,
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.shade200),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.blue, width: 2),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        validator: (value) {
          if (required && (value == null || value.isEmpty)) {
            return widget.isArabic ? "حقل إجباري" : "Champ requis";
          }
          return null;
        },
      ),
    );
  }
}
