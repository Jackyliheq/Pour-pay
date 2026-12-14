import 'cart_item_model.dart';

class TransactionModel {
  const TransactionModel({
    this.id,
    this.clientUuid,
    this.syncOperationId,
    this.paymentId,
    required this.invoiceNo,
    required this.orderType,
    this.customerName = '',
    this.tableNumber = '',
    this.customerAge,
    required this.totalAmount,
    required this.paymentMethod,
    this.paymentStatus = 'paid',
    this.cashReceived = 0,
    this.changeAmount = 0,
    this.cashierId,
    this.cashierName = '',
    this.syncStatus = 'PENDING',
    required this.createdAt,
    this.items = const [],
  });

  final int? id;
  final String? clientUuid;
  final String? syncOperationId;
  final String? paymentId;
  final String invoiceNo;
  final String orderType;
  final String customerName;
  final String tableNumber;
  final int? customerAge;
  final int totalAmount;
  final String paymentMethod;
  final String paymentStatus;
  final int cashReceived;
  final int changeAmount;
  final int? cashierId;
  final String cashierName;
  final String syncStatus;
  final String createdAt;
  final List<CartItemModel> items;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'client_uuid': clientUuid,
      'sync_operation_id': syncOperationId,
      'payment_id': paymentId,
      'invoice_no': invoiceNo,
      'order_type': orderType,
      'customer_name': customerName,
      'table_number': tableNumber,
      'customer_age': customerAge,
      'total_amount': totalAmount,
      'payment_method': paymentMethod,
      'payment_status': paymentStatus,
      'cash_received': cashReceived,
      'change_amount': changeAmount,
      'cashier_id': cashierId,
      'cashier_name': cashierName,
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
      clientUuid: map['client_uuid'] as String?,
      syncOperationId: map['sync_operation_id'] as String?,
      paymentId: map['payment_id'] as String?,
      invoiceNo: map['invoice_no'] as String,
      orderType: map['order_type'] as String,
      customerName: map['customer_name'] as String? ?? '',
      tableNumber: map['table_number'] as String? ?? '',
      customerAge: map['customer_age'] as int?,
      totalAmount: map['total_amount'] as int,
      paymentMethod: map['payment_method'] as String,
      paymentStatus: map['payment_status'] as String? ?? 'paid',
      cashReceived: map['cash_received'] as int? ?? 0,
      changeAmount: map['change_amount'] as int? ?? 0,
      cashierId: map['cashier_id'] as int?,
      cashierName: map['cashier_name'] as String? ?? '',
      syncStatus: map['sync_status'] as String? ?? 'PENDING',
      createdAt: map['created_at'] as String,
      items: items,
    );
  }
}
