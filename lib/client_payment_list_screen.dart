import 'package:flutter/material.dart';
import 'dart:async';
import 'client_payment_entry_screen.dart';
import 'database/client_payments_database.dart';
import 'utils/payment_printer.dart';
import 'services/cache_service.dart';
import 'services/deleted_records_service.dart';
import 'services/settings_service.dart';

class ClientPaymentListScreen extends StatefulWidget {
  final bool isArabic;
  const ClientPaymentListScreen({super.key, this.isArabic = false});

  @override
  State<ClientPaymentListScreen> createState() => _ClientPaymentListScreenState();
}

class _ClientPaymentListScreenState extends State<ClientPaymentListScreen> {
  // Pagination State
  static const int _pageSize = 30; // Smart Loading: 30 per page
  List<ClientPayment> _payments = [];
  int _currentPage = 1;
  int _totalCount = 0;
  bool _isLoading = false;
  
  // Filters
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 1));
  DateTime _endDate = DateTime.now();
  
  // Search
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  


  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }


  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    
    try {
      // Calculate offset for pagination
      final offset = (_currentPage - 1) * _pageSize;
      
      // Load ONLY current page (Smart Loading)
      final payments = await clientPaymentsDatabase.getPaymentsPaginated(
        limit: _pageSize,
        offset: offset,
        startDate: _startDate,
        endDate: _endDate,
      );
      
      // Load count with caching
      final cacheKey = 'client_payments_count_${_startDate.toIso8601String()}_${_endDate.toIso8601String()}';
      int count;
      if (cacheService.has(cacheKey)) {
        count = cacheService.get(cacheKey);
      } else {
        count = await clientPaymentsDatabase.getPaymentsCount(
          startDate: _startDate,
          endDate: _endDate,
        );
        cacheService.set(cacheKey, count);
      }
      
        if (mounted) {
          setState(() {
            _payments = payments;
            _totalCount = count;
            _isLoading = false;
          });
        }
    } catch (e) {
      debugPrint("Error loading payments: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int get _totalPages => (_totalCount / _pageSize).ceil();

  void _nextPage() {
    if (_currentPage < _totalPages) {
      setState(() => _currentPage++);
      _loadData();
    }
  }

  void _prevPage() {
    if (_currentPage > 1) {
      setState(() => _currentPage--);
      _loadData();
    }
  }

  void _onDateFilterChanged() {
    setState(() => _currentPage = 1);
    _loadData();
  }

  Future<void> _selectDate(BuildContext context, bool isStart) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
      _onDateFilterChanged();
    }
  }

  // Delete Payment
  Future<void> _deletePayment(int id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(widget.isArabic ? "تأكيد" : "Confirmation"),
        content: Text(widget.isArabic ? "هل تريد حقًا حذف هذه الدفعة؟" : "Voulez-vous vraiment supprimer ce versement ?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(widget.isArabic ? "إلغاء" : "Annuler")),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(widget.isArabic ? "حذف" : "Supprimer", style: const TextStyle(color: Colors.red))),
        ],
      ),
    );
    
    if (confirm == true) {
      // Track deletion for server sync
      final prefix = await SettingsService.getInvoicePrefix();
      await DeletedRecordsService.trackDeletion(
        tableName: 'client_payments',
        invoicePrefix: prefix,
        localId: id,
      );
      
      setState(() => _isLoading = true);
      await clientPaymentsDatabase.deletePaymentWithTransaction(id);
      cacheService.clear(); // Clear cache on delete
      _loadData(); // Refresh
    }
  }

  String _formatDateDetailed(DateTime date) {
    // Manual formatting for French "Vendredi 30 Janvier"
    final days = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
    final months = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
    if (widget.isArabic) {
      // Simple Arabic date formatting
      return "${date.year}/${date.month}/${date.day}";
    }
    return "${days[date.weekday - 1]} ${date.day} ${months[date.month - 1]}";
  }

  String _formatDate(DateTime date) {
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
  }

  String _getStatusLabel(PaymentStatus status) {
    switch (status) {
      case PaymentStatus.draft: return widget.isArabic ? 'مسودة' : 'Brouillon';
      case PaymentStatus.pending: return widget.isArabic ? 'قيد الانتظار' : 'En attente';
      case PaymentStatus.confirmed: return widget.isArabic ? 'مؤكد' : 'Confirmé';
      case PaymentStatus.cancelled: return widget.isArabic ? 'ملغى' : 'Annulé';
      case PaymentStatus.reversed: return widget.isArabic ? 'معكوس' : 'Renversé';
    }
  }

  Color _getStatusColor(PaymentStatus status) {
    switch (status) {
      case PaymentStatus.draft: return Colors.grey;
      case PaymentStatus.pending: return Colors.orange;
      case PaymentStatus.confirmed: return Colors.green;
      case PaymentStatus.cancelled: return Colors.red;
      case PaymentStatus.reversed: return Colors.purple;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE0E0E0),
      appBar: AppBar(
        backgroundColor: const Color(0xFF6A7B9C),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.isArabic ? "قائمة مدفوعات الزبائن" : "Liste des Versements Clients",
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
        elevation: 0,
      ),
      body: Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Column(
        children: [
          // Header Section
          Container(
            padding: const EdgeInsets.all(8.0),
            color: const Color(0xFFEEEEEE),
            child: Column(
              children: [
                // Date Range and Pagination Row
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(widget.isArabic ? "من : " : "Du : ", style: const TextStyle(fontWeight: FontWeight.bold)),
                      _buildDateSelector(context, _startDate, true),
                      const SizedBox(width: 10),
                      Text(widget.isArabic ? "إلى : " : "au : ", style: const TextStyle(fontWeight: FontWeight.bold)),
                      _buildDateSelector(context, _endDate, false),
                      const SizedBox(width: 20),
                      // Pagination Buttons
                      Container(
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Colors.grey),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.chevron_left, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 30),
                              onPressed: _currentPage > 1 ? _prevPage : null,
                            ),
                            Container(width: 1, color: Colors.grey, height: 30),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4.0),
                              child: Text(
                                "$_currentPage / ${_totalPages == 0 ? 1 : _totalPages}", 
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                            Container(width: 1, color: Colors.grey, height: 30),
                            IconButton(
                              icon: const Icon(Icons.chevron_right, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 30),
                              onPressed: _currentPage < _totalPages ? _nextPage : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Green Add Button
                      Container(
                        height: 30,
                        width: 30,
                        decoration: BoxDecoration(
                          color: Colors.green,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.add, color: Colors.white, size: 20),
                          padding: EdgeInsets.zero,
                          onPressed: () async {
                            final result = await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => ClientPaymentEntryScreen(isArabic: widget.isArabic)),
                            );
                            if (result == true) {
                              cacheService.clear(); // Clear cache on add
                              _loadData(); // Refresh on return
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Info: Total records
                Text(
                  widget.isArabic ? "المجموع: $_totalCount دفعة" : "Total: $_totalCount versements",
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),
          
          // List Section
          Expanded(
            child: _isLoading 
              ? const Center(child: CircularProgressIndicator())
              : _payments.isEmpty 
                ? Center(child: Text(widget.isArabic ? "لا توجد دفعات" : "Aucun versement trouvé"))
                : ListView.builder(
                    itemCount: _payments.length,
                    padding: const EdgeInsets.all(8),
                    itemBuilder: (context, index) {
                      final payment = _payments[index];
                      // Determine type label
                      String typeLabel = widget.isArabic ? "عادي" : "Standard";
                      if (payment.type == PaymentType.avance) typeLabel = widget.isArabic ? "تسبقة" : "Avance";
                      else if (payment.type == PaymentType.remboursement) typeLabel = widget.isArabic ? "استرداد" : "Remboursement";

                      return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                               BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 4, offset: const Offset(0, 2)),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Index Row
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.grey.shade200,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      "${(_currentPage - 1) * _pageSize + index + 1}",
                                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 11),
                                    ),
                                  ),
                                  const Spacer(),
                                ],
                              ),
                              const SizedBox(height: 4),
                              // Top Row: Icon + Title + Date
                              Row(
                                children: [
                                  // Use same asset or fallback icon
                                  Image.asset('assets/images/versements.png', width: 24, height: 24, errorBuilder: (c, e, s) => const Icon(Icons.payment, color: Colors.blue)), 
                                  const SizedBox(width: 8),
                                  Text(
                                    "${widget.isArabic ? 'دفعة رقم' : 'Versement n°'} ${payment.invoicePrefix ?? ''}${payment.originalId ?? payment.id}",
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                  const Spacer(),
                                  Text(
                                    _formatDateDetailed(payment.date),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                  ),
                                ],
                              ),
                              const Divider(height: 12, color: Colors.grey),
                              
                              // Middle Row: Info + Amount/Delete
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Print Icon
                                  IconButton(
                                    icon: const Icon(Icons.print, color: Colors.black54, size: 20),
                                    onPressed: () {
                                      PaymentPrinter.printPayment(
                                        id: payment.id,
                                        name: payment.clientName,
                                        date: payment.date,
                                        amount: payment.amount,
                                        typeLabel: typeLabel,
                                      );
                                    },
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  ),
                                  const SizedBox(width: 8),
                                  
                                  // Name, Type, Status
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          " : ${payment.clientName}", 
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Text(
                                              typeLabel, 
                                              style: TextStyle(color: Colors.blue[800], fontWeight: FontWeight.bold, fontSize: 13),
                                            ),
                                            const SizedBox(width: 10),
                                            // Status Label (Now Beside Type)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: _getStatusColor(payment.status).withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(4),
                                                border: Border.all(color: _getStatusColor(payment.status).withOpacity(0.5)),
                                              ),
                                              child: Text(
                                                _getStatusLabel(payment.status),
                                                style: TextStyle(fontSize: 10, color: _getStatusColor(payment.status), fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  
                                  // Amount and Delete
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Row(
                                        children: [
                                          // Amount (Green for Clients because it is IN)
                                          Text(
                                            "${payment.amount.toStringAsFixed(2)} DA", // Or formatCurrency
                                            style: const TextStyle(
                                              color: Colors.green, // KEEP GREEN for clients
                                              fontWeight: FontWeight.bold,
                                              fontSize: 18,
                                              fontFamily: 'Courier', 
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          // Trash Icon
                                          InkWell(
                                            onTap: () => _deletePayment(payment.id),
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: BoxDecoration(
                                                color: Colors.red.withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: const Icon(Icons.delete, color: Colors.red, size: 20),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                      );
                    },
                  ),
          ),


        ],
        ),
      ),
    );
  }

  Widget _buildDateSelector(BuildContext context, DateTime date, bool isStart) {
    return InkWell(
      onTap: () => _selectDate(context, isStart),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: Colors.white,
        child: Text(
          _formatDate(date),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }


}
