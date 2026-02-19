import 'package:flutter/material.dart';

/// Transaction category for color coding
enum TransactionCategory { recette, depense }

/// Unified transaction model for Cash Drawer display
class CaisseTransaction {
  final int id;
  final String type;           // 'sale', 'purchase', 'client_payment', 'supplier_payment'
  final String label;          // 'Vente', 'Achat', 'Versement client', 'Versement fournisseur'
  final String labelPrefix;    // 'BL', 'BA', '', ''
  final String partyName;
  final double amount;
  final DateTime date;
  final TransactionCategory category;
  
  /// Background color based on category
  Color get backgroundColor => category == TransactionCategory.recette 
    ? Colors.green[50]! 
    : Colors.red[50]!;
  
  /// Border/accent color based on category
  Color get borderColor => category == TransactionCategory.recette 
    ? Colors.green[300]! 
    : Colors.red[300]!;
    
  /// Text color for labels
  Color get textColor => category == TransactionCategory.recette 
    ? Colors.green[800]! 
    : Colors.red[800]!;
    
  /// Amount color (prominent display)
  Color get amountColor => category == TransactionCategory.recette 
    ? Colors.green[700]! 
    : Colors.red[700]!;

  CaisseTransaction({
    required this.id,
    required this.type,
    required this.label,
    required this.labelPrefix,
    required this.partyName,
    required this.amount,
    required this.date,
    required this.category,
  });
  
  /// Factory for Sales (Recette - Green)
  factory CaisseTransaction.fromSale({
    required int id,
    required String clientName,
    required double amount,
    required DateTime date,
  }) {
    return CaisseTransaction(
      id: id,
      type: 'sale',
      label: 'Vente',
      labelPrefix: 'BL',
      partyName: clientName,
      amount: amount,
      date: date,
      category: TransactionCategory.recette,
    );
  }
  
  /// Factory for Purchases (Dépense - Red)
  factory CaisseTransaction.fromPurchase({
    required int id,
    required String supplierName,
    required double amount,
    required DateTime date,
  }) {
    return CaisseTransaction(
      id: id,
      type: 'purchase',
      label: 'Achat',
      labelPrefix: 'BA',
      partyName: supplierName,
      amount: amount,
      date: date,
      category: TransactionCategory.depense,
    );
  }
  
  /// Factory for Client Payments (Recette - Green)
  factory CaisseTransaction.fromClientPayment({
    required int id,
    required String clientName,
    required double amount,
    required DateTime date,
  }) {
    return CaisseTransaction(
      id: id,
      type: 'client_payment',
      label: 'Versement client',
      labelPrefix: '',
      partyName: clientName,
      amount: amount,
      date: date,
      category: TransactionCategory.recette,
    );
  }
  
  /// Factory for Supplier Payments (Dépense - Red)
  factory CaisseTransaction.fromSupplierPayment({
    required int id,
    required String supplierName,
    required double amount,
    required DateTime date,
  }) {
    return CaisseTransaction(
      id: id,
      type: 'supplier_payment',
      label: 'Versement fournisseur',
      labelPrefix: '',
      partyName: supplierName,
      amount: amount,
      date: date,
      category: TransactionCategory.depense,
    );
  }
}

/// Summary totals for Cash Drawer footer
class CaisseTotals {
  final double recettes;   // Sales paid + Client payments
  final double depenses;   // Purchases paid + Supplier payments
  
  /// Net balance (Recettes - Dépenses)
  double get total => recettes - depenses;
  
  CaisseTotals({
    required this.recettes, 
    required this.depenses,
  });
  
  /// Empty totals
  factory CaisseTotals.empty() {
    return CaisseTotals(recettes: 0.0, depenses: 0.0);
  }
}
