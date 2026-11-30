import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../models/transaction_model.dart';
import '../providers/cart_provider.dart';
import '../providers/transaction_provider.dart';
import 'receipt_success_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String _orderType = 'TAKEAWAY';
  String _paymentMethod = 'CASH';
  final _customerController = TextEditingController();
  final _cashController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _customerController.dispose();
    _cashController.dispose();
    super.dispose();
  }

  int get _cashReceived =>
      int.tryParse(_cashController.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  void _setCash(int amount) {
    _cashController.text = amount.toString();
    setState(() {});
  }

  Future<void> _confirmPayment(CartProvider cart) async {
    if (_isSaving) return;
    if (_paymentMethod == 'CASH' && _cashReceived < cart.subtotal) return;

    setState(() => _isSaving = true);
    final now = DateTime.now();
    final suffix = (now.millisecondsSinceEpoch % 10000).toString().padLeft(
      4,
      '0',
    );
    final invoice =
        'PP-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-$suffix';
    final change = _paymentMethod == 'CASH'
        ? (_cashReceived - cart.subtotal)
        : 0;
    final transaction = TransactionModel(
      invoiceNo: invoice,
      orderType: _orderType,
      customerName: _customerController.text.trim(),
      totalAmount: cart.subtotal,
      paymentMethod: _paymentMethod,
      cashReceived: _paymentMethod == 'CASH' ? _cashReceived : 0,
      changeAmount: change,
      createdAt: now.toIso8601String(),
      items: cart.items,
    );

    try {
      final id = await context.read<TransactionProvider>().saveTransaction(
        transaction,
      );
      final saved = TransactionModel(
        id: id,
        invoiceNo: transaction.invoiceNo,
        orderType: transaction.orderType,
        customerName: transaction.customerName,
        totalAmount: transaction.totalAmount,
        paymentMethod: transaction.paymentMethod,
        cashReceived: transaction.cashReceived,
        changeAmount: transaction.changeAmount,
        syncStatus: transaction.syncStatus,
        createdAt: transaction.createdAt,
        items: transaction.items,
      );
      if (!mounted) return;
      cart.clear();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => ReceiptSuccessScreen(transaction: saved),
        ),
        (route) => route.isFirst,
      );
    } catch (error, stackTrace) {
      debugPrint('Failed to save transaction: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transaksi gagal disimpan. Silakan coba lagi.'),
        ),
      );
    }
  }

  Future<void> _showQris(CartProvider cart) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Pembayaran QRIS'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 180,
                height: 180,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.backgroundCream,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.textMuted.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.qr_code_2,
                  size: 120,
                  color: AppColors.primaryEspresso,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                formatRupiah(cart.subtotal),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Kembali'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentTeal,
              ),
              onPressed: _isSaving
                  ? null
                  : () {
                      Navigator.of(dialogContext).pop();
                      _confirmPayment(cart);
                    },
              child: const Text('Konfirmasi Pembayaran QRIS Diterima'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final cashValid = _cashReceived >= cart.subtotal;
    final change = _paymentMethod == 'CASH' ? _cashReceived - cart.subtotal : 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: cart.items.isEmpty
          ? const Center(child: Text('Keranjang kosong'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'TAKEAWAY',
                      label: Text('Takeaway'),
                      icon: Icon(Icons.shopping_bag_outlined),
                    ),
                    ButtonSegment(
                      value: 'DINE_IN',
                      label: Text('Dine-In'),
                      icon: Icon(Icons.restaurant_outlined),
                    ),
                  ],
                  selected: {_orderType},
                  onSelectionChanged: (selection) {
                    setState(() => _orderType = selection.first);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _customerController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Pelanggan / No. Meja',
                    hintText: 'Opsional',
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pesanan',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 10),
                        for (final item in cart.items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.product.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (item.variantSummary.isNotEmpty)
                                        Text(
                                          item.variantSummary,
                                          style: const TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      Text(
                                        '${formatRupiah(item.price)} / item',
                                        style: const TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      onPressed: () => cart.decrement(item),
                                      icon: const Icon(Icons.remove),
                                      tooltip: 'Kurangi',
                                    ),
                                    Text('${item.quantity}'),
                                    IconButton(
                                      onPressed: () => cart.increment(item),
                                      icon: const Icon(Icons.add),
                                      tooltip: 'Tambah',
                                    ),
                                  ],
                                ),
                                SizedBox(
                                  width: 82,
                                  child: Text(
                                    formatRupiah(item.subtotal),
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const Divider(),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Total',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              formatRupiah(cart.subtotal),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Metode Pembayaran',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'CASH',
                      label: Text('Cash'),
                      icon: Icon(Icons.payments_outlined),
                    ),
                    ButtonSegment(
                      value: 'QRIS',
                      label: Text('QRIS'),
                      icon: Icon(Icons.qr_code),
                    ),
                  ],
                  selected: {_paymentMethod},
                  onSelectionChanged: (selection) {
                    setState(() => _paymentMethod = selection.first);
                  },
                ),
                if (_paymentMethod == 'CASH') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _cashController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Uang diterima',
                      prefixText: 'Rp ',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () => _setCash(cart.subtotal),
                        child: const Text('Uang Pas'),
                      ),
                      for (final amount in [20000, 50000, 100000])
                        OutlinedButton(
                          onPressed: () => _setCash(amount),
                          child: Text(formatRupiah(amount)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceWhite,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Expanded(child: Text('Kembalian')),
                        Text(
                          cashValid
                              ? formatRupiah(change)
                              : 'Nominal belum cukup',
                          style: TextStyle(
                            color: cashValid
                                ? AppColors.accentTeal
                                : Colors.red.shade700,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isSaving
                        ? null
                        : () {
                            if (_paymentMethod == 'QRIS') {
                              _showQris(cart);
                            } else if (cashValid) {
                              _confirmPayment(cart);
                            }
                          },
                    child: _isSaving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.surfaceWhite,
                            ),
                          )
                        : Text(
                            _paymentMethod == 'QRIS'
                                ? 'Konfirmasi Pembayaran QRIS'
                                : 'Bayar',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}
