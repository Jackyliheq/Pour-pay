import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../core/currency_formatter.dart';
import '../providers/cart_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/cashier_provider.dart';
import '../providers/product_provider.dart';
import '../providers/sync_provider.dart';
import '../widgets/cashier_profile_switcher.dart';
import '../widgets/account_menu.dart';
import '../widgets/coffee_variant_sheet.dart';
import '../widgets/product_card.dart';
import 'checkout_screen.dart';

class CashierScreen extends StatefulWidget {
  const CashierScreen({super.key});

  @override
  State<CashierScreen> createState() => _CashierScreenState();
}

class _CashierScreenState extends State<CashierScreen> {
  final _searchController = TextEditingController();
  String _category = 'Semua';
  String? _recentlyAddedProductName;
  Timer? _addToCartNoticeTimer;

  @override
  void dispose() {
    _searchController.dispose();
    _addToCartNoticeTimer?.cancel();
    super.dispose();
  }

  void _showAddedToCart(String productName) {
    _addToCartNoticeTimer?.cancel();
    setState(() => _recentlyAddedProductName = productName);
    _addToCartNoticeTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _recentlyAddedProductName = null);
      _addToCartNoticeTimer = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final productProvider = context.watch<ProductProvider>();
    final cart = context.watch<CartProvider>();
    final activeCashier = context.watch<CashierProvider>().activeCashier;
    final auth = context.watch<AuthProvider>();
    final sync = context.watch<SyncProvider>();
    final products = productProvider.filteredProducts(
      search: _searchController.text,
      category: _category,
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('PourPay'),
            Text(
              activeCashier == null
                  ? 'Coffee & Snack POS'
                  : 'Coffee & Snack POS • Kasir: ${auth.role == 'cashier' ? auth.cashierName ?? activeCashier.name : activeCashier.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        toolbarHeight: 68,
        actions: const [
          AccountMenu(),
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(child: CashierProfileSwitcher()),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Stack(
          children: [
            Column(
              children: [
                if (sync.isSyncing) const LinearProgressIndicator(minHeight: 2),
                if (sync.errorMessage.isNotEmpty)
                  MaterialBanner(
                    content: Text(sync.errorMessage),
                    actions: [
                      TextButton(
                        onPressed: sync.isSyncing ? null : sync.syncPending,
                        child: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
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
                            selectedColor: AppColors.accentAmber.withValues(
                              alpha: 0.18,
                            ),
                            labelStyle: TextStyle(
                              color: _category == category
                                  ? AppColors.primaryEspresso
                                  : AppColors.textMuted,
                              fontWeight: _category == category
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            side: BorderSide(
                              color: _category == category
                                  ? AppColors.accentAmber
                                  : AppColors.textMuted.withValues(alpha: 0.25),
                            ),
                            showCheckmark: false,
                          ),
                        ),
                    ],
                  ),
                ),
                if (productProvider.errorMessage.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _LoadErrorBanner(
                      message: productProvider.errorMessage,
                      onRetry: productProvider.loadProducts,
                    ),
                  ),
                const SizedBox(height: 4),
                Expanded(
                  child:
                      productProvider.isLoading &&
                          productProvider.products.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : products.isEmpty
                      ? const _EmptyState()
                      : GridView.builder(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            8,
                            16,
                            cart.items.isEmpty
                                ? 16
                                : _recentlyAddedProductName == null
                                ? 104
                                : 160,
                          ),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                childAspectRatio: 0.72,
                              ),
                          itemCount: products.length,
                          itemBuilder: (context, index) {
                            final product = products[index];
                            return ProductCard(
                              product: product,
                              onTap: () {
                                if (product.hasVariants) {
                                  CoffeeVariantSheet.show(
                                    context,
                                    product,
                                    onAdded: _showAddedToCart,
                                  );
                                } else {
                                  cart.addProduct(product);
                                  _showAddedToCart(product.name);
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
            if (cart.items.isNotEmpty)
              Positioned(
                left: 12,
                right: 12,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryEspresso,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0, 0.15),
                                      end: Offset.zero,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                            child: _recentlyAddedProductName == null
                                ? const SizedBox(
                                    key: ValueKey('cart-notice-hidden'),
                                  )
                                : _AddedToCartNotice(
                                    key: ValueKey(_recentlyAddedProductName),
                                    productName: _recentlyAddedProductName!,
                                  ),
                          ),
                        ),
                        if (_recentlyAddedProductName != null)
                          const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${cart.itemCount} item',
                                    style: const TextStyle(
                                      color: AppColors.surfaceWhite,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    formatRupiah(cart.subtotal),
                                    style: const TextStyle(
                                      color: AppColors.surfaceWhite,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ElevatedButton(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const CheckoutScreen(),
                                  ),
                                );
                              },
                              child: const Text(
                                'Lihat Pesanan →',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AddedToCartNotice extends StatelessWidget {
  const _AddedToCartNotice({super.key, required this.productName});

  final String productName;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surfaceWhite.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: AppColors.accentTeal,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$productName ditambahkan',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.surfaceWhite,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off, size: 40, color: AppColors.textMuted),
          SizedBox(height: 10),
          Text(
            'Menu tidak ditemukan',
            style: TextStyle(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _LoadErrorBanner extends StatelessWidget {
  const _LoadErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: Colors.red.shade800, fontSize: 12),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Coba Lagi')),
        ],
      ),
    );
  }
}
