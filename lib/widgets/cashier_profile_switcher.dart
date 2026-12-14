import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../providers/cart_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/cashier_provider.dart';

class CashierProfileSwitcher extends StatelessWidget {
  const CashierProfileSwitcher({super.key});

  static const _addCashierAction = 'add_cashier';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CashierProvider>();
    final auth = context.watch<AuthProvider>();
    if (auth.role == 'cashier') {
      return Tooltip(
        message: 'Kasir masuk: ${auth.cashierName ?? auth.email}',
        child: Chip(
          avatar: const Icon(Icons.person_outline, size: 18),
          label: Text(
            auth.cashierName ?? 'Kasir',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    final hasOpenOrder = context.watch<CartProvider>().items.isNotEmpty;
    final activeName = provider.activeCashier?.name ?? 'Pilih kasir';
    final enabled = !provider.isLoading && !hasOpenOrder;

    return PopupMenuButton<String>(
      key: const Key('cashier-profile-switcher'),
      enabled: enabled,
      tooltip: hasOpenOrder
          ? 'Selesaikan atau kosongkan pesanan sebelum mengganti kasir'
          : 'Kasir aktif: $activeName. Ketuk untuk mengganti profil.',
      onSelected: (value) => _handleSelection(context, value),
      itemBuilder: (context) => [
        for (final cashier in provider.cashiers)
          PopupMenuItem(
            value: cashier.id.toString(),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    cashier.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (cashier.id == provider.activeCashier?.id)
                  const Icon(
                    Icons.check,
                    color: AppColors.accentTeal,
                    size: 18,
                  ),
              ],
            ),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _addCashierAction,
          child: Row(
            children: [
              Icon(Icons.person_add_alt_1, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tambah profil kasir',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
      icon: const CircleAvatar(
        radius: 18,
        backgroundColor: AppColors.backgroundCream,
        child: Icon(
          Icons.person_outline,
          color: AppColors.primaryEspresso,
          size: 21,
        ),
      ),
    );
  }

  Future<void> _handleSelection(BuildContext context, String value) async {
    final cart = context.read<CartProvider>();
    if (cart.items.isNotEmpty) {
      _showMessage(
        context,
        'Selesaikan atau kosongkan pesanan sebelum mengganti kasir.',
      );
      return;
    }

    final provider = context.read<CashierProvider>();
    try {
      if (value == _addCashierAction) {
        final name = await _askForCashierName(context);
        if (name == null || !context.mounted) return;
        await provider.addCashier(name);
      } else {
        final id = int.tryParse(value);
        if (id == null) return;
        await provider.selectCashier(id);
      }
    } on FormatException catch (error) {
      if (context.mounted) _showMessage(context, error.message);
    } catch (error, stackTrace) {
      debugPrint('Failed to switch cashier profile: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      if (context.mounted) {
        _showMessage(context, 'Profil kasir gagal diperbarui. Coba lagi.');
      }
    }
  }

  Future<String?> _askForCashierName(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (_) => const _AddCashierDialog(),
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }
}

class _AddCashierDialog extends StatefulWidget {
  const _AddCashierDialog();

  @override
  State<_AddCashierDialog> createState() => _AddCashierDialogState();
}

class _AddCashierDialogState extends State<_AddCashierDialog> {
  final _nameController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah profil kasir'),
      content: TextField(
        controller: _nameController,
        autofocus: true,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) {
          if (_errorText != null) {
            setState(() => _errorText = null);
          }
        },
        decoration: InputDecoration(
          labelText: 'Nama kasir',
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            final value = _nameController.text.trim();
            if (value.isEmpty) {
              setState(() => _errorText = 'Nama kasir wajib diisi.');
              return;
            }
            Navigator.of(context).pop(value);
          },
          child: const Text('Simpan & gunakan'),
        ),
      ],
    );
  }
}
