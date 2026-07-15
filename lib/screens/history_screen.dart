import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../models/transaction_record.dart';
import '../models/expense_record.dart';
import '../blocs/branding/branding_bloc.dart';
import '../blocs/branding/branding_state.dart';
import 'package:isar/isar.dart';
import '../main.dart' show isar;

// ─────────────────────────────────────────────────────────────
//  HISTORY SCREEN
// ─────────────────────────────────────────────────────────────
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final branding = context.watch<BrandingBloc>().state;
    final accent = branding.resolvedAccent;

    return Scaffold(
      appBar: AppBar(
        title: const Text('History', style: TextStyle(fontWeight: FontWeight.w700)),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: accent,
          labelColor: accent,
          unselectedLabelColor: cs.onSurface.withOpacity(0.5),
          tabs: const [
            Tab(icon: Icon(Icons.receipt_long), text: 'Sales'),
            Tab(icon: Icon(Icons.account_balance_wallet), text: 'Expenses'),
            Tab(icon: Icon(Icons.list_alt), text: 'All'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _SalesTab(),
          _ExpensesTab(),
          _AllTab(),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  SALES TAB
// ─────────────────────────────────────────────────────────────
class _SalesTab extends StatelessWidget {
  const _SalesTab();

  @override
  Widget build(BuildContext context) {
    final tenantId = context.read<BrandingBloc>().tenantId;
    return _IsarSalesList(tenantId: tenantId);
  }
}

class _IsarSalesList extends StatefulWidget {
  final String tenantId;
  const _IsarSalesList({required this.tenantId});

  @override
  State<_IsarSalesList> createState() => _IsarSalesListState();
}

class _IsarSalesListState extends State<_IsarSalesList> {
  late Future<List<IsarTransaction>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<IsarTransaction>> _load() async {
    final isar = _getIsar(context);
    return isar.isarTransactions
        .filter()
        .tenantIdEqualTo(widget.tenantId)
        .sortByTimestampDesc()
        .findAll();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<IsarTransaction>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final txns = snap.data!;
        if (txns.isEmpty) return _EmptyState(emoji: '🧾', label: 'No sales yet');
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: txns.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) => _SaleTile(txn: txns[i]),
        );
      },
    );
  }
}

class _SaleTile extends StatelessWidget {
  final IsarTransaction txn;
  const _SaleTile({required this.txn});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fmt = DateFormat('MMM d, y  h:mm a');
    final currency = NumberFormat.currency(symbol: '₱');

    return Card(
      elevation: 0,
      color: cs.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: cs.primaryContainer,
          child: Icon(Icons.point_of_sale, color: cs.primary, size: 20),
        ),
        title: Text(
          currency.format(txn.totalAmount),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        subtitle: Text(fmt.format(txn.timestamp),
            style: TextStyle(color: cs.onSurface.withOpacity(0.5), fontSize: 12)),
        trailing: Chip(
          label: Text('${txn.items.length} item${txn.items.length == 1 ? '' : 's'}',
              style: const TextStyle(fontSize: 11)),
          backgroundColor: cs.primaryContainer,
          padding: EdgeInsets.zero,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: [
                ...txn.items.map((item) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Expanded(child: Text(item.productName,
                              style: const TextStyle(fontSize: 13))),
                          Text('x${item.qty}',
                              style: TextStyle(
                                  color: cs.onSurface.withOpacity(0.5),
                                  fontSize: 13)),
                          const SizedBox(width: 12),
                          Text(currency.format(item.subtotal),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13)),
                        ],
                      ),
                    )),
                const Divider(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Cash', style: TextStyle(color: cs.onSurface.withOpacity(0.5))),
                    Text(currency.format(txn.cashReceived),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Change', style: TextStyle(color: cs.onSurface.withOpacity(0.5))),
                    Text(currency.format(txn.change),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  EXPENSES TAB
// ─────────────────────────────────────────────────────────────
class _ExpensesTab extends StatelessWidget {
  const _ExpensesTab();

  @override
  Widget build(BuildContext context) {
    final tenantId = context.read<BrandingBloc>().tenantId;
    return _ExpensesList(tenantId: tenantId);
  }
}

class _ExpensesList extends StatefulWidget {
  final String tenantId;
  const _ExpensesList({required this.tenantId});

  @override
  State<_ExpensesList> createState() => _ExpensesListState();
}

class _ExpensesListState extends State<_ExpensesList>
    with SingleTickerProviderStateMixin {
  late TabController _sub;

  @override
  void initState() {
    super.initState();
    _sub = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _sub.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final branding = context.watch<BrandingBloc>().state;
    final accent = branding.resolvedAccent;

    return Column(
      children: [
        TabBar(
          controller: _sub,
          indicatorColor: accent,
          labelColor: accent,
          unselectedLabelColor: cs.onSurface.withOpacity(0.5),
          tabs: const [
            Tab(text: 'Business'),
            Tab(text: 'Procurement'),
            Tab(text: 'Payroll'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _sub,
            children: [
              _BusinessExpenseList(tenantId: widget.tenantId),
              _ProcurementList(tenantId: widget.tenantId),
              _PayrollList(tenantId: widget.tenantId),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Business Expenses ──
class _BusinessExpenseList extends StatefulWidget {
  final String tenantId;
  const _BusinessExpenseList({required this.tenantId});

  @override
  State<_BusinessExpenseList> createState() => _BusinessExpenseListState();
}

class _BusinessExpenseListState extends State<_BusinessExpenseList> {
  late Future<List<IsarBusinessExpense>> _future;

  @override
  void initState() {
    super.initState();
    _future = _getIsar(context)
        .isarBusinessExpenses
        .filter()
        .tenantIdEqualTo(widget.tenantId)
        .sortByDateDesc()
        .findAll();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currency = NumberFormat.currency(symbol: '₱');
    final fmt = DateFormat('MMM d, y');

    return FutureBuilder<List<IsarBusinessExpense>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return _EmptyState(emoji: '💸', label: 'No business expenses');
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final e = list[i];
            return Card(
              elevation: 0,
              color: cs.surfaceContainerHighest,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.orange.withOpacity(0.15),
                  child: const Icon(Icons.money_off, color: Colors.orange, size: 20),
                ),
                title: Text(e.description.isEmpty ? e.category : e.description,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${e.category} • ${fmt.format(e.date)}',
                    style: TextStyle(color: cs.onSurface.withOpacity(0.5), fontSize: 12)),
                trailing: Text(currency.format(e.amount),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Colors.orange,
                        fontSize: 15)),
              ),
            );
          },
        );
      },
    );
  }
}

// ── Procurement ──
class _ProcurementList extends StatefulWidget {
  final String tenantId;
  const _ProcurementList({required this.tenantId});

  @override
  State<_ProcurementList> createState() => _ProcurementListState();
}

class _ProcurementListState extends State<_ProcurementList> {
  late Future<List<IsarProcurement>> _future;

  @override
  void initState() {
    super.initState();
    _future = _getIsar(context)
        .isarProcurements
        .filter()
        .tenantIdEqualTo(widget.tenantId)
        .sortByDateDesc()
        .findAll();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currency = NumberFormat.currency(symbol: '₱');
    final fmt = DateFormat('MMM d, y');

    return FutureBuilder<List<IsarProcurement>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return _EmptyState(emoji: '📦', label: 'No procurement records');
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final p = list[i];
            final total = p.unitCost * p.quantity;
            return Card(
              elevation: 0,
              color: cs.surfaceContainerHighest,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.blue.withOpacity(0.15),
                  child: const Icon(Icons.inventory_2, color: Colors.blue, size: 20),
                ),
                title: Text(p.itemName,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                    '${p.supplier} • ${p.quantity} units • ${fmt.format(p.date)}',
                    style: TextStyle(
                        color: cs.onSurface.withOpacity(0.5), fontSize: 12)),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(currency.format(total),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.blue,
                            fontSize: 15)),
                    Text(currency.format(p.unitCost) + '/unit',
                        style: TextStyle(
                            color: cs.onSurface.withOpacity(0.45), fontSize: 11)),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ── Payroll ──
class _PayrollList extends StatefulWidget {
  final String tenantId;
  const _PayrollList({required this.tenantId});

  @override
  State<_PayrollList> createState() => _PayrollListState();
}

class _PayrollListState extends State<_PayrollList> {
  late Future<List<IsarPayroll>> _future;

  @override
  void initState() {
    super.initState();
    _future = _getIsar(context)
        .isarPayrolls
        .filter()
        .tenantIdEqualTo(widget.tenantId)
        .sortByPeriodStartDesc()
        .findAll();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currency = NumberFormat.currency(symbol: '₱');
    final fmt = DateFormat('MMM d');

    return FutureBuilder<List<IsarPayroll>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) return _EmptyState(emoji: '👷', label: 'No payroll records');
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final p = list[i];
            final deductions = p.components
                .where((c) => c.isDeduction)
                .fold(0.0, (sum, c) => sum + c.amount);
            final additions = p.components
                .where((c) => !c.isDeduction)
                .fold(0.0, (sum, c) => sum + c.amount);
            final net = p.baseSalary + additions - deductions;
            return Card(
              elevation: 0,
              color: cs.surfaceContainerHighest,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ExpansionTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.green.withOpacity(0.15),
                  child: const Icon(Icons.person, color: Colors.green, size: 20),
                ),
                title: Text(p.employeeName,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                    '${p.position} • ${fmt.format(p.periodStart)}–${fmt.format(p.periodEnd)}',
                    style: TextStyle(
                        color: cs.onSurface.withOpacity(0.5), fontSize: 12)),
                trailing: Text(currency.format(net),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Colors.green,
                        fontSize: 15)),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      children: [
                        _PayRow('Base Salary', p.baseSalary, cs),
                        ...p.components.map((c) => _PayRow(
                            c.label,
                            c.isDeduction ? -c.amount : c.amount,
                            cs)),
                        const Divider(height: 16),
                        _PayRow('Net Pay', net, cs, bold: true),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _PayRow extends StatelessWidget {
  final String label;
  final double amount;
  final ColorScheme cs;
  final bool bold;

  const _PayRow(this.label, this.amount, this.cs, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(symbol: '₱');
    final isNeg = amount < 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                  fontSize: 13)),
          Text(
            (isNeg ? '-' : '') + currency.format(amount.abs()),
            style: TextStyle(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                fontSize: 13,
                color: isNeg
                    ? Colors.red
                    : bold
                        ? Colors.green
                        : cs.onSurface),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  ALL TAB — combined chronological feed
// ─────────────────────────────────────────────────────────────
class _AllTab extends StatelessWidget {
  const _AllTab();

  @override
  Widget build(BuildContext context) {
    final tenantId = context.read<BrandingBloc>().tenantId;
    return _AllList(tenantId: tenantId);
  }
}

class _AllList extends StatefulWidget {
  final String tenantId;
  const _AllList({required this.tenantId});

  @override
  State<_AllList> createState() => _AllListState();
}

sealed class _FeedItem {
  DateTime get date;
}

class _SaleFeed extends _FeedItem {
  final IsarTransaction txn;
  _SaleFeed(this.txn);
  @override
  DateTime get date => txn.timestamp;
}

class _ExpenseFeed extends _FeedItem {
  final IsarBusinessExpense expense;
  _ExpenseFeed(this.expense);
  @override
  DateTime get date => expense.date;
}

class _ProcurementFeed extends _FeedItem {
  final IsarProcurement proc;
  _ProcurementFeed(this.proc);
  @override
  DateTime get date => proc.date;
}

class _PayrollFeed extends _FeedItem {
  final IsarPayroll payroll;
  _PayrollFeed(this.payroll);
  @override
  DateTime get date => payroll.periodStart;
}

class _AllListState extends State<_AllList> {
  late Future<List<_FeedItem>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<_FeedItem>> _load() async {
    final isar = _getIsar(context);
    final txns = await isar.isarTransactions
        .filter()
        .tenantIdEqualTo(widget.tenantId)
        .findAll();
    final expenses = await isar.isarBusinessExpenses
        .filter()
        .tenantIdEqualTo(widget.tenantId)
        .findAll();
    final procs = await isar.isarProcurements
        .filter()
        .tenantIdEqualTo(widget.tenantId)
        .findAll();
    final payrolls = await isar.isarPayrolls
        .filter()
        .tenantIdEqualTo(widget.tenantId)
        .findAll();

    final feed = <_FeedItem>[
      ...txns.map(_SaleFeed.new),
      ...expenses.map(_ExpenseFeed.new),
      ...procs.map(_ProcurementFeed.new),
      ...payrolls.map(_PayrollFeed.new),
    ]..sort((a, b) => b.date.compareTo(a.date));

    return feed;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currency = NumberFormat.currency(symbol: '₱');
    final fmt = DateFormat('MMM d, y  h:mm a');
    final fmtDate = DateFormat('MMM d, y');

    return FutureBuilder<List<_FeedItem>>(
      future: _future,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final feed = snap.data!;
        if (feed.isEmpty) return _EmptyState(emoji: '📋', label: 'No records yet');

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: feed.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final item = feed[i];
            return switch (item) {
              _SaleFeed(:final txn) => Card(
                  elevation: 0,
                  color: cs.surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: cs.primaryContainer,
                      child: Icon(Icons.point_of_sale,
                          color: cs.primary, size: 18),
                    ),
                    title: Text('Sale — ${currency.format(txn.totalAmount)}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(fmt.format(txn.timestamp),
                        style: TextStyle(
                            color: cs.onSurface.withOpacity(0.5),
                            fontSize: 12)),
                    trailing: Text('${txn.items.length} items',
                        style: TextStyle(
                            color: cs.onSurface.withOpacity(0.45),
                            fontSize: 12)),
                  ),
                ),
              _ExpenseFeed(:final expense) => Card(
                  elevation: 0,
                  color: cs.surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.orange.withOpacity(0.15),
                      child: const Icon(Icons.money_off,
                          color: Colors.orange, size: 18),
                    ),
                    title: Text(
                        'Expense — ${currency.format(expense.amount)}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        '${expense.category} • ${fmtDate.format(expense.date)}',
                        style: TextStyle(
                            color: cs.onSurface.withOpacity(0.5),
                            fontSize: 12)),
                  ),
                ),
              _ProcurementFeed(:final proc) => Card(
                  elevation: 0,
                  color: cs.surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.blue.withOpacity(0.15),
                      child: const Icon(Icons.inventory_2,
                          color: Colors.blue, size: 18),
                    ),
                    title: Text(
                        'Procurement — ${currency.format(proc.unitCost * proc.quantity)}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        '${proc.itemName} • ${fmtDate.format(proc.date)}',
                        style: TextStyle(
                            color: cs.onSurface.withOpacity(0.5),
                            fontSize: 12)),
                  ),
                ),
              _PayrollFeed(:final payroll) => Card(
                  elevation: 0,
                  color: cs.surfaceContainerHighest,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.green.withOpacity(0.15),
                      child: const Icon(Icons.person,
                          color: Colors.green, size: 18),
                    ),
                    title: Text('Payroll — ${payroll.employeeName}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                        '${payroll.position} • ${fmtDate.format(payroll.periodStart)}',
                        style: TextStyle(
                            color: cs.onSurface.withOpacity(0.5),
                            fontSize: 12)),
                    trailing: Text(
                        currency.format(payroll.baseSalary),
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.green,
                            fontSize: 13)),
                  ),
                ),
            };
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  HELPERS
// ─────────────────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  final String emoji, label;
  const _EmptyState({required this.emoji, required this.label});

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 48)),
            const SizedBox(height: 12),
            Text(label,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

// Gets Isar from the global `isar` variable in main.dart
// Import main.dart's `isar` at the top of your file, or pass it down via constructor.
// This helper assumes `isar` is accessible as a global (as in your main.dart).
Isar _getIsar(BuildContext context) => isar;

