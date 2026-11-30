import '../models/product_model.dart';

const List<ProductModel> seedProducts = [
  ProductModel(
    name: 'Kopi Susu Gula Aren',
    category: 'Kopi',
    price: 18000,
    imagePath: 'assets/images/kopi_susu_aren.jpg',
  ),
  ProductModel(
    name: 'Caffe Latte',
    category: 'Kopi',
    price: 22000,
    imagePath: 'assets/images/caffe_latte.jpg',
  ),
  ProductModel(
    name: 'Americano',
    category: 'Kopi',
    price: 16000,
    imagePath: 'assets/images/iced_americano.jpg',
  ),
  ProductModel(
    name: 'Cappuccino',
    category: 'Kopi',
    price: 22000,
    imagePath: 'assets/images/cappuccino.jpg',
  ),
  ProductModel(
    name: 'Butter Croissant',
    category: 'Makanan Ringan',
    price: 25000,
    imagePath: 'assets/images/croissant.jpg',
    hasVariants: false,
  ),
  ProductModel(
    name: 'Kentang Goreng',
    category: 'Makanan Ringan',
    price: 18000,
    imagePath: 'assets/images/kentang_goreng.jpg',
    hasVariants: false,
  ),
];
