import 'dart:io';
import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'client_list_screen.dart';
import 'stock_screen.dart';
import 'database/database.dart' as db; // Import Product Model
import 'utils/invoice_printer.dart';
import 'database/sales_database.dart' as sales_db;
import 'utils/sale_session_cache.dart';
import 'services/settings_service.dart';
import 'services/trial_service.dart';

class SalesEntryScreen extends StatefulWidget {
  final sales_db.Sale? existingSale;
  final List<sales_db.SaleItem>? existingItems;

  final bool isArabic;

  const SalesEntryScreen({super.key, this.existingSale, this.existingItems, this.isArabic = false});

  @override
  State<SalesEntryScreen> createState() => _SalesEntryScreenState();
}


class _SalesEntryScreenState extends State<SalesEntryScreen> {
  // State
  Map<String, dynamic>? _selectedClient;
  List<Map<String, dynamic>> _saleItems = [];
  bool _isLoading = false;
  
  bool _isVenteRapide = false;
  
  // Families
  List<db.ProductFamily> _families = [];
  int? _selectedFamilyId;

  // Family Products Grid
  List<db.Product> _familyProducts = [];
  List<db.Product> _filteredFamilyProducts = [];
  bool _isLoadingProducts = false;
  String _productSearchQuery = '';
  final TextEditingController _productSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    SaleSessionCache.clear(); // Clear cache on new session
    _loadVenteRapideSetting();
    _loadFamilies();
    if (widget.existingSale != null) {
      _initExistingSale();
    }
  }

  Future<void> _loadVenteRapideSetting() async {
    final venteRapide = await SettingsService.isVenteRapideEnabled();
    if (mounted) {
      setState(() {
        _isVenteRapide = venteRapide;
      });
    }
  }

  @override
  void dispose() {
    _productSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadFamilies() async {
    final families = await db.database.getAllFamilies();
    if (mounted) {
      setState(() {
        _families = families;
      });
    }
  }

  Future<void> _initExistingSale() async {
    setState(() => _isLoading = true);
    
    // 1. Setup Client
    if (widget.existingSale!.clientId != null) {
       // We only store ID and Name in Sale text. 
       // Ideally we fetch full client, but we only really need ID and Name for display/logic currently used.
       _selectedClient = {
         'id': widget.existingSale!.clientId,
         'name': widget.existingSale!.clientName,
       };
    } else {
       // Comptoir logic or name only
       if (widget.existingSale!.clientName != "Client Comptoir") {
          _selectedClient = {'name': widget.existingSale!.clientName};
       }
    }

    // 2. Hydrate Items from SaleItem snapshot data
    if (widget.existingItems != null) {
      for (var item in widget.existingItems!) {
        // Try to fetch the current product from database
        final product = await db.database.getProductById(item.productId);
        
        if (product != null) {
          // Product exists - use current data but keep invoice price
          _saleItems.add({
            'product': product,
            'qty': item.quantity,
            'price': item.price, // Keep invoice price
            'purchasePrice': item.purchasePrice, // Use snapshot purchase price for accurate profit
            'colis': item.colis,
            'total': item.total,
            'isDeleted': false, // Product still exists
          });
        } else {
          // Product was deleted - create a proxy Product from snapshot data
          // This allows viewing the invoice but prevents editing (no stock)
          final proxyProduct = db.Product(
            id: item.productId,
            name: item.productName,
            purchasePrice: item.purchasePrice,
            salePrice: item.price,
            stock: 0, // No stock since product is deleted
          );
          
          _saleItems.add({
            'product': proxyProduct,
            'qty': item.quantity,
            'price': item.price,
            'purchasePrice': item.purchasePrice,
            'colis': item.colis,
            'total': item.total,
            'isDeleted': true, // Mark as deleted - prevents quantity increase
          });
        }
      }
    }

    setState(() => _isLoading = false);
  }

  // ... (Keep existing methods until _addProduct) ...

  // Helper to find existing item index
  int _findProductIndex(int productId) {
    return _saleItems.indexWhere((item) => (item['product'] as db.Product).id == productId);
  }

  // Client Selection
  double get _totalSale {
    return _saleItems.fold(0.0, (sum, item) => sum + (item['total'] as double));
  }

  Future<void> _selectClient() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const ClientListScreen(isSelectionMode: true)),
    );

    if (result != null && result is Map<String, dynamic>) {
      setState(() {
        _selectedClient = result;
      });
    }
  }

  // Product Selection
  Future<void> _selectProduct() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const StockScreen(isSelectionMode: true)),
    );

    if (result != null && result is db.Product) {
      if (result.stock <= 0) {
         ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Stock أ©puisأ© pour ${result.name}!"), backgroundColor: Colors.red));
         return;
      }
      _showQuantityDialog(result);
    }
  }
  
  // Quantity Dialog (Handles Add & Edit)
  void _showQuantityDialog(db.Product product, {int? index, Map<String, dynamic>? existingItem, bool isDeleted = false}) {
    double quantity = existingItem != null ? existingItem['qty'] : 1.0;
    double originalQty = quantity; // Store original quantity for deleted products
    double price = existingItem != null ? existingItem['price'] : product.salePrice;
    double colisQty = existingItem != null ? existingItem['colis'] : 0.0;
    
    // Create Controller OUTSIDE StatefulBuilder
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
                   // ... (Product Name Header) ...
                  Row(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        color: Colors.white,
                        child: Image.asset('assets/images/box.png', errorBuilder: (_,__,___) => const Icon(Icons.image)),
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
                  
                  // Price Input
                  Text(widget.isArabic ? "السعر :" : "Prix U :", style: const TextStyle(fontWeight: FontWeight.bold)),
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
                        controller: priceController, // Use persistent controller
                        onChanged: (val) {
                          // Only update state variable, don't recreate controller
                          final newPrice = double.tryParse(val) ?? 0.0;
                          price = newPrice; 
                          // NOTE: We do NOT call setDialogState here if we don't need to rebuild other widgets based on price.
                          // But if we did, the controller would NOT be recreated, preserving cursor.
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
                              content: Text(widget.isArabic ? "المنتج محذوف - لا يمكن زيادة الكمية" : "Produit supprimé - Impossible d'augmenter la quantité"),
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
                  Text(widget.isArabic ? "كمية الطرد : 0" : "Quantité Colis : 0", style: const TextStyle(fontWeight: FontWeight.bold)),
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
                  
                  // Action Buttons (OnPressed uses current variables)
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
      _saleItems.add({
        'product': product,
        'qty': qty,
        'price': price,
        'purchasePrice': product.purchasePrice, // For profit calculation
        'colis': colis,
        'total': qty * price,
        'isDeleted': false, // New products are never deleted
      });
    });
  }

  void _updateItem(int index, db.Product product, double qty, double price, double colis, {bool isDeleted = false}) {
    setState(() {
      _saleItems[index] = {
        'product': product,
        'qty': qty,
        'price': price,
        'purchasePrice': _saleItems[index]['purchasePrice'] ?? product.purchasePrice, // Preserve snapshot purchase price
        'colis': colis,
        'total': qty * price,
        'isDeleted': isDeleted, // Preserve deleted status
      };
    });
  }
  
  void _removeProduct(int index) {
      setState(() {
          _saleItems.removeAt(index);
      });
  }

  // Sale Validation Dialog
  void _showValidationDialog() {
    double total = _totalSale;
    
    // Initialize Logic:
    double remise = widget.existingSale?.discount ?? 0.0;
    double versement = widget.existingSale?.paidAmount ?? total;
    bool isNonPaye = widget.existingSale != null ? !widget.existingSale!.isPaid : false;

    // Controllers for Validation Dialog (created once)
    final TextEditingController remiseController = TextEditingController(text: remise == 0 ? "" : remise.toStringAsFixed(2));
    final TextEditingController versementController = TextEditingController(text: versement == 0 ? "" : versement.toStringAsFixed(2));
    
    // FocusNode for Versement to handle formatting on blur
    final FocusNode versementFocusNode = FocusNode();

    // Add listener to format on blur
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
                   Text(widget.isArabic ? "رقم الوصل :" : "BON N° :", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                   const Spacer(),
                   Text(widget.isArabic ? "غير مدفوع" : "Non Payé", style: const TextStyle(fontSize: 14)),
                   const SizedBox(width: 8),
                   Switch(
                     value: isNonPaye,
                     onChanged: (val) {
                       setDialogState(() {
                         isNonPaye = val;
                         if (isNonPaye) {
                           // If switching to Non Payأ©, default to 0, but user CAN edit it for partial payment
                           versement = 0.0;
                           versementController.text = "0.00";
                         } else {
                           // When toggling to "Payأ©", fill full amount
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
                         // Auto-update versement if fully paid (and not marked Unpaid)
                         if (!isNonPaye) {
                            versement = total - remise;
                            versementController.text = versement == 0 ? "" : versement.toStringAsFixed(2);
                         }
                       });
                    }),
                    const SizedBox(height: 10),
                    
                    // Total (Read Only)
                    _buildLabelValueRow(widget.isArabic ? "الإجمالي" : "TOTAL", finalTotal),
                    const SizedBox(height: 10),

                    // Versement
                    _buildLabelInputRow(widget.isArabic ? "المدفوع" : "VERSEMENT", versementController, (val) {
                       setDialogState(() => versement = val);
                    }, isEnabled: true, focusNode: versementFocusNode), // Always enabled
                    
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
                        label: Text(widget.isArabic ? "إلغاء" : "Annuler", style: const TextStyle(color: Colors.white, fontSize: 16)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, padding: const EdgeInsets.symmetric(vertical: 12)),
                        onPressed: _isLoading ? null : () async {
                           setState(() => _isLoading = true); // Lock UI
                           try {
                             await _saveSale(finalTotal, versement, reste, remise, isNonPaye);
                             if (context.mounted) {
                               Navigator.pop(context); // Close Validation Dialog
                               // Navigator.pop(context); // REMOVED: Keep Sales Screen Open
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

  Future<void> _saveSale(double total, double versement, double reste, double remise, bool isNonPaye) async {
    // Check Trial Version
    if (!await TrialService.isTrialActive()) {
      if (mounted) TrialService.showTrialExpiredDialog(context);
      return;
    }

    // 0. Pre-Validation
    if (_saleItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Le panier est vide !")));
      throw Exception("Sortie: Panier vide"); // Stop execution (caught by dialog button?)
      // Actually dialog button doesn't catch. We should probably return bool or handle UI here.
      // But caller expects void future completion for success.
      // Let's rely on SnackBar and throw.
    }
    
    if (versement < 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Le versement ne peut pas أھtre nأ©gatif !")));
      throw Exception("Sortie: Versement nأ©gatif");
    }

    if (!isNonPaye && versement > (total - remise) + 0.01) { // Tolerance for float
       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Le versement dأ©passe le total !")));
       throw Exception("Sortie: Versement excessif");
    }

    // Show Loading
    // showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    // We handle loading state in buttons now to prevent stacking dialogs

    bool stockDeducted = false;

    try {
      // 1. Stock Availability Check (skip deleted products)
      for (var item in _saleItems) {
        final product = item['product'] as db.Product;
        final qty = item['qty'] as double;
        final isDeleted = item['isDeleted'] == true;
        
        // Skip stock check for deleted products - they have no stock to check
        if (isDeleted) continue;
        
        final currentProduct = await db.database.getProductById(product.id);
        if (currentProduct == null) {
          // Product was deleted after being added to cart - mark it and continue
          item['isDeleted'] = true;
          continue;
        }
        
        // Calculate available stock
        // If Editing, we must add back the OLD quantity to see true available stock.
        double availableStock = currentProduct.stock;
        
        if (widget.existingSale != null && widget.existingItems != null) {
           // Find if this product was in old items
           final oldItem = widget.existingItems!.firstWhere(
             (element) => element.productId == product.id, 
             orElse: () => const sales_db.SaleItem(id: -1, saleId: -1, productId: -1, productName: '', price: 0, purchasePrice: 0, quantity: 0, colis: 0, total: 0) // Dummy
           );
           if (oldItem.id != -1) {
             availableStock += oldItem.quantity; // Virtual helper: if we revert, we have this much.
           }
        }

        if (qty > availableStock) {
          throw Exception("Stock insuffisant pour ${product.name} (Dispo: $availableStock)");
        }
      }

      // 2. Handle Stock Updates (Real Database Ops)
      if (widget.existingSale != null) {
        // Edit Mode: Revert old items first (only for products that still exist)
        if (widget.existingItems != null) {
          for (var oldItem in widget.existingItems!) {
             // Check if product still exists before reverting stock
             final existingProduct = await db.database.getProductById(oldItem.productId);
             if (existingProduct != null) {
               await db.database.updateStockQuantity(oldItem.productId, oldItem.quantity);
             }
          }
        }
      }

      // Deduct New Items (skip deleted products)
      for (var item in _saleItems) {
         final product = item['product'] as db.Product;
         final qty = item['qty'] as double;
         final isDeleted = item['isDeleted'] == true;
         
         // Skip stock deduction for deleted products
         if (isDeleted) continue;
         
         await db.database.updateStockQuantity(product.id, -qty);
      }
      stockDeducted = true; // Mark as done for Rollback

      // 3. Get invoice prefix for new sales
      String? invoicePrefix;
      if (widget.existingSale == null) {
        // Only apply prefix to NEW sales
        invoicePrefix = await SettingsService.getInvoicePrefix();
        if (invoicePrefix.isEmpty) invoicePrefix = null;
      } else {
        // Keep existing prefix for edits
        invoicePrefix = widget.existingSale!.invoicePrefix;
      }

      // 4. Save to Database
      final sale = sales_db.SalesCompanion(
         clientId: _selectedClient != null ? drift.Value(_selectedClient!['id']) : const drift.Value.absent(),
         clientName: drift.Value(_selectedClient != null ? _selectedClient!['name'] : 'Client Comptoir'),
         totalAmount: drift.Value(total),
         paidAmount: drift.Value(versement),
         remainingAmount: drift.Value(reste),
         discount: drift.Value(remise),
         isPaid: drift.Value(!isNonPaye), 
         status: const drift.Value('Final'), // Mark as Final
         date: drift.Value(widget.existingSale?.date ?? DateTime.now()),
         invoicePrefix: invoicePrefix != null ? drift.Value(invoicePrefix) : const drift.Value.absent(),
      );
      
      final items = _saleItems.map((item) {
         final product = item['product'] as db.Product;
         final qty = item['qty'] as double;
         return sales_db.SaleItemsCompanion(
           productId: drift.Value(product.id),
           productName: drift.Value(product.name),
           price: drift.Value(item['price']),
           purchasePrice: drift.Value(item['purchasePrice'] ?? 0.0), // For profit calculation
           quantity: drift.Value(item['qty']),
           colis: drift.Value(item['colis']),
           total: drift.Value(item['total']),
         );
      }).toList();

      await sales_db.salesDatabase.transaction(() async {
         if (widget.existingSale != null) {
            await sales_db.salesDatabase.updateSaleWithItems(widget.existingSale!.id, sale, items);
         } else {
            await sales_db.salesDatabase.createSaleWithItems(sale, items);
         }
      });
      
      SaleSessionCache.clear(); // Clear cache after success

      if (mounted) {
         if (widget.existingSale != null) {
            Navigator.pop(context); // Return to list if editing
         } else {
            // New Sale: Stay and Clear
            _clearSession(); 
            // Focus Search again if needed? 
            // _productSearchController.clear(); // Already done in _clearSession
         }
      }
    } catch (e) {
      // if (mounted) {
         // Navigator.pop(context); // Pop Loading - REMOVED
         ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Erreur: $e")));
      // }
      
      // ROLLBACK LOGIC
      if (stockDeducted) {
         try {
           // Revert new items deduction
           for (var item in _saleItems) {
             final product = item['product'] as db.Product;
             final qty = item['qty'] as double;
             await db.database.updateStockQuantity(product.id, qty); // Add back
           }
           
           // If Edit, we also added back old items. We must revert that (Deduct them again) to restore original state.
           if (widget.existingSale != null && widget.existingItems != null) {
              for (var oldItem in widget.existingItems!) {
                 await db.database.updateStockQuantity(oldItem.productId, -oldItem.quantity);
              }
           }
         } catch (rollbackError) {
            debugPrint("CRITICAL: Rollback failed: $rollbackError");
            // In production, log this critical inconsistency
         }
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: PopScope(
      canPop: !_isLoading,
      onPopInvoked: (didPop) {
         if (!didPop && _isLoading) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Veuillez patienter..."), duration: Duration(milliseconds: 500)));
         }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFE0E0E0),
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: _isVenteRapide 
            ? Row(
                children: [
                  Text(widget.isArabic ? "بيع" : "Vente", style: const TextStyle(color: Colors.white, fontSize: 18)),
                  const SizedBox(width: 10),
                  // Horizontal Family List
                  Expanded(
                    child: Container(
                      height: 45,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.1), // Distinct background
                        borderRadius: BorderRadius.circular(25),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.rtl, // Start from Right
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _families.length,
                          separatorBuilder: (context, index) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final family = _families[index];
                            final isSelected = _selectedFamilyId == family.id;
                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () {
                                  _onFamilySelected(family.id);
                                },
                                borderRadius: BorderRadius.circular(20),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                                  decoration: BoxDecoration(
                                    color: isSelected ? Colors.white : Colors.transparent,
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: isSelected ? [
                                      BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4, offset: const Offset(0, 2))
                                    ] : null,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    family.name,
                                    style: TextStyle(
                                      color: isSelected ? Colors.blue.shade800 : Colors.white,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : Text(
                widget.isArabic ? "بيع" : "Vente",
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.normal),
              ),
          actions: [
            // Vente Rapide Actions
            if (_isVenteRapide) ...[
              IconButton(
                onPressed: _selectClient,
                icon: Image.asset('assets/images/client.png', width: 32, height: 32),
                tooltip: widget.isArabic ? "الزبون" : "Client",
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _selectProduct,
                icon: Image.asset('assets/images/stock.png', width: 32, height: 32),
                tooltip: widget.isArabic ? "منتجات" : "Produits",
              ),
              const SizedBox(width: 8),
            ],

            IconButton(
              onPressed: _printCurrentSale,
              icon: const Icon(Icons.print, color: Colors.white),
              tooltip: widget.isArabic ? "طباعة" : "Imprimer",
            ),
            const SizedBox(width: 8),

            TextButton(
              onPressed: () {
                 if (_saleItems.isEmpty) return;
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
      body: Directionality(
          textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: _isVenteRapide ? _buildVenteRapideLayout() : _buildStandardLayout()
      ),
      ),
      ),
    );
  }
  Widget _buildVenteRapideLayout() {
    return Row(
      children: [
        // Left Side: Sale List (Smaller width)
        Expanded(
          flex: 3, // Reduced from 4 to 3 (30% width)
          child: Column(
            children: [
              // Client Name Display (Optional, since input is gone)
              if (_selectedClient != null)
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      const Icon(Icons.person, color: Colors.blue),
                      const SizedBox(width: 8),
                      Text("Client: ${_selectedClient!['name']}", style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),

              // Headers
              _buildHeaders(),

              // Main List Area
              Expanded(
                child: _buildSaleList(),
              ),

              // Footer Total
              _buildFooter(),
            ],
          ),
        ),
        
        // Right Side: Product Grid
        Expanded(
          flex: 7,
          child: _buildProductGrid(),
        ),
      ],
    );
  }

  // ===== Family Products Logic =====

  void _onFamilySelected(int familyId) {
    if (_selectedFamilyId == familyId) {
      // Deselect
      setState(() {
        _selectedFamilyId = null;
        _familyProducts = [];
        _filteredFamilyProducts = [];
        _productSearchQuery = '';
        _productSearchController.clear();
      });
    } else {
      setState(() {
        _selectedFamilyId = familyId;
        _familyProducts = [];
        _filteredFamilyProducts = [];
        _productSearchQuery = '';
        _productSearchController.clear();
      });
      _loadFamilyProducts(familyId);
    }
  }

  Future<void> _loadFamilyProducts(int familyId) async {
    setState(() => _isLoadingProducts = true);
    try {
      final products = await db.database.getProductsByFamilyId(familyId);
      if (mounted && _selectedFamilyId == familyId) {
        setState(() {
          _familyProducts = products;
          _filteredFamilyProducts = products;
          _isLoadingProducts = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingProducts = false);
      }
    }
  }

  void _filterFamilyProducts(String query) {
    setState(() {
      _productSearchQuery = query;
      if (query.isEmpty) {
        _filteredFamilyProducts = _familyProducts;
      } else {
        final lowerQuery = query.toLowerCase();
        _filteredFamilyProducts = _familyProducts.where((p) {
          return p.name.toLowerCase().contains(lowerQuery) ||
                 (p.barCode?.contains(query) ?? false) ||
                 (p.reference?.toLowerCase().contains(lowerQuery) ?? false);
        }).toList();
      }
    });
  }

  void _addProductDirectly(db.Product product) {
    if (product.stock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isArabic ? "نفذ المخزون لـ ${product.name}!" : "Stock épuisé pour ${product.name}!"),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 1),
        ),
      );
      return;
    }

    // Check if product already exists in sale list
    final existingIndex = _findProductIndex(product.id);
    if (existingIndex != -1) {
      // Increment quantity
      final existingItem = _saleItems[existingIndex];
      final currentQty = existingItem['qty'] as double;
      final price = existingItem['price'] as double;
      final colis = existingItem['colis'] as double;
      _updateItem(existingIndex, product, currentQty + 1, price, colis);
    } else {
      // Add new item with qty = 1
      _addProduct(product, 1.0, product.salePrice, 0.0);
    }
  }

  // ===== Product Grid UI =====

  void _clearSession() {
    setState(() {
      _saleItems.clear();
      _selectedClient = null; // Revert to Comptoir
      
      // Preserve Family Selection for Rapid Sales
      // We do NOT clear _selectedFamilyId or _familyProducts
      
      // Reset Search and Filter
      _productSearchController.clear();
      _productSearchQuery = '';
      _filteredFamilyProducts = _familyProducts; // Show all products in current family
      
      SaleSessionCache.clear();
    });
  }

  Map<String, double> _calculateTotals() {
    double total = 0.0;
    for (var item in _saleItems) {
      total += (item['total'] as double);
    }
    return {'total': total};
  }

  Future<void> _printCurrentSale() async {
    if (_saleItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.isArabic ? "السلة فارغة !" : "Le panier est vide !")));
      return;
    }

    final totals = _calculateTotals();
    final total = totals['total']!;
    
    // Construct Temporary Sale Object for Printing
    final sale = sales_db.Sale(
      id: 0, // Temp ID
      clientId: _selectedClient?['id'],
      clientName: _selectedClient != null ? _selectedClient!['name'] : 'Client Comptoir',
      totalAmount: total,
      paidAmount: 0.0, 
      remainingAmount: total,
      discount: 0.0,
      isPaid: false,
      status: 'Brouillon',
      date: DateTime.now(),
      invoicePrefix: await SettingsService.getInvoicePrefix(),
      originalId: null,
      updatedAt: null,
    );

    final items = _saleItems.map((item) {
      final product = item['product'] as db.Product;
      return sales_db.SaleItem(
        id: 0,
        saleId: 0,
        productId: product.id,
        productName: product.name,
        price: item['price'],
        purchasePrice: item['purchasePrice'] ?? 0.0,
        quantity: item['qty'],
        colis: item['colis'],
        total: item['total'],
      );
    }).toList();

    await InvoicePrinter.printInvoice(sale, items);
  }

  Widget _buildProductGrid() {
    return Container(
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Search Index Bar (only show when family is selected)
          if (_selectedFamilyId != null)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  // Search field
                  Expanded(
                    child: Container(
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: TextField(
                        controller: _productSearchController,
                        onChanged: _filterFamilyProducts,
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: "Rechercher dans cette famille...",
                          hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                          prefixIcon: Icon(Icons.search, color: Colors.grey.shade500, size: 20),
                          suffixIcon: _productSearchQuery.isNotEmpty
                            ? IconButton(
                                icon: Icon(Icons.clear, color: Colors.grey.shade500, size: 18),
                                onPressed: () {
                                  _productSearchController.clear();
                                  _filterFamilyProducts('');
                                },
                              )
                            : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Product count badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6A7B9C).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "${_filteredFamilyProducts.length}",
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Color(0xFF6A7B9C),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Grid Content
          Expanded(
            child: _selectedFamilyId == null
              // Empty state: no family selected
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.touch_app_rounded, size: 64, color: Colors.grey.shade300),
                      const SizedBox(height: 12),
                      Text(
                        widget.isArabic ? "اختر عائلة لعرض المنتجات" : "Choisissez une famille",
                        style: TextStyle(
                          color: Colors.grey.shade400,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                )
              : _isLoadingProducts
                // Loading state
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF6A7B9C)),
                  )
                : _filteredFamilyProducts.isEmpty
                  // No results
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.inventory_2_outlined, size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 8),
                          Text(
                            _productSearchQuery.isNotEmpty
                              ? (widget.isArabic ? "لا يوجد منتج" : "Aucun produit trouvé")
                              : (widget.isArabic ? "لا يوجد منتج في هذه العائلة" : "Aucun produit dans cette famille"),
                            style: TextStyle(color: Colors.grey.shade400, fontSize: 14),
                          ),
                        ],
                      ),
                    )
                  // Product Grid
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        childAspectRatio: 0.75,
                        crossAxisSpacing: 6,
                        mainAxisSpacing: 6,
                      ),
                      itemCount: _filteredFamilyProducts.length,
                      itemBuilder: (context, index) {
                        return _buildProductCard(_filteredFamilyProducts[index]);
                      },
                    ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductCard(db.Product product) {
    final bool hasStock = product.stock > 0;
    final bool hasImage = product.thumbnailPath != null && product.thumbnailPath!.isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _addProductDirectly(product),
        borderRadius: BorderRadius.circular(12),
        splashColor: Colors.blue.withOpacity(0.1),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: hasStock ? Colors.white : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasStock ? Colors.grey.shade200 : Colors.red.shade100,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Product Image (square)
              AspectRatio(
                aspectRatio: 1.0,
                child: Container(
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: hasImage
                      ? Image.file(
                          File(product.thumbnailPath!),
                          fit: BoxFit.cover,
                          cacheWidth: 150,
                          cacheHeight: 150,
                          errorBuilder: (_, __, ___) => Center(
                            child: Icon(Icons.inventory_2_outlined, size: 22, color: Colors.grey.shade400),
                          ),
                        )
                      : Center(
                          child: Icon(Icons.inventory_2_outlined, size: 22, color: Colors.grey.shade400),
                        ),
                  ),
                ),
              ),

              // Product Info (compact)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  children: [
                    Text(
                      product.name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: hasStock ? Colors.black87 : Colors.grey,
                      ),
                    ),
                    Text(
                      "${product.salePrice.toStringAsFixed(2)}",
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: hasStock ? const Color(0xFF1565C0) : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStandardLayout() {
    return Column(
      children: [
        // Top Input Section
        Container(
          color: const Color(0xFFEEEEEE),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Column(
            children: [
              // Row 1: Client Selection
              Row(
                children: [
                  SizedBox(width: 40, height: 40, child: Image.asset('assets/images/client.png')),
                  const SizedBox(width: 8),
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
                          onTap: _selectClient,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Row(
                              children: [
                                const Text("Client", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                const Spacer(),
                                Text(
                                  _selectedClient != null ? _selectedClient!['name'] : (widget.isArabic ? "<بدون>" : "<aucun>"),
                                  style: TextStyle(
                                    color: _selectedClient != null ? Colors.black : Colors.black54,
                                    fontWeight: _selectedClient != null ? FontWeight.bold : FontWeight.normal,
                                  ),
                                ),
                                const Icon(Icons.chevron_right, color: Colors.grey),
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
                  SizedBox(width: 40, height: 40, child: Image.asset('assets/images/stock.png')),
                  const SizedBox(width: 8),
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
                            child: Padding(
                              padding: const EdgeInsets.only(left: 10, bottom: 4),
                              child: TextField(
                                readOnly: true,
                                onTap: _selectProduct,
                                decoration: InputDecoration(
                                  hintText: widget.isArabic ? "إضافة منتج" : "Ajouter un produit",
                                  border: InputBorder.none,
                                  isDense: true,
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
                  Container(
                    height: 45,
                    width: 45,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2ECC71),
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

        // Headers
        _buildHeaders(),

        // Main List Area
        Expanded(
          child: _buildSaleList(),
        ),

        // Footer Total
        _buildFooter(),
      ],
    );
  }

  Widget _buildHeaders() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: const Color(0xFFE0E0E0),
      child: Row(
        children: [
           const SizedBox(width: 40), // Space for image
           const SizedBox(width: 40), // Space for buttons
          Expanded(flex: 3, child: Text(widget.isArabic ? "صورة" : "PHOTO", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
          Expanded(flex: 1, child: Text(widget.isArabic ? "كمية" : "QTE", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
          Expanded(flex: 1, child: Text(widget.isArabic ? "طرد" : "COLIS", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
          Expanded(flex: 2, child: Text(widget.isArabic ? "سعر" : "PRIX U", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue, fontSize: 12))),
          Expanded(flex: 2, child: Text(widget.isArabic ? "مجموع" : "TOTAL", textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red, fontSize: 12))),
        ],
      ),
    );
  }

  Widget _buildSaleList() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEEEEEE),
        border: Border.all(color: Colors.grey.shade400),
      ),
      child: ListView.builder(
        itemCount: _saleItems.length,
        itemBuilder: (context, index) {
           final item = _saleItems[index];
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
                 color: isDeleted ? Colors.orange.shade50 : Colors.white, 
                 borderRadius: BorderRadius.circular(8), 
                 border: isDeleted ? Border.all(color: Colors.orange, width: 1) : null,
                 boxShadow: [
                   BoxShadow(
                     color: Colors.black.withOpacity(0.05),
                     blurRadius: 2,
                     offset: const Offset(0, 1),
                   )
                 ]
               ),
               height: 90, 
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
                            if (isDeleted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("Produit supprimأ© - Impossible d'augmenter la quantitأ©"),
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
                             color: isDeleted ? Colors.grey : const Color(0xFF2ECC71), 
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
    );
  }

  Widget _buildFooter() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: const Color(0xFFEEEEEE),
      child: Row(
        children: [
          Text(
            widget.isArabic ? "الإجمالي" : "TOTAL",
            style: const TextStyle(
              color: Colors.red,
              fontSize: 24,
              fontWeight: FontWeight.bold,
              fontFamily: "Courier", 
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
                _totalSale.toStringAsFixed(2),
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
    );
  }
}
