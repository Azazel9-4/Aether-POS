import 'package:isar/isar.dart';

part 'transaction_record.g.dart';

@embedded
class IsarSaleItem {
  String productName = '';
  int qty = 0;
  double price = 0.0;
  double subtotal = 0.0;
}

@collection
class IsarTransaction {
  Id id = Isar.autoIncrement;
  @Index()
  String? tenantId; // <-- ADDED FOR MULTI-TENANCY  


  String uid = ''; // maps to your TransactionRecord.id string
  DateTime timestamp = DateTime.now();
  List<IsarSaleItem> items = [];
  double totalAmount = 0.0;
  double cashReceived = 0.0;
  double change = 0.0;
  bool isSynced = false; // ✅ ADD HERE

}