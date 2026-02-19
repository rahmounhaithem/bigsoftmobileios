import 'dart:io';
import 'package:flutter/material.dart';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:drift/drift.dart' as drift;
import 'package:image_picker/image_picker.dart';
import 'database/database.dart';
import 'services/image_service.dart';
import 'package:uuid/uuid.dart';
import 'package:pdf/pdf.dart' hide TextDirection;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:barcode/barcode.dart';
import 'package:intl/intl.dart';
import 'services/trial_service.dart';

class AddProductScreen extends StatefulWidget {
  final Product? productToEdit;
  final bool isArabic; // Added language flag
  
  const AddProductScreen({super.key, this.productToEdit, this.isArabic = false});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _nameController = TextEditingController();
  final _barcodeController = TextEditingController();
  final _categoryController = TextEditingController(); // Famille
  final _purchasePriceController = TextEditingController();
  final _salePriceController = TextEditingController();
  final _stockController = TextEditingController();
  final _uuid = const Uuid(); // Initialize Uuid
  
  // Fields not yet in DB, but keeping controllers for UI consistency
  final _referenceController = TextEditingController();
  final _tvaController = TextEditingController();
  final _qtyPerCartonController = TextEditingController();
  final _numCartonsController = TextEditingController();

  // Image state
  File? _selectedImage;
  String? _existingImagePath;
  String? _existingThumbnailPath;
  bool _isProcessingImage = false;
  DateTime? _expiryDate;
  
  // Families
  List<ProductFamily> _families = [];
  int? _selectedFamilyId;

  @override
  void initState() {
    super.initState();
    _loadFamilies();
    if (widget.productToEdit != null) {
      final p = widget.productToEdit!;
      _nameController.text = p.name;
      _barcodeController.text = p.barCode ?? '';
      _categoryController.text = p.category ?? '';
      _purchasePriceController.text = p.purchasePrice.toString();
      _salePriceController.text = p.salePrice.toString();
      _stockController.text = p.stock.toString();
      _referenceController.text = p.reference ?? '';
      _expiryDate = p.expiryDate;
      _existingImagePath = p.imagePath;
      _existingThumbnailPath = p.thumbnailPath;
      _selectedFamilyId = p.familyId;
    }
  }

  Future<void> _loadFamilies() async {
    final families = await database.getAllFamilies();
    setState(() {
      _families = families;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _barcodeController.dispose();
    _categoryController.dispose();
    _purchasePriceController.dispose();
    _salePriceController.dispose();
    _stockController.dispose();
    _referenceController.dispose();
    _tvaController.dispose();
    _qtyPerCartonController.dispose();
    _qtyPerCartonController.dispose();
    _numCartonsController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: Text(widget.isArabic ? 'كاميرا' : 'Caméra'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text(widget.isArabic ? 'معرض الصور' : 'Galerie'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    final pickedFile = await picker.pickImage(source: source);
    if (pickedFile != null) {
      setState(() {
        _selectedImage = File(pickedFile.path);
      });
    }
  }

  void _removeImage() {
    setState(() {
      _selectedImage = null;
      _existingImagePath = null;
      _existingThumbnailPath = null;
    });
  }

  void _generateEAN13() {
    final random = Random();
    String code = '200';
    for (int i = 0; i < 9; i++) {
      code += (random.nextInt(10)).toString();
    }
    
    int sum = 0;
    for (int i = 0; i < 12; i++) {
       int digit = int.parse(code[i]);
       if (i % 2 == 0) {
         sum += digit;
       } else {
         sum += digit * 3;
       }
    }
    int checksum = (10 - (sum % 10)) % 10;
    code += checksum.toString();
    
    setState(() {
      _barcodeController.text = code;
    });
  }

  Future<void> _generateReference() async {
    final count = await database.getProductsCount();
    final nextNum = count + 1;
    final ref = 'REF-${nextNum.toString().padLeft(5, '0')}';
    setState(() {
      _referenceController.text = ref;
    });
  }

  Future<void> _saveProduct() async {
    // Check Trial Version
    if (!await TrialService.isTrialActive()) {
      if (mounted) TrialService.showTrialExpiredDialog(context);
      return;
    }

    if (_nameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isArabic ? 'اسم المنتج مطلوب' : 'Le nom du produit est obligatoire')),
      );
      return;
    }

    try {
      final purchasePrice = double.tryParse(_purchasePriceController.text) ?? 0.0;
      final salePrice = double.tryParse(_salePriceController.text) ?? 0.0;
      final stock = double.tryParse(_stockController.text) ?? 0.0;

      final stockValue = double.tryParse(_stockController.text) ?? 0.0;

      if (widget.productToEdit == null) {
        // Insert - first insert to get the ID, then process image
        final newProductId = await database.into(database.products).insert(
          ProductsCompanion(
            name: drift.Value(_nameController.text),
            barCode: drift.Value(_barcodeController.text.isEmpty ? null : _barcodeController.text),
            category: drift.Value(_categoryController.text.isEmpty ? null : _categoryController.text),
            purchasePrice: drift.Value(purchasePrice),
            salePrice: drift.Value(salePrice),
            stock: drift.Value(stockValue),
            reference: drift.Value(_referenceController.text.isEmpty ? null : _referenceController.text),
            expiryDate: drift.Value(_expiryDate),
            familyId: drift.Value(_selectedFamilyId),
          ),
        );

        // Process image if selected
        if (_selectedImage != null) {
          setState(() => _isProcessingImage = true);
          try {
            final imagePaths = await imageService.processAndSaveImage(_selectedImage!.path, newProductId);
            // Update product with image paths
            await (database.update(database.products)..where((t) => t.id.equals(newProductId))).write(
              ProductsCompanion(
                imagePath: drift.Value(imagePaths['imagePath']),
                thumbnailPath: drift.Value(imagePaths['thumbnailPath']),
                syncId: drift.Value(widget.productToEdit?.syncId ?? _uuid.v4()), // Ensure syncId exists
              ),
            );
          } catch (e) {
            debugPrint('Error processing image: $e');
          }
          setState(() => _isProcessingImage = false);
        }
      } else {
        // Update
        String? finalImagePath = _existingImagePath;
        String? finalThumbnailPath = _existingThumbnailPath;

        // Process new image if selected
        if (_selectedImage != null) {
          setState(() => _isProcessingImage = true);
          try {
            // Delete old images if they exist
            await imageService.deleteProductImages(_existingImagePath, _existingThumbnailPath);
            final imagePaths = await imageService.processAndSaveImage(_selectedImage!.path, widget.productToEdit!.id);
            finalImagePath = imagePaths['imagePath'];
            finalThumbnailPath = imagePaths['thumbnailPath'];
          } catch (e) {
            debugPrint('Error processing image: $e');
          }
          setState(() => _isProcessingImage = false);
        } else if (_existingImagePath == null && widget.productToEdit!.imagePath != null) {
          // User removed the image
          await imageService.deleteProductImages(widget.productToEdit!.imagePath, widget.productToEdit!.thumbnailPath);
        }

        final updatedProduct = Product(
          id: widget.productToEdit!.id,
          name: _nameController.text,
          barCode: _barcodeController.text.isEmpty ? null : _barcodeController.text,
          category: _categoryController.text.isEmpty ? null : _categoryController.text,
          purchasePrice: purchasePrice,
          salePrice: salePrice,
          stock: stockValue,
          unit: widget.productToEdit!.unit,
          imagePath: finalImagePath,
          thumbnailPath: finalThumbnailPath,
          syncId: widget.productToEdit!.syncId, // Preserve syncId
          reference: _referenceController.text.isEmpty ? null : _referenceController.text,
          expiryDate: _expiryDate,
          familyId: _selectedFamilyId,
        );
        await database.updateProduct(updatedProduct);
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.productToEdit == null 
              ? (widget.isArabic ? 'تم إضافة المنتج' : 'Produit ajouté') 
              : (widget.isArabic ? 'تم تعديل المنتج' : 'Produit modifié'))),
        );
        Navigator.pop(context, true); // Return true to indicate change
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.isArabic ? 'خطأ: $e' : 'Erreur lors de l\'ajout: $e')),
        );
      }
    }
  }

  void _showBarcodePrintDialog() {
    bool includeName = true;
    bool includePrice = true;
    DateTime selectedDate = DateTime.now();
    final name = _nameController.text;
    final price = _salePriceController.text;
    final barcodeData = _barcodeController.text;
    final copiesController = TextEditingController(text: "1");

    if (barcodeData.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isArabic ? 'يرجى إدخال الباركود أولاً' : 'Veuillez saisir un code-barres d\'abord')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return Directionality(
              textDirection: widget.isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
              child: AlertDialog(
                title: Text(widget.isArabic ? "طباعة الباركود" : "Imprimer Barcode", style: const TextStyle(fontWeight: FontWeight.bold)),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CheckboxListTile(
                        title: Text(widget.isArabic ? "الاسم" : "Nom"),
                        value: includeName,
                        onChanged: (val) => setStateDialog(() => includeName = val!),
                      ),
                      CheckboxListTile(
                        title: Text(widget.isArabic ? "السعر" : "Prix"),
                        value: includePrice,
                        onChanged: (val) => setStateDialog(() => includePrice = val!),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: selectedDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime(2101),
                          );
                          if (picked != null) setStateDialog(() => selectedDate = picked);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(DateFormat('dd/MM/yyyy').format(selectedDate)),
                              const Icon(Icons.calendar_today, size: 20, color: Colors.blue),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: copiesController,
                        keyboardType: TextInputType.number,
                        textDirection: widget.isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: widget.isArabic ? "عدد النسخ" : "Nombre de copies",
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                          isDense: true,
                          prefixIcon: const Icon(Icons.copy),
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(widget.isArabic ? "إلغاء" : "Annuler", style: const TextStyle(color: Colors.red)),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      final copies = int.tryParse(copiesController.text) ?? 1;
                      Navigator.pop(context);
                      _printBarcode(barcodeData, includeName ? name : null, includePrice ? price : null, selectedDate, copies);
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800]),
                    child: Text(widget.isArabic ? "طباعة" : "Imprimer", style: const TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _printBarcode(String data, String? name, String? price, DateTime date, int count) async {
    final pdf = pw.Document();
    final bc = Barcode.code128();

    for (int i = 0; i < count; i++) {
      pdf.addPage(
        pw.Page(
          pageFormat: const PdfPageFormat(40 * PdfPageFormat.mm, 20 * PdfPageFormat.mm, marginAll: 1 * PdfPageFormat.mm),
          build: (pw.Context context) {
            return pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                if (name != null)
                  pw.Text(name, style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold), textAlign: pw.TextAlign.center),
                pw.SizedBox(height: 1),
                pw.Container(
                  width: 38 * PdfPageFormat.mm,
                  height: 10 * PdfPageFormat.mm,
                  child: pw.BarcodeWidget(
                    barcode: bc,
                    data: data,
                    width: 38 * PdfPageFormat.mm,
                    height: 10 * PdfPageFormat.mm,
                    drawText: true,
                    textStyle: const pw.TextStyle(fontSize: 6),
                  ),
                ),
                pw.SizedBox(height: 1),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    if (price != null)
                      pw.Text("$price DA", style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold)),
                    pw.Text(DateFormat('dd/MM/yyyy').format(date), style: const pw.TextStyle(fontSize: 6)),
                  ],
                ),
              ],
            );
          },
        ),
      );
    }

    await Printing.layoutPdf(onLayout: (PdfPageFormat format) async => pdf.save());
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F5F5),
        appBar: AppBar(
          title: Text(widget.productToEdit == null 
              ? (widget.isArabic ? "إضافة منتج" : "Ajouter un produit") 
              : (widget.isArabic ? "تعديل منتج" : "Modifier un produit"), 
              style: const TextStyle(fontSize: 18)),
          backgroundColor: const Color(0xFF1E2329),
          foregroundColor: Colors.white,
          elevation: 0,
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
                onPressed: _saveProduct,
                child: Text(widget.isArabic ? "تأكيد" : "Valider", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],

        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight,
                  ),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Fields
                          CustomTextField(label: widget.isArabic ? "اسم المنتج" : "Nom du produit", controller: _nameController),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: CustomTextField(label: widget.isArabic ? "المرجع" : "Référence", controller: _referenceController)),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 50,
                                child: ElevatedButton.icon(
                                  onPressed: _generateReference,
                                  icon: const Icon(Icons.auto_fix_high, size: 18),
                                  label: Text(widget.isArabic ? "تلقائي" : "Auto"),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: Colors.blue,
                                    side: BorderSide(color: Colors.grey.shade300),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(0)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          // Family Dropdown
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButtonFormField<int>(
                                value: _selectedFamilyId,
                                decoration: InputDecoration(
                                  labelText: widget.isArabic ? "العائلة" : "Famille",
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                items: _families.map((family) {
                                  return DropdownMenuItem<int>(
                                    value: family.id,
                                    child: Text(family.name),
                                  );
                                }).toList(),
                                onChanged: (value) {
                                  setState(() {
                                    _selectedFamilyId = value;
                                    // Optional: Also update legacy category text if needed
                                    // _categoryController.text = _families.firstWhere((f) => f.id == value).name;
                                  });
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          
                          Row(
                            children: [
                              Expanded(child: CustomTextField(label: widget.isArabic ? "الباركود" : "Code Barre", controller: _barcodeController)),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 50,
                                child: ElevatedButton.icon(
                                  onPressed: _generateEAN13,
                                  icon: const Icon(Icons.auto_fix_high, size: 18),
                                  label: Text(widget.isArabic ? "تلقائي" : "Auto"),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: Colors.blue,
                                    side: BorderSide(color: Colors.grey.shade300),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(0)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: _showBarcodePrintDialog,
                                child: Container(
                                  height: 50,
                                  width: 50,
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    border: Border.all(color: Colors.grey.shade300),
                                    borderRadius: BorderRadius.circular(0),
                                  ),
                                  child: Image.asset('assets/images/barcode.png', fit: BoxFit.contain),
                                ),
                              ),
                            ],
                          ),
                          
                          const SizedBox(height: 10),
                          
                          // Expiry Date Field
                          GestureDetector(
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _expiryDate ?? DateTime.now(),
                                firstDate: DateTime.now(),
                                lastDate: DateTime(2100),
                              );
                              if (picked != null) {
                                setState(() => _expiryDate = picked);
                              }
                            },
                            child: Container(
                              height: 50,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                border: Border.all(color: Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(0),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    _expiryDate == null 
                                        ? (widget.isArabic ? "تاريخ انتهاء الصلاحية" : "Date d'expiration")
                                        : DateFormat('dd/MM/yyyy').format(_expiryDate!),
                                    style: TextStyle(
                                      fontSize: 16, 
                                      color: _expiryDate == null ? Colors.grey : Colors.black,
                                    ),
                                  ),
                                  const Spacer(),
                                  const Icon(Icons.calendar_today, size: 20, color: Colors.grey),
                                ],
                              ),
                            ),
                          ),
                          
                          const SizedBox(height: 20),

                          // Pricing Section
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(widget.isArabic ? "السعر" : "Prix", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(child: CustomTextField(label: widget.isArabic ? "شراء" : "P. Achat", controller: _purchasePriceController, isNumeric: true)),
                                    const SizedBox(width: 8),
                                    Expanded(child: CustomTextField(label: widget.isArabic ? "ضريبة" : "TVA %", controller: _tvaController, isNumeric: true)),
                                    const SizedBox(width: 8),
                                    Expanded(child: CustomTextField(label: widget.isArabic ? "بيع" : "P. Vente", controller: _salePriceController, isNumeric: true)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 15),

                          // Stock Section
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(widget.isArabic ? "المخزون" : "Stock", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(child: CustomTextField(label: widget.isArabic ? "الكمية" : "Qté Totale", controller: _stockController, isNumeric: true)),
                                    const SizedBox(width: 8),
                                    Expanded(child: CustomTextField(label: widget.isArabic ? "في علبة" : "Par Carton", controller: _qtyPerCartonController, isNumeric: true)),
                                    const SizedBox(width: 8),
                                    Expanded(child: CustomTextField(label: widget.isArabic ? "عدد العلب" : "Nbr Cartons", controller: _numCartonsController, isNumeric: true)),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const Spacer(), 
                          
                          // Image and Delete Section (Bottom)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              // Image Button with Preview
                              GestureDetector(
                                onTap: _isProcessingImage ? null : _pickImage,
                                child: Container(
                                  width: 110, 
                                  height: 110, 
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    border: Border.all(color: Colors.grey.shade300),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: _isProcessingImage
                                      ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                                      : _selectedImage != null
                                          ? ClipRRect(
                                              borderRadius: BorderRadius.circular(12),
                                              child: Image.file(_selectedImage!, fit: BoxFit.cover, width: 110, height: 110),
                                            )
                                          : _existingImagePath != null
                                              ? ClipRRect(
                                                  borderRadius: BorderRadius.circular(12),
                                                  child: Image.file(File(_existingImagePath!), fit: BoxFit.cover, width: 110, height: 110),
                                                )
                                              : Stack(
                                                  alignment: Alignment.center,
                                                  children: [
                                                    Image.asset('assets/images/add image.png', width: 40, height: 40),
                                                    Positioned(
                                                      bottom: 10,
                                                      child: Text(widget.isArabic ? "صورة" : "Image", style: const TextStyle(color: Colors.grey, fontSize: 11)),
                                                    ),
                                                  ],
                                                ),
                                ),
                              ),
                              const SizedBox(width: 20),
                              // Delete Image Button
                              GestureDetector(
                                onTap: (_selectedImage != null || _existingImagePath != null) ? _removeImage : null,
                                child: Container(
                                  width: 45,
                                  height: 45,
                                  decoration: BoxDecoration(
                                    color: (_selectedImage != null || _existingImagePath != null) 
                                        ? Colors.red.shade50 
                                        : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(8.0),
                                    child: Image.asset('assets/images/delete image.png', fit: BoxFit.contain,
                                        color: (_selectedImage != null || _existingImagePath != null) ? null : Colors.grey.shade400),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class CustomTextField extends StatelessWidget {
  final String label;
  final TextEditingController? controller;
  final bool isNumeric;

  const CustomTextField({
    super.key, 
    required this.label, 
    this.controller,
    this.isNumeric = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(0),
      ),
      child: TextField(
        controller: controller,
        keyboardType: isNumeric ? TextInputType.number : TextInputType.text,
        style: const TextStyle(fontSize: 16),
        decoration: InputDecoration(
          hintText: label,
          border: InputBorder.none,
          isDense: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          hintStyle: const TextStyle(fontSize: 14, color: Colors.grey),
        ),
      ),
    );
  }
}
