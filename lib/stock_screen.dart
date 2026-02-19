import 'dart:io';
import 'package:flutter/material.dart';
import 'add_product_screen.dart';
import 'database/database.dart';
import 'utils/sale_session_cache.dart';
import 'services/deleted_records_service.dart';
import 'services/settings_service.dart';

// Helper class for cursor
class ProductCursor {
  final String name;
  final int id;
  ProductCursor(this.name, this.id);
}

class StockScreen extends StatefulWidget {
  final bool isSelectionMode;
  final bool isArabic; // Added language flag
  
  const StockScreen({super.key, this.isSelectionMode = false, this.isArabic = false});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  final int _pageSize = 60;
  
  // Cursor Pagination State
  List<ProductCursor?> _cursorStack = []; // History of start cursors
  ProductCursor? _currentCursor; // Cursor for the CURRENT page
  int _estimatedOffset = 0; // For display purposes only (e.g. "1-60")
  String _searchQuery = "";

  int _totalCount = 0;
  List<Product> _products = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData(fetchCount: true); // Initial load fetches count
  }

  // Optimized Load Data
  Future<void> _loadData({bool fetchCount = false}) async {
    setState(() => _isLoading = true);
    
    // SMART CACHING OPTIMIZATION
    if (widget.isSelectionMode && 
        SaleSessionCache.productsLoaded && 
        _currentCursor == null && 
        _searchQuery.isEmpty) { // Cache applies to initial state
          
         // Use Cache
         if (mounted) {
           setState(() {
             _products = List.from(SaleSessionCache.products!);
             _isLoading = false;
             // Restore Count from Cache if available
             if (SaleSessionCache.productsCount != null) {
                _totalCount = SaleSessionCache.productsCount!;
             }
           });
           
           if (fetchCount && SaleSessionCache.productsCount == null) {
              _totalCount = await database.getProductsCount();
              SaleSessionCache.productsCount = _totalCount; // Store it
              if (mounted) setState(() {});
           }
           return;
         }
    }

    try {
      final futures = <Future<dynamic>>[
        database.getProductsCursor(
          _pageSize,
          lastProductName: _currentCursor?.name,
          lastProductId: _currentCursor?.id,
          searchQuery: _searchQuery,
        ),
      ];

      // Optimization: Fetch count ONLY if requested (init or search change)
      if (fetchCount) {
        futures.add(database.getProductsCount(searchQuery: _searchQuery));
      }

      final results = await Future.wait(futures);

      if (mounted) {
        setState(() {
          _products = results[0] as List<Product>;
          if (fetchCount) {
            _totalCount = results[1] as int;
          }
          _isLoading = false;
        });

        // Populate Cache if in Selection Mode and this is the First Page/Init load
        if (widget.isSelectionMode && _currentCursor == null && _searchQuery.isEmpty) {
           SaleSessionCache.products = List.from(_products);
           if (fetchCount) SaleSessionCache.productsCount = _totalCount;
           SaleSessionCache.productsLoaded = true;
        }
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

  // 1 & 3: Reset Logic (Called on Add/Edit data OR Search)
  void _resetAndLoad() {
    setState(() {
      _cursorStack.clear();
      _currentCursor = null;
      _estimatedOffset = 0;
      // Invalidate Cache because data changed or context changed (Search/Reset)
      // This enforces "Red 1: Clear Cache on Reset/Update"
      if (widget.isSelectionMode) {
          SaleSessionCache.products = null;
          SaleSessionCache.productsCount = null;
          SaleSessionCache.productsLoaded = false;
      }
    });
    // Always fetch count on reset because search might have changed,
    // or we are resetting to full list.
    _loadData(fetchCount: true);
  }

  // 2: Search Logic
  void _onSearchChanged(String value) {
    if (_searchQuery != value) {
      setState(() {
        _searchQuery = value;
      });
      // Context Switch: Must reset everything
      _resetAndLoad();
    }
  }

  void _nextPage() {
    if (_products.isNotEmpty) {
      setState(() {
        _cursorStack.add(_currentCursor);
        final lastProduct = _products.last;
        _currentCursor = ProductCursor(lastProduct.name, lastProduct.id);
        _estimatedOffset += _products.length;
      });
      _loadData(fetchCount: false); // OPTIMIZATION: Do not fetch count
    }
  }

  void _prevPage() {
    if (_cursorStack.isNotEmpty) {
      setState(() {
        _currentCursor = _cursorStack.removeLast();
        _estimatedOffset = (_estimatedOffset - _pageSize).clamp(0, _totalCount);
      });
      _loadData(fetchCount: false); // OPTIMIZATION: Do not fetch count
    }
  }

  Future<void> _showAddFamilyDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => FamilyManagerDialog(isArabic: widget.isArabic),
    );
  }

  /// Build product thumbnail with lazy loading and fade-in effect
  Widget _buildProductThumbnail(Product product) {
    if (product.thumbnailPath != null && product.thumbnailPath!.isNotEmpty) {
      final file = File(product.thumbnailPath!);
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: FutureBuilder<bool>(
          future: file.exists(),
          builder: (context, snapshot) {
            if (snapshot.data == true) {
              return SizedBox(
                width: 55,
                height: 55,
                child: Image.file(
                  file,
                  fit: BoxFit.cover,
                  cacheWidth: 150,  // Limit memory usage
                  cacheHeight: 150,
                  errorBuilder: (context, error, stackTrace) => _buildPlaceholder(product),
                ),
              );
            }
            return _buildPlaceholder(product);
          },
        ),
      );
    }
    return _buildPlaceholder(product);
  }

  Widget _buildPlaceholder(Product product) {
    return CircleAvatar(
      backgroundColor: Colors.blue.shade100,
      child: Text(
        product.name.isNotEmpty ? product.name[0].toUpperCase() : "?",
        style: const TextStyle(color: Colors.blue),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int startDisplay = _totalCount == 0 ? 0 : _estimatedOffset + 1;
    final int endDisplay = (_estimatedOffset + _products.length);

    final bool canGoBack = _cursorStack.isNotEmpty;
    // We can go next if we have a full page.
    final bool canGoNext = _products.length == _pageSize;

    return Directionality( // Support RTL
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F5),
        body: SafeArea(
          child: Column(
            children: [
              // Custom Header Area
              Container(
                padding: const EdgeInsets.all(16.0),
                color: Colors.white,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back, color: Colors.grey),
                          onPressed: () => Navigator.pop(context),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          widget.isArabic ? "قائمة المقالات" : "liste des articles",
                          style: const TextStyle(
                              fontSize: 14,
                              color: Colors.grey,
                              fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 45,
                            decoration: BoxDecoration(
                              color: Colors.grey[200],
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: TextField(
                              onChanged: _onSearchChanged, // Search Listener
                              textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                              decoration: InputDecoration(
                                hintText: widget.isArabic ? "بحث..." : "Rechercher...",
                                hintTextDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                                prefixIcon:
                                    const Icon(Icons.search, color: Colors.grey),
                                border: InputBorder.none,
                                contentPadding:
                                    const EdgeInsets.symmetric(vertical: 12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Add Family Button
                        Container(
                          width: 45,
                          height: 45,
                          decoration: BoxDecoration(
                            color: Colors.blue,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.category, color: Colors.white),
                            tooltip: widget.isArabic ? "إضافة عائلة" : "Ajouter Famille",
                            onPressed: () => _showAddFamilyDialog(context),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 45,
                          height: 45,
                          decoration: BoxDecoration(
                            color: Colors.green,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.add, color: Colors.white),
                            onPressed: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (context) =>
                                        AddProductScreen(isArabic: widget.isArabic)),
                              );
                              
                              // 1: Ensure Consistency
                              // If user added something, or even just came back, 
                              // we reset to ensure correct order/data.
                              // We can just check result==true if strictly passed, 
                              // or just reload always to be safe.
                              // For maximum consistency as requested: Reset.
                              _resetAndLoad(); 
                              
                              // Note: We could optimize further by just _totalCount++ locally
                              // if we knew for sure 1 item was added, but _resetAndLoad is safer
                              // and fast enough (< 50ms for top 60 items).
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
  
              // List Content
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _products.isEmpty
                        ? Center(child: Text(widget.isArabic ? "لم يتم العثور على أي مقال" : "Aucun article trouvé"))
                        : ListView.builder(
                            itemCount: _products.length,
                            padding: const EdgeInsets.all(10),
                            itemBuilder: (context, index) {
                              final product = _products[index];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                  child: ListTile(
                                    onTap: () async {
                                      if (widget.isSelectionMode) {
                                        Navigator.pop(context, product);
                                        return;
                                      }
                                      
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (context) =>
                                                AddProductScreen(productToEdit: product, isArabic: widget.isArabic)),
                                      );
                                      // Reset and reload to ensure consistency after edit
                                      _resetAndLoad();
                                    },
                                    leading: _buildProductThumbnail(product),
                                    title: Text(product.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold, fontSize: 16)),
                                    subtitle: Text(
                                      "${widget.isArabic ? 'المخزون' : 'Stock'}: ${product.stock.toStringAsFixed(0)} ${product.unit ?? ''}",
                                      style: const TextStyle(
                                        color: Colors.blue,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          "${product.salePrice.toStringAsFixed(2)} ${widget.isArabic ? 'د.ج' : 'DA'}",
                                          style: const TextStyle(
                                              color: Colors.green,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 16),
                                        ),
                                        const SizedBox(width: 8),
                                        if (!widget.isSelectionMode)
                                          IconButton(
                                            icon: const Icon(Icons.delete, color: Colors.red, size: 24),
                                            onPressed: () async {
                                              final confirm = await showDialog<bool>(
                                                context: context,
                                                builder: (context) => Directionality(
                                                  textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                                                  child: AlertDialog(
                                                    title: Text(widget.isArabic ? "حذف" : "Supprimer"),
                                                    content: Text(widget.isArabic 
                                                        ? "هل تريد حذف \"${product.name}\" ؟"
                                                        : "Voulez-vous supprimer \"${product.name}\" ?"),
                                                    actions: [
                                                      TextButton(
                                                        onPressed: () => Navigator.pop(context, false),
                                                        child: Text(widget.isArabic ? "إلغاء" : "Annuler"),
                                                      ),
                                                      TextButton(
                                                        onPressed: () => Navigator.pop(context, true),
                                                        child: Text(widget.isArabic ? "حذف" : "Supprimer", style: const TextStyle(color: Colors.red)),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                              
                                              if (confirm == true) {
                                                // Track deletion for server sync
                                                final prefix = product.invoicePrefix ?? await SettingsService.getInvoicePrefix();
                                                await DeletedRecordsService.trackDeletion(
                                                  tableName: 'products',
                                                  invoicePrefix: prefix,
                                                  localId: product.id,
                                                );
                                                
                                                await database.deleteProduct(product.id);
                                                _resetAndLoad();
                                                if (mounted) {
                                                  ScaffoldMessenger.of(context).showSnackBar(
                                                    SnackBar(
                                                      content: Text(widget.isArabic ? "تم حذف المنتج" : "Produit supprimé"), 
                                                      backgroundColor: Colors.green
                                                    ),
                                                  );
                                                }
                                              }
                                            },
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
  
              // Footer (Stats and Pagination)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Colors.black12)),
                ),
                child: Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.isArabic ? "إجمالي المقالات" : "Total Articles",
                            style: const TextStyle(fontSize: 10, color: Colors.grey)),
                        Text("$_totalCount",
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                      ],
                    ),
                    const Spacer(),
                    // Pagination Controls
                    Row(
                      children: [
                        IconButton(
                          icon: Icon(widget.isArabic ? Icons.chevron_right : Icons.chevron_left, // Flip arrow for RTL
                              color: canGoBack ? Colors.black : Colors.grey),
                          onPressed: canGoBack ? _prevPage : null,
                        ),
                        Text(
                          _totalCount == 0
                              ? "0 / 0"
                              : "${_cursorStack.length + 1} / ${(_totalCount / _pageSize).ceil()}",
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        IconButton(
                          icon: Icon(widget.isArabic ? Icons.chevron_left : Icons.chevron_right, // Flip arrow for RTL
                              color: canGoNext ? Colors.black : Colors.grey),
                          onPressed: canGoNext ? _nextPage : null,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FamilyManagerDialog extends StatefulWidget {
  final bool isArabic;
  const FamilyManagerDialog({super.key, this.isArabic = false});

  @override
  State<FamilyManagerDialog> createState() => _FamilyManagerDialogState();
}

class _FamilyManagerDialogState extends State<FamilyManagerDialog> {
  final _controller = TextEditingController();
  List<ProductFamily> _families = [];
  ProductFamily? _editingFamily;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadFamilies();
  }

  Future<void> _loadFamilies() async {
    final families = await database.getAllFamilies();
    setState(() {
      _families = families;
      _isLoading = false;
    });
  }

  Future<void> _saveFamily() async {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    
    if (_editingFamily != null) {
      // Update
      final updatedFamily = _editingFamily!.copyWith(name: name);
      await database.updateFamily(updatedFamily);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text(widget.isArabic ? "تم تعديل العائلة" : "Famille modifiée")),
        );
      }
    } else {
      // Create
      await database.createFamily(name);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
           SnackBar(content: Text(widget.isArabic ? "تم إضافة العائلة" : "Famille ajoutée")),
        );
      }
    }
    
    _controller.clear();
    setState(() => _editingFamily = null);
    _loadFamilies(); 
  }

  void _onEdit(ProductFamily family) {
    setState(() {
      _editingFamily = family;
      _controller.text = family.name;
    });
  }

  void _cancelEdit() {
     setState(() {
      _editingFamily = null;
      _controller.clear();
    });
  }

  Future<void> _deleteFamily(ProductFamily family) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          title: Text(widget.isArabic ? "حذف" : "Supprimer"),
          content: Text(widget.isArabic 
              ? "هل تريد حذف العائلة \"${family.name}\" ؟" 
              : "Voulez-vous supprimer la famille \"${family.name}\" ?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false), 
              child: Text(widget.isArabic ? "إلغاء" : "Annuler")
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true), 
              child: Text(widget.isArabic ? "حذف" : "Supprimer", style: const TextStyle(color: Colors.red))
            ),
          ],
        ),
      ),
    );

    if (confirm == true) {
      await database.deleteFamily(family.id);
      if (_editingFamily == family) _cancelEdit();
      _loadFamilies();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Container(
          width: 400, // Constrained width as requested
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.isArabic ? "إدارة العائلات" : "Gérer les familles", 
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)
              ),
              const SizedBox(height: 16),
              
              // Input Section
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: _editingFamily != null 
                            ? (widget.isArabic ? "تعديل العائلة" : "Modifier la famille")
                            : (widget.isArabic ? "عائلة جديدة" :"Nouvelle famille"),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        // Fix for trailing icon in RTL: SuffixIcon works, but close button logic remains same
                        suffixIcon: _editingFamily != null 
                          ? IconButton(icon: const Icon(Icons.close), onPressed: _cancelEdit)
                          : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _saveFamily,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _editingFamily != null ? Colors.orange : Colors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    ),
                    child: Text(_editingFamily != null 
                        ? (widget.isArabic ? "تعديل" :"Modifier")
                        : (widget.isArabic ? "إضافة" : "Ajouter")),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              
              const Divider(),
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                  child: Text(
                    widget.isArabic ? "قائمة العائلات" : "Liste des familles", 
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)
                  ),
                ),
              ),
              
              // List Section
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 300), // Limit height
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _families.isEmpty
                          ? Center(child: Text(
                              widget.isArabic ? "لا توجد عائلة" : "Aucune famille", 
                              style: const TextStyle(color: Colors.grey)
                            ))
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: _families.length,
                              separatorBuilder: (context, index) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final family = _families[index];
                                final isSelected = _editingFamily?.id == family.id;
                                return ListTile(
                                  tileColor: isSelected ? Colors.blue.shade50 : null,
                                  title: Text(family.name, style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                                  onTap: () => _onEdit(family),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                                    onPressed: () => _deleteFamily(family),
                                  ),
                                );
                              },
                            ),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(widget.isArabic ? "إغلاق" : "Fermer"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
