import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'database/suppliers_database.dart';
import 'database/purchases_database.dart' as purchases_db;
import 'database/supplier_payments_database.dart'; // Import Supplier Payments DB
import 'services/trial_service.dart';

class SupplierScreen extends StatefulWidget {
  final int? supplierId;
  final bool isArabic;
  
  const SupplierScreen({super.key, this.supplierId, this.isArabic = false});

  @override
  State<SupplierScreen> createState() => _SupplierScreenState();
}

class _SupplierScreenState extends State<SupplierScreen> {
  // Input Controllers
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  
  // Fiscal Controllers
  final TextEditingController _rcController = TextEditingController();
  final TextEditingController _nifController = TextEditingController();
  final TextEditingController _aiController = TextEditingController();
  final TextEditingController _ribController = TextEditingController();
  final TextEditingController _synchroController = TextEditingController();
  
  // Financial Controllers
  final TextEditingController _debtController = TextEditingController();
  final TextEditingController _paidController = TextEditingController();
  final TextEditingController _totalAmountsController = TextEditingController();
  
  bool _isLoading = false;
  String? _existingSyncId;

  @override
  void initState() {
    super.initState();
    if (widget.supplierId != null) {
      _loadSupplierData();
    }
  }

  Future<void> _loadSupplierData() async {
    setState(() => _isLoading = true);
    try {
      final supplier = await suppliersDatabase.getSupplierById(widget.supplierId!);
      
      // Fetch Dynamic Stats
      final stats = await purchases_db.purchasesDatabase.getSupplierStats(widget.supplierId!);

      if (supplier != null) {
        _nameController.text = supplier.name;
        _phoneController.text = supplier.phone ?? "";
        _addressController.text = supplier.address ?? "";
        _rcController.text = supplier.rc ?? "";
        _nifController.text = supplier.nif ?? "";
        _aiController.text = supplier.ai ?? "";
        _ribController.text = supplier.rib ?? "";
        _synchroController.text = supplier.synchro ?? "";
        
        // Fetch Payments Stat from SupplierPayments DB
        final separatePayments = await supplierPaymentsDatabase.getSupplierTotalPayments(widget.supplierId!);
        
        // Dynamic Calculation
        final debtFromPurchases = stats.totalDebt;
        
        // Global Total Paid = Paid on Purchase (stats.totalPaid) + Separate Versements (separatePayments)
        final globalTotalPaid = stats.totalPaid + separatePayments; 
        
        // Net Debt logic remains: (Total Purchases - Paid on Purchase) - Separate Versements
        // Which is: stats.totalDebt - separatePayments
        final netDebt = debtFromPurchases - separatePayments;

        // Use Dynamic Stats
        _debtController.text = netDebt.toStringAsFixed(2);
        _paidController.text = globalTotalPaid.toStringAsFixed(2);
        
        _totalAmountsController.text = stats.totalPurchases.toStringAsFixed(2);
        
        _existingSyncId = supplier.syncId; // Populate syncId
      }
    } catch (e) {
      debugPrint("Error loading supplier: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _rcController.dispose();
    _nifController.dispose();
    _aiController.dispose();
    _ribController.dispose();
    _synchroController.dispose();
    _debtController.dispose();
    _paidController.dispose();
    _totalAmountsController.dispose();
    super.dispose();
  }

  Future<void> _saveSupplier() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isArabic ? "اسم المورد مطلوب" : "Le nom du fournisseur est obligatoire")),
      );
      return;
    }
    
    // Financials are IGNORED during save (Calculated Only)

    try {
      if (widget.supplierId == null) {
        // CREATE
        final companion = SuppliersCompanion(
          name: drift.Value(name),
          phone: drift.Value(_phoneController.text.isEmpty ? null : _phoneController.text),
          address: drift.Value(_addressController.text.isEmpty ? null : _addressController.text),
          rc: drift.Value(_rcController.text.isEmpty ? null : _rcController.text),
          nif: drift.Value(_nifController.text.isEmpty ? null : _nifController.text),
          ai: drift.Value(_aiController.text.isEmpty ? null : _aiController.text),
          rib: drift.Value(_ribController.text.isEmpty ? null : _ribController.text),
          synchro: drift.Value(_synchroController.text.isEmpty ? null : _synchroController.text),
          // Defaults for financials
          debt: const drift.Value(0.0),
          paid: const drift.Value(0.0),
          totalAmounts: const drift.Value(0.0),
        );
        await suppliersDatabase.createSupplier(companion);
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? "تم إضافة المورد بنجاح" : "Fournisseur ajouté avec succès")));
        }
      } else {
        // UPDATE (Keep existing financials or ignore them, we don't overwrite them)
        // Ideally we should use a Companion for partial updates to avoid touching financial columns
        // But since we are moving away from using them, we can just write back what we read OR 0.0.
        // Let's use 0.0 or keep them as is. Since we use REPLACE in `updateSupplier`, we need a full object.
        // However, `updateSupplier` expects a `Supplier` object. 
        // We will just save 0.0 or the current displayed value (it doesn't matter as we don't read it anymore).
        
        final supplier = Supplier(
          id: widget.supplierId!,
          name: name,
          phone: _phoneController.text.isEmpty ? null : _phoneController.text,
          address: _addressController.text.isEmpty ? null : _addressController.text,
          rc: _rcController.text.isEmpty ? null : _rcController.text,
          nif: _nifController.text.isEmpty ? null : _nifController.text,
          ai: _aiController.text.isEmpty ? null : _aiController.text,
          rib: _ribController.text.isEmpty ? null : _ribController.text,
          synchro: _synchroController.text.isEmpty ? null : _synchroController.text,
          debt: 0.0, // Ignored
          paid: 0.0, // Ignored
          totalAmounts: 0.0, // Ignored
          isDeleted: false,
          syncId: _existingSyncId, // Use existingSyncId state
        );
        await suppliersDatabase.updateSupplier(supplier);
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? "تم تعديل المورد بنجاح" : "Fournisseur modifié avec succès")));
        }
      }
      
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isArabic ? "خطأ أثناء الحفظ: $e" : "Erreur lors de l'enregistrement: $e")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(widget.supplierId == null 
            ? (widget.isArabic ? "إضافة مورد" : "Ajouter Fournisseur") 
            : (widget.isArabic ? "تعديل مورد" : "Modifier Fournisseur"), 
            style: const TextStyle(fontSize: 18)),
        backgroundColor: const Color(0xFF1E2329),
        foregroundColor: Colors.white,
        elevation: 0,
        toolbarHeight: 50,
        actions: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              onPressed: _isLoading ? null : () {
                TrialService.checkTrialAndShowDialog(context, _saveSupplier);
              },
              child: _isLoading 
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text(widget.isArabic ? "تأكيد" : "Valider", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator()) 
        : SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                Directionality(
                  textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                  child: Column(children: [ 
                // Rectangle 1: Info General
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(widget.isArabic ? "معلومات عامة" : "Informations Générales", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(width: 8),
                           Image.asset('assets/images/information general.png', height: 25),
                        ],
                      ),
                      const SizedBox(height: 12),
                      CustomTextField(label: widget.isArabic ? "اسم المورد" : "Nom du fournisseur", controller: _nameController, isArabic: widget.isArabic),
                      const SizedBox(height: 10),
                      CustomTextField(label: widget.isArabic ? "الهاتف" : "Téléphone", keyboardType: TextInputType.phone, controller: _phoneController, isArabic: widget.isArabic),
                      const SizedBox(height: 10),
                      CustomTextField(label: widget.isArabic ? "العنوان" : "Adresse / Lieu", controller: _addressController, isArabic: widget.isArabic),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
  
                // Rectangle 2: Fiscal Info
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(widget.isArabic ? "معلومات جبائية" : "Informations Fiscales", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(width: 8),
                           Image.asset('assets/images/information flscales.png', height: 25),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: CustomTextField(label: "RC", controller: _rcController, isArabic: widget.isArabic)),
                          const SizedBox(width: 10),
                          Expanded(child: CustomTextField(label: "NIF", controller: _nifController, isArabic: widget.isArabic)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: CustomTextField(label: "AI", controller: _aiController, isArabic: widget.isArabic)),
                          const SizedBox(width: 10),
                          Expanded(child: CustomTextField(label: "RIB", controller: _ribController, isArabic: widget.isArabic)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      CustomTextField(label: "SYNCHRO", controller: _synchroController, isArabic: widget.isArabic),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
  
                // Rectangle 3: Financials
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(widget.isArabic ? "الوضعية المالية" : "Situation Financière", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          const SizedBox(width: 8),
                           Image.asset('assets/images/situation financiere.png', height: 25),
                        ],
                      ),
                      const SizedBox(height: 12),
                      CustomTextField(label: widget.isArabic ? "مجموع المبالغ" : "Total des montants", keyboardType: TextInputType.number, controller: _totalAmountsController, readOnly: true, isArabic: widget.isArabic),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: CustomTextField(label: widget.isArabic ? "الديون" : "Dettes", keyboardType: TextInputType.number, controller: _debtController, readOnly: true, isArabic: widget.isArabic)),
                          const SizedBox(width: 10),
                          Expanded(child: CustomTextField(label: widget.isArabic ? "المدفوع" : "Payé", keyboardType: TextInputType.number, controller: _paidController, readOnly: true, isArabic: widget.isArabic)),
                        ],
                      ),
                    ],
                  ),
                ),
                ]),),
              ],
            ),
          ),
        ),
    );
  }
}

class CustomTextField extends StatelessWidget {
  final String label;
  final TextInputType? keyboardType;
  final TextEditingController? controller;
  final bool readOnly;
  final bool isArabic;
  
  const CustomTextField({
    super.key, 
    required this.label, 
    this.keyboardType, 
    this.controller,
    this.readOnly = false,
    this.isArabic = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: readOnly ? Colors.grey[100] : Colors.white,
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.05),
            blurRadius: 3,
            offset: const Offset(0, 1),
          )
        ],
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        readOnly: readOnly,
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        style: TextStyle(fontSize: 15, color: readOnly ? Colors.grey[700] : Colors.black),
        decoration: InputDecoration(
          labelText: label, // Using labelText for better UX
          labelStyle: const TextStyle(fontSize: 13, color: Colors.grey),
          border: InputBorder.none,
          isDense: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 8), 
          floatingLabelBehavior: FloatingLabelBehavior.auto,
        ),
      ),
    );
  }
}
