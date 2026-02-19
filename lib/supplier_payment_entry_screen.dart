import 'package:flutter/material.dart';
import 'supplier_list_screen.dart'; // Import Supplier List
import 'database/supplier_payments_database.dart'; // Import DB
import 'database/suppliers_database.dart'; // Import Supplier DB for name lookup if needed
import 'database/purchases_database.dart' as purchases_db; // Import Purchases DB for stats
import 'services/settings_service.dart';
import 'services/trial_service.dart';

class SupplierPaymentEntryScreen extends StatefulWidget {
  final bool isArabic;
  const SupplierPaymentEntryScreen({super.key, this.isArabic = false});

  @override
  State<SupplierPaymentEntryScreen> createState() => _SupplierPaymentEntryScreenState();
}

class _SupplierPaymentEntryScreenState extends State<SupplierPaymentEntryScreen> {
  int? _selectedSupplierId;
  String _selectedSupplierName = '';
  PaymentType _selectedType = PaymentType.standard;
  DateTime _selectedDate = DateTime.now();
  bool _isPaid = true;
  DateTime? _dueDate;
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  bool _isSaving = false;
  double _currentDebt = 0.0; // Track current debt

  Future<void> _savePayment() async {
    // Check Trial Version
    if (!await TrialService.isTrialActive()) {
      if (mounted) TrialService.showTrialExpiredDialog(context);
      return;
    }

    if (_selectedSupplierId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? 'يرجى تحديد مورد' : 'Veuillez sélectionner un fournisseur')));
      return;
    }
    
    final amount = double.tryParse(_amountController.text) ?? 0.0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? 'المبلغ يجب أن يكون أكبر من 0' : 'Le montant doit être supérieur à 0')));
      return;
    }

    // Debt Validation
    if (amount > _currentDebt) {
       ScaffoldMessenger.of(context).showSnackBar(
         SnackBar(content: Text(widget.isArabic ? 'المبلغ لا يمكن أن يتجاوز الدين الحالي (${_currentDebt.toStringAsFixed(2)} د.ج)' : 'Le montant ne peut pas dépasser la dette actuelle (${_currentDebt.toStringAsFixed(2)} DA)')),
       );
       return;
    }

    setState(() => _isSaving = true);

    try {
      // 1. Generate Ref
      final refCode = supplierPaymentsDatabase.generateReferenceCode();
      
      // 2. Get invoice prefix
      final invoicePrefix = await SettingsService.getInvoicePrefix();
      
      // 3. Fetch current dynamic balance (Total Purchases - Total Paid)
      
      // 4. Save
      await supplierPaymentsDatabase.createPaymentWithTransaction(
        supplierId: _selectedSupplierId!,
        supplierName: _selectedSupplierName,
        amount: amount,
        referenceCode: refCode,
        type: _selectedType,
        status: _isPaid ? PaymentStatus.confirmed : PaymentStatus.pending,
        note: _noteController.text,
        dueDate: _dueDate,
        currentSupplierBalance: 0.0, // Placeholder, can be improved later
        invoicePrefix: invoicePrefix.isNotEmpty ? invoicePrefix : null,
      );

      if (mounted) {
        Navigator.pop(context, true); // Return true to refresh list
      }
    } catch (e) {
      debugPrint("Error saving payment: $e");
      if (mounted) {
         ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Erreur: $e')));
         setState(() => _isSaving = false);
      }
    }
  }

  String _getTypeLabel(PaymentType type) {
    if (widget.isArabic) {
      switch (type) {
        case PaymentType.standard: return 'عادي';
        case PaymentType.avance: return 'تسبقة';
        case PaymentType.remboursement: return 'استرداد';
      }
    }
    switch (type) {
      case PaymentType.standard: return 'Standard';
      case PaymentType.avance: return 'Avance';
      case PaymentType.remboursement: return 'Remboursement';
    }
  }

  Future<void> _selectDate(BuildContext context, bool isDueDate) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isDueDate ? (_dueDate ?? DateTime.now()) : _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null) {
      setState(() {
        if (isDueDate) {
          _dueDate = picked;
        } else {
          _selectedDate = picked;
        }
      });
    }
  }

  String _formatDate(DateTime date) {
    if (widget.isArabic) {
      return "${date.year}/${date.month}/${date.day}";
    }
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        child: Column(
          children: [
            // Supplier Selection Row
            InkWell(
              onTap: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => SupplierListScreen(isSelectionMode: true, isArabic: widget.isArabic)),
                );
                
                  if (result != null && result is Map) {
                    setState(() {
                      _selectedSupplierId = result['id'];
                      _selectedSupplierName = result['name'];
                      // Debt is passed from SupplierListScreen in selection mode!
                      // In SupplierListScreen.dart: 
                      // 'debt': debt
                      _currentDebt = result['debt'] ?? 0.0;
                    });
                  }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                     Image.asset('assets/images/supliers.png', width: 40, height: 40),
                     const SizedBox(width: 10),
                     Text(widget.isArabic ? "الموردين" : "Fournisseurs", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                     const Spacer(),
                     Text(_selectedSupplierName.isNotEmpty ? _selectedSupplierName : (widget.isArabic ? "<لا أحد>" : "<aucun>"), 
                       style: TextStyle(color: _selectedSupplierName.isNotEmpty ? Colors.black : Colors.grey, fontWeight: _selectedSupplierName.isNotEmpty ? FontWeight.bold : FontWeight.normal)),
                     const Icon(Icons.chevron_right, color: Colors.grey),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Type Field
            _buildFormRow(widget.isArabic ? "النوع" : "Type", 
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<PaymentType>(
                    value: _selectedType,
                    isExpanded: true,
                    icon: Container(
                      color: const Color(0xFF0D47A1), // Dark blue arrow bg
                      child: const Icon(Icons.arrow_drop_down, color: Colors.white),
                    ),
                    items: PaymentType.values.map((PaymentType type) {
                      return DropdownMenuItem<PaymentType>(
                        value: type,
                        child: Text(_getTypeLabel(type)),
                      );
                    }).toList(),
                    onChanged: (newValue) {
                      setState(() {
                        _selectedType = newValue!;
                      });
                    },
                  ),
                ),
              )
            ),

            const SizedBox(height: 10),

            // Date Field
            _buildFormRow(widget.isArabic ? "تاريخ" : "Date", 
              InkWell(
                onTap: () => _selectDate(context, false),
                child: Container(
                  height: 40,
                  alignment: widget.isArabic ? Alignment.centerLeft : Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(_formatDate(_selectedDate)),
                ),
              )
            ),

            const SizedBox(height: 10),

            // Montant Field
            _buildFormRow(widget.isArabic ? "المبلغ" : "Montant", 
              Container(
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: TextField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0), // Vertically centered
                  ),
                ),
              )
            ),

            const SizedBox(height: 10),

            // Note Field
            _buildFormRow(widget.isArabic ? "ملاحظة" : "Note", 
              Container(
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: TextField(
                  controller: _noteController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.all(10),
                  ),
                ),
              )
            ),

            const SizedBox(height: 10),

            // Payé Toggle
            Row(
              children: [
                const SizedBox(width: 80), // Alignment padding
                Text(widget.isArabic ? "مدفوع" : "Payé", style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 20),
                Transform.scale(
                  scale: 1.2,
                  child: Switch(
                    value: _isPaid,
                    activeColor: Colors.white,
                    activeTrackColor: const Color(0xFF2C547F), // Dark blue track
                    onChanged: (val) {
                      setState(() {
                        _isPaid = val;
                      });
                    },
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

             // Date d'échéance Field
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(widget.isArabic ? "تاريخ الاستحقاق" : "Date d'échéance", style: const TextStyle(fontSize: 15)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                   child: InkWell(
                    onTap: () => _selectDate(context, true),
                    child: Container(
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      alignment: widget.isArabic ? Alignment.centerRight : Alignment.centerLeft,
                      child: Text(_dueDate != null ? _formatDate(_dueDate!) : ""),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 40),

            // Action Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Cancel Button
                SizedBox(
                  width: 140,
                  height: 45,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF44336), // Red
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(widget.isArabic ? "إلغاء" : "Annuler", style: const TextStyle(color: Colors.white, fontSize: 16)),
                        const SizedBox(width: 10),
                        const Icon(Icons.close, color: Colors.white, size: 20),
                      ],
                    ),
                  ),
                ),
                
                // Validate Button
                SizedBox(
                  width: 140,
                  height: 45,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2196F3), // Blue
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                       padding: EdgeInsets.zero,
                    ),
                    onPressed: _isSaving ? null : () {
                      TrialService.checkTrialAndShowDialog(context, _savePayment);
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(_isSaving ? (widget.isArabic ? "جاري الحفظ..." : "Enregistrement...") : (widget.isArabic ? "حفظ" : "Valider"), style: const TextStyle(color: Colors.white, fontSize: 16)),
                         const SizedBox(width: 10),
                        if (!_isSaving) const Icon(Icons.check, color: Colors.white, size: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildFormRow(String label, Widget field) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center, // Center vertically
      children: [
        SizedBox(
          width: 80, // Fixed label width
          child: Text(label, style: const TextStyle(fontSize: 16)),
        ),
        const SizedBox(width: 10),
        Expanded(child: field),
      ],
    );
  }
}
