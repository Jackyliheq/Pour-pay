import 'cart_item_model.dart';

class TransactionModel {
  const TransactionModel({
    this.id,
    required this.invoiceNo,
    required this.orderType,
    this.customerName = '',
    required this.totalAmount,
    required this.paymentMethod,
    this.cashReceived = 0,
    this.changeAmount = 0,
    this.syncStatus = 'PENDING',
    required this.createdAt,
    this.items = const [],
  });

  final int? id;
  final String invoiceNo;
  final String orderType;
  final String customerName;
  final int totalAmount;
  final String paymentMethod;
  final int cashReceived;
  final int changeAmount;
  final String syncStatus;
  final String createdAt;
  final List<CartItemModel> items;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'invoice_no': invoiceNo,
      'order_type': orderType,
      'customer_name': customerName,
      'total_amount': totalAmount,
      'payment_method': paymentMethod,
      'cash_received': cashReceived,
      'change_amount': changeAmount,
      'sync_status': syncStatus,
      'created_at': createdAt,
    };
  }

  factory TransactionModel.fromMap(
    Map<String, Object?> map, {
    List<CartItemModel> items = const [],
  }) {
    return TransactionModel(
      id: map['id'] as int?,
      invoiceNo: map['invoice_no'] as String,
      orderType: map['order_type'] as String,
      customerName: map['customer_name'] as String? ?? '',
      totalAmount: map['total_amount'] as int,
      paymentMethod: map['payment_method'] as String,
      cashReceived: map['cash_received'] as int? ?? 0,
      changeAmount: map['change_amount'] as int? ?? 0,
      syncStatus: map['sync_status'] as String? ?? 'PENDING',
      createdAt: map['created_at'] as String,
      items: items,
    );
  }
}
