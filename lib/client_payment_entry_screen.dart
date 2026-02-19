import 'package:flutter/material.dart';
import 'client_list_screen.dart';
import 'database/client_payments_database.dart';
import 'database/clients_database.dart';
import 'services/settings_service.dart';
import 'services/trial_service.dart';

class ClientPaymentEntryScreen extends StatefulWidget {
  final bool isArabic;
  const ClientPaymentEntryScreen({super.key, this.isArabic = false});

  @override
  State<ClientPaymentEntryScreen> createState() => _ClientPaymentEntryScreenState();
}

class _ClientPaymentEntryScreenState extends State<ClientPaymentEntryScreen> {
  PaymentType _selectedType = PaymentType.standard;
  DateTime _selectedDate = DateTime.now();
  PaymentStatus _paymentStatus = PaymentStatus.confirmed;
  DateTime? _dueDate;
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  
  // Selected Client
  int? _selectedClientId;
  String _selectedClientName = '<aucun>';
  
  bool _isLoading = false;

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

  Future<void> _selectClient() async {
    final result = await Navigator.push<Client>(
      context,
      MaterialPageRoute(
        builder: (context) => ClientListScreen(selectionMode: true, isArabic: widget.isArabic),
      ),
    );
    
    if (result != null) {
      setState(() {
        _selectedClientId = result.id;
        _selectedClientName = result.name;
      });
    }
  }

  Future<void> _savePayment() async {
    // Check Trial Version
    if (!await TrialService.isTrialActive()) {
      if (mounted) TrialService.showTrialExpiredDialog(context);
      return;
    }

    // Validation
    if (_selectedClientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
         SnackBar(content: Text(widget.isArabic ? 'يرجى تحديد زبون' : 'Veuillez sélectionner un client'), backgroundColor: Colors.red),
      );
      return;
    }
    
    final amount = double.tryParse(_amountController.text) ?? 0;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
         SnackBar(content: Text(widget.isArabic ? 'المبلغ يجب أن يكون أكبر من 0' : 'Le montant doit être supérieur à 0'), backgroundColor: Colors.red),
      );
      return;
    }
    
    setState(() => _isLoading = true);
    
    try {
      // Generate unique reference code
      final referenceCode = clientPaymentsDatabase.generateReferenceCode();
      
      // Get invoice prefix
      final invoicePrefix = await SettingsService.getInvoicePrefix();
      
      // Get current client balance (from Sales - not stored, calculated dynamically)
      // For now, we'll pass 0 as we're not tracking client debt in this screen
      final currentBalance = 0.0;
      
      // Save payment with transaction
      await clientPaymentsDatabase.createPaymentWithTransaction(
        clientId: _selectedClientId!,
        clientName: _selectedClientName,
        amount: amount,
        referenceCode: referenceCode,
        type: _selectedType,
        status: _paymentStatus,
        note: _noteController.text.isEmpty ? null : _noteController.text,
        dueDate: _dueDate,
        currentClientBalance: currentBalance,
        invoicePrefix: invoicePrefix.isNotEmpty ? invoicePrefix : null,
      );
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text(widget.isArabic ? 'تم تسجيل الدفعة بنجاح' : 'Versement enregistré avec succès'), backgroundColor: Colors.green),
        );
        Navigator.pop(context, true); // Return true to indicate success
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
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
            // Client Selection Row
            InkWell(
              onTap: _selectClient,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _selectedClientId != null ? Colors.green : Colors.grey.shade300),
                ),
                child: Row(
                  children: [
                     Image.asset('assets/images/client.png', width: 40, height: 40),
                     const SizedBox(width: 10),
                     Text(widget.isArabic ? "زبون" : "Clients", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                     const Spacer(),
                     Text(
                       _selectedClientName, 
                       style: TextStyle(
                         color: _selectedClientId != null ? Colors.black : Colors.grey,
                         fontWeight: _selectedClientId != null ? FontWeight.bold : FontWeight.normal,
                       ),
                     ),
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
                      color: const Color(0xFF0D47A1),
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
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0),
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

            // Status Toggle (replaces isPaid)
            Row(
              children: [
                const SizedBox(width: 80),
                Text(widget.isArabic ? "مؤكد" : "Confirmé", style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 20),
                Transform.scale(
                  scale: 1.2,
                  child: Switch(
                    value: _paymentStatus == PaymentStatus.confirmed,
                    activeColor: Colors.white,
                    activeTrackColor: const Color(0xFF2C547F),
                    onChanged: (val) {
                      setState(() {
                        _paymentStatus = val ? PaymentStatus.confirmed : PaymentStatus.pending;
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
                      backgroundColor: const Color(0xFFF44336),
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
                      backgroundColor: const Color(0xFF2196F3),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                       padding: EdgeInsets.zero,
                    ),
                    onPressed: _isLoading ? null : () {
                      TrialService.checkTrialAndShowDialog(context, _savePayment);
                    },
                    child: _isLoading
                      ? const SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(widget.isArabic ? "حفظ" : "Valider", style: const TextStyle(color: Colors.white, fontSize: 16)),
                             const SizedBox(width: 10),
                            const Icon(Icons.check, color: Colors.white, size: 20),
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

  Widget _buildFormRow(String label, Widget field) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 80,
          child: Text(label, style: const TextStyle(fontSize: 16)),
        ),
        const SizedBox(width: 10),
        Expanded(child: field),
      ],
    );
  }
}
