import 'package:flutter/material.dart';
import 'database/sales_database.dart';
import 'database/database.dart' as db;

class StatisticsScreen extends StatefulWidget {
  final bool isArabic;
  const StatisticsScreen({super.key, this.isArabic = false});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 1));
  DateTime _endDate = DateTime.now();
  
  // Stats Data
  double _totalVentes = 0.0;
  int _totalArticles = 0; // Product count (integer)
  double _totalVersements = 0.0;
  double _margeBeneficiaire = 0.0;
  
  // Loading State
  bool _isLoading = true;
  
  // Cache (keyed by "start_end" string)
  final Map<String, Map<String, dynamic>> _statsCache = {};

  @override
  void initState() {
    super.initState();
    _fetchStats();
  }

  String _getCacheKey() {
    return '${_startDate.toIso8601String()}_${_endDate.toIso8601String()}';
  }

  Future<void> _fetchStats() async {
    final cacheKey = _getCacheKey();
    
    // Check cache first
    if (_statsCache.containsKey(cacheKey)) {
      final cached = _statsCache[cacheKey]!;
      setState(() {
        _totalVentes = cached['totalVentes'] ?? 0.0;
        _totalArticles = cached['totalArticles'] ?? 0;
        _totalVersements = cached['totalVersements'] ?? 0.0;
        _margeBeneficiaire = cached['margeBeneficiaire'] ?? 0.0;
        _isLoading = false;
      });
      return;
    }
    
    // Show loading immediately
    setState(() => _isLoading = true);
    
    try {
      // Parallel queries: Sales stats + Product count
      final salesStatsFuture = salesDatabase.getStatsSummary(_startDate, _endDate);
      final productCountFuture = db.database.getProductsCount();
      
      final salesStats = await salesStatsFuture;
      final productCount = await productCountFuture;
      
      final totalVentes = salesStats['totalSales'] ?? 0.0;
      final totalVersements = salesStats['totalPaid'] ?? 0.0;
      final margeBeneficiaire = salesStats['totalProfit'] ?? 0.0;
      
      // Save to cache
      _statsCache[cacheKey] = {
        'totalVentes': totalVentes,
        'totalArticles': productCount,
        'totalVersements': totalVersements,
        'margeBeneficiaire': margeBeneficiaire,
      };
      
      if (mounted) {
        setState(() {
          _totalVentes = totalVentes;
          _totalArticles = productCount;
          _totalVersements = totalVersements;
          _margeBeneficiaire = margeBeneficiaire;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
    }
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
      _fetchStats(); // Trigger fetch on date change
    }
  }

  String _formatDate(DateTime date) {
    if (widget.isArabic) {
      return "${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}";
    }
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
  }

  String _formatNumber(double value) {
    return value.toStringAsFixed(2).replaceAll('.', ',');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(widget.isArabic ? "الإحصائيات" : "Statistiques", style: const TextStyle(fontSize: 18)),
        backgroundColor: const Color(0xFF1E2329),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      body: Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                // Date Selection Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(widget.isArabic ? "من : " : "Du : ", style: const TextStyle(fontWeight: FontWeight.bold)),
                    _buildDateSelector(context, _startDate, true),
                    const SizedBox(width: 15),
                    Text(widget.isArabic ? "إلى : " : "au : ", style: const TextStyle(fontWeight: FontWeight.bold)),
                    _buildDateSelector(context, _endDate, false),
                  ],
                ),
                const SizedBox(height: 20),

                // "Statistiques Généraux" Header
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6A7B9C), Color(0xFF2C3E50)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    widget.isArabic ? "الإحصائيات العامة" : "Statistiques Généraux",
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                _isLoading 
                  ? const Center(child: CircularProgressIndicator())
                  : LayoutBuilder(builder: (context, constraints) {
                      return Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: constraints.maxWidth > 0 ? constraints.maxWidth : MediaQuery.of(context).size.width,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 16,
                              runSpacing: 16,
                              children: [
                                _buildStatCard(widget.isArabic ? "إجمالي المبيعات" : "Total Vente", _formatNumber(_totalVentes), "assets/images/total vonte.png", Colors.black),
                                _buildStatCard(widget.isArabic ? "إجمالي المواد" : "Total Articles", _totalArticles.toString(), "assets/images/total charges.png", Colors.blue[700]!),
                                _buildStatCard(widget.isArabic ? "إجمالي الدفوعات" : "Total versements", _formatNumber(_totalVersements), "assets/images/total versements.png", Colors.black),
                                _buildStatCard(widget.isArabic ? "هامش الربح" : "Marge Bénéficiaire", _formatNumber(_margeBeneficiaire), "assets/images/هامش الربح.png", Colors.green[700]!),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDateSelector(BuildContext context, DateTime date, bool isStart) {
    return InkWell(
      onTap: () => _selectDate(context, isStart),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Text(
          _formatDate(date),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildStatCard(String title, String value, String imagePath, Color valueColor) {
    return Container(
      width: 160, 
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 5,
            spreadRadius: 1,
            offset: const Offset(0, 2),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.black87)),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: Image.asset(imagePath, width: 40, height: 40, fit: BoxFit.contain),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.bottomRight,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: valueColor,
                fontFamily: "Courier",
              ),
            ),
          ),
        ],
      ),
    );
  }
}
