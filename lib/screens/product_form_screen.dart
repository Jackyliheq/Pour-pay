import 'dart:async';

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/app_colors.dart';
import '../models/product_model.dart';
import '../providers/product_provider.dart';
import '../providers/sync_provider.dart';
import '../widgets/product_image.dart';

class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({super.key, this.product});

  final ProductModel? product;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  String _category = 'Kopi';
  String _imagePath = 'assets/images/kopi_susu_aren.jpg';
  bool _isAsset = true;
  bool _hasVariants = true;
  bool _isAvailable = true;
  bool _isSaving = false;

  static const _assetImages = [
    'assets/images/kopi_susu_aren.jpg',
    'assets/images/caffe_latte.jpg',
    'assets/images/iced_americano.jpg',
    'assets/images/cappuccino.jpg',
    'assets/images/croissant.jpg',
    'assets/images/kentang_goreng.jpg',
  ];

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    if (product != null) {
      _nameController.text = product.name;
      _priceController.text = product.price.toString();
      _category = product.category;
      _imagePath = product.imagePath;
      _isAsset = product.isAsset;
      _hasVariants = product.hasVariants;
      _isAvailable = product.isAvailable;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  Future<void> _pickFromGallery() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (file == null) return;
      final mimeType = file.mimeType?.startsWith('image/') == true
          ? file.mimeType!
          : 'image/jpeg';
      final imagePath = kIsWeb
          ? 'data:$mimeType;base64,'
                '${base64Encode(await file.readAsBytes())}'
          : file.path;
      setState(() {
        _imagePath = imagePath;
        _isAsset = false;
      });
    } catch (error, stackTrace) {
      debugPrint('Failed to pick product image: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Foto tidak dapat dibuka.')));
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final product = ProductModel(
      id: widget.product?.id,
      clientUuid: widget.product?.clientUuid,
      name: _nameController.text.trim(),
      category: _category,
      price: int.parse(_priceController.text),
      imagePath: _imagePath,
      isAsset: _isAsset,
      hasVariants: _hasVariants,
      isAvailable: _isAvailable,
      createdAt: widget.product?.createdAt,
      deletedAt: widget.product?.deletedAt,
    );

    try {
      final provider = context.read<ProductProvider>();
      final syncProvider = context.read<SyncProvider>();
      if (widget.product == null) {
        await provider.addProduct(product);
      } else {
        await provider.updateProduct(product);
      }
      unawaited(syncProvider.syncPending());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error, stackTrace) {
      debugPrint('Failed to save product form: $error');
      debugPrintStack(stackTrace: stackTrace, maxFrames: 12);
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Menu gagal disimpan.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.product != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Edit Menu' : 'Tambah Menu')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            TextFormField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Nama Menu'),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Nama menu wajib diisi';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: const [
                DropdownMenuItem(value: 'Kopi', child: Text('Kopi')),
                DropdownMenuItem(
                  value: 'Makanan Ringan',
                  child: Text('Makanan Ringan'),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() {
                  _category = value;
                  _hasVariants = value == 'Kopi';
                });
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _priceController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Harga Jual',
                prefixText: 'Rp ',
              ),
              validator: (value) {
                final price = int.tryParse(value ?? '');
                if (price == null || price <= 0) {
                  return 'Masukkan harga yang valid';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Kustomisasi Varian'),
              subtitle: const Text('Hot/Iced, ukuran, gula, dan add-on'),
              value: _hasVariants,
              onChanged: (value) => setState(() => _hasVariants = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tersedia'),
              subtitle: Text(_isAvailable ? 'Stok tersedia' : 'Stok habis'),
              value: _isAvailable,
              onChanged: (value) => setState(() => _isAvailable = value),
            ),
            const SizedBox(height: 8),
            Text(
              'Gambar Menu',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 86,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final image in _assetImages)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _imagePath = image;
                          _isAsset = true;
                        }),
                        child: Container(
                          width: 86,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _isAsset && _imagePath == image
                                  ? AppColors.accentAmber
                                  : AppColors.textMuted.withValues(alpha: 0.25),
                              width: _isAsset && _imagePath == image ? 3 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.asset(image, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickFromGallery,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Pilih dari Galeri'),
            ),
            if (!_isAsset)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ProductImage(
                    product: ProductModel(
                      name: _nameController.text,
                      category: _category,
                      price: int.tryParse(_priceController.text) ?? 0,
                      imagePath: _imagePath,
                      isAsset: false,
                    ),
                    height: 150,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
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
                        isEdit ? 'Simpan Perubahan' : 'Tambah Menu',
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
