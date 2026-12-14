import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../models/transaction_model.dart';
import '../services/pdf_receipt_service.dart';

class ReceiptSuccessScreen extends StatelessWidget {
  const ReceiptSuccessScreen({super.key, required this.transaction});

  final TransactionModel transaction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              const Icon(
                Icons.check_circle,
                color: AppColors.accentTeal,
                size: 88,
              ),
              const SizedBox(height: 18),
              Text(
                'Pembayaran Berhasil',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 24),
              if (transaction.paymentMethod == 'CASH' &&
                  transaction.syncStatus != 'SYNCED')
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Transaksi tersimpan di perangkat dan akan disinkronkan saat online.',
                    textAlign: TextAlign.center,
                  ),
                ),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      _ReceiptRow(
                        label: 'Nomor Invoice',
                        value: transaction.invoiceNo,
                      ),
                      _ReceiptRow(
                        label: 'Total Bayar',
                        value: formatRupiah(transaction.totalAmount),
                      ),
                      _ReceiptRow(
                        label: 'Metode',
                        value: transaction.paymentMethod,
                      ),
                      if (transaction.customerName.isNotEmpty)
                        _ReceiptRow(
                          label: 'Pelanggan',
                          value: transaction.customerName,
                        ),
                      if (transaction.tableNumber.isNotEmpty)
                        _ReceiptRow(
                          label: 'No. Meja',
                          value: transaction.tableNumber,
                        ),
                      if (transaction.customerAge != null)
                        _ReceiptRow(
                          label: 'Umur pelanggan',
                          value: '${transaction.customerAge} tahun',
                        ),
                      if (transaction.cashierName.isNotEmpty)
                        _ReceiptRow(
                          label: 'Kasir',
                          value: transaction.cashierName,
                        ),
                      if (transaction.paymentMethod == 'CASH')
                        _ReceiptRow(
                          label: 'Kembalian',
                          value: formatRupiah(transaction.changeAmount),
                        ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentTeal,
                  ),
                  onPressed: () => PdfReceiptService.preview(transaction),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text(
                    'Lihat & Cetak Struk (PDF)',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).popUntil((route) => route.isFirst),
                  child: const Text(
                    'Transaksi Baru',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
