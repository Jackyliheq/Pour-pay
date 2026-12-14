import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/currency_formatter.dart';
import '../models/transaction_model.dart';

class PdfReceiptService {
  static Future<void> preview(TransactionModel transaction) {
    return Printing.layoutPdf(
      name: '${transaction.invoiceNo}.pdf',
      onLayout: (_) => buildReceipt(transaction),
    );
  }

  static Future<Uint8List> buildReceipt(TransactionModel transaction) async {
    final document = pw.Document();
    final createdAt = DateTime.tryParse(transaction.createdAt);
    final dateText = createdAt == null
        ? transaction.createdAt
        : DateFormat('dd MMM yyyy, HH:mm', 'id_ID').format(createdAt);

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(
          58 * PdfPageFormat.mm,
          200 * PdfPageFormat.mm,
          marginAll: 4 * PdfPageFormat.mm,
        ),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Text(
                  'PourPay',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Center(
                child: pw.Text(
                  'Coffee & Snack POS',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Text(transaction.invoiceNo),
              pw.Text(dateText),
              pw.Text(
                transaction.orderType == 'TAKEAWAY' ? 'Takeaway' : 'Dine-In',
              ),
              if (transaction.customerName.isNotEmpty)
                pw.Text('Pelanggan: ${transaction.customerName}'),
              if (transaction.tableNumber.isNotEmpty)
                pw.Text('Meja: ${transaction.tableNumber}'),
              if (transaction.customerAge != null)
                pw.Text('Umur pelanggan: ${transaction.customerAge} tahun'),
              if (transaction.cashierName.isNotEmpty)
                pw.Text('Kasir: ${transaction.cashierName}'),
              pw.Divider(),
              for (final item in transaction.items)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 6),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(
                        children: [
                          pw.Expanded(
                            child: pw.Text(
                              '${item.quantity}x ${item.product.name}',
                            ),
                          ),
                          pw.Text(formatRupiah(item.subtotal)),
                        ],
                      ),
                      if (item.variantSummary.isNotEmpty)
                        pw.Text(
                          item.variantSummary,
                          style: const pw.TextStyle(fontSize: 8),
                        ),
                    ],
                  ),
                ),
              pw.Divider(),
              pw.Row(
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      'Total',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                  ),
                  pw.Text(
                    formatRupiah(transaction.totalAmount),
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                ],
              ),
              pw.Text('Metode: ${transaction.paymentMethod}'),
              if (transaction.paymentMethod == 'CASH') ...[
                pw.Text('Tunai: ${formatRupiah(transaction.cashReceived)}'),
                pw.Text('Kembalian: ${formatRupiah(transaction.changeAmount)}'),
              ],
              pw.SizedBox(height: 14),
              pw.Center(child: pw.Text('Terima kasih')),
            ],
          );
        },
      ),
    );

    return document.save();
  }
}
