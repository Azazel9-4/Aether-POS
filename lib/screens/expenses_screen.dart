import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'dart:math';

import 'package:isar/isar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/expense_record.dart';

// ─────────────────────────────────────────────────────────────
//  MODELS
// ─────────────────────────────────────────────────────────────

class BusinessExpense {
  final String id;
  final String category; // Utility, Rent, Supplies, Other
  final String subcategory; // Electricity, Water, Internet, etc.
  final String description;
  final double amount;
  final DateTime date;
  final String? notes;

  BusinessExpense({
    required this.id,
    required this.category,
    required this.subcategory,
    required this.description,
    required this.amount,
    required this.date,
    this.notes,
  });
}

class ProcurementEntry {
  final String id;
  final String itemName;
  final String supplier;
  final int quantity;
  final double unitCost;
  final DateTime date;
  final String? notes;

  double get totalCost => quantity * unitCost;

  ProcurementEntry({
    required this.id,
    required this.itemName,
    required this.supplier,
    required this.quantity,
    required this.unitCost,
    required this.date,
    this.notes,
  });
}

class PayrollComponent {
  final String id;
  final String label;
  final double amount;
  final bool isDeduction; // false = addition (bonus, overtime), true = deduction (SSS, PhilHealth, cash advance)

  PayrollComponent({
    required this.id,
    required this.label,
    required this.amount,
    required this.isDeduction,
  });
}

class PayrollEntry {
  final String id;
  final String employeeName;
  final String position;
  final double baseSalary;
  final List<PayrollComponent> components;
  final DateTime periodStart;
  final DateTime periodEnd;

  double get totalDeductions =>
      components.where((c) => c.isDeduction).fold(0.0, (s, c) => s + c.amount);

  double get totalAdditions =>
      components.where((c) => !c.isDeduction).fold(0.0, (s, c) => s + c.amount);

  double get netPay => baseSalary + totalAdditions - totalDeductions;

  PayrollEntry({
    required this.id,
    required this.employeeName,
    required this.position,
    required this.baseSalary,
    required this.components,
    required this.periodStart,
    required this.periodEnd,
  });
}

// ─────────────────────────────────────────────────────────────
//  EVENTS & STATE
// ─────────────────────────────────────────────────────────────

abstract class ExpensesEvent {}

class LoadExpenses extends ExpensesEvent {}

class AddBusinessExpense extends ExpensesEvent {
  final BusinessExpense expense;
  AddBusinessExpense(this.expense);
}

class AddProcurement extends ExpensesEvent {
  final ProcurementEntry entry;
  AddProcurement(this.entry);
}

class AddPayroll extends ExpensesEvent {
  final PayrollEntry entry;
  AddPayroll(this.entry);
}

class ExpensesState {
  final List<BusinessExpense> businessExpenses;
  final List<ProcurementEntry> procurements;
  final List<PayrollEntry> payrolls;

  ExpensesState({
    this.businessExpenses = const [],
    this.procurements = const [],
    this.payrolls = const [],
  });

  ExpensesState copyWith({
    List<BusinessExpense>? businessExpenses,
    List<ProcurementEntry>? procurements,
    List<PayrollEntry>? payrolls,
  }) =>
      ExpensesState(
        businessExpenses: businessExpenses ?? this.businessExpenses,
        procurements: procurements ?? this.procurements,
        payrolls: payrolls ?? this.payrolls,
      );

  double get totalBusinessExpenses =>
      businessExpenses.fold(0.0, (s, e) => s + e.amount);

  double get totalProcurement =>
      procurements.fold(0.0, (s, e) => s + e.totalCost);

  double get totalPayroll =>
      payrolls.fold(0.0, (s, e) => s + e.netPay);

  double get grandTotal => totalBusinessExpenses + totalProcurement + totalPayroll;
}

class ExpensesBloc extends Bloc<ExpensesEvent, ExpensesState> {
  final Isar _isar;
  final String tenantId;

  ExpensesBloc(this._isar, {required this.tenantId}) : super(ExpensesState()) {
    on<LoadExpenses>(_onLoad);
    on<AddBusinessExpense>(_onAddBiz);
    on<AddProcurement>(_onAddProc);
    on<AddPayroll>(_onAddPayroll);
  }

// NEW
Future<void> _onLoad(LoadExpenses event, Emitter<ExpensesState> emit) async {
  // 1. Pull from Supabase → seed Isar
  try {
    final bizRows = await Supabase.instance.client
        .from('tenant_expenses')
        .select()
        .eq('tenant_id', tenantId);
    await _isar.writeTxn(() async {
      for (final row in bizRows) {
        final exists = await _isar.isarBusinessExpenses
            .filter().uidEqualTo(row['uid']).findFirst();
        if (exists == null) {
          await _isar.isarBusinessExpenses.put(IsarBusinessExpense()
            ..uid = row['uid'] ?? ''
            ..tenantId = tenantId
            ..category = row['category'] ?? ''
            ..subcategory = row['subcategory'] ?? ''
            ..description = row['description'] ?? ''
            ..amount = (row['amount'] as num).toDouble()
            ..date = DateTime.parse(row['date'])
            ..notes = row['notes']);
        }
      }
    });
  } catch (err) {
    debugPrint('⚠️ Expenses Supabase fetch failed: $err');
  }

  try {
    final procRows = await Supabase.instance.client
        .from('tenant_procurement')
        .select()
        .eq('tenant_id', tenantId);
    await _isar.writeTxn(() async {
      for (final row in procRows) {
        final exists = await _isar.isarProcurements
            .filter().uidEqualTo(row['uid']).findFirst();
        if (exists == null) {
          await _isar.isarProcurements.put(IsarProcurement()
            ..uid = row['uid'] ?? ''
            ..tenantId = tenantId
            ..itemName = row['item_name'] ?? ''
            ..supplier = row['supplier'] ?? ''
            ..quantity = (row['quantity'] as num).toInt()
            ..unitCost = (row['unit_cost'] as num).toDouble()
            ..date = DateTime.parse(row['date'])
            ..notes = row['notes']);
        }
      }
    });
  } catch (err) {
    debugPrint('⚠️ Procurement Supabase fetch failed: $err');
  }

  try {
    final payRows = await Supabase.instance.client
        .from('tenant_payroll')
        .select()
        .eq('tenant_id', tenantId);
    await _isar.writeTxn(() async {
      for (final row in payRows) {
        final exists = await _isar.isarPayrolls
            .filter().uidEqualTo(row['uid']).findFirst();
        if (exists == null) {
          await _isar.isarPayrolls.put(IsarPayroll()
            ..uid = row['uid'] ?? ''
            ..tenantId = tenantId
            ..employeeName = row['employee_name'] ?? ''
            ..position = row['position'] ?? ''
            ..baseSalary = (row['base_salary'] as num).toDouble()
            ..periodStart = DateTime.parse(row['period_start'])
            ..periodEnd = DateTime.parse(row['period_end'])
            ..components = ((row['components'] ?? []) as List)
                .map((c) => IsarPayrollComponent()
                  ..label = c['label'] ?? ''
                  ..amount = (c['amount'] as num).toDouble()
                  ..isDeduction = c['is_deduction'] ?? true)
                .toList());
        }
      }
    });
  } catch (err) {
    debugPrint('⚠️ Payroll Supabase fetch failed: $err');
  }

    // ✅ FLUSH: push dirty business expenses
  final dirtyBiz = await _isar.isarBusinessExpenses
      .filter().tenantIdEqualTo(tenantId).isSyncedEqualTo(false).findAll();
  for (final item in dirtyBiz) {
    try {
      await Supabase.instance.client.from('tenant_expenses').insert({
        'tenant_id': tenantId, 'uid': item.uid,
        'category': item.category, 'subcategory': item.subcategory,
        'description': item.description, 'amount': item.amount,
        'date': item.date.toIso8601String(), 'notes': item.notes,
      });
      await _isar.writeTxn(() async {
        final fresh = await _isar.isarBusinessExpenses.get(item.id);
        if (fresh != null) { fresh.isSynced = true; await _isar.isarBusinessExpenses.put(fresh); }
      });
    } catch (e) { debugPrint('⚠️ Biz expense retry failed: $e'); }
  }

  // ✅ FLUSH: push dirty procurement
  final dirtyProc = await _isar.isarProcurements
      .filter().tenantIdEqualTo(tenantId).isSyncedEqualTo(false).findAll();
  for (final item in dirtyProc) {
    try {
      await Supabase.instance.client.from('tenant_procurement').insert({
        'tenant_id': tenantId, 'uid': item.uid,
        'item_name': item.itemName, 'supplier': item.supplier,
        'quantity': item.quantity, 'unit_cost': item.unitCost,
        'date': item.date.toIso8601String(), 'notes': item.notes,
      });
      await _isar.writeTxn(() async {
        final fresh = await _isar.isarProcurements.get(item.id);
        if (fresh != null) { fresh.isSynced = true; await _isar.isarProcurements.put(fresh); }
      });
    } catch (e) { debugPrint('⚠️ Procurement retry failed: $e'); }
  }

  // ✅ FLUSH: push dirty payroll
  final dirtyPay = await _isar.isarPayrolls
      .filter().tenantIdEqualTo(tenantId).isSyncedEqualTo(false).findAll();
  for (final item in dirtyPay) {
    try {
      await Supabase.instance.client.from('tenant_payroll').insert({
        'tenant_id': tenantId, 'uid': item.uid,
        'employee_name': item.employeeName, 'position': item.position,
        'base_salary': item.baseSalary,
        'period_start': item.periodStart.toIso8601String(),
        'period_end': item.periodEnd.toIso8601String(),
        'components': item.components.map((c) => {
          'label': c.label, 'amount': c.amount, 'is_deduction': c.isDeduction,
        }).toList(),
      });
      await _isar.writeTxn(() async {
        final fresh = await _isar.isarPayrolls.get(item.id);
        if (fresh != null) { fresh.isSynced = true; await _isar.isarPayrolls.put(fresh); }
      });
    } catch (e) { debugPrint('⚠️ Payroll retry failed: $e'); }
  }

  // 2. Read from Isar (now populated)
  final bizList = await _isar.isarBusinessExpenses
      .filter().tenantIdEqualTo(tenantId).findAll();
  final procList = await _isar.isarProcurements
      .filter().tenantIdEqualTo(tenantId).findAll();
  final payList = await _isar.isarPayrolls
      .filter().tenantIdEqualTo(tenantId).findAll();

  emit(ExpensesState(
    businessExpenses: bizList.map((e) => BusinessExpense(
      id: e.uid, category: e.category, subcategory: e.subcategory,
      description: e.description, amount: e.amount, date: e.date, notes: e.notes,
    )).toList(),
    procurements: procList.map((e) => ProcurementEntry(
      id: e.uid, itemName: e.itemName, supplier: e.supplier,
      quantity: e.quantity, unitCost: e.unitCost, date: e.date, notes: e.notes,
    )).toList(),
    payrolls: payList.map((e) => PayrollEntry(
      id: e.uid, employeeName: e.employeeName, position: e.position,
      baseSalary: e.baseSalary,
      components: e.components.map((c) => PayrollComponent(
        id: _uid(), label: c.label, amount: c.amount, isDeduction: c.isDeduction,
      )).toList(),
      periodStart: e.periodStart, periodEnd: e.periodEnd,
    )).toList(),
  ));
}

Future<void> _onAddBiz(AddBusinessExpense event, Emitter<ExpensesState> emit) async {
  final e = event.expense;
  final record = IsarBusinessExpense()
    ..uid = e.id
    ..tenantId = tenantId
    ..category = e.category
    ..subcategory = e.subcategory
    ..description = e.description
    ..amount = e.amount
    ..date = e.date
    ..notes = e.notes
    ..isSynced = false; // ✅ ADD THIS


  await _isar.writeTxn(() async => await _isar.isarBusinessExpenses.put(record));

  try {
    await Supabase.instance.client.from('tenant_expenses').insert({
      'tenant_id': tenantId,
      'uid': e.id,
      'category': e.category,
      'subcategory': e.subcategory,
      'description': e.description,
      'amount': e.amount,
      'date': e.date.toIso8601String(),
      'notes': e.notes,
    });
    // ✅ ADD THIS BLOCK
    await _isar.writeTxn(() async {
      final fresh = await _isar.isarBusinessExpenses.get(record.id);
      if (fresh != null) {
        fresh.isSynced = true;
        await _isar.isarBusinessExpenses.put(fresh);
      }
    });

  } catch (e) {
    debugPrint('❌ Expense sync failed: $e');
    // isSynced stays false → flush on next _onLoad
  }

  emit(state.copyWith(businessExpenses: [...state.businessExpenses, event.expense]));
}


Future<void> _onAddProc(AddProcurement event, Emitter<ExpensesState> emit) async {
  final e = event.entry;
  final record = IsarProcurement()
    ..uid = e.id
    ..tenantId = tenantId
    ..itemName = e.itemName
    ..supplier = e.supplier
    ..quantity = e.quantity
    ..unitCost = e.unitCost
    ..date = e.date
    ..notes = e.notes
    ..isSynced = false; // ✅ ADD THIS


  await _isar.writeTxn(() async => await _isar.isarProcurements.put(record));

  try {
    await Supabase.instance.client.from('tenant_procurement').insert({
      'tenant_id': tenantId,
      'uid': e.id,
      'item_name': e.itemName,
      'supplier': e.supplier,
      'quantity': e.quantity,
      'unit_cost': e.unitCost,
      'date': e.date.toIso8601String(),
      'notes': e.notes,
    });
    // ✅ ADD THIS BLOCK
    await _isar.writeTxn(() async {
      final fresh = await _isar.isarProcurements.get(record.id);
      if (fresh != null) {
        fresh.isSynced = true;
        await _isar.isarProcurements.put(fresh);
      }
    });
  } catch (e) {
    debugPrint('❌ Procurement sync failed: $e');
  }

  emit(state.copyWith(procurements: [...state.procurements, event.entry]));
}

Future<void> _onAddPayroll(AddPayroll event, Emitter<ExpensesState> emit) async {
  final e = event.entry;
  final record = IsarPayroll()
    ..uid = e.id
    ..tenantId = tenantId
    ..employeeName = e.employeeName
    ..position = e.position
    ..baseSalary = e.baseSalary
    ..components = e.components.map((c) => IsarPayrollComponent()
      ..label = c.label
      ..amount = c.amount
      ..isDeduction = c.isDeduction).toList()
    ..periodStart = e.periodStart
    ..periodEnd = e.periodEnd
    ..isSynced = false; // ✅ ADD THIS


  await _isar.writeTxn(() async => await _isar.isarPayrolls.put(record));

  try {
    await Supabase.instance.client.from('tenant_payroll').insert({
      'tenant_id': tenantId,
      'uid': e.id,
      'employee_name': e.employeeName,
      'position': e.position,
      'base_salary': e.baseSalary,
      'period_start': e.periodStart.toIso8601String(),
      'period_end': e.periodEnd.toIso8601String(),
      'components': e.components.map((c) => {
        'label': c.label,
        'amount': c.amount,
        'is_deduction': c.isDeduction,
      }).toList(),
    });
    // ✅ ADD THIS BLOCK
    await _isar.writeTxn(() async {
      final fresh = await _isar.isarPayrolls.get(record.id);
      if (fresh != null) {
        fresh.isSynced = true;
        await _isar.isarPayrolls.put(fresh);
      }
    });
  } catch (e) {
    debugPrint('❌ Payroll sync failed: $e');
  }

  emit(state.copyWith(payrolls: [...state.payrolls, event.entry]));
}
}

// ─────────────────────────────────────────────────────────────
//  HELPERS
// ─────────────────────────────────────────────────────────────

final _fmt = NumberFormat('#,##0.00');
final _dateFmt = DateFormat('MMM dd, yyyy');

String _peso(double v) => '₱${_fmt.format(v)}';

String _uid() => DateTime.now().millisecondsSinceEpoch.toString() +
    Random().nextInt(9999).toString();

// ─────────────────────────────────────────────────────────────
//  CATEGORY CONFIG
// ─────────────────────────────────────────────────────────────

const Map<String, Map<String, dynamic>> _bizCategories = {
  'Utility': {
    'icon': Icons.bolt_outlined,
    'color': Color(0xFFF59E0B),
    'subcategories': ['Electricity', 'Water', 'Internet', 'Gas', 'Other'],
  },
  'Rent': {
    'icon': Icons.store_outlined,
    'color': Color(0xFF8B5CF6),
    'subcategories': ['Monthly Rent', 'Security Deposit', 'Maintenance', 'Other'],
  },
  'Supplies': {
    'icon': Icons.inventory_2_outlined,
    'color': Color(0xFF10B981),
    'subcategories': ['Office Supplies', 'Cleaning', 'Packaging', 'Equipment', 'Other'],
  },
  'Other': {
    'icon': Icons.more_horiz,
    'color': Color(0xFF6B7280),
    'subcategories': ['Miscellaneous'],
  },
};

// ─────────────────────────────────────────────────────────────
//  MAIN SCREEN
// ─────────────────────────────────────────────────────────────

class ExpensesScreen extends StatelessWidget {
  const ExpensesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _ExpensesView();
  }
}

class _ExpensesView extends StatefulWidget {
  const _ExpensesView();

  @override
  State<_ExpensesView> createState() => _ExpensesViewState();
}

class _ExpensesViewState extends State<_ExpensesView>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
    _tab.addListener(() => setState(() {}));
    context.read<ExpensesBloc>().add(LoadExpenses());

  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

@override
Widget build(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  final tt = Theme.of(context).textTheme;

  return BlocBuilder<ExpensesBloc, ExpensesState>(
    builder: (context, state) {
      return Scaffold(
        backgroundColor: cs.surface,
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverAppBar(
              expandedHeight: 240,
              pinned: true,
              backgroundColor: cs.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              automaticallyImplyLeading: false,
              title: Text(
                'Expenses',
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.pin,
                background: _SummaryHeader(state: state),
              ),
              // ← NO bottom: here anymore
            ),
            SliverPersistentHeader(
              pinned: true,
              delegate: _TabBarDelegate(controller: _tab),
            ),
          ],
          body: TabBarView(
            controller: _tab,
            children: [
              _BusinessExpensesTab(expenses: state.businessExpenses),
              _ProcurementTab(entries: state.procurements),
              _PayrollTab(entries: state.payrolls),
            ],
          ),
        ),
        floatingActionButton: _buildFAB(context),
      );
    },
  );
}

  Widget _buildFAB(BuildContext context) {
    //final cs = Theme.of(context).colorScheme;
    final labels = ['Business Expense', 'Procurement', 'Payroll'];
    final icons = [Icons.receipt_long, Icons.local_shipping_outlined, Icons.badge_outlined];
    final actions = [
      () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            backgroundColor: Colors.transparent,
            builder: (_) => BlocProvider.value(
              value: context.read<ExpensesBloc>(),
              child: const _AddBusinessExpenseSheet(),
            ),
          ),
      () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            backgroundColor: Colors.transparent,
            builder: (_) => BlocProvider.value(
              value: context.read<ExpensesBloc>(),
              child: const _AddProcurementSheet(),
            ),
          ),
      () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            backgroundColor: Colors.transparent,
            builder: (_) => BlocProvider.value(
              value: context.read<ExpensesBloc>(),
              child: const _AddPayrollSheet(),
            ),
          ),
    ];

    return FloatingActionButton.extended(
      onPressed: actions[_tab.index],
      icon: Icon(icons[_tab.index]),
      label: Text('Add ${labels[_tab.index]}'),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  SUMMARY HEADER
// ─────────────────────────────────────────────────────────────

class _SummaryHeader extends StatelessWidget {
  final ExpensesState state;
  const _SummaryHeader({required this.state});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      color: cs.surface,
      padding: const EdgeInsets.fromLTRB(20, 80, 20, 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _peso(state.grandTotal),
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
                letterSpacing: -1,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Total outflow this period',
            style: TextStyle(color: cs.outline, fontSize: 13),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SummaryChip(
                  label: 'Expenses',
                  amount: state.totalBusinessExpenses,
                  color: const Color(0xFFF59E0B),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryChip(
                  label: 'Procurement',
                  amount: state.totalProcurement,
                  color: const Color(0xFF10B981),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SummaryChip(
                  label: 'Payroll',
                  amount: state.totalPayroll,
                  color: const Color(0xFF8B5CF6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;

  const _SummaryChip({
    required this.label,
    required this.amount,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: color,
              letterSpacing: 0.4,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            _peso(amount),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  TAB BAR
// ─────────────────────────────────────────────────────────────

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabController controller;
  const _TabBarDelegate({required this.controller});

  @override
  double get minExtent => 60;
  @override
  double get maxExtent => 60;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      alignment: Alignment.topCenter,
      child: _TabBar(controller: controller),
    );
  }

  @override
  bool shouldRebuild(_TabBarDelegate oldDelegate) =>
      oldDelegate.controller != controller;
}

class _TabBar extends StatelessWidget {
  final TabController controller;
  const _TabBar({required this.controller});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      height: 44,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TabBar(
        controller: controller,
        indicator: BoxDecoration(
          color: cs.primary,
          borderRadius: BorderRadius.circular(10),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: cs.onPrimary,
        unselectedLabelColor: cs.onSurfaceVariant,
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        tabs: const [
          Tab(text: 'Business'),
          Tab(text: 'Procurement'),
          Tab(text: 'Payroll'),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  TAB 1 — BUSINESS EXPENSES
// ─────────────────────────────────────────────────────────────

class _BusinessExpensesTab extends StatelessWidget {
  final List<BusinessExpense> expenses;
  const _BusinessExpensesTab({required this.expenses});

  @override
  Widget build(BuildContext context) {
    //final cs = Theme.of(context).colorScheme;
    if (expenses.isEmpty) return _EmptyState(icon: Icons.receipt_long, label: 'No business expenses yet');

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      itemCount: expenses.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final e = expenses[i];
        final cfg = _bizCategories[e.category]!;
        final color = cfg['color'] as Color;
        final icon = cfg['icon'] as IconData;
        return _ExpenseCard(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          title: e.description,
          subtitle: '${e.subcategory} · ${_dateFmt.format(e.date)}',
          amount: e.amount,
          isDeduction: true,
          notes: e.notes,
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  TAB 2 — PROCUREMENT
// ─────────────────────────────────────────────────────────────

class _ProcurementTab extends StatelessWidget {
  final List<ProcurementEntry> entries;
  const _ProcurementTab({required this.entries});

  @override
  Widget build(BuildContext context) {
    //final cs = Theme.of(context).colorScheme;
    if (entries.isEmpty) return _EmptyState(icon: Icons.local_shipping_outlined, label: 'No procurement records yet');

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final e = entries[i];
        return _ExpenseCard(
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.inventory_2_outlined, color: Color(0xFF10B981), size: 22),
          ),
          title: e.itemName,
          subtitle: 'x${e.quantity} · ${e.supplier} · ${_dateFmt.format(e.date)}',
          amount: e.totalCost,
          isDeduction: true,
          notes: e.notes,
          badge: '${e.quantity} pcs @ ${_peso(e.unitCost)}',
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  TAB 3 — PAYROLL
// ─────────────────────────────────────────────────────────────

class _PayrollTab extends StatelessWidget {
  final List<PayrollEntry> entries;
  const _PayrollTab({required this.entries});

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return _EmptyState(icon: Icons.badge_outlined, label: 'No payroll records yet');

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => _PayrollCard(entry: entries[i]),
    );
  }
}

class _PayrollCard extends StatefulWidget {
  final PayrollEntry entry;
  const _PayrollCard({required this.entry});

  @override
  State<_PayrollCard> createState() => _PayrollCardState();
}

class _PayrollCardState extends State<_PayrollCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final e = widget.entry;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.5)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.person_outline, color: Color(0xFF8B5CF6), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.employeeName,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${e.position} · ${_dateFmt.format(e.periodStart)} – ${_dateFmt.format(e.periodEnd)}',
                          style: TextStyle(fontSize: 12, color: cs.outline),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        _peso(e.netPay),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                      Text(
                        'net pay',
                        style: TextStyle(fontSize: 11, color: cs.outline),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: cs.outline,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, color: cs.outlineVariant.withOpacity(0.5)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                children: [
                  _PayrollRow(label: 'Base Salary', amount: e.baseSalary, color: cs.onSurface),
                  if (e.components.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Divider(height: 1, color: cs.outlineVariant.withOpacity(0.4)),
                    const SizedBox(height: 8),
                    ...e.components.map((c) => _PayrollRow(
                          label: c.label,
                          amount: c.amount,
                          color: c.isDeduction ? Colors.redAccent : Colors.green,
                          prefix: c.isDeduction ? '– ' : '+ ',
                        )),
                    const SizedBox(height: 8),
                    Divider(height: 1, color: cs.outlineVariant.withOpacity(0.4)),
                    const SizedBox(height: 8),
                  ],
                  _PayrollRow(
                    label: 'Net Pay',
                    amount: e.netPay,
                    color: cs.primary,
                    bold: true,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PayrollRow extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;
  final String prefix;
  final bool bold;

  const _PayrollRow({
    required this.label,
    required this.amount,
    required this.color,
    this.prefix = '',
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: bold ? color : Theme.of(context).colorScheme.onSurface,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            '$prefix${_peso(amount)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  SHARED EXPENSE CARD
// ─────────────────────────────────────────────────────────────

class _ExpenseCard extends StatelessWidget {
  final Widget leading;
  final String title;
  final String subtitle;
  final double amount;
  final bool isDeduction;
  final String? notes;
  final String? badge;

  const _ExpenseCard({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.isDeduction,
    this.notes,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: cs.outline),
                  overflow: TextOverflow.ellipsis,
                ),
                if (badge != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
                if (notes != null && notes!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    notes!,
                    style: TextStyle(fontSize: 11, color: cs.outline, fontStyle: FontStyle.italic),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${isDeduction ? "–" : "+"}${_peso(amount)}',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: isDeduction ? Colors.redAccent : Colors.green,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  EMPTY STATE
// ─────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String label;
  const _EmptyState({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 52, color: cs.outlineVariant),
          const SizedBox(height: 12),
          Text(label, style: TextStyle(color: cs.outline, fontSize: 14)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  SHEET: ADD BUSINESS EXPENSE
// ─────────────────────────────────────────────────────────────

class _AddBusinessExpenseSheet extends StatefulWidget {
  const _AddBusinessExpenseSheet();

  @override
  State<_AddBusinessExpenseSheet> createState() => _AddBusinessExpenseSheetState();
}

class _AddBusinessExpenseSheetState extends State<_AddBusinessExpenseSheet> {
  final _descCtrl = TextEditingController();
  final _amtCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _category = 'Utility';
  String _subcategory = 'Electricity';
  DateTime _date = DateTime.now();

  @override
  void dispose() {
    _descCtrl.dispose();
    _amtCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  List<String> get _subcategories =>
      (_bizCategories[_category]!['subcategories'] as List<String>);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return _BottomSheet(
      title: 'New Business Expense',
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label('Category'),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _bizCategories.keys.map((cat) {
                final cfg = _bizCategories[cat]!;
                final color = cfg['color'] as Color;
                final selected = _category == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: selected,
                    selectedColor: color.withOpacity(0.2),
                    labelStyle: TextStyle(
                      color: selected ? color : cs.onSurfaceVariant,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                    side: BorderSide(color: selected ? color : cs.outlineVariant),
                    onSelected: (_) {
                      setState(() {
                        _category = cat;
                        _subcategory = _subcategories.first;
                      });
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          _Label('Subcategory'),
          const SizedBox(height: 8),
          _Dropdown(
            value: _subcategory,
            items: _subcategories,
            onChanged: (v) => setState(() => _subcategory = v!),
          ),
          const SizedBox(height: 16),
          _Label('Description'),
          const SizedBox(height: 8),
          _Field(controller: _descCtrl, hint: 'e.g. Meralco Bill – June'),
          const SizedBox(height: 16),
          _Label('Amount (₱)'),
          const SizedBox(height: 8),
          _Field(
            controller: _amtCtrl,
            hint: '0.00',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
          ),
          const SizedBox(height: 16),
          _Label('Date'),
          const SizedBox(height: 8),
          _DatePicker(
            date: _date,
            onChanged: (d) => setState(() => _date = d),
          ),
          const SizedBox(height: 16),
          _Label('Notes (optional)'),
          const SizedBox(height: 8),
          _Field(controller: _notesCtrl, hint: 'Any additional info…', maxLines: 2),
        ],
      ),
    );
  }

  void _save() {
    if (_descCtrl.text.isEmpty || _amtCtrl.text.isEmpty) return;
    context.read<ExpensesBloc>().add(AddBusinessExpense(BusinessExpense(
      id: _uid(),
      category: _category,
      subcategory: _subcategory,
      description: _descCtrl.text,
      amount: double.tryParse(_amtCtrl.text) ?? 0,
      date: _date,
      notes: _notesCtrl.text.isEmpty ? null : _notesCtrl.text,
    )));
    Navigator.pop(context);
  }
}

// ─────────────────────────────────────────────────────────────
//  SHEET: ADD PROCUREMENT
// ─────────────────────────────────────────────────────────────

class _AddProcurementSheet extends StatefulWidget {
  const _AddProcurementSheet();

  @override
  State<_AddProcurementSheet> createState() => _AddProcurementSheetState();
}

class _AddProcurementSheetState extends State<_AddProcurementSheet> {
  final _itemCtrl = TextEditingController();
  final _supplierCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _unitCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  DateTime _date = DateTime.now();

  double get _total =>
      (int.tryParse(_qtyCtrl.text) ?? 0) *
      (double.tryParse(_unitCtrl.text) ?? 0);

  @override
  void initState() {
    super.initState();
    _qtyCtrl.addListener(() => setState(() {}));
    _unitCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _itemCtrl.dispose();
    _supplierCtrl.dispose();
    _qtyCtrl.dispose();
    _unitCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return _BottomSheet(
      title: 'New Procurement',
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label('Item Name'),
          const SizedBox(height: 8),
          _Field(controller: _itemCtrl, hint: 'e.g. Bottled Water 500ml'),
          const SizedBox(height: 16),
          _Label('Supplier / Source'),
          const SizedBox(height: 8),
          _Field(controller: _supplierCtrl, hint: 'e.g. SM Supermarket'),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Label('Quantity'),
                    const SizedBox(height: 8),
                    _Field(
                      controller: _qtyCtrl,
                      hint: '0',
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Label('Unit Cost (₱)'),
                    const SizedBox(height: 8),
                    _Field(
                      controller: _unitCtrl,
                      hint: '0.00',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Live total preview
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF10B981).withOpacity(0.3)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Total Cost',
                  style: TextStyle(fontWeight: FontWeight.w600, color: cs.onSurface),
                ),
                Text(
                  _peso(_total),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: Color(0xFF10B981),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Label('Date'),
          const SizedBox(height: 8),
          _DatePicker(date: _date, onChanged: (d) => setState(() => _date = d)),
          const SizedBox(height: 16),
          _Label('Notes (optional)'),
          const SizedBox(height: 8),
          _Field(controller: _notesCtrl, hint: 'e.g. for restocking shelf C', maxLines: 2),
        ],
      ),
    );
  }

  void _save() {
    if (_itemCtrl.text.isEmpty || _unitCtrl.text.isEmpty) return;
    context.read<ExpensesBloc>().add(AddProcurement(ProcurementEntry(
      id: _uid(),
      itemName: _itemCtrl.text,
      supplier: _supplierCtrl.text,
      quantity: int.tryParse(_qtyCtrl.text) ?? 1,
      unitCost: double.tryParse(_unitCtrl.text) ?? 0,
      date: _date,
      notes: _notesCtrl.text.isEmpty ? null : _notesCtrl.text,
    )));
    Navigator.pop(context);
  }
}

// ─────────────────────────────────────────────────────────────
//  SHEET: ADD PAYROLL
// ─────────────────────────────────────────────────────────────

class _AddPayrollSheet extends StatefulWidget {
  const _AddPayrollSheet();

  @override
  State<_AddPayrollSheet> createState() => _AddPayrollSheetState();
}

class _PayrollComponentRow {
  final TextEditingController labelCtrl;
  final TextEditingController amtCtrl;
  bool isDeduction;

  _PayrollComponentRow({
    String label = '',
    String amount = '',
    this.isDeduction = true,
  })  : labelCtrl = TextEditingController(text: label),
        amtCtrl = TextEditingController(text: amount);

  void dispose() {
    labelCtrl.dispose();
    amtCtrl.dispose();
  }
}

class _AddPayrollSheetState extends State<_AddPayrollSheet> {
  final _nameCtrl = TextEditingController();
  final _posCtrl = TextEditingController();
  final _baseCtrl = TextEditingController();
  DateTime _start = DateTime.now().subtract(const Duration(days: 14));
  DateTime _end = DateTime.now();

  final List<_PayrollComponentRow> _components = [];

  double get _base => double.tryParse(_baseCtrl.text) ?? 0;
  double get _additions => _components
      .where((c) => !c.isDeduction)
      .fold(0.0, (s, c) => s + (double.tryParse(c.amtCtrl.text) ?? 0));
  double get _deductions => _components
      .where((c) => c.isDeduction)
      .fold(0.0, (s, c) => s + (double.tryParse(c.amtCtrl.text) ?? 0));
  double get _net => _base + _additions - _deductions;

  @override
  void initState() {
    super.initState();
    _baseCtrl.addListener(() => setState(() {}));
    // Preset common deductions
    _components.addAll([
      _PayrollComponentRow(label: 'SSS', isDeduction: true),
      _PayrollComponentRow(label: 'PhilHealth', isDeduction: true),
    ]);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _posCtrl.dispose();
    _baseCtrl.dispose();
    for (final c in _components) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return _BottomSheet(
      title: 'New Payroll Entry',
      onSave: _save,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label('Employee Name'),
          const SizedBox(height: 8),
          _Field(controller: _nameCtrl, hint: 'e.g. Maria Santos'),
          const SizedBox(height: 16),
          _Label('Position'),
          const SizedBox(height: 8),
          _Field(controller: _posCtrl, hint: 'e.g. Cashier'),
          const SizedBox(height: 16),
          _Label('Base Salary (₱)'),
          const SizedBox(height: 8),
          _Field(
            controller: _baseCtrl,
            hint: '0.00',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Label('Period Start'),
                    const SizedBox(height: 8),
                    _DatePicker(date: _start, onChanged: (d) => setState(() => _start = d)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Label('Period End'),
                    const SizedBox(height: 8),
                    _DatePicker(date: _end, onChanged: (d) => setState(() => _end = d)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                'Salary Components',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: cs.onSurface),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => setState(() => _components.add(_PayrollComponentRow(isDeduction: true))),
                icon: const Icon(Icons.remove_circle_outline, size: 16),
                label: const Text('Deduction', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _components.add(_PayrollComponentRow(isDeduction: false))),
                icon: const Icon(Icons.add_circle_outline, size: 16),
                label: const Text('Addition', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(foregroundColor: Colors.green),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._components.asMap().entries.map((entry) {
            final idx = entry.key;
            final comp = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _ComponentRow(
                row: comp,
                onDelete: () => setState(() {
                  comp.dispose();
                  _components.removeAt(idx);
                }),
                onChanged: () => setState(() {}),
              ),
            );
          }),
          const SizedBox(height: 12),
          // Live net pay preview
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withOpacity(0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.primary.withOpacity(0.3)),
            ),
            child: Column(
              children: [
                _PayrollRow(label: 'Base Salary', amount: _base, color: cs.onSurface),
                if (_additions > 0)
                  _PayrollRow(label: 'Total Additions', amount: _additions, color: Colors.green, prefix: '+ '),
                if (_deductions > 0)
                  _PayrollRow(label: 'Total Deductions', amount: _deductions, color: Colors.redAccent, prefix: '– '),
                const SizedBox(height: 6),
                Divider(height: 1, color: cs.outlineVariant),
                const SizedBox(height: 6),
                _PayrollRow(label: 'Net Pay', amount: _net, color: cs.primary, bold: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _save() {
    if (_nameCtrl.text.isEmpty || _baseCtrl.text.isEmpty) return;
    context.read<ExpensesBloc>().add(AddPayroll(PayrollEntry(
      id: _uid(),
      employeeName: _nameCtrl.text,
      position: _posCtrl.text,
      baseSalary: _base,
      components: _components
          .map((c) => PayrollComponent(
                id: _uid(),
                label: c.labelCtrl.text,
                amount: double.tryParse(c.amtCtrl.text) ?? 0,
                isDeduction: c.isDeduction,
              ))
          .where((c) => c.label.isNotEmpty && c.amount > 0)
          .toList(),
      periodStart: _start,
      periodEnd: _end,
    )));
    Navigator.pop(context);
  }
}

class _ComponentRow extends StatelessWidget {
  final _PayrollComponentRow row;
  final VoidCallback onDelete;
  final VoidCallback onChanged;

  const _ComponentRow({
    required this.row,
    required this.onDelete,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = row.isDeduction ? Colors.redAccent : Colors.green;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(
            row.isDeduction ? Icons.remove_circle_outline : Icons.add_circle_outline,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: TextField(
              controller: row.labelCtrl,
              onChanged: (_) => onChanged(),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Label (e.g. SSS)',
                hintStyle: TextStyle(color: cs.outline, fontSize: 13),
                isDense: true,
                border: InputBorder.none,
              ),
            ),
          ),
          Container(width: 1, height: 24, color: cs.outlineVariant),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: TextField(
              controller: row.amtCtrl,
              onChanged: (_) => onChanged(),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              textAlign: TextAlign.right,
              decoration: InputDecoration(
                hintText: '0.00',
                hintStyle: TextStyle(color: cs.outline, fontSize: 13),
                isDense: true,
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDelete,
            child: Icon(Icons.close, size: 16, color: cs.outline),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  SHARED SHEET WRAPPER
// ─────────────────────────────────────────────────────────────

class _BottomSheet extends StatelessWidget {
  final String title;
  final Widget child;
  final VoidCallback onSave;

  const _BottomSheet({
    required this.title,
    required this.child,
    required this.onSave,
  });

 @override
Widget build(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  final mq = MediaQuery.of(context);
  // Cap sheet at 90% of screen height so it never overflows on any resolution
  final maxHeight = mq.size.height * 0.90;

  return ConstrainedBox(
    constraints: BoxConstraints(maxHeight: maxHeight),
    child: Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: cs.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                  style: IconButton.styleFrom(
                    backgroundColor: cs.surfaceContainerHighest,
                    padding: const EdgeInsets.all(6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: SingleChildScrollView(
              // keyboard inset lives here — scroll area absorbs it
              padding: EdgeInsets.fromLTRB(20, 8, 20, mq.viewInsets.bottom + 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  child,
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: onSave,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Save',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
}

// ─────────────────────────────────────────────────────────────
//  SHARED FORM WIDGETS
// ─────────────────────────────────────────────────────────────

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.outline,
        letterSpacing: 0.4,
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;

  const _Field({
    required this.controller,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        maxLines: maxLines,
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: cs.outline, fontSize: 14),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.transparent,
        ),
      ),
    );
  }
}

class _Dropdown extends StatelessWidget {
  final String value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  const _Dropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          items: items
              .map((i) => DropdownMenuItem(value: i, child: Text(i, style: const TextStyle(fontSize: 14))))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _DatePicker extends StatelessWidget {
  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  const _DatePicker({required this.date, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
        );
        if (picked != null) onChanged(picked);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_outlined, size: 16, color: cs.outline),
            const SizedBox(width: 8),
            Text(
              _dateFmt.format(date),
              style: const TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}