import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_colors.dart';
import '../models/product_model.dart';

class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.product,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  final ProductModel product;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (product.isAsset) {
      return Image.asset(
        product.imagePath,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => const _ImageFallback(),
      );
    }

    if (kIsWeb && product.imagePath.startsWith('data:image/')) {
      final separator = product.imagePath.indexOf(',');
      if (separator < 0) return const _ImageFallback();
      try {
        return Image.memory(
          base64Decode(product.imagePath.substring(separator + 1)),
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, _, _) => const _ImageFallback(),
        );
      } on FormatException {
        return const _ImageFallback();
      }
    }

    if (!kIsWeb) {
      return Image.file(
        File(product.imagePath),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => const _ImageFallback(),
      );
    }

    return const _ImageFallback();
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.backgroundCream,
      child: Center(
        child: Icon(
          Icons.local_cafe_outlined,
          color: AppColors.textMuted,
          size: 38,
        ),
      ),
    );
  }
}
