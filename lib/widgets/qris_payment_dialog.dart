import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';

class QrisPaymentResult {
  const QrisPaymentResult({required this.orderId});

  final String orderId;
}

class QrisPaymentDialog extends StatefulWidget {
  const QrisPaymentDialog({
    super.key,
    required this.amount,
    required this.orderId,
  });

  final int amount;
  final String orderId;

  @override
  State<QrisPaymentDialog> createState() => _QrisPaymentDialogState();
}

class _QrisPaymentDialogState extends State<QrisPaymentDialog> {
  static const _stageDelay = Duration(milliseconds: 260);
  static const _webhookDelay = Duration(milliseconds: 450);

  String _status = 'creating';
  int _activeStage = 1;
  bool _isBusy = true;

  @override
  void initState() {
    super.initState();
    _createQr();
  }

  Future<void> _createQr() async {
    setState(() {
      _status = 'creating';
      _activeStage = 1;
      _isBusy = true;
    });

    for (var stage = 1; stage <= 3; stage++) {
      if (!mounted) return;
      setState(() => _activeStage = stage);
      await Future<void>.delayed(_stageDelay);
    }

    if (!mounted) return;
    setState(() {
      _status = 'waiting';
      _activeStage = 4;
      _isBusy = false;
    });
  }

  Future<void> _simulatePayment({required bool paid}) async {
    if (_isBusy || _status != 'waiting') return;

    setState(() {
      _status = 'webhook';
      _activeStage = 5;
      _isBusy = true;
    });
    await Future<void>.delayed(_webhookDelay);
    if (!mounted) return;

    if (paid) {
      Navigator.of(context).pop(QrisPaymentResult(orderId: widget.orderId));
      return;
    }

    setState(() {
      _status = 'expired';
      _isBusy = false;
    });
  }

  String get _statusMessage => switch (_status) {
    'creating' => 'Mensimulasikan permintaan QRIS ke backend dan sandbox.',
    'waiting' => 'QR simulasi siap. Pilih hasil pembayaran di bawah; kode ini tidak bisa dipindai.',
    'webhook' => 'Mensimulasikan notifikasi status dari gateway ke backend.',
    'expired' => 'Simulasi kedaluwarsa. Tidak ada transaksi yang disimpan.',
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isBusy || _status == 'creating',
      child: Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Simulasi Pembayaran QRIS',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup simulasi',
                      onPressed: _isBusy && _status != 'creating'
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.accentAmber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.accentAmber.withValues(alpha: 0.35),
                    ),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: AppColors.accentAmber,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Mode demo lokal. Tidak terhubung ke Midtrans/Xendit; '
                          'pembayaran sukses simulasi akan dicatat sebagai '
                          'transaksi QRIS lokal.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentAmber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        color: AppColors.accentAmber,
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Provider: Midtrans Sandbox',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DetailRow(label: 'Invoice', value: widget.orderId),
                        const SizedBox(height: 8),
                        _DetailRow(
                          label: 'Total tagihan',
                          value: formatRupiah(widget.amount),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var stage = 1; stage <= 5; stage++)
                              _StageChip(
                                number: stage,
                                label: switch (stage) {
                                  1 => 'Kasir',
                                  2 => 'Backend',
                                  3 => 'Gateway',
                                  4 => 'Scan',
                                  _ => 'Webhook',
                                },
                                active: stage == _activeStage,
                                complete: stage < _activeStage,
                                failed: _status == 'expired' && stage == 5,
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: _buildPaymentState(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _statusMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (_status == 'waiting') ...[
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _isBusy
                          ? null
                          : () => _simulatePayment(paid: true),
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Simulasikan pembayaran berhasil'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _isBusy
                        ? null
                        : () => _simulatePayment(paid: false),
                    child: const Text('Simulasikan QRIS kedaluwarsa'),
                  ),
                ] else if (_status == 'expired') ...[
                  SizedBox(
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: _isBusy ? null : _createQr,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Buat simulasi QRIS baru'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Kembali ke checkout'),
                  ),
                ] else if (_status == 'creating' || _status == 'webhook')
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentState() {
    if (_status == 'expired') {
      return const Column(
        key: ValueKey('expired'),
        children: [
          Icon(Icons.timer_off_outlined, color: Colors.red, size: 52),
          SizedBox(height: 8),
          Text(
            'QRIS Simulasi Kedaluwarsa',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      );
    }
    if (_status == 'webhook') {
      return const Column(
        key: ValueKey('webhook'),
        children: [
          Icon(Icons.sync, color: AppColors.accentTeal, size: 52),
          SizedBox(height: 8),
          Text(
            'Menunggu callback simulasi',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      );
    }
    if (_status == 'creating') {
      return const Column(
        key: ValueKey('creating'),
        children: [
          Icon(Icons.swap_horiz, color: AppColors.accentAmber, size: 52),
          SizedBox(height: 8),
          Text(
            'Menghubungkan alur simulasi',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      );
    }

    return Column(
      key: const ValueKey('waiting'),
      children: [
        Container(
          width: 144,
          height: 144,
          decoration: BoxDecoration(
            color: AppColors.backgroundCream,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.textMuted.withValues(alpha: 0.25),
            ),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code_2, size: 76, color: AppColors.primaryEspresso),
              Text(
                'DEMO • BUKAN QR',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          formatRupiah(widget.amount),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
        Text(
          'Midtrans Sandbox',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textMuted),
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _StageChip extends StatelessWidget {
  const _StageChip({
    required this.number,
    required this.label,
    required this.active,
    required this.complete,
    required this.failed,
  });

  final int number;
  final String label;
  final bool active;
  final bool complete;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final color = failed
        ? Colors.red
        : complete
        ? AppColors.accentTeal
        : active
        ? AppColors.accentAmber
        : AppColors.textMuted;

    return Semantics(
      label: 'Tahap $number: $label${active ? ', aktif' : ''}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(
            alpha: active || complete || failed ? 0.12 : 0.06,
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: color.withValues(alpha: active ? 0.65 : 0.2),
          ),
        ),
        child: Text(
          '$number. $label',
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
