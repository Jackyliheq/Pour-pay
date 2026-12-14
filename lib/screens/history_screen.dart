import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../providers/transaction_provider.dart';
import '../services/pdf_receipt_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _searchController = TextEditingController();
  bool _todayOnly = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<TransactionProvider>().loadTransactions();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TransactionProvider>();
    final todayPrefix = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final normalizedSearch = _searchController.text.trim().toLowerCase();
    final visibleTransactions = provider.transactions.where((transaction) {
      final matchesDate =
          !_todayOnly || transaction.createdAt.startsWith(todayPrefix);
      final matchesSearch =
          normalizedSearch.isEmpty ||
          transaction.invoiceNo.toLowerCase().contains(normalizedSearch) ||
          transaction.customerName.toLowerCase().contains(normalizedSearch) ||
          transaction.tableNumber.toLowerCase().contains(normalizedSearch);
      return matchesDate && matchesSearch;
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat')),
      body:
          provider.isLoading &&
              provider.transactions.isEmpty &&
              provider.errorMessage.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _SummaryCard(
                  title: 'Total Omzet Hari Ini',
                  amount: provider.todayRevenue,
                  background: AppColors.primaryEspresso,
                  foreground: AppColors.surfaceWhite,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        title: 'Total Tunai',
                        amount: provider.todayCash,
                        background: AppColors.accentAmber,
                        foreground: AppColors.surfaceWhite,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SummaryCard(
                        title: 'Total QRIS',
                        amount: provider.todayQris,
                        background: AppColors.accentTeal,
                        foreground: AppColors.surfaceWhite,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (provider.errorMessage.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            provider.errorMessage,
                            style: TextStyle(
                              color: Colors.red.shade800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: provider.loadTransactions,
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Cari invoice, pelanggan, atau meja...',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Hari Ini'),
                      selected: _todayOnly,
                      onSelected: (_) => setState(() => _todayOnly = true),
                      selectedColor: AppColors.accentAmber.withValues(
                        alpha: 0.18,
                      ),
                      showCheckmark: false,
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Semua Transaksi'),
                      selected: !_todayOnly,
                      onSelected: (_) => setState(() => _todayOnly = false),
                      selectedColor: AppColors.accentAmber.withValues(
                        alpha: 0.18,
                      ),
                      showCheckmark: false,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (visibleTransactions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        'Tidak ada transaksi yang cocok',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    ),
                  )
                else
                  for (final transaction in visibleTransactions)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        title: Text(
                          transaction.invoiceNo,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(
                          [
                            _formatTime(transaction.createdAt),
                            if (transaction.customerName.isNotEmpty)
                              'Pelanggan: ${transaction.customerName}',
                            if (transaction.tableNumber.isNotEmpty)
                              'Meja: ${transaction.tableNumber}',
                            if (transaction.cashierName.isNotEmpty)
                              'Kasir: ${transaction.cashierName}',
                          ].join(' • '),
                        ),
                        trailing: SizedBox(
                          width: 112,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            (transaction.paymentMethod == 'QRIS'
                                                    ? AppColors.accentTeal
                                                    : AppColors.accentAmber)
                                                .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        transaction.paymentStatus == 'paid'
                                            ? transaction.paymentMethod
                                            : '${transaction.paymentMethod} • ${_paymentStatus(transaction.paymentStatus)}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color:
                                              transaction.paymentMethod ==
                                                  'QRIS'
                                              ? AppColors.accentTeal
                                              : AppColors.accentAmber,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      formatRupiah(transaction.totalAmount),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Cetak ulang PDF',
                                onPressed: transaction.paymentStatus == 'paid'
                                    ? () async {
                                        try {
                                          await PdfReceiptService.preview(
                                            transaction,
                                          );
                                        } catch (error, stackTrace) {
                                          debugPrint(
                                            'Failed to preview receipt PDF: $error',
                                          );
                                          debugPrintStack(
                                            stackTrace: stackTrace,
                                            maxFrames: 12,
                                          );
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Struk PDF gagal dibuka. Coba lagi.',
                                                  ),
                                                ),
                                              );
                                        }
                                      }
                                    : null,
                                icon: const Icon(
                                  Icons.picture_as_pdf_outlined,
                                  color: AppColors.accentTeal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
    );
  }

  String _formatTime(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return iso;
    return DateFormat('HH:mm').format(date);
  }

  String _paymentStatus(String status) {
    return switch (status) {
      'pending' => 'Menunggu',
      'expired' => 'Kedaluwarsa',
      'cancelled' => 'Dibatalkan',
      'failed' => 'Gagal',
      _ => status,
    };
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.amount,
    required this.background,
    required this.foreground,
  });

  final String title;
  final int amount;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 92),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: foreground,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            formatRupiah(amount),
            style: TextStyle(
              color: foreground,
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
