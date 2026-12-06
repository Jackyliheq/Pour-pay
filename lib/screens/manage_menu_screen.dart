import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../models/product_model.dart';
import '../providers/product_provider.dart';
import '../widgets/product_image.dart';
import 'product_form_screen.dart';

class ManageMenuScreen extends StatefulWidget {
  const ManageMenuScreen({super.key});

  @override
  State<ManageMenuScreen> createState() => _ManageMenuScreenState();
}

class _ManageMenuScreenState extends State<ManageMenuScreen> {
  final _searchController = TextEditingController();
  String _category = 'Semua';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete(
    BuildContext context,
    ProductModel product,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Menu'),
          content: Text('Yakin ingin menghapus menu "${product.name}"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await context.read<ProductProvider>().deleteProduct(product.id!);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Menu "${product.name}" dihapus')));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Menu gagal dihapus')));
    }
  }

  Future<void> _openProductForm({ProductModel? product}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProductFormScreen(product: product)),
    );
    if (saved != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          product == null
              ? 'Menu berhasil ditambahkan'
              : 'Menu berhasil diperbarui',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductProvider>();
    final products = provider.filteredProducts(
      search: _searchController.text,
      category: _category,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Menu')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: provider.hasLoaded ? _openProductForm : null,
        backgroundColor: AppColors.accentAmber,
        foregroundColor: AppColors.surfaceWhite,
        icon: const Icon(Icons.add),
        label: const Text(
          'Tambah Menu',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Cari menu...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final category in const {
                  'Semua': 'Semua',
                  'Kopi': 'Kopi',
                  'Makanan Ringan': 'Snacks',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(category.value),
                      selected: _category == category.key,
                      onSelected: (_) {
                        setState(() => _category = category.key);
                      },
                      showCheckmark: false,
                      selectedColor: AppColors.accentAmber.withValues(
                        alpha: 0.18,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (provider.errorMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Container(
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
                      onPressed: provider.loadProducts,
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            ),
          if (provider.isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: provider.isLoading && provider.products.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : products.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada menu',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                    itemCount: products.length,
                    itemBuilder: (context, index) {
                      final product = products[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: product.id == null || !provider.hasLoaded
                              ? null
                              : () => _openProductForm(product: product),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: SizedBox(
                                    width: 68,
                                    height: 68,
                                    child: ProductImage(product: product),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        product.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        formatRupiah(product.price),
                                        style: const TextStyle(
                                          color: AppColors.primaryEspresso,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        product.displayCategory,
                                        style: const TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Column(
                                  children: [
                                    Text(
                                      product.isAvailable
                                          ? 'Tersedia'
                                          : 'Habis',
                                      style: TextStyle(
                                        color: product.isAvailable
                                            ? AppColors.accentTeal
                                            : Colors.red.shade700,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Switch(
                                      value: product.isAvailable,
                                      onChanged:
                                          product.id == null ||
                                              !provider.hasLoaded
                                          ? null
                                          : (_) async {
                                              try {
                                                await provider
                                                    .toggleAvailability(
                                                      product,
                                                    );
                                                if (!context.mounted) return;
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      '${product.name} '
                                                      '${product.isAvailable ? 'ditandai habis' : 'ditandai tersedia'}',
                                                    ),
                                                  ),
                                                );
                                              } catch (_) {
                                                if (!context.mounted) return;
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                      const SnackBar(
                                                        content: Text(
                                                          'Status stok gagal diperbarui',
                                                        ),
                                                      ),
                                                    );
                                              }
                                            },
                                    ),
                                  ],
                                ),
                                IconButton(
                                  tooltip: 'Hapus menu',
                                  onPressed:
                                      product.id == null || !provider.hasLoaded
                                      ? null
                                      : () => _confirmDelete(context, product),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.red,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
