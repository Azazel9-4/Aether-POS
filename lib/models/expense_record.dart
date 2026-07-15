import 'package:isar/isar.dart';

part 'expense_record.g.dart';

@collection
class IsarBusinessExpense {
  Id id = Isar.autoIncrement;
  @Index()
  String? tenantId; // <-- ADDED FOR MULTI-TENANCY
  String uid = '';
  String category = '';
  String subcategory = '';
  String description = '';
  double amount = 0.0;
  DateTime date = DateTime.now();
  String? notes;
  bool isSynced = false; // ✅ ADD THIS

}

@collection
class IsarProcurement {
  Id id = Isar.autoIncrement;

  String? tenantId; // <-- ADDED FOR MULTI-TENANCY
  String uid = '';
  String itemName = '';
  String supplier = '';
  int quantity = 1;
  double unitCost = 0.0;
  DateTime date = DateTime.now();
  String? notes;
  bool isSynced = false;

}

@embedded
class IsarPayrollComponent {
  String label = '';
  double amount = 0.0;
  bool isDeduction = true;
}

@collection
class IsarPayroll {
  Id id = Isar.autoIncrement;

  String? tenantId; // <-- ADDED FOR MULTI-TENANCY
  String uid = '';
  String employeeName = '';
  String position = '';
  double baseSalary = 0.0;
  List<IsarPayrollComponent> components =[];
  DateTime periodStart = DateTime.now();
  DateTime periodEnd = DateTime.now();
  bool isSynced = false; // ✅ ADD THIS

}