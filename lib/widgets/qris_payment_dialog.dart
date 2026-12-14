import 'dart:async';

import 'package:flutter/material.dart';

import '../core/currency_formatter.dart';
import '../services/pourpay_api_client.dart';

class QrisPaymentDialog extends StatefulWidget {
  const QrisPaymentDialog({
    required this.paymentId,
    required this.amount,
    required this.api,
    super.key,
  });

  final String paymentId;
  final int amount;
  final PourPayApiClient api;

  @override
  State<QrisPaymentDialog> createState() => _QrisPaymentDialogState();
}

class _QrisPaymentDialogState extends State<QrisPaymentDialog> {
  Timer? _pollTimer;
  bool _isChecking = false;
  bool _isCancelling = false;
  String _status = 'pending';
  String _error = '';

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _checkStatus(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkStatus());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkStatus() async {
    if (_isChecking || !mounted) return;
    setState(() {
      _isChecking = true;
      _error = '';
    });
    try {
      final response = await widget.api.get('/payments/${widget.paymentId}');
      final payment = response['payment']! as Map<String, Object?>;
      final status = payment['status']! as String;
      if (!mounted) return;
      setState(() => _status = status);
      if (status != 'pending') {
        _pollTimer?.cancel();
        Navigator.of(context).pop(status);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Status pembayaran belum dapat diperiksa.');
      }
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _cancel() async {
    if (_isCancelling) return;
    setState(() {
      _isCancelling = true;
      _error = '';
    });
    try {
      await widget.api.post(
        '/payments/cancel?id=${Uri.encodeQueryComponent(widget.paymentId)}',
      );
      await _checkStatus();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Pembayaran tidak dapat dibatalkan saat ini.');
      }
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final qrUri = Uri.parse(
      '${widget.api.baseUrl}/api/v1/payments/qr?id=${Uri.encodeQueryComponent(widget.paymentId)}',
    );
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('Bayar dengan QRIS'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 220,
                height: 220,
                child: Image.network(
                  qrUri.toString(),
                  semanticLabel: 'Kode QRIS untuk pembayaran',
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Center(
                    child: Text(
                      'QR belum tersedia. Status akan diperiksa kembali.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                formatRupiah(widget.amount),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(switch (_status) {
                'paid' => 'Pembayaran berhasil.',
                'expired' => 'Kode QR telah kedaluwarsa.',
                'failed' => 'Pembayaran gagal.',
                'cancelled' => 'Pembayaran dibatalkan.',
                _ =>
                  'Menunggu pembayaran. Halaman ini memeriksa status otomatis.',
              }, textAlign: TextAlign.center),
              if (_isChecking) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
              ],
              if (_error.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _error,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isCancelling ? null : _checkStatus,
            child: const Text('Periksa status'),
          ),
          FilledButton.tonal(
            onPressed: _isCancelling || _status != 'pending' ? null : _cancel,
            child: _isCancelling
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Batalkan'),
          ),
        ],
      ),
    );
  }
}
