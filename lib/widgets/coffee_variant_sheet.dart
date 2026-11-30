import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../models/product_model.dart';
import '../providers/cart_provider.dart';

class CoffeeVariantSheet extends StatefulWidget {
  const CoffeeVariantSheet({super.key, required this.product});

  final ProductModel product;

  static Future<void> show(BuildContext context, ProductModel product) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => CoffeeVariantSheet(product: product),
    );
  }

  @override
  State<CoffeeVariantSheet> createState() => _CoffeeVariantSheetState();
}

class _CoffeeVariantSheetState extends State<CoffeeVariantSheet> {
  String temperature = 'Iced';
  String size = 'Regular';
  String sugar = 'Normal Sugar';
  bool extraEspresso = false;
  bool oatMilk = false;

  int get finalPrice {
    var price = widget.product.price;
    if (size == 'Large') price += 5000;
    if (extraEspresso) price += 6000;
    if (oatMilk) price += 8000;
    return price;
  }

  String get summary {
    final options = <String>[temperature, size, sugar];
    if (extraEspresso) options.add('Extra Espresso Shot');
    if (oatMilk) options.add('Oat Milk');
    return options.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: 20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.textMuted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.product.name,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 18),
            _OptionGroup(
              title: 'Suhu',
              children: [
                _ChoiceChip(
                  label: 'Iced',
                  selected: temperature == 'Iced',
                  onSelected: () => setState(() => temperature = 'Iced'),
                ),
                _ChoiceChip(
                  label: 'Hot',
                  selected: temperature == 'Hot',
                  onSelected: () => setState(() => temperature = 'Hot'),
                ),
              ],
            ),
            _OptionGroup(
              title: 'Ukuran',
              children: [
                _ChoiceChip(
                  label: 'Regular (+Rp 0)',
                  selected: size == 'Regular',
                  onSelected: () => setState(() => size = 'Regular'),
                ),
                _ChoiceChip(
                  label: 'Large (+Rp 5.000)',
                  selected: size == 'Large',
                  onSelected: () => setState(() => size = 'Large'),
                ),
              ],
            ),
            _OptionGroup(
              title: 'Kadar Gula',
              children: [
                _ChoiceChip(
                  label: 'Normal Sugar',
                  selected: sugar == 'Normal Sugar',
                  onSelected: () => setState(() => sugar = 'Normal Sugar'),
                ),
                _ChoiceChip(
                  label: 'Less Sugar',
                  selected: sugar == 'Less Sugar',
                  onSelected: () => setState(() => sugar = 'Less Sugar'),
                ),
                _ChoiceChip(
                  label: 'No Sugar',
                  selected: sugar == 'No Sugar',
                  onSelected: () => setState(() => sugar = 'No Sugar'),
                ),
              ],
            ),
            _OptionGroup(
              title: 'Add-On',
              children: [
                FilterChip(
                  label: const Text('Extra Espresso Shot (+Rp 6.000)'),
                  selected: extraEspresso,
                  onSelected: (value) {
                    setState(() => extraEspresso = value);
                  },
                ),
                FilterChip(
                  label: const Text('Oat Milk (+Rp 8.000)'),
                  selected: oatMilk,
                  onSelected: (value) {
                    setState(() => oatMilk = value);
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: () {
                  context.read<CartProvider>().addProduct(
                    widget.product,
                    variantSummary: summary,
                    unitPrice: finalPrice,
                  );
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${widget.product.name} ditambahkan'),
                    ),
                  );
                },
                child: Text(
                  'Tambah ke Pesanan • ${formatRupiah(finalPrice)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionGroup extends StatelessWidget {
  const _OptionGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.primaryEspresso,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: children),
        ],
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
      selectedColor: AppColors.accentAmber.withValues(alpha: 0.18),
      labelStyle: TextStyle(
        color: selected ? AppColors.primaryEspresso : AppColors.textMuted,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      side: BorderSide(
        color: selected
            ? AppColors.accentAmber
            : AppColors.textMuted.withValues(alpha: 0.25),
      ),
      showCheckmark: false,
    );
  }
}
