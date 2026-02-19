import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../database/client_payments_database.dart';

class PaymentPrinter {
  
  /// Prints a payment receipt matching the user's provided layout.
  /// Works for both ClientPayment and SupplierPayment due to shared field names or manual mapping.
  static Future<void> printPayment({
    required int id,
    required String name,
    required DateTime date,
    required double amount,
    required String typeLabel,
    bool isClient = true,
  }) async {
    final font = await PdfGoogleFonts.cairoRegular();
    final boldFont = await PdfGoogleFonts.cairoBold();
    
    final doc = pw.Document();

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: font, bold: boldFont),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.SizedBox(height: 10),
              // Header Title
              pw.Text(
                "BON DE VERSEMENT",
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 16,
                  decoration: pw.TextDecoration.underline,
                ),
              ),
              pw.SizedBox(height: 8),
              
              // Main Box
              pw.Container(
                width: 400,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.black, width: 1),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    // Top Section: Info + Signature
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(8),
                      child: pw.Row(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Expanded(
                            flex: 2,
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  "BV N°: $id",
                                  style: pw.TextStyle(
                                    fontWeight: pw.FontWeight.bold,
                                    fontSize: 12,
                                    decoration: pw.TextDecoration.underline,
                                  ),
                                ),
                                pw.SizedBox(height: 6),
                                _buildInfoRow("Nom :", name),
                                pw.SizedBox(height: 6),
                                _buildInfoRow("Date :", DateFormat('dd/MM/yyyy').format(date)),
                                pw.SizedBox(height: 6),
                                _buildInfoRow("Type :", typeLabel),
                              ],
                            ),
                          ),
                          pw.Expanded(
                            flex: 1,
                            child: pw.Align(
                              alignment: pw.Alignment.topRight,
                              child: pw.Text(
                                "Signature",
                                style: pw.TextStyle(
                                  fontSize: 8,
                                  color: PdfColors.grey600,
                                  fontStyle: pw.FontStyle.italic,
                                  decoration: pw.TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    
                    // Divider
                    pw.Container(
                      height: 1,
                      color: PdfColors.black,
                    ),
                    
                    // Bottom Section: Versement
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text("Versement :", style: pw.TextStyle(fontSize: 12)),
                          pw.Text(
                            _formatCurrency(amount),
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => doc.save(),
      name: 'Versement_$id.pdf',
    );
  }

  static pw.Widget _buildInfoRow(String label, String value) {
    return pw.Row(
      children: [
        pw.SizedBox(
          width: 45,
          child: pw.Text(label, style: const pw.TextStyle(fontSize: 12)),
        ),
        pw.SizedBox(width: 8),
        pw.Text(value, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12)),
      ],
    );
  }

  static String _formatCurrency(double amount) {
    return NumberFormat("#,##0.00", "fr_FR").format(amount);
  }
}
