import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../models/product_model.dart';
import '../providers/product_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/sync_provider.dart';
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

  Future<void> _confirmArchive(
    BuildContext context,
    ProductModel product,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Arsipkan Menu'),
          content: Text(
            'Menu "${product.name}" tidak akan dijual, tetapi riwayat transaksinya tetap disimpan.',
          ),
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
              child: const Text('Arsipkan'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final syncProvider = context.read<SyncProvider>();
      await context.read<ProductProvider>().archiveProduct(product);
      unawaited(syncProvider.syncPending());
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Menu "${product.name}" diarsipkan')),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Menu gagal diarsipkan')));
    }
  }

  Future<void> _restoreProduct(
    BuildContext context,
    ProductModel product,
  ) async {
    try {
      final syncProvider = context.read<SyncProvider>();
      await context.read<ProductProvider>().restoreProduct(product);
      unawaited(syncProvider.syncPending());
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Menu "${product.name}" dipulihkan')),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Menu gagal dipulihkan')));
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
    final auth = context.watch<AuthProvider>();
    final canManage =
        !auth.backendEnabled || !auth.isAuthenticated || auth.role == 'owner';
    final sync = context.watch<SyncProvider>();
    final products = provider.filteredProducts(
      search: _searchController.text,
      category: _category,
      includeArchived: true,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Menu')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: provider.hasLoaded && canManage ? _openProductForm : null,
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
          if (auth.backendEnabled &&
              auth.isAuthenticated &&
              auth.role == 'owner')
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: OutlinedButton.icon(
                onPressed: sync.isSyncing
                    ? null
                    : () => _confirmMenuUpload(context, provider),
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Kirim menu perangkat ini ke server'),
              ),
            ),
          if (auth.backendEnabled &&
              auth.isAuthenticated &&
              auth.role == 'cashier')
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text('Menu hanya dapat diubah oleh owner.'),
            ),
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
                for (final category in const [
                  'Semua',
                  'Kopi',
                  'Makanan Ringan',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(category),
                      selected: _category == category,
                      onSelected: (_) {
                        setState(() => _category = category);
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
          if (sync.errorMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                sync.errorMessage,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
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
                          onTap:
                              product.id == null ||
                                  !provider.hasLoaded ||
                                  !canManage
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
                                        product.category,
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
                                    if (product.deletedAt != null)
                                      const Text(
                                        'Diarsipkan',
                                        style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      )
                                    else ...[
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
                                                !provider.hasLoaded ||
                                                !canManage
                                            ? null
                                            : (_) async {
                                                try {
                                                  final syncProvider = context
                                                      .read<SyncProvider>();
                                                  await provider
                                                      .toggleAvailability(
                                                        product,
                                                      );
                                                  unawaited(
                                                    syncProvider.syncPending(),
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
                                  ],
                                ),
                                IconButton(
                                  tooltip: product.deletedAt == null
                                      ? 'Arsipkan menu'
                                      : 'Pulihkan menu',
                                  onPressed:
                                      product.id == null ||
                                          !provider.hasLoaded ||
                                          !canManage
                                      ? null
                                      : () => product.deletedAt == null
                                            ? _confirmArchive(context, product)
                                            : _restoreProduct(context, product),
                                  icon: Icon(
                                    product.deletedAt == null
                                        ? Icons.archive_outlined
                                        : Icons.unarchive_outlined,
                                    color: product.deletedAt == null
                                        ? Colors.red
                                        : AppColors.accentTeal,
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

  Future<void> _confirmMenuUpload(
    BuildContext context,
    ProductProvider provider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Kirim menu ke server?'),
        content: Text(
          '${provider.products.length} menu dari database lokal akan digabungkan ke server. Data lokal tidak dihapus. Gambar khusus perangkat ini tidak ikut diunggah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Kirim menu'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await context.read<SyncProvider>().uploadLocalMenu();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Menu belum tersinkron: $error')));
    }
  }
}
