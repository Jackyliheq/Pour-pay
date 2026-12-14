import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../models/transaction_model.dart';
import '../models/cashier_model.dart';
import '../providers/cart_provider.dart';
import '../providers/cashier_provider.dart';
import '../providers/transaction_provider.dart';
import 'receipt_success_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String _orderType = 'TAKEAWAY';
  final _customerController = TextEditingController();
  final _tableNumberController = TextEditingController();
  final _customerAgeController = TextEditingController();
  final _cashController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _customerController.dispose();
    _tableNumberController.dispose();
    _customerAgeController.dispose();
    _cashController.dispose();
    super.dispose();
  }

  int get _cashReceived =>
      int.tryParse(_cashController.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  int? get _customerAge {
    final value = _customerAgeController.text.trim();
    return value.isEmpty ? null : int.tryParse(value);
  }

  void _setCash(int amount) {
    _cashController.text = amount.toString();
    setState(() {});
  }

  Future<void> _confirmPayment(CartProvider cart) async {
    if (_isSaving) return;
    if (_cashReceived < cart.subtotal) return;
    final cashier = _validatedCashier();
    if (cashier == null) {
      return;
    }

    setState(() => _isSaving = true);
    final now = DateTime.now();
    final transaction = _newTransaction(cart, cashier, now);

    try {
      final id = await context.read<TransactionProvider>().saveTransaction(
        transaction,
      );
      final saved = TransactionModel(
        id: id,
        invoiceNo: transaction.invoiceNo,
        orderType: transaction.orderType,
        customerName: transaction.customerName,
        tableNumber: transaction.tableNumber,
        customerAge: transaction.customerAge,
        totalAmount: transaction.totalAmount,
        paymentMethod: transaction.paymentMethod,
        paymentStatus: transaction.paymentStatus,
        cashReceived: transaction.cashReceived,
        changeAmount: transaction.changeAmount,
        cashierId: transaction.cashierId,
        cashierName: transaction.cashierName,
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

  CashierModel? _validatedCashier() {
    final customerAgeText = _customerAgeController.text.trim();
    final customerAge = _customerAge;
    if (customerAgeText.isNotEmpty &&
        (customerAge == null || customerAge < 1 || customerAge > 120)) {
      _showCheckoutMessage('Umur pelanggan harus 1 sampai 120 tahun.');
      return null;
    }
    if (customerAge != null && _customerController.text.trim().isEmpty) {
      _showCheckoutMessage('Isi nama pelanggan untuk menyimpan umurnya.');
      return null;
    }
    final cashier = context.read<CashierProvider>().activeCashier;
    if (cashier == null) {
      _showCheckoutMessage('Pilih profil kasir sebelum membayar.');
    }
    return cashier;
  }

  TransactionModel _newTransaction(
    CartProvider cart,
    CashierModel cashier,
    DateTime now,
  ) {
    final age = _customerAge;
    return TransactionModel(
      invoiceNo: _newInvoice(now),
      orderType: _orderType,
      customerName: _customerController.text.trim(),
      tableNumber: _orderType == 'DINE_IN'
          ? _tableNumberController.text.trim()
          : '',
      customerAge: age,
      totalAmount: cart.subtotal,
      paymentMethod: 'CASH',
      paymentStatus: 'paid',
      cashReceived: _cashReceived,
      changeAmount: _cashReceived - cart.subtotal,
      cashierId: cashier.id,
      cashierName: cashier.name,
      syncStatus: 'LOCAL',
      createdAt: now.toIso8601String(),
      items: cart.items,
    );
  }

  String _newInvoice(DateTime now) {
    final date =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return 'PP-$date-${const Uuid().v4().substring(0, 8)}';
  }

  void _showCheckoutMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final cashValid = _cashReceived >= cart.subtotal;
    final change = _cashReceived - cart.subtotal;

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: cart.items.isEmpty
          ? const Center(child: Text('Keranjang kosong'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                SegmentedButton<String>(
                  segments: [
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
                    labelText: 'Nama Pelanggan (opsional)',
                  ),
                ),
                const SizedBox(height: 8),
                if (_orderType == 'DINE_IN') ...[
                  TextField(
                    key: const ValueKey('table-number-field'),
                    controller: _tableNumberController,
                    decoration: const InputDecoration(
                      labelText: 'No. Meja (opsional)',
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  key: const ValueKey('customer-age-field'),
                  controller: _customerAgeController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 3,
                  decoration: const InputDecoration(
                    labelText: 'Umur pelanggan (opsional)',
                    helperText: 'Isi hanya jika nama pelanggan di atas diisi.',
                    counterText: '',
                    suffixText: 'tahun',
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
                  'Pembayaran',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                const Chip(
                  avatar: Icon(Icons.payments_outlined),
                  label: Text('Tunai'),
                ),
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
                const SizedBox(height: 18),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isSaving || !cashValid
                        ? null
                        : () => _confirmPayment(cart),
                    child: _isSaving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.surfaceWhite,
                            ),
                          )
                        : const Text(
                            'Bayar',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}
