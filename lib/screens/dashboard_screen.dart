import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/branding/branding_bloc.dart';
import '../blocs/inventory/inventory_bloc.dart';
import '../blocs/inventory/inventory_state.dart';
import '../models/product.dart';
import 'expenses_screen.dart';

import 'package:isar/isar.dart';
import '../models/transaction_record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

// ─────────────────────────────────────────────────────────────
//  1. SALES MODELS
// ─────────────────────────────────────────────────────────────
class SaleItemRecord {
  final String productName;
  final int qty;
  final double price;
  final double subtotal;

  SaleItemRecord({
    required this.productName,
    required this.qty,
    required this.price,
    required this.subtotal,
  });
}

class TransactionRecord {
  final String id;
  final DateTime timestamp;
  final List<SaleItemRecord> items;
  final double totalAmount;
  final double cashReceived;
  final double change;

  TransactionRecord({
    required this.id,
    required this.timestamp,
    required this.items,
    required this.totalAmount,
    required this.cashReceived,
    required this.change,
  });
}

// ─────────────────────────────────────────────────────────────
//  2. SALES BLOC & STATE
// ─────────────────────────────────────────────────────────────
abstract class SalesEvent {}

class LoadTransactions extends SalesEvent {}

class AddTransaction extends SalesEvent {
  final TransactionRecord transaction;
  AddTransaction(this.transaction);
}

class SalesState {
  final List<TransactionRecord> transactions;
  SalesState(this.transactions);
}

class SalesBloc extends Bloc<SalesEvent, SalesState> {
  final Isar _isar;
  final String tenantId;

  SalesBloc(this._isar, {required this.tenantId}) : super(SalesState([])) {
    on<LoadTransactions>(_onLoad);
    on<AddTransaction>(_onAdd);
  }

// NEW
Future<void> _onLoad(LoadTransactions event, Emitter<SalesState> emit) async {
  // 1. Pull from Supabase → seed Isar
  try {
    final rows = await Supabase.instance.client
        .from('tenant_transactions')
        .select()
        .eq('tenant_id', tenantId);

    await _isar.writeTxn(() async {
      for (final row in rows) {
        final exists = await _isar.isarTransactions
            .filter().uidEqualTo(row['uid']).findFirst();
        if (exists == null) {
          await _isar.isarTransactions.put(IsarTransaction()
            ..uid = row['uid'] ?? ''
            ..tenantId = tenantId
            ..timestamp = DateTime.parse(row['timestamp'])
            ..totalAmount = (row['total_amount'] as num).toDouble()
            ..cashReceived = (row['cash_received'] as num).toDouble()
            ..change = (row['change'] as num).toDouble()
            ..isSynced = true // ✅ ADD THIS — seeded from Supabase = already synced
            ..items = ((row['items'] ?? []) as List).map((i) => IsarSaleItem()
              ..productName = i['product_name'] ?? ''
              ..qty = (i['qty'] as num).toInt()
              ..price = (i['price'] as num).toDouble()
              ..subtotal = (i['subtotal'] as num).toDouble()).toList());
        }
      }
    });
  } catch (err) {
    debugPrint('⚠️ Transactions Supabase fetch failed: $err');
  }
    // ✅ ADD THIS BLOCK — flush dirty offline transactions
  final dirtyTxns = await _isar.isarTransactions
      .filter()
      .tenantIdEqualTo(tenantId)
      .isSyncedEqualTo(false)
      .findAll();

  for (final t in dirtyTxns) {
    try {
      await Supabase.instance.client.from('tenant_transactions').insert({
        'tenant_id': tenantId,
        'uid': t.uid,
        'timestamp': t.timestamp.toIso8601String(),
        'total_amount': t.totalAmount,
        'cash_received': t.cashReceived,
        'change': t.change,
        'items': t.items.map((i) => {
          'product_name': i.productName,
          'qty': i.qty,
          'price': i.price,
          'subtotal': i.subtotal,
        }).toList(),
      });
      await _isar.writeTxn(() async {
        final fresh = await _isar.isarTransactions.get(t.id);
        if (fresh != null) {
          fresh.isSynced = true;
          await _isar.isarTransactions.put(fresh);
        }
      });
      debugPrint('✅ Flushed offline transaction: ${t.uid}');
    } catch (err) {
      debugPrint('⚠️ Transaction retry failed: $err');
    }
  }

  // 2. Read from Isar (now populated)
  final records = await _isar.isarTransactions
      .filter()
      .tenantIdEqualTo(tenantId)
      .findAll();

  final transactions = records.map((r) => TransactionRecord(
    id: r.uid,
    timestamp: r.timestamp,
    items: r.items.map((i) => SaleItemRecord(
      productName: i.productName,
      qty: i.qty,
      price: i.price,
      subtotal: i.subtotal,
    )).toList(),
    totalAmount: r.totalAmount,
    cashReceived: r.cashReceived,
    change: r.change,
  )).toList();

  emit(SalesState(transactions));
}

Future<void> _onAdd(AddTransaction event, Emitter<SalesState> emit) async {
  final t = event.transaction;
  final record = IsarTransaction()
    ..uid = t.id
    ..tenantId = tenantId
    ..timestamp = t.timestamp
    ..items = t.items.map((i) => IsarSaleItem()
      ..productName = i.productName
      ..qty = i.qty
      ..price = i.price
      ..subtotal = i.subtotal).toList()
    ..totalAmount = t.totalAmount
    ..cashReceived = t.cashReceived
    ..change = t.change
    ..isSynced = false; // ✅ ADD THIS LINE HERE (mark dirty before save)


  await _isar.writeTxn(() async => await _isar.isarTransactions.put(record));

  try {
    await Supabase.instance.client.from('tenant_transactions').insert({
      'tenant_id': tenantId,
      'uid': t.id,
      'timestamp': t.timestamp.toIso8601String(),
      'total_amount': t.totalAmount,
      'cash_received': t.cashReceived,
      'change': t.change,
      'items': t.items.map((i) => {
        'product_name': i.productName,
        'qty': i.qty,
        'price': i.price,
        'subtotal': i.subtotal,
      }).toList(),
    });
    // ✅ ADD THIS BLOCK — only runs if Supabase succeeded
    await _isar.writeTxn(() async {
      final fresh = await _isar.isarTransactions.get(record.id);
      if (fresh != null) {
        fresh.isSynced = true;
        await _isar.isarTransactions.put(fresh);
      }
    });

  } catch (e) {
    debugPrint('❌ Transaction sync failed: $e');
    // isSynced stays false → flush on next _onLoad
  }

  final updated = List<TransactionRecord>.from(state.transactions)..add(t);
  emit(SalesState(updated));
}
}

// ─────────────────────────────────────────────────────────────
//  3. DASHBOARD SCREEN UI
// ─────────────────────────────────────────────────────────────
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final branding = context.watch<BrandingBloc>().state;
    final cs = Theme.of(context).colorScheme;
    final accent = branding.resolvedAccent;

    // Listen to Sales and Inventory
    final salesState = context.watch<SalesBloc>().state;
    final invState = context.watch<InventoryBloc>().state;

    // Calculate Today's Sales
    final now = DateTime.now();
    final todaysTransactions = salesState.transactions.where((t) =>
        t.timestamp.year == now.year &&
        t.timestamp.month == now.month &&
        t.timestamp.day == now.day).toList();

    final todaysSales = todaysTransactions.fold(0.0, (sum, t) => sum + t.totalAmount);
    final txnCount = todaysTransactions.length;

    final expensesState = context.watch<ExpensesBloc>().state;
    final netProfit = todaysSales - expensesState.grandTotal;

    // Calculate Low Stock Alerts
    final allProducts = invState is InventoryLoaded ? invState.products : <Product>[];
    final lowStockProducts = allProducts.where((p) => p.stock > 0 && p.stock <= 5).toList();
    final outOfStockProducts = allProducts.where((p) => p.stock <= 0).toList();

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 700;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(28.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children:[
                  // ── HEADER (Logo & Name) ──
                  Row(
                    children:[
                      Container(
                        width: 56, height: 56,
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: accent.withOpacity(0.35), width: 1.5),
                        ),
                        child: branding.logoBytes != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.memory(branding.logoBytes!, fit: BoxFit.cover),
                              )
                            : Icon(Icons.storefront_outlined, color: accent, size: 28),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children:[
                            Text(
                              branding.businessName.isEmpty ? 'My Store' : branding.businessName,
                            style: branding.selectedFont == 'Default'
                                ? TextStyle(
                                    color: branding.fontColor,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 26,
                                    letterSpacing: -0.5,
                                  )
                                : GoogleFonts.getFont(
                                    branding.selectedFont,
                                    color: branding.fontColor,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 26,
                                    letterSpacing: -0.5,
                                  ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 36),

                  // ── SUMMARY CARDS ──
                  if (isWide)
                    Row(children:[
                      Expanded(child: _SummaryCard(title: 'Gross Sales', value: '₱${todaysSales.toStringAsFixed(2)}', icon: Icons.insights_rounded, color: accent)),
                      const SizedBox(width: 16),
                      Expanded(child: _SummaryCard(title: 'Transactions', value: '$txnCount', icon: Icons.receipt_long_rounded, color: Colors.blue)),
                      const SizedBox(width: 16),
                      Expanded(child: _SummaryCard(title: 'Net Profit', value: '₱${netProfit.toStringAsFixed(2)}', icon: Icons.account_balance_wallet_rounded, color: netProfit >= 0 ? Colors.green : Colors.redAccent, subtitle: netProfit < 0 ? 'Operating at a loss' : null)),
                    ])
                  else
                    Column(children:[
                      _SummaryCard(title: 'Gross Sales', value: '₱${todaysSales.toStringAsFixed(2)}', icon: Icons.insights_rounded, color: accent),
                      const SizedBox(height: 12),
                      Row(children:[
                        Expanded(child: _SummaryCard(title: 'Transactions', value: '$txnCount', icon: Icons.receipt_long_rounded, color: Colors.blue)),
                        const SizedBox(width: 12),
                        Expanded(child: _SummaryCard(title: 'Net Profit', value: '₱${netProfit.toStringAsFixed(2)}', icon: Icons.account_balance_wallet_rounded, color: netProfit >= 0 ? Colors.green : Colors.redAccent, subtitle: netProfit < 0 ? 'Operating at a loss' : null)),
                      ]),
                    ]),
                  
                  const SizedBox(height: 36),

                  // ── INVENTORY ALERTS ──
                  Text('Inventory Alerts', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface)),
                  const SizedBox(height: 12),

                  if (outOfStockProducts.isEmpty && lowStockProducts.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(color: cs.surfaceContainerHighest.withOpacity(0.3), borderRadius: BorderRadius.circular(12), border: Border.all(color: cs.outlineVariant.withOpacity(0.5))),
                      child: Column(children:[
                        Icon(Icons.check_circle_outline_rounded, size: 40, color: Colors.green.withOpacity(0.7)),
                        const SizedBox(height: 8),
                        Text('Stock levels are healthy!', style: TextStyle(fontWeight: FontWeight.w600, color: cs.outline)),
                      ]),
                    )
                  else ...[
                    // Out of stock list
                    ...outOfStockProducts.map((p) => _AlertTile(product: p, isOut: true, cs: cs)),
                    // Low stock list
                    ...lowStockProducts.map((p) => _AlertTile(product: p, isOut: false, cs: cs)),
                  ]
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// ─── DASHBOARD WIDGETS ───────────────────────────────────────
class _SummaryCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  final Color color;
  final String? subtitle;

  const _SummaryCard({required this.title, required this.value, required this.icon, required this.color, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
        Row(children:[
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          
          // ✅ THE FIX: Wrapped Text in Expanded and added TextOverflow.ellipsis
          Expanded(
            child: Text(
              title, 
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          
        ]),
        const SizedBox(height: 16),
        // ✅ ANOTHER SAFEGUARD: Wrap the value text with FittedBox so large numbers don't overflow
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: cs.onSurface)),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: TextStyle(fontSize: 11, color: cs.outline)),
        ]
      ]),
    );
  }
}

class _AlertTile extends StatelessWidget {
  final Product product;
  final bool isOut;
  final ColorScheme cs;

  const _AlertTile({required this.product, required this.isOut, required this.cs});

  @override
  Widget build(BuildContext context) {
    final color = isOut ? Colors.redAccent : Colors.orangeAccent;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.4)),
        boxShadow:[BoxShadow(color: color.withOpacity(0.05), blurRadius: 8)],
      ),
      child: Row(children:[
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withOpacity(0.15), shape: BoxShape.circle),
          child: Icon(isOut ? Icons.error_outline_rounded : Icons.warning_amber_rounded, size: 18, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children:[
            Text(product.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            Text(isOut ? 'Out of stock' : 'Only ${product.stock} left in stock', style: TextStyle(color: cs.outline, fontSize: 12)),
          ]),
        ),
        TextButton(
          onPressed: () {}, // Future: Jump to inventory edit
          style: TextButton.styleFrom(foregroundColor: color),
          child: const Text('Restock'),
        )
      ]),
    );
  }
}