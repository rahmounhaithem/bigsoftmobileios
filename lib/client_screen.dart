import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'database/clients_database.dart';
import 'database/sales_database.dart'; // Import for ClientStats
import 'database/client_payments_database.dart'; // Import Client Payments DB
import 'services/trial_service.dart';

class ClientScreen extends StatefulWidget {
  final int? clientId;
  final bool isArabic;
  
  const ClientScreen({super.key, this.clientId, this.isArabic = false});

  @override
  State<ClientScreen> createState() => _ClientScreenState();
}

class _ClientScreenState extends State<ClientScreen> {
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
  
  String? _existingSyncId;
  
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.clientId != null) {
      _loadClientData();
    }
  }

  Future<void> _loadClientData() async {
    setState(() => _isLoading = true);
    try {
      final client = await clientsDatabase.getClientById(widget.clientId!);
      
      // Fetch dynamic stats
      ClientStats? stats;
      double separatePayments = 0.0;
      
      try {
        // 1. Get Sales Stats (Debt from Invoices)
        stats = await salesDatabase.getClientFinancialStats(widget.clientId!);
        
        // 2. Get Payments from ClientPayments DB (Independent Payments)
        separatePayments = await clientPaymentsDatabase.getClientTotalPayments(widget.clientId!);
      } catch (e) {
        debugPrint("Error fetching stats: $e");
      }

      if (client != null) {
        _nameController.text = client.name;
        _phoneController.text = client.phone ?? "";
        _addressController.text = client.address ?? "";
        _rcController.text = client.rc ?? "";
        _nifController.text = client.nif ?? "";
        _aiController.text = client.ai ?? "";
        _ribController.text = client.rib ?? "";
        _synchroController.text = client.synchro ?? "";
        
        // Dynamic Calculation
        final debtFromSales = stats?.totalDebt ?? 0.0;
        final netDebt = debtFromSales - separatePayments;
        
        // Note: Paid displayed here is the SUM of payments on invoice + separate payments
        // Or strictly separate payments depending on user preference. 
        // For now, let's show total valid money received.
        final totalPaid = (stats?.totalPaid ?? 0.0) + separatePayments;

        _debtController.text = netDebt.toStringAsFixed(2);
        _paidController.text = totalPaid.toStringAsFixed(2);
        _totalAmountsController.text = (stats?.totalSales ?? 0.0).toStringAsFixed(2);
        
        _existingSyncId = client.syncId; // Populate syncId
      }
    } catch (e) {
      debugPrint("Error loading client: $e");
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

  Future<void> _saveClient() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isArabic ? "اسم العميل مطلوب" : "Le nom du client est obligatoire")),
      );
      return;
    }
    
    // Financial parse
    final debt = double.tryParse(_debtController.text) ?? 0.0;
    final paid = double.tryParse(_paidController.text) ?? 0.0;
    final total = double.tryParse(_totalAmountsController.text) ?? 0.0;

    try {
      if (widget.clientId == null) {
        // CREATE
        final companion = ClientsCompanion(
          name: drift.Value(name),
          phone: drift.Value(_phoneController.text.isEmpty ? null : _phoneController.text),
          address: drift.Value(_addressController.text.isEmpty ? null : _addressController.text),
          rc: drift.Value(_rcController.text.isEmpty ? null : _rcController.text),
          nif: drift.Value(_nifController.text.isEmpty ? null : _nifController.text),
          ai: drift.Value(_aiController.text.isEmpty ? null : _aiController.text),
          rib: drift.Value(_ribController.text.isEmpty ? null : _ribController.text),
          synchro: drift.Value(_synchroController.text.isEmpty ? null : _synchroController.text),
          debt: drift.Value(debt),
          paid: drift.Value(paid),
          totalAmounts: drift.Value(total),
        );
        await clientsDatabase.createClient(companion);
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? "تم إضافة العميل بنجاح" : "Client ajouté avec succès")));
        }
      } else {
        // UPDATE
        final client = Client(
          id: widget.clientId!,
          name: name,
          phone: _phoneController.text.isEmpty ? null : _phoneController.text,
          address: _addressController.text.isEmpty ? null : _addressController.text,
          rc: _rcController.text.isEmpty ? null : _rcController.text,
          nif: _nifController.text.isEmpty ? null : _nifController.text,
          ai: _aiController.text.isEmpty ? null : _aiController.text,
          rib: _ribController.text.isEmpty ? null : _ribController.text,
          synchro: _synchroController.text.isEmpty ? null : _synchroController.text,
          debt: debt,
          paid: paid,
          totalAmounts: total,
          isDeleted: false,
          syncId: _existingSyncId, // Use existingSyncId state
        );
        await clientsDatabase.updateClient(client);
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? "تم تعديل العميل بنجاح" : "Client modifié avec succès")));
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
        title: Text(widget.clientId == null 
            ? (widget.isArabic ? "إضافة عميل" : "Ajouter Client") 
            : (widget.isArabic ? "تعديل عميل" : "Modifier Client"), 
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
                TrialService.checkTrialAndShowDialog(context, _saveClient);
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
                      CustomTextField(label: widget.isArabic ? "اسم العميل" : "Nom du client", controller: _nameController, isArabic: widget.isArabic),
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
