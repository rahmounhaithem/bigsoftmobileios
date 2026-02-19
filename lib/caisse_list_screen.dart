import 'dart:async';
import 'package:flutter/material.dart';
import 'models/caisse_models.dart';
import 'services/caisse_service.dart';

class CaisseListScreen extends StatefulWidget {
  final bool isArabic;
  const CaisseListScreen({super.key, this.isArabic = false});

  @override
  State<CaisseListScreen> createState() => _CaisseListScreenState();
}

class _CaisseListScreenState extends State<CaisseListScreen> {
  // Date Range
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 1));
  DateTime _endDate = DateTime.now();
  
  // Data
  List<CaisseTransaction> _transactions = [];
  CaisseTotals _totals = CaisseTotals.empty();
  int _totalCount = 0;
  
  // State
  bool _isLoading = true;
  bool _hasError = false;
  
  // Pagination
  int _currentPage = 1;
  static const int _pageSize = 30;
  
  // Search
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    // CLEAR CASH - Memory cleanup on exit
    _transactions.clear();
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  /// Load data from all 4 databases using CaisseService
  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });

    try {
      final searchQuery = _searchController.text.isEmpty ? null : _searchController.text;
      
      // Parallel execution: transactions, totals, and count
      final results = await Future.wait([
        caisseService.getTransactions(
          startDate: _startDate,
          endDate: _endDate,
          searchQuery: searchQuery,
          page: _currentPage,
          limit: _pageSize,
        ),
        caisseService.getTotals(
          startDate: _startDate,
          endDate: _endDate,
        ),
        caisseService.getTotalCount(
          startDate: _startDate,
          endDate: _endDate,
          searchQuery: searchQuery,
        ),
      ]);

      if (!mounted) return;
      
      setState(() {
        _transactions = results[0] as List<CaisseTransaction>;
        _totals = results[1] as CaisseTotals;
        _totalCount = results[2] as int;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hasError = true;
        _isLoading = false;
      });
      debugPrint('Error loading caisse data: $e');
    }
  }

  /// Handle search with debounce (300ms)
  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _currentPage = 1;
      _loadData();
    });
  }

  /// Select date for start or end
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
        _currentPage = 1;
      });
      _loadData();
    }
  }

  String _formatDate(DateTime date) {
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
  }

  String _formatAmount(double amount) {
    return amount.toStringAsFixed(2).replaceAll('.', ',');
  }

  int get _totalPages => (_totalCount / _pageSize).ceil().clamp(1, 999);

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
          widget.isArabic ? "الخزينة" : "Caisses enregistreuses",
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
        elevation: 0,
      ),
      body: Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Column(
          children: [
            // Header Section
            _buildHeader(),
            
            // List Section
            Expanded(
              child: _buildTransactionList(),
            ),

            // Footer Section
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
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
                _buildPaginationControls(),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Search Bar
          Container(
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: widget.isArabic ? "بحث بالاسم..." : "Recherche par nom...",
                hintStyle: const TextStyle(color: Colors.grey),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                prefixIcon: const Icon(Icons.search, color: Colors.grey),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateSelector(BuildContext context, DateTime date, bool isStart) {
    return InkWell(
      onTap: () => _selectDate(context, isStart),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: Colors.grey[300]!),
        ),
        child: Text(
          _formatDate(date),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildPaginationControls() {
    return Container(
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
            icon: Icon(widget.isArabic ? Icons.chevron_right : Icons.chevron_left, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30),
            onPressed: _currentPage > 1 ? () {
              setState(() => _currentPage--);
              _loadData();
            } : null,
          ),
          Container(width: 1, color: Colors.grey, height: 30),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4.0),
            child: Text(
              "$_currentPage / $_totalPages",
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
          Container(width: 1, color: Colors.grey, height: 30),
          IconButton(
            icon: Icon(widget.isArabic ? Icons.chevron_left : Icons.chevron_right, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30),
            onPressed: _currentPage < _totalPages ? () {
              setState(() => _currentPage++);
              _loadData();
            } : null,
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionList() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_hasError) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 16),
            Text(widget.isArabic ? "خطأ في التحميل" : "Erreur de chargement"),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _loadData,
              child: Text(widget.isArabic ? "إعادة المحاولة" : "Réessayer"),
            ),
          ],
        ),
      );
    }

    if (_transactions.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              widget.isArabic ? "لا توجد معاملات" : "Aucune transaction",
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            ),
          ],
        ),
      );
    }

    return Container(
      color: const Color(0xFFF5F5F5),
      child: ListView.builder(
        padding: const EdgeInsets.all(8),
        itemCount: _transactions.length,
        itemBuilder: (context, index) {
          return _buildTransactionCard(_transactions[index]);
        },
      ),
    );
  }

  Widget _buildTransactionCard(CaisseTransaction transaction) {
    final isRecette = transaction.category == TransactionCategory.recette;
    
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: transaction.backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border(
           // RTL safe border
           right: widget.isArabic ? BorderSide(color: transaction.borderColor, width: 4) : BorderSide.none,
           left: widget.isArabic ? BorderSide.none : BorderSide(color: transaction.borderColor, width: 4),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(13),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Icon
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isRecette ? Colors.green[100] : Colors.red[100],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _getIconForType(transaction.type),
                color: transaction.textColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title Row: Label + N°
                  Row(
                    children: [
                      Text(
                        transaction.label,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: transaction.textColor,
                        ),
                      ),
                      if (transaction.labelPrefix.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          "${transaction.labelPrefix} ${widget.isArabic ? 'رقم' : 'N°'} : ${transaction.id}",
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[700],
                          ),
                        ),
                      ] else ...[
                        const SizedBox(width: 8),
                        Text(
                          "${widget.isArabic ? 'رقم' : 'N°'} : ${transaction.id}",
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isRecette 
                      ? "${widget.isArabic ? 'لـ' : 'Pour'} : ${transaction.partyName}" 
                      : "${widget.isArabic ? 'من' : 'Par'} : ${transaction.partyName}",
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[600],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            // Amount
            Text(
              _formatAmount(transaction.amount),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: transaction.amountColor,
                fontFamily: "Courier",
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getIconForType(String type) {
    switch (type) {
      case 'sale':
        return Icons.receipt_long;
      case 'purchase':
        return Icons.shopping_cart;
      case 'client_payment':
        return Icons.payments;
      case 'supplier_payment':
        return Icons.payment;
      default:
        return Icons.attach_money;
    }
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: const Color(0xFFEEEEEE),
      child: Column(
        children: [
          _buildFooterRow(widget.isArabic ? "المجموع :" : "Total :", _formatAmount(_totals.total), Colors.blue[900]!),
          const SizedBox(height: 5),
          _buildFooterRow(widget.isArabic ? "المداخيل :" : "Recettes :", _formatAmount(_totals.recettes), Colors.green[700]!),
          const SizedBox(height: 5),
          _buildFooterRow(widget.isArabic ? "المصاريف :" : "Dépenses :", _formatAmount(_totals.depenses), Colors.red[700]!),
        ],
      ),
    );
  }

  Widget _buildFooterRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: color,
            fontFamily: "Courier",
          ),
        ),
      ],
    );
  }
}
