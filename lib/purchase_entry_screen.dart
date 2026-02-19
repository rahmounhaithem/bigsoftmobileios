import 'dart:io';
import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'supplier_list_screen.dart';
import 'stock_screen.dart';
import 'database/database.dart' as db;
import 'database/purchases_database.dart' as purchases_db;
import 'services/settings_service.dart';
import 'services/trial_service.dart';

class PurchaseEntryScreen extends StatefulWidget {
  final purchases_db.Purchase? existingPurchase;
  final List<purchases_db.PurchaseItem>? existingItems;
  final bool isArabic;

  const PurchaseEntryScreen({super.key, this.existingPurchase, this.existingItems, this.isArabic = false});

  @override
  State<PurchaseEntryScreen> createState() => _PurchaseEntryScreenState();
}

class _PurchaseEntryScreenState extends State<PurchaseEntryScreen> {
  // State
  Map<String, dynamic>? _selectedSupplier;
  List<Map<String, dynamic>> _purchaseItems = []; // Not final so we can re-assign if needed, but List is mutable
  
  bool _isLoading = false;

  double get _totalPurchase => _purchaseItems.fold(0.0, (sum, item) => sum + (item['total'] as double));

  @override
  void initState() {
    super.initState();
    if (widget.existingPurchase != null) {
      _initExistingPurchase();
    }
  }

  Future<void> _initExistingPurchase() async {
    setState(() => _isLoading = true);
    
    // 1. Setup Supplier
    if (widget.existingPurchase!.supplierId != null) {
       _selectedSupplier = {
         'id': widget.existingPurchase!.supplierId,
         'name': widget.existingPurchase!.supplierName,
       };
    } else {
       if (widget.existingPurchase!.supplierName != "Fournisseur Inconnu") {
          _selectedSupplier = {'name': widget.existingPurchase!.supplierName};
       }
    }

    // 2. Hydrate Items from PurchaseItem snapshot data
    if (widget.existingItems != null) {
      for (var item in widget.existingItems!) {
        // Try to fetch the current product from database
        final product = await db.database.getProductById(item.productId);
        
        if (product != null) {
          // Product exists - use current data but keep invoice price
          _purchaseItems.add({
            'product': product,
            'qty': item.quantity,
            'price': item.price, // Keep invoice price
            'colis': item.colis,
            'total': item.total,
            'isDeleted': false, // Product still exists
          });
        } else {
          // Product was deleted - create a proxy Product from snapshot data
          final proxyProduct = db.Product(
            id: item.productId,
            name: item.productName,
            purchasePrice: item.price,
            salePrice: 0, // Not relevant for purchases
            stock: 0, // No stock since product is deleted
          );
          
          _purchaseItems.add({
            'product': proxyProduct,
            'qty': item.quantity,
            'price': item.price,
            'colis': item.colis,
            'total': item.total,
            'isDeleted': true, // Mark as deleted - prevents quantity increase
          });
        }
      }
    }

    if (mounted) setState(() => _isLoading = false);
  }

  // Supplier Selection
  Future<void> _selectSupplier() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => SupplierListScreen(isSelectionMode: true, isArabic: widget.isArabic)),
    );

    if (result != null && result is Map<String, dynamic>) {
      setState(() {
        _selectedSupplier = result;
      });
    }
  }

  // Product Selection
  Future<void> _selectProduct() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => StockScreen(isSelectionMode: true, isArabic: widget.isArabic)),
    );

    if (result != null && result is db.Product) {
      _showQuantityDialog(result);
    }
  }

  // Quantity Dialog (Using Purchase Price)
  void _showQuantityDialog(db.Product product, {int? index, Map<String, dynamic>? existingItem, bool isDeleted = false}) {
    double quantity = existingItem != null ? existingItem['qty'] : 1.0;
    double originalQty = quantity; // Store original quantity for deleted products
    double price = existingItem != null ? existingItem['price'] : product.purchasePrice; // Use Purchase Price
    double colisQty = existingItem != null ? existingItem['colis'] : 0.0;
    
    // Create Controller
    final TextEditingController priceController = TextEditingController(text: price.toStringAsFixed(2));
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              contentPadding: const EdgeInsets.all(20),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                   // Header
                  Row(
                    children: [
                      // Product Image
                      Container(
                        width: 55,
                        height: 55,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: Colors.grey.shade100,
                        ),
                        child: product.thumbnailPath != null && product.thumbnailPath!.isNotEmpty
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.file(
                                  File(product.thumbnailPath!),
                                  fit: BoxFit.cover,
                                  cacheWidth: 150,
                                  cacheHeight: 150,
                                  errorBuilder: (_, __, ___) => Image.asset('assets/images/box.png'),
                                ),
                              )
                            : Image.asset('assets/images/box.png', errorBuilder: (_, __, ___) => const Icon(Icons.image)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          product.name,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  
                  // Price Input (Purchase Price)
                  Text(widget.isArabic ? "سعر الشراء :" : "Prix Achat :", style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 5),
                  Center(
                    child: Container(
                      width: 150,
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: Colors.blue, width: 2)),
                      ),
                      child: TextField(
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        controller: priceController, 
                        onChanged: (val) {
                          final newPrice = double.tryParse(val) ?? 0.0;
                          price = newPrice; 
                        },
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                        decoration: const InputDecoration(border: InputBorder.none),
                      ),
                    ),
                  ),
                  const SizedBox(height: 15),

                  // Quantity Controls
                  Text(widget.isArabic ? "الكمية :" : "Quantité :", style: const TextStyle(fontWeight: FontWeight.bold)),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildSquareBtn(Icons.remove, () {
                        if (quantity > 1) { 
                           setDialogState(() => quantity--);
                        }
                      }),
                      const SizedBox(width: 15),
                      Text(
                        quantity.toStringAsFixed(0), 
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
                      ),
                      const SizedBox(width: 15),
                      _buildSquareBtn(Icons.add, () {
                        // Prevent increasing quantity if product is deleted (no stock)
                        if (isDeleted && quantity >= originalQty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(widget.isArabic ? "منتج محذوف - لا يمكن زيادة الكمية" : "Produit supprimé - Impossible d'augmenter la quantité"),
                              backgroundColor: Colors.orange,
                            )
                          );
                          return;
                        }
                        setDialogState(() => quantity++);
                      }),
                    ],
                  ),
                  const SizedBox(height: 10),
                   
                  // Colis Controls
                  Text("${widget.isArabic ? "كمية العلب" : "Quantité Colis"} : 0", style: const TextStyle(fontWeight: FontWeight.bold)),
                   Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildSquareBtn(Icons.remove, () {
                        if (colisQty > 0) { 
                           setDialogState(() => colisQty--);
                        }
                      }),
                      const SizedBox(width: 15),
                      Text(
                        colisQty.toStringAsFixed(2), 
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
                      ),
                      const SizedBox(width: 15),
                      _buildSquareBtn(Icons.add, () => setDialogState(() => colisQty++)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  
                  // Buttons
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, color: Colors.white),
                          label: Text(widget.isArabic ? "إلغاء" : "Annuler", style: const TextStyle(color: Colors.white)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                          onPressed: () {
                            if (index != null) {
                              _updateItem(index, product, quantity, price, colisQty, isDeleted: isDeleted);
                            } else {
                              _addProduct(product, quantity, price, colisQty);
                            }
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.check, color: Colors.white),
                          label: Text(widget.isArabic ? "تأكيد" : "Valider", style: const TextStyle(color: Colors.white)),
                        ),
                      ),
                    ],
                  )
                ],
              ),
            );
          }
        );
      },
    );
  }

  Widget _buildSquareBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        color: const Color(0xFF7986CB),
        child: Icon(icon, color: Colors.white),
      ),
    );
  }

  void _addProduct(db.Product product, double qty, double price, double colis) {
    setState(() {
      _purchaseItems.add({
        'product': product,
        'qty': qty,
        'price': price,
        'colis': colis,
        'total': qty * price,
        'isDeleted': false, // New products are never deleted
      });
    });
  }

  void _updateItem(int index, db.Product product, double qty, double price, double colis, {bool isDeleted = false}) {
    setState(() {
      _purchaseItems[index] = {
        'product': product,
        'qty': qty,
        'price': price,
        'colis': colis,
        'total': qty * price,
        'isDeleted': isDeleted, // Preserve deleted status
      };
    });
  }
  
  void _removeProduct(int index) {
      setState(() {
          _purchaseItems.removeAt(index);
      });
  }

  // --- Validation & Save Logic ---

  void _showValidationDialog() {
    double total = _totalPurchase;
    
    double remise = widget.existingPurchase?.discount ?? 0.0;
    double versement = widget.existingPurchase?.paidAmount ?? total;
    bool isNonPaye = widget.existingPurchase != null ? !widget.existingPurchase!.isPaid : false;

    final TextEditingController remiseController = TextEditingController(text: remise == 0 ? "" : remise.toStringAsFixed(2));
    final TextEditingController versementController = TextEditingController(text: versement == 0 ? "" : versement.toStringAsFixed(2));
    final FocusNode versementFocusNode = FocusNode();

    versementFocusNode.addListener(() {
      if (!versementFocusNode.hasFocus) {
        if (versementController.text.isNotEmpty) {
           double val = double.tryParse(versementController.text) ?? 0.0;
           versementController.text = val.toStringAsFixed(2);
        }
      }
    });

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            double finalTotal = total - remise;
            double reste = finalTotal - versement;

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              title: Row(
                children: [
                   Text(widget.isArabic ? "شراء رقم :" : "ACHAT N° :", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                   const Spacer(),
                   Text(widget.isArabic ? "غير مدفوع" : "Non Payé", style: const TextStyle(fontSize: 14)),
                   const SizedBox(width: 8),
                   Switch(
                     value: isNonPaye,
                     onChanged: (val) {
                       setDialogState(() {
                         isNonPaye = val;
                         if (isNonPaye) {
                           versement = 0.0;
                           versementController.text = "0.00";
                         } else {
                           versement = finalTotal;
                           versementController.text = versement.toStringAsFixed(2);
                         }
                       });
                     },
                     activeColor: Colors.red,
                   )
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Remise
                    _buildLabelInputRow(widget.isArabic ? "تخفيض" : "REMISE", remiseController, (val) {
                       setDialogState(() {
                         remise = val;
                         if (!isNonPaye) {
                            versement = total - remise;
                            versementController.text = versement == 0 ? "" : versement.toStringAsFixed(2);
                         }
                       });
                    }),
                    const SizedBox(height: 10),
                    
                    // Total (Read Only)
                    _buildLabelValueRow(widget.isArabic ? "المجموع" : "TOTAL", finalTotal),
                    const SizedBox(height: 10),

                    // Versement
                    _buildLabelInputRow(widget.isArabic ? "دفعة" : "VERSEMENT", versementController, (val) {
                       setDialogState(() => versement = val);
                    }, isEnabled: true, focusNode: versementFocusNode),
                    
                    const SizedBox(height: 10),
                    const Divider(),
                    const SizedBox(height: 10),

                    // Reste
                    _buildLabelValueRow(widget.isArabic ? "الباقي" : "RESTE", reste),
                  ],
                ),
              ),
              actions: [
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red, padding: const EdgeInsets.symmetric(vertical: 12)),
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, color: Colors.white),
                        label: const Text("Annuler", style: TextStyle(color: Colors.white, fontSize: 16)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, padding: const EdgeInsets.symmetric(vertical: 12)),
                        onPressed: _isLoading ? null : () async {
                           setState(() => _isLoading = true);
                           try {
                             await _savePurchase(finalTotal, versement, reste, remise, isNonPaye);
                             if (context.mounted) {
                               Navigator.pop(context); // Close Dialog
                               Navigator.pop(context); // Close Screen
                             }
                           } catch (e) {
                             // Error handled
                           } finally {
                             if (mounted) setState(() => _isLoading = false);
                           }
                        },
                        icon: _isLoading ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check, color: Colors.white),
                        label: Text(_isLoading ? "..." : (widget.isArabic ? "تأكيد" : "Valider"), style: const TextStyle(color: Colors.white, fontSize: 16)),
                      ),
                    ),
                  ],
                )
              ],
            );
          }
        );
      },
    );
  }

  Widget _buildLabelInputRow(String label, TextEditingController controller, Function(double) onChanged, {bool isEnabled = true, FocusNode? focusNode}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Courier')),
        SizedBox(
          width: 120,
          child: TextField(
            focusNode: focusNode,
            enabled: isEnabled,
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, fontFamily: 'Courier'),
            controller: controller,
            onChanged: (val) {
               onChanged(double.tryParse(val) ?? 0.0);
            },
             decoration: const InputDecoration(
               isDense: true,
               contentPadding: EdgeInsets.only(bottom: 4),
               border: UnderlineInputBorder(borderSide: BorderSide(color: Colors.blue, width: 2)),
             ),
          ),
        )
      ],
    );
  }

  Widget _buildLabelValueRow(String label, double value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, fontFamily: 'Courier')),
        Text(
          value.toStringAsFixed(2), 
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, fontFamily: 'Courier')
        ),
      ],
    );
  }

  Future<void> _savePurchase(double total, double versement, double reste, double remise, bool isNonPaye) async {
    // Check Trial Version
    if (!await TrialService.isTrialActive()) {
      if (mounted) TrialService.showTrialExpiredDialog(context);
      return;
    }

    if (_purchaseItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? "السلة فارغة !" : "Le panier est vide !")));
      throw Exception("Sortie: Panier vide");
    }
    
    if (versement < 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? "الدفعة لا يمكن أن تكون سلبية !" : "Le versement ne peut pas être négatif !")));
      throw Exception("Sortie: Versement négatif");
    }

    if (!isNonPaye && versement > (total - remise) + 0.01) {
       ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? "الدفعة أكبر من الإجمالي !" : "Le versement dépasse le total !")));
       throw Exception("Sortie: Versement excessif");
    }

    bool stockUpdated = false;

    try {
      // 1. Stock Update (ADDITION Logic)
      
      // If Editing: Revert the PREVIOUS update first.
      // Previous update was ADDITION, so we must SUBTRACT the old items to reset.
      if (widget.existingPurchase != null && widget.existingItems != null) {
        for (var oldItem in widget.existingItems!) {
           // Check if product still exists before reverting stock
           final existingProduct = await db.database.getProductById(oldItem.productId);
           if (existingProduct != null) {
             // Revert: Subtract what was added
             await db.database.updateStockQuantity(oldItem.productId, -oldItem.quantity);
           }
        }
      }

      // Apply New Logic: ADD items to stock (skip deleted products)
      for (var item in _purchaseItems) {
         final product = item['product'] as db.Product;
         final qty = item['qty'] as double;
         final isDeleted = item['isDeleted'] == true;
         
         // Skip stock addition for deleted products
         if (isDeleted) continue;
         
         await db.database.updateStockQuantity(product.id, qty); 
      }
      stockUpdated = true; 

      // 2. Get invoice prefix for new purchases
      String? invoicePrefix;
      if (widget.existingPurchase == null) {
        // Only apply prefix to NEW purchases
        invoicePrefix = await SettingsService.getInvoicePrefix();
        if (invoicePrefix.isEmpty) invoicePrefix = null;
      } else {
        // Keep existing prefix for edits
        invoicePrefix = widget.existingPurchase!.invoicePrefix;
      }

      // 3. Save to Database
      final purchase = purchases_db.PurchasesCompanion(
         supplierId: _selectedSupplier != null ? drift.Value(_selectedSupplier!['id']) : const drift.Value.absent(),
         supplierName: drift.Value(_selectedSupplier != null ? _selectedSupplier!['name'] : (widget.isArabic ? 'مجهول' : 'Fournisseur Inconnu')),
         totalAmount: drift.Value(total),
         paidAmount: drift.Value(versement),
         remainingAmount: drift.Value(reste),
         discount: drift.Value(remise),
         isPaid: drift.Value(!isNonPaye), 
         status: const drift.Value('Final'),
         date: drift.Value(widget.existingPurchase?.date ?? DateTime.now()),
         invoicePrefix: invoicePrefix != null ? drift.Value(invoicePrefix) : const drift.Value.absent(),
      );
      
      final items = _purchaseItems.map((item) {
         final product = item['product'] as db.Product;
         return purchases_db.PurchaseItemsCompanion(
           productId: drift.Value(product.id),
           productName: drift.Value(product.name),
           price: drift.Value(item['price']),
           quantity: drift.Value(item['qty']),
           colis: drift.Value(item['colis']),
           total: drift.Value(item['total']),
         );
      }).toList();

      await purchases_db.purchasesDatabase.transaction(() async {
         if (widget.existingPurchase != null) {
            await purchases_db.purchasesDatabase.updatePurchaseWithItems(widget.existingPurchase!.id, purchase, items);
         } else {
            await purchases_db.purchasesDatabase.createPurchaseWithItems(purchase, items);
         }
      });
      
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Erreur: $e")));
      
      // ROLLBACK LOGIC
      if (stockUpdated) {
         try {
           // Revert New Logic: Subtract what was added
           for (var item in _purchaseItems) {
             final product = item['product'] as db.Product;
             final qty = item['qty'] as double;
             await db.database.updateStockQuantity(product.id, -qty); 
           }
           
           // Restore Old Logic: Add back what was removed (re-add old items)
           if (widget.existingPurchase != null && widget.existingItems != null) {
              for (var oldItem in widget.existingItems!) {
                 await db.database.updateStockQuantity(oldItem.productId, oldItem.quantity);
              }
           }
         } catch (rollbackError) {
             debugPrint("CRITICAL: Rollback failed: $rollbackError");
         }
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isLoading,
      child: Scaffold(
        backgroundColor: const Color(0xFFE0E0E0), 
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            widget.isArabic ? "نافذة الشراء" : "FEN ACHAT",
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.normal),
          ),
          actions: [
            TextButton(
              onPressed: () {
                if (_purchaseItems.isEmpty) return;
                TrialService.checkTrialAndShowDialog(context, _showValidationDialog);
              },
              child: Text(
                widget.isArabic ? "تأكيد" : "VALIDER",
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
          backgroundColor: const Color(0xFF6A7B9C), 
          elevation: 0,
        ),
        body: Column(
          children: [
            // Top Input Section
            Directionality(
             textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
             child: Column(children: [ 
            Container(
              color: const Color(0xFFEEEEEE),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Column(
                children: [
                  // Row 1: Supplier Selection
                  Row(
                    children: [
                      // Supplier Icon
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: Image.asset('assets/images/supliers.png'),
                      ),
                      const SizedBox(width: 8),
                      // Supplier Field
                      Expanded(
                        child: Container(
                          height: 45,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: Colors.grey.shade400),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: _selectSupplier,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                child: Row(
                                  children: [
                                    Text(
                                      widget.isArabic ? "الموردين" : "Fournisseurs",
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                    ),
                                    const Spacer(),
                                    Text(
                                      _selectedSupplier != null ? _selectedSupplier!['name'] : (widget.isArabic ? "<لا يوجد>" : "<aucun>"),
                                      style: TextStyle(
                                        color: _selectedSupplier != null ? Colors.black : Colors.black54,
                                        fontWeight: _selectedSupplier != null ? FontWeight.bold : FontWeight.normal
                                      ),
                                    ),
                                    Icon(widget.isArabic ? Icons.chevron_left : Icons.chevron_right, color: Colors.grey),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Row 2: Product Addition
                  Row(
                    children: [
                      // Stock Icon
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: Image.asset('assets/images/stock.png'),
                      ),
                      const SizedBox(width: 8),
                      // Add Product Input
                      Expanded(
                        child: Container(
                          height: 45,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: Colors.grey.shade400),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell( 
                                  onTap: _selectProduct,
                                  child: IgnorePointer( 
                                    child: TextField(
                                      decoration: InputDecoration(
                                        hintText: widget.isArabic ? "إضافة منتج" : "Ajouter un produit",
                                        border: InputBorder.none,
                                        isDense: true,
                                        contentPadding: const EdgeInsets.only(left: 10),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const Icon(Icons.add, color: Colors.black),
                              const SizedBox(width: 8),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Green Plus Button
                      Container(
                        height: 45,
                        width: 45,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2ECC71), // Green color
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.add, color: Colors.white),
                          onPressed: _selectProduct,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
             ]),
            ),

            // Headers
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: const Color(0xFFE0E0E0),
               child: Directionality(
                 textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                 child: Row(
                 children: [
                    const SizedBox(width: 40), // Space for image
                    const SizedBox(width: 40), // Space for buttons
                   Expanded(flex: 3, child: Text(widget.isArabic ? "صورة" : "PHOTO", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                   Expanded(flex: 1, child: Text(widget.isArabic ? "الكمية" : "QTE", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                   Expanded(flex: 1, child: Text(widget.isArabic ? "العلبة" : "COLIS", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                   Expanded(flex: 2, child: Text(widget.isArabic ? "سعر الوحدة" : "PRIX U", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue, fontSize: 12))),
                   Expanded(flex: 2, child: Text(widget.isArabic ? "المجموع" : "TOTAL", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 12))),
                 ],
               ),
               ),
            ),

            // Main List Area
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEEEEE),
                  border: Border.all(color: Colors.grey.shade400),
                ),
                child: ListView.builder(
                  itemCount: _purchaseItems.length,
                  itemBuilder: (context, index) {
                     final item = _purchaseItems[index];
                     final product = item['product'] as db.Product;
                     final qty = item['qty'] as double;
                     final colis = item['colis'] as double;
                     final isDeleted = item['isDeleted'] == true;
                     
                     return GestureDetector(
                       onTap: () {
                         _showQuantityDialog(product, index: index, existingItem: item, isDeleted: isDeleted);
                       },
                       child: Container(
                         margin: const EdgeInsets.only(bottom: 4),
                         padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                         decoration: BoxDecoration(
                           color: isDeleted ? Colors.orange.shade50 : Colors.white, // Highlight deleted products
                           borderRadius: BorderRadius.circular(8), // Rounded corners
                           border: isDeleted ? Border.all(color: Colors.orange, width: 1) : null,
                           boxShadow: [
                             BoxShadow(
                               color: Colors.black.withOpacity(0.05),
                               blurRadius: 2,
                               offset: const Offset(0, 1),
                             )
                           ]
                         ),
                         height: 90, // Taller container
                         child: Row(
                           children: [
                             // Product Image/Thumbnail
                             Container(
                                width: 55,
                                height: 55,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  color: Colors.grey.shade100,
                                ),
                                child: product.thumbnailPath != null && product.thumbnailPath!.isNotEmpty
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.file(
                                          File(product.thumbnailPath!),
                                          fit: BoxFit.cover,
                                          cacheWidth: 150,
                                          cacheHeight: 150,
                                          errorBuilder: (_, __, ___) => Image.asset('assets/images/box.png'),
                                        ),
                                      )
                                    : Image.asset('assets/images/box.png', errorBuilder: (_, __, ___) => const Icon(Icons.image)),
                              ),
                               
                             // Stacked Buttons
                             Column(
                               mainAxisAlignment: MainAxisAlignment.center,
                               children: [
                                 // Red Minus Button
                                 InkWell(
                                   onTap: () {
                                      if (qty > 1) {
                                         _updateItem(index, product, qty - 1, item['price'], colis, isDeleted: isDeleted);
                                      } else {
                                         _removeProduct(index);
                                      }
                                   },
                                   child: Container(
                                     width: 30,
                                     height: 30,
                                     decoration: BoxDecoration(
                                       color: Colors.red,
                                       borderRadius: BorderRadius.circular(4),
                                     ),
                                     alignment: Alignment.center,
                                     child: const Icon(Icons.remove, color: Colors.white, size: 20),
                                   ),
                                 ),
                                 const SizedBox(height: 4),
                                 // Green Plus Button
                                 InkWell(
                                   onTap: () {
                                      // Prevent increasing quantity for deleted products
                                      if (isDeleted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text("Produit supprimé - Impossible d'augmenter la quantité"),
                                            backgroundColor: Colors.orange,
                                          )
                                        );
                                        return;
                                      }
                                      _updateItem(index, product, qty + 1, item['price'], colis, isDeleted: isDeleted);
                                   },
                                   child: Container(
                                     width: 30,
                                     height: 30,
                                     decoration: BoxDecoration(
                                       color: isDeleted ? Colors.grey : const Color(0xFF2ECC71), // Grey out if deleted
                                       borderRadius: BorderRadius.circular(4),
                                     ),
                                     alignment: Alignment.center,
                                     child: const Icon(Icons.add, color: Colors.white, size: 20),
                                   ),
                                 ),
                               ],
                             ),
                             const SizedBox(width: 10),
                             
                             // Details
                             Expanded(
                               child: Column(
                                 crossAxisAlignment: CrossAxisAlignment.start,
                                 mainAxisAlignment: MainAxisAlignment.center,
                                 children: [
                                    // Product Name
                                    Text(
                                      product.name, 
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis
                                    ),
                                    const SizedBox(height: 8),
                                    // Stats Row
                                    Row(
                                      children: [
                                         // Qty
                                         Expanded(
                                           flex: 1,
                                           child: Text(
                                              "${qty.toInt()}", 
                                              textAlign: TextAlign.center, 
                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)
                                           )
                                         ),
                                         // Colis (Conditional)
                                         Expanded(
                                           flex: 1,
                                           child: colis > 0 
                                              ? Text("$colis", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))
                                              : const SizedBox(),
                                         ),
                                         // Price
                                         Expanded(
                                           flex: 2,
                                           child: Text(
                                              "${(item['price'] as double).toStringAsFixed(2)}",
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 18)
                                           ),
                                         ),
                                         // Total
                                         Expanded(
                                           flex: 2,
                                           child: Text(
                                              "${(item['total'] as double).toStringAsFixed(2)}",
                                              textAlign: TextAlign.center,
                                              style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 18)
                                           ),
                                         ),
                                      ],
                                    )
                                 ],
                               ),
                             ),
                           ],
                         ),
                       ),
                     );
                  },
                ),
              ),
            ),

            // Footer Total
            Container(
              padding: const EdgeInsets.all(12),
              color: const Color(0xFFEEEEEE),
              child: Row(
                children: [
                  const Text(
                    "TOTAL",
                    style: TextStyle(
                      color: Colors.red,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      fontFamily: "Courier", // Monospace to simulate digital look
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Colors.grey.shade400),
                      ),
                      child: Text(
                        _totalPurchase.toStringAsFixed(2),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          fontFamily: "Courier",
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
