import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../models/transaction_model.dart';
import '../models/cashier_model.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/cashier_provider.dart';
import '../providers/transaction_provider.dart';
import '../providers/sync_provider.dart';
import '../widgets/qris_payment_dialog.dart';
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
    if (_paymentMethod == 'QRIS') {
      await _startQrisPayment(cart);
      return;
    }
    final syncProvider = context.read<SyncProvider>();
    if (_cashReceived < cart.subtotal) return;
    final cashier = _validatedCashier();
    if (cashier == null) {
      return;
    }

    setState(() => _isSaving = true);
    final now = DateTime.now();
    final transaction = _newTransaction(
      cart,
      cashier,
      now,
      paymentMethod: 'CASH',
    );

    try {
      final id = await context.read<TransactionProvider>().saveTransaction(
        transaction,
      );
      unawaited(syncProvider.syncPending());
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
        syncStatus: transaction.syncStatus,
        clientUuid: transaction.clientUuid,
        syncOperationId: transaction.syncOperationId,
        paymentId: transaction.paymentId,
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
    DateTime now, {
    required String paymentMethod,
    String paymentStatus = 'paid',
    String syncStatus = 'PENDING',
    String? paymentId,
    String? clientUuid,
    String? operationId,
  }) {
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
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      cashReceived: paymentMethod == 'CASH' ? _cashReceived : 0,
      changeAmount: paymentMethod == 'CASH' ? _cashReceived - cart.subtotal : 0,
      cashierId: cashier.id,
      cashierName: context.read<AuthProvider>().role == 'cashier'
          ? context.read<AuthProvider>().cashierName ?? cashier.name
          : cashier.name,
      syncStatus: syncStatus,
      clientUuid: clientUuid,
      syncOperationId: operationId,
      paymentId: paymentId,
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

  Future<void> _startQrisPayment(CartProvider cart) async {
    final auth = context.read<AuthProvider>();
    final transactionProvider = context.read<TransactionProvider>();
    if (!auth.backendEnabled || !auth.isAuthenticated) {
      _showCheckoutMessage(
        'Masuk ke akun backend untuk menggunakan QRIS Sandbox.',
      );
      return;
    }
    final cashier = _validatedCashier();
    if (cashier == null) return;

    final now = DateTime.now();
    final transaction = _newTransaction(
      cart,
      cashier,
      now,
      paymentMethod: 'QRIS',
      paymentStatus: 'pending',
      syncStatus: 'SYNCED',
      clientUuid: const Uuid().v4(),
      operationId: const Uuid().v4(),
    );
    final paymentPayload = {
      'operation_id': transaction.syncOperationId,
      'client_uuid': transaction.clientUuid,
      'invoice_no': transaction.invoiceNo,
      'order_type': transaction.orderType,
      'customer_name': transaction.customerName,
      'customer_age': transaction.customerAge,
      'table_number': transaction.tableNumber,
      'total_amount': transaction.totalAmount,
      'cashier_id': auth.role == 'cashier' ? auth.cashierId : null,
      'cashier_name': auth.role == 'owner' ? cashier.name : '',
      'created_at': now.toUtc().toIso8601String(),
      'items': transaction.items
          .map(
            (item) => {
              'product_id': null,
              'product_name': item.product.name,
              'variant_summary': item.variantSummary,
              'unit_price': item.price,
              'quantity': item.quantity,
            },
          )
          .toList(),
    };

    setState(() => _isSaving = true);
    String? paymentId;
    try {
      final response = await auth.api.post(
        '/payments/qris',
        body: paymentPayload,
      );
      final payment = response['payment']! as Map<String, Object?>;
      paymentId = payment['id']! as String;
      final pendingTransaction = _copyTransaction(
        transaction,
        paymentId: paymentId,
      );
      final localId = await transactionProvider.saveTransaction(
        pendingTransaction,
      );
      if (!mounted) return;
      final status = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => QrisPaymentDialog(
          paymentId: paymentId!,
          amount: transaction.totalAmount,
          api: auth.api,
        ),
      );
      if (status != null &&
          const {'paid', 'expired', 'failed', 'cancelled'}.contains(status)) {
        await transactionProvider.updateLocalPaymentStatus(localId, status);
      }
      if (status == 'paid' && mounted) {
        cart.clear();
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => ReceiptSuccessScreen(
              transaction: _copyTransaction(
                pendingTransaction,
                id: localId,
                paymentStatus: 'paid',
              ),
            ),
          ),
          (route) => route.isFirst,
        );
      } else if (mounted && status != null) {
        _showCheckoutMessage('Status QRIS: ${_paymentStatusLabel(status)}.');
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to start QRIS payment: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      if (paymentId != null) {
        try {
          await auth.api.post(
            '/payments/cancel?id=${Uri.encodeQueryComponent(paymentId)}',
          );
        } catch (cancelError) {
          debugPrint(
            'Could not cancel incomplete local QRIS payment: $cancelError',
          );
        }
      }
      if (mounted) {
        _showCheckoutMessage(
          'QRIS gagal disiapkan. Periksa koneksi dan coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  TransactionModel _copyTransaction(
    TransactionModel transaction, {
    int? id,
    String? paymentId,
    String? paymentStatus,
  }) {
    return TransactionModel(
      id: id ?? transaction.id,
      clientUuid: transaction.clientUuid,
      syncOperationId: transaction.syncOperationId,
      paymentId: paymentId ?? transaction.paymentId,
      invoiceNo: transaction.invoiceNo,
      orderType: transaction.orderType,
      customerName: transaction.customerName,
      tableNumber: transaction.tableNumber,
      customerAge: transaction.customerAge,
      totalAmount: transaction.totalAmount,
      paymentMethod: transaction.paymentMethod,
      paymentStatus: paymentStatus ?? transaction.paymentStatus,
      cashReceived: transaction.cashReceived,
      changeAmount: transaction.changeAmount,
      cashierId: transaction.cashierId,
      cashierName: transaction.cashierName,
      syncStatus: transaction.syncStatus,
      createdAt: transaction.createdAt,
      items: transaction.items,
    );
  }

  String _paymentStatusLabel(String status) {
    return switch (status) {
      'paid' => 'lunas',
      'expired' => 'kedaluwarsa',
      'failed' => 'gagal',
      'cancelled' => 'dibatalkan',
      _ => 'menunggu pembayaran',
    };
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final auth = context.watch<AuthProvider>();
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
                  'Metode Pembayaran',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'CASH',
                      label: Text('Cash'),
                      icon: Icon(Icons.payments_outlined),
                    ),
                    ButtonSegment(
                      value: 'QRIS',
                      label: Text('QRIS'),
                      icon: Icon(Icons.qr_code),
                      enabled: auth.backendEnabled && auth.isAuthenticated,
                      tooltip: auth.backendEnabled && auth.isAuthenticated
                          ? 'Midtrans Sandbox'
                          : 'Masuk ke backend untuk menggunakan QRIS Sandbox',
                    ),
                  ],
                  selected: {_paymentMethod},
                  onSelectionChanged: (selection) {
                    setState(() => _paymentMethod = selection.first);
                  },
                ),
                if (!auth.backendEnabled || !auth.isAuthenticated)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'QRIS Midtrans Sandbox tersedia setelah masuk ke backend.',
                    ),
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
                              _confirmPayment(cart);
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
                                ? 'Buat QRIS Sandbox'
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
