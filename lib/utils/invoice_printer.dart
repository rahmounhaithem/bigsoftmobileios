import 'dart:io';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import '../database/sales_database.dart';
import '../services/settings_service.dart';

class InvoicePrinter {
  
  static Future<void> printInvoice(Sale sale, List<SaleItem> items) async {
    // Initialize Locales
    await initializeDateFormatting('fr_FR', null);

    final format = await SettingsService.getPrintFormat();
    
    if (format == SettingsService.formatTicket) {
       await _printTicket(sale, items);
    } else {
       await _printA4(sale, items);
    }
  }

  static Future<void> _printTicket(Sale sale, List<SaleItem> items) async {
      final font = await PdfGoogleFonts.cairoRegular();
      final boldFont = await PdfGoogleFonts.cairoBold();
      final doc = pw.Document();

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.roll80,
          theme: pw.ThemeData.withFont(base: font, bold: boldFont),
          build: (context) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text("BL N°", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 16, decoration: pw.TextDecoration.underline)),
                    pw.SizedBox(width: 20),
                    pw.Text("${sale.invoicePrefix ?? ''}${sale.originalId ?? sale.id}", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 26)),
                  ]
                ),
                pw.SizedBox(height: 8),
                pw.Text("Le: ${DateFormat('dd/MM/yyyy HH:mm').format(sale.date)}", style: const pw.TextStyle(fontSize: 10)),
                pw.Text("Client : ${sale.clientName}", style: const pw.TextStyle(fontSize: 10)),
                pw.Divider(),
                // Headers
                pw.Row(
                  children: [
                    pw.SizedBox(width: 15, child: pw.Text("N°", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8))),
                    pw.Expanded(child: pw.Text("PRODUIT", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8))),
                    pw.SizedBox(width: 25, child: pw.Text("QTE", textAlign: pw.TextAlign.center, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8))),
                    pw.SizedBox(width: 50, child: pw.Text("TOTAL", textAlign: pw.TextAlign.right, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8))),
                  ]
                ),
                pw.SizedBox(height: 2),
                // Simplified Ticket Items
                ...List.generate(items.length, (index) {
                  final item = items[index];
                  return pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 1),
                    child: pw.Row(
                      children: [
                        pw.SizedBox(width: 15, child: pw.Text("${index + 1}", style: const pw.TextStyle(fontSize: 8))),
                        pw.Expanded(child: pw.Text(item.productName, style: const pw.TextStyle(fontSize: 8))),
                        pw.SizedBox(width: 25, child: pw.Text("${item.quantity.toStringAsFixed(0)}", textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 8))),
                        pw.SizedBox(width: 50, child: pw.Text(_formatCurrency(item.total), textAlign: pw.TextAlign.right, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8))),
                      ]
                    ),
                  );
                }),
                pw.Divider(),
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                   pw.Text("TOTAL", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                   pw.Text(_formatCurrency(sale.totalAmount), style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                ]),
                pw.SizedBox(height: 2),
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                   pw.Text("Versement", style: const pw.TextStyle(fontSize: 9)),
                   pw.Text(_formatCurrency(sale.paidAmount), style: const pw.TextStyle(fontSize: 9)),
                ]),
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                   pw.Text("Reste", style: const pw.TextStyle(fontSize: 9)),
                   pw.Text(_formatCurrency(sale.remainingAmount), style: const pw.TextStyle(fontSize: 9)),
                ]),
                pw.Divider(borderStyle: pw.BorderStyle.dashed),
                pw.SizedBox(height: 5),
                pw.Center(
                  child: pw.Text(
                    "Merci de votre confiance",
                    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                  ),
                ),
              ]
            );
          }
        )
      );

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => doc.save(),
        name: 'Ticket_${sale.id}.pdf',
      );
  }

  static Future<void> _printA4(Sale sale, List<SaleItem> items) async {
    pw.Font font;
    pw.Font boldFont;

    try {
      font = await PdfGoogleFonts.cairoRegular();
      boldFont = await PdfGoogleFonts.cairoBold();
    } catch (e) {
      print("Error loading fonts: $e");
      font = pw.Font.courier();
      boldFont = pw.Font.courierBold();
    }
    
    final entInfo = await SettingsService.getEnterpriseInfo();
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.copyWith(marginLeft: 10, marginRight: 10, marginTop: 10, marginBottom: 10),
        theme: pw.ThemeData.withFont(
          base: font,
          bold: boldFont,
        ),
        footer: (context) => _buildFooter(context),
        build: (context) {
          return [
            pw.SizedBox(height: 15), // Reduced from 25
            _buildShopHeader(entInfo), // New Shop Header
            pw.Divider(), 
            _buildHeader(sale),
            pw.Divider(), // Added line under header
            pw.SizedBox(height: 5), 
            _buildItemsTable(items),
            pw.SizedBox(height: 20),
            _buildSummary(sale),
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => doc.save(),
      name: 'Facture_${sale.id}.pdf',
    );
  }

  static pw.Widget _buildShopHeader(Map<String, String> entInfo) {
    final logoPath = entInfo['logo'];
    final image = (logoPath != null && logoPath.isNotEmpty &&  File(logoPath).existsSync())
        ? pw.MemoryImage(File(logoPath).readAsBytesSync())
        : null;

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (image != null)
          pw.Container(
            height: 80,
            width: 80,
            margin: const pw.EdgeInsets.only(right: 15),
            child: pw.Image(image),
          ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(entInfo['name'] ?? '', style: pw.TextStyle(color: PdfColors.green, fontSize: 18, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 5),
            pw.Text(entInfo['location'] ?? '', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
            pw.Text(entInfo['phone1'] != null && entInfo['phone1']!.isNotEmpty ? "Tél : ${entInfo['phone1']}" : "", style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildHeader(Sale sale) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Left Side: Invoice Info
        pw.Expanded(
          flex: 6,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text("BON DE LIVRAISON", style: pw.TextStyle(color: PdfColors.green, fontSize: 12, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 1), 
              pw.Text("BL N°: ${sale.invoicePrefix ?? ''}${sale.originalId ?? sale.id}", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
              pw.SizedBox(height: 1),
              pw.Text("DATE : ${DateFormat('dd/MM/yyyy').format(sale.date)}", style: const pw.TextStyle(fontSize: 8)),
              pw.Text("HEURE : ${DateFormat('h:mm:ss a').format(sale.date)}", style: const pw.TextStyle(fontSize: 8)),
            ],
          ),
        ),
        
        // Vertical Divider
        // Vertical Divider
        pw.Container(
          height: 50, // Reduced height to match tighter content
          width: 0.5,
          color: PdfColors.grey,
          margin: const pw.EdgeInsets.symmetric(horizontal: 10),
        ),

        // Right Side: Client Info
        pw.Expanded(
          flex: 4,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
               pw.Text("Client  ${sale.clientName}", style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
               pw.Text("ADRESSE : ", style: const pw.TextStyle(fontSize: 8)),
               pw.Text("TEL : ", style: const pw.TextStyle(fontSize: 8)),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildItemsTable(List<SaleItem> items) {
    return pw.TableHelper.fromTextArray(
      headers: ['N°', 'DESIGNATION', 'QTE', 'PRIX/U', 'TOTAL'],
      data: List<List<dynamic>>.generate(
        items.length,
        (index) {
          final item = items[index];
          return [
            (index + 1).toString(),
            item.productName, // Arabic text should render correctly with the font
            item.quantity.toStringAsFixed(2),
            _formatCurrency(item.price),
            _formatCurrency(item.total),
          ];
        },
      ),
      headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 8),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.green),
      border: pw.TableBorder.all(width: 0.5, color: PdfColors.black), // Full borders for vertical lines
      rowDecoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5))),
      cellStyle: const pw.TextStyle(fontSize: 8),
      cellAlignment: pw.Alignment.centerLeft,
      cellAlignments: {
        0: pw.Alignment.center,
        2: pw.Alignment.center,
        3: pw.Alignment.centerRight,
        4: pw.Alignment.centerRight,
      },
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 2, vertical: 1),
    );
  }

  static pw.Widget _buildSummary(Sale sale) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.end, // Align to right (opposite side)
      children: [
        pw.Container(
          width: 150, // Ultra compact
          child: pw.Table(
             border: pw.TableBorder.all(width: 1, color: PdfColors.grey),
             children: [
               _buildSummaryRow("REMISE(0%) :", _formatCurrency(sale.discount)),
               _buildSummaryRow("TOTAL :", _formatCurrency(sale.totalAmount)),
               _buildSummaryRow("Net Payé :", _formatCurrency(sale.paidAmount), isBold: true),
               _buildSummaryRow("Total Restant :", _formatCurrency(sale.remainingAmount), isBold: true),
             ]
          ),
        ),
      ],
    );
  }

  static pw.TableRow _buildSummaryRow(String label, String value, {bool isBold = false}) {
    final style = isBold ? pw.TextStyle(fontWeight: pw.FontWeight.bold) : null;
    return pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.all(2),
          child: pw.Text(label, textAlign: pw.TextAlign.right, style: style?.copyWith(fontSize: 8) ?? const pw.TextStyle(fontSize: 8)),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(2),
          child: pw.Text(value, textAlign: pw.TextAlign.right, style: style?.copyWith(fontSize: 8) ?? const pw.TextStyle(fontSize: 8)),
        ),
      ],
    );
  }

  static pw.Widget _buildFooter(pw.Context context) {
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      margin: const pw.EdgeInsets.only(top: 10),
      child: pw.Text("Page ${context.pageNumber} / ${context.pagesCount}", style: const pw.TextStyle(color: PdfColors.grey, fontSize: 10)),
    );
  }

  static String _formatCurrency(double amount) {
    return NumberFormat("#,##0.00", "fr_FR").format(amount);
  }
}
