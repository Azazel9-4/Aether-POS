import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'dashboard_screen.dart';
import '../blocs/branding/branding_bloc.dart';
import '../blocs/branding/branding_state.dart';
import '../blocs/inventory/inventory_bloc.dart';
import '../blocs/inventory/inventory_event.dart';
import '../blocs/inventory/inventory_state.dart';
import '../models/product.dart';
import '../models/form_field.dart';

// ── Stock mode constants (must match inventory_screen.dart) ───
const _kStockModeKey = '__stockMode__';
const _kStockModeAvailable = 'available';

bool _isAvailableMode(Product p) =>
    (p.customFields[_kStockModeKey] ?? '') == _kStockModeAvailable;

// ─── Cart item ────────────────────────────────────────────────
class CartItem {
  final Product product;
  int qty;
  CartItem({required this.product, this.qty = 1});
  double get subtotal => product.price * qty;
}

// ─────────────────────────────────────────────────────────────
//  REGISTER SCREEN
// ─────────────────────────────────────────────────────────────
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final List<CartItem> _cart = [];
  String _selectedCategory = 'All';
  String _searchQuery = '';
  double _cashReceived = 0;
  int _transactionCount = 0;
  double _salesTotal = 0;

  final _searchCtrl = TextEditingController();
  final _cashCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _cashCtrl.dispose();
    super.dispose();
  }

  List<String> _getCategories(List<FormFields> fields) {
    final cats = <String>['All'];
    for (final f in fields) {
      if (f.type == FieldType.dropdown &&
          f.label.toLowerCase() == 'category') {
        cats.addAll(f.options);
        break;
      }
    }
    return cats;
  }

  String? _findLabelByType(List<FormFields> fields, FieldType type,
      {String? preferLabel}) {
    if (preferLabel != null) {
      for (final f in fields) {
        if (f.type == type &&
            f.label.toLowerCase() == preferLabel.toLowerCase()) return f.label;
      }
    }
    for (final f in fields) {
      if (f.type == type) return f.label;
    }
    return null;
  }

  List<Product> _filter(List<Product> all, List<FormFields> fields) {
    final barcodeLabel = _findLabelByType(fields, FieldType.barcode);
    final categoryLabel =
        _findLabelByType(fields, FieldType.dropdown, preferLabel: 'category');

    return all.where((p) {
      final cat = categoryLabel != null
          ? (p.customFields[categoryLabel] ?? 'Other')
          : 'Other';
      final matchesCat =
          _selectedCategory == 'All' || cat == _selectedCategory;
      final matchesSearch =
          p.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              (barcodeLabel != null &&
                  (p.customFields[barcodeLabel] ?? '')
                      .toLowerCase()
                      .contains(_searchQuery.toLowerCase()));

      return matchesCat && matchesSearch;
    }).toList();
  }

  double get _total => _cart.fold(0.0, (s, i) => s + i.subtotal);
  double get _change =>
      (_cashReceived - _total).clamp(0, double.infinity);
  int get _totalItems => _cart.fold(0, (s, i) => s + i.qty);
  bool get _canCharge => _cart.isNotEmpty && _cashReceived >= _total;

  void _addToCart(Product p) => setState(() {
        if (p.stock <= 0) return;
        final found = _cart.where((i) => i.product.id == p.id);
        if (found.isNotEmpty) {
          // Available-mode products cap at qty 1
          if (_isAvailableMode(p)) return;
          if (found.first.qty < p.stock) found.first.qty++;
        } else {
          _cart.add(CartItem(product: p));
        }
      });

  void _removeFromCart(int id) =>
      setState(() => _cart.removeWhere((i) => i.product.id == id));

  void _updateQty(int id, int delta) => setState(() {
        final item = _cart.firstWhere((i) => i.product.id == id);
        // Available-mode: qty is always 1, don't allow changes
        if (_isAvailableMode(item.product)) return;
        item.qty = (item.qty + delta).clamp(1, item.product.stock);
      });

  void _clearCart() => setState(() {
        _cart.clear();
        _cashReceived = 0;
        _cashCtrl.clear();
      });

  void _charge() {
    if (!_canCharge) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReceiptDialog(
        cart: _cart,
        total: _total,
        cash: _cashReceived,
        change: _change,
        transactionNo: _transactionCount + 1,
        onDone: () {
          Navigator.pop(context);

          final saleItems = _cart
              .map((item) => SaleItemRecord(
                    productName: item.product.name,
                    qty: item.qty,
                    price: item.product.price,
                    subtotal: item.subtotal,
                  ))
              .toList();

          final record = TransactionRecord(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            timestamp: DateTime.now(),
            items: saleItems,
            totalAmount: _total,
            cashReceived: _cashReceived,
            change: _change,
          );

          context.read<SalesBloc>().add(AddTransaction(record));

          // ── Sync inventory stock ──
          final invBloc = context.read<InventoryBloc>();
          for (final item in _cart) {
            final p = item.product;

            // Available-mode: don't decrement stock (stays 1 = still available)
            if (_isAvailableMode(p)) continue;

            // NEW
            final updatedProduct = Product()
              ..id = p.id
              ..cloudId = p.cloudId
              ..tenantId = p.tenantId        // ✅ carry over tenantId
              ..name = p.name
              ..category = p.category        // ✅ carry over category
              ..price = p.price
              ..stock = p.stock - item.qty
              ..isSynced = p.isSynced
              ..lastModified = DateTime.now()
              ..imageBytes = p.imageBytes?.toList()
              ..customAttributes = p.customAttributes
                  .map((a) => ProductAttribute()
                    ..key = a.key
                    ..value = a.value)
                  .toList();
            invBloc.add(UpdateProduct(updatedProduct));
          }

          setState(() {
            _transactionCount++;
            _salesTotal += _total;
            _clearCart();
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final branding = context.watch<BrandingBloc>().state;
    final cs = Theme.of(context).colorScheme;
    final isNarrow = MediaQuery.of(context).size.width < 700;

    return BlocBuilder<InventoryBloc, InventoryState>(
      builder: (context, invState) {
        final products =
            invState is InventoryLoaded ? invState.products : <Product>[];
        final customFields = invState is InventoryLoaded
            ? invState.customFields
            : <FormFields>[];

        final categories = _getCategories(customFields);
        final filtered = _filter(products, customFields);

        if (!categories.contains(_selectedCategory) &&
            _selectedCategory != 'All') {
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => setState(() => _selectedCategory = 'All'));
        }

        if (isNarrow) {
          return _MobileLayout(
            branding: branding,
            cs: cs,
            products: filtered,
            allProducts: products,
            categories: categories,
            cart: _cart,
            totalItems: _totalItems,
            total: _total,
            cashReceived: _cashReceived,
            change: _change,
            canCharge: _canCharge,
            selectedCategory: _selectedCategory,
            searchQuery: _searchQuery,
            searchCtrl: _searchCtrl,
            cashCtrl: _cashCtrl,
            salesTotal: _salesTotal,
            transactionCount: _transactionCount,
            onAddToCart: _addToCart,
            onRemoveFromCart: _removeFromCart,
            onQtyChanged: _updateQty,
            onClearCart: _clearCart,
            onCharge: _charge,
            onCategoryChanged: (c) => setState(() => _selectedCategory = c),
            onSearchChanged: (v) => setState(() => _searchQuery = v),
            onCashChanged: (v) =>
                setState(() => _cashReceived = double.tryParse(v) ?? 0),
          );
        }

        return _DesktopLayout(
          branding: branding,
          cs: cs,
          products: filtered,
          allProducts: products,
          categories: categories,
          cart: _cart,
          totalItems: _totalItems,
          total: _total,
          cashReceived: _cashReceived,
          change: _change,
          canCharge: _canCharge,
          selectedCategory: _selectedCategory,
          searchQuery: _searchQuery,
          searchCtrl: _searchCtrl,
          cashCtrl: _cashCtrl,
          salesTotal: _salesTotal,
          transactionCount: _transactionCount,
          onAddToCart: _addToCart,
          onRemoveFromCart: _removeFromCart,
          onQtyChanged: _updateQty,
          onClearCart: _clearCart,
          onCharge: _charge,
          onCategoryChanged: (c) => setState(() => _selectedCategory = c),
          onSearchChanged: (v) => setState(() => _searchQuery = v),
          onCashChanged: (v) =>
              setState(() => _cashReceived = double.tryParse(v) ?? 0),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  DESKTOP LAYOUT
// ─────────────────────────────────────────────────────────────
class _DesktopLayout extends StatelessWidget {
  final BrandingState branding;
  final ColorScheme cs;
  final List<Product> products;
  final List<Product> allProducts;
  final List<String> categories;
  final List<CartItem> cart;
  final int totalItems;
  final double total, cashReceived, change, salesTotal;
  final bool canCharge;
  final String selectedCategory, searchQuery;
  final TextEditingController searchCtrl, cashCtrl;
  final int transactionCount;
  final ValueChanged<Product> onAddToCart;
  final ValueChanged<int> onRemoveFromCart;
  final ValueChanged<String> onCategoryChanged, onSearchChanged;
  final void Function(int, int) onQtyChanged;
  final VoidCallback onClearCart, onCharge;
  final ValueChanged<String> onCashChanged;

  const _DesktopLayout({
    required this.branding,
    required this.cs,
    required this.products,
    required this.allProducts,
    required this.categories,
    required this.cart,
    required this.totalItems,
    required this.total,
    required this.cashReceived,
    required this.change,
    required this.canCharge,
    required this.selectedCategory,
    required this.searchQuery,
    required this.searchCtrl,
    required this.cashCtrl,
    required this.salesTotal,
    required this.transactionCount,
    required this.onAddToCart,
    required this.onRemoveFromCart,
    required this.onQtyChanged,
    required this.onClearCart,
    required this.onCharge,
    required this.onCategoryChanged,
    required this.onSearchChanged,
    required this.onCashChanged,
  });

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          flex: 3,
          child: _ProductPanel(
            branding: branding,
            cs: cs,
            products: products,
            allProducts: allProducts,
            categories: categories,
            cart: cart,
            selectedCategory: selectedCategory,
            searchQuery: searchQuery,
            searchCtrl: searchCtrl,
            salesTotal: salesTotal,
            transactionCount: transactionCount,
            totalItems: totalItems,
            onAddToCart: onAddToCart,
            onCategoryChanged: onCategoryChanged,
            onSearchChanged: onSearchChanged,
            isNarrow: MediaQuery.of(context).size.width < 850,
          ),
        ),
        Container(width: 1, color: cs.outlineVariant),
        SizedBox(
          width: 340,
          child: _CartPanel(
            branding: branding,
            cs: cs,
            cart: cart,
            totalItems: totalItems,
            total: total,
            cashReceived: cashReceived,
            change: change,
            canCharge: canCharge,
            cashCtrl: cashCtrl,
            onRemoveFromCart: onRemoveFromCart,
            onQtyChanged: onQtyChanged,
            onClearCart: onClearCart,
            onCharge: onCharge,
            onCashChanged: onCashChanged,
          ),
        ),
      ]);
}

// ─────────────────────────────────────────────────────────────
//  MOBILE LAYOUT
// ─────────────────────────────────────────────────────────────
class _MobileLayout extends StatefulWidget {
  // ... keep all the same fields ...
  final BrandingState branding;
  final ColorScheme cs;
  final List<Product> products;
  final List<Product> allProducts;
  final List<String> categories;
  final List<CartItem> cart;
  final int totalItems;
  final double total, cashReceived, change, salesTotal;
  final bool canCharge;
  final String selectedCategory, searchQuery;
  final TextEditingController searchCtrl, cashCtrl;
  final int transactionCount;
  final ValueChanged<Product> onAddToCart;
  final ValueChanged<int> onRemoveFromCart;
  final ValueChanged<String> onCategoryChanged, onSearchChanged;
  final void Function(int, int) onQtyChanged;
  final VoidCallback onClearCart, onCharge;
  final ValueChanged<String> onCashChanged;

  const _MobileLayout({
    required this.branding,
    required this.cs,
    required this.products,
    required this.allProducts,
    required this.categories,
    required this.cart,
    required this.totalItems,
    required this.total,
    required this.cashReceived,
    required this.change,
    required this.canCharge,
    required this.selectedCategory,
    required this.searchQuery,
    required this.searchCtrl,
    required this.cashCtrl,
    required this.salesTotal,
    required this.transactionCount,
    required this.onAddToCart,
    required this.onRemoveFromCart,
    required this.onQtyChanged,
    required this.onClearCart,
    required this.onCharge,
    required this.onCategoryChanged,
    required this.onSearchChanged,
    required this.onCashChanged,
  });

  @override
  State<_MobileLayout> createState() => _MobileLayoutState();
}

class _MobileLayoutState extends State<_MobileLayout> {
    final _cartTicker = ValueNotifier<int>(0);  // ← just a counter to trigger rebuilds

    void _tick() => _cartTicker.value++;


    @override
    void dispose() {
      _cartTicker.dispose();
      super.dispose();
    }

    @override
    void didUpdateWidget(_MobileLayout old) {
      super.didUpdateWidget(old);
      _tick(); // parent rebuilt (e.g. product added) → notify sheet
    }

   void _openCart() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        minChildSize: 0.4,
        builder: (_, ctrl) => Container(
          decoration: BoxDecoration(
            color: widget.cs.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: ValueListenableBuilder<int>(   // ← listens to ticker
            valueListenable: _cartTicker,
            builder: (_, __, ___) => _CartPanel(
              branding: widget.branding,
              cs: widget.cs,
              cart: widget.cart,
              totalItems: widget.totalItems,
              total: widget.total,
              cashReceived: widget.cashReceived,
              change: widget.change,
              canCharge: widget.canCharge,
              cashCtrl: widget.cashCtrl,
              onRemoveFromCart: (id) {
                widget.onRemoveFromCart(id);
                _tick();
              },
              onQtyChanged: (id, d) {
                widget.onQtyChanged(id, d);
                _tick();
              },
              onClearCart: () {
                widget.onClearCart();
                _tick();
              },
              onCharge: () {
                Navigator.pop(ctx);          // ← close sheet FIRST
                Future.microtask(() =>       // ← then charge after sheet is fully gone
                    widget.onCharge());
              },
              onCashChanged: (v) {
                widget.onCashChanged(v);
                _tick();
              },
              scrollController: ctrl,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.branding.resolvedAccent;
    return Stack(children: [
      Column(children: [
        Expanded(
          child: _ProductPanel(
            branding: widget.branding,
            cs: widget.cs,
            products: widget.products,
            allProducts: widget.allProducts,
            categories: widget.categories,
            cart: widget.cart,
            selectedCategory: widget.selectedCategory,
            searchQuery: widget.searchQuery,
            searchCtrl: widget.searchCtrl,
            salesTotal: widget.salesTotal,
            transactionCount: widget.transactionCount,
            totalItems: widget.totalItems,
            onAddToCart: (p) {
              widget.onAddToCart(p);
              _tick();   // ← notify sheet when product added from grid
            },
            onCategoryChanged: widget.onCategoryChanged,
            onSearchChanged: widget.onSearchChanged,
            isNarrow: MediaQuery.of(context).size.width < 850,
          ),
        ),
        const SizedBox(height: 58),
      ]),
      Positioned(
        bottom: 0,
        left: 0,
        right: 0,
        child: GestureDetector(
          onTap: _openCart,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: accent,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withOpacity(0.2), blurRadius: 16)
              ],
            ),
            child: Row(children: [
              const Icon(Icons.shopping_cart_outlined,
                  color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Text(
                  '${widget.totalItems} item${widget.totalItems != 1 ? 's' : ''}',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text('₱${widget.total.toStringAsFixed(2)}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16)),
              const SizedBox(width: 6),
              const Icon(Icons.keyboard_arrow_up_rounded,
                  color: Colors.white),
            ]),
          ),
        ),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────
//  PRODUCT PANEL
// ─────────────────────────────────────────────────────────────
class _ProductPanel extends StatelessWidget {
  final BrandingState branding;
  final ColorScheme cs;
  final List<Product> products;
  final List<Product> allProducts;
  final List<String> categories;
  final List<CartItem> cart;
  final String selectedCategory, searchQuery;
  final TextEditingController searchCtrl;
  final double salesTotal;
  final int transactionCount, totalItems;
  final ValueChanged<Product> onAddToCart;
  final ValueChanged<String> onCategoryChanged, onSearchChanged;
  final bool isNarrow;

  const _ProductPanel({
    required this.branding,
    required this.cs,
    required this.products,
    required this.allProducts,
    required this.categories,
    required this.cart,
    required this.selectedCategory,
    required this.searchQuery,
    required this.searchCtrl,
    required this.salesTotal,
    required this.transactionCount,
    required this.totalItems,
    required this.onAddToCart,
    required this.onCategoryChanged,
    required this.onSearchChanged,
    required this.isNarrow,
  });

  @override
  Widget build(BuildContext context) {
    final accent = branding.resolvedAccent;
    return Column(children: [
      // Header
      Container(
        padding: const EdgeInsets.fromLTRB(20, 48, 20, 12),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(bottom: BorderSide(color: cs.outlineVariant)),
        ),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Register',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: cs.onSurface)),
              Text('${allProducts.length} products available',
                  style: TextStyle(fontSize: 12, color: cs.outline)),
            ]),
            const Spacer(),
            if (!isNarrow) ...[
              _Chip(
                  label: 'Sales',
                  value: '₱${salesTotal.toStringAsFixed(0)}',
                  accent: accent),
              const SizedBox(width: 6),
              _Chip(
                  label: 'Txns',
                  value: '$transactionCount',
                  accent: accent),
              const SizedBox(width: 6),
              _Chip(label: 'Cart', value: '$totalItems', accent: accent),
            ],
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: searchCtrl,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search products or scan barcode…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        searchCtrl.clear();
                        onSearchChanged('');
                      })
                  : Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(Icons.qr_code_scanner,
                          size: 20, color: cs.outline)),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10)),
              filled: true,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          ),
        ]),
      ),

      // Category chips
      SizedBox(
        height: 46,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          itemCount: categories.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, i) {
            final cat = categories[i];
            final sel = cat == selectedCategory;
            final onAccent =
                accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;
            return GestureDetector(
              onTap: () => onCategoryChanged(cat),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color:
                      sel ? accent : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(cat,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            sel ? FontWeight.w700 : FontWeight.w400,
                        color: sel
                            ? onAccent
                            : cs.onSurface.withOpacity(0.65))),
              ),
            );
          },
        ),
      ),

      // Grid
      Expanded(
        child: allProducts.isEmpty
            ? _EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'No products yet',
                subtitle: 'Go to Inventory to add products',
                cs: cs)
            : products.isEmpty
                ? _EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'No products found',
                    subtitle: searchQuery.isNotEmpty
                        ? '"$searchQuery"'
                        : 'Try another category',
                    cs: cs)
                : GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 190,
                      mainAxisExtent: 150,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: products.length,
                    itemBuilder: (_, i) {
                      final p = products[i];
                      final inCart =
                          cart.any((c) => c.product.id == p.id);
                      final qty = inCart
                          ? cart
                              .firstWhere((c) => c.product.id == p.id)
                              .qty
                          : 0;
                      return _ProductCard(
                        product: p,
                        accent: accent,
                        inCart: inCart,
                        cartQty: qty,
                        onTap: () => onAddToCart(p),
                      );
                    },
                  ),
      ),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────
//  CART PANEL
// ─────────────────────────────────────────────────────────────
class _CartPanel extends StatelessWidget {
  final BrandingState branding;
  final ColorScheme cs;
  final List<CartItem> cart;
  final int totalItems;
  final double total, cashReceived, change;
  final bool canCharge;
  final TextEditingController cashCtrl;
  final ValueChanged<int> onRemoveFromCart;
  final void Function(int, int) onQtyChanged;
  final VoidCallback onClearCart, onCharge;
  final ValueChanged<String> onCashChanged;
  final ScrollController? scrollController;

  const _CartPanel({
    required this.branding,
    required this.cs,
    required this.cart,
    required this.totalItems,
    required this.total,
    required this.cashReceived,
    required this.change,
    required this.canCharge,
    required this.cashCtrl,
    required this.onRemoveFromCart,
    required this.onQtyChanged,
    required this.onClearCart,
    required this.onCharge,
    required this.onCashChanged,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final accent = branding.resolvedAccent;
    final short = cashReceived > 0 && cashReceived < total;
    final onAccent =
        accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;

    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(bottom: BorderSide(color: cs.outlineVariant)),
        ),
        child: Row(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cart',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface)),
            if (cart.isNotEmpty)
              Text('$totalItems item${totalItems != 1 ? 's' : ''}',
                  style: TextStyle(fontSize: 11, color: cs.outline)),
          ]),
          const Spacer(),
          if (cart.isNotEmpty)
            TextButton.icon(
              onPressed: onClearCart,
              icon: const Icon(Icons.delete_sweep_outlined, size: 15),
              label: const Text('Clear'),
              style: TextButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  padding: EdgeInsets.zero,
                  textStyle: const TextStyle(fontSize: 12)),
            ),
        ]),
      ),

      Expanded(
        child: cart.isEmpty
            ? Center(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.shopping_cart_outlined,
                          size: 52, color: cs.outlineVariant),
                      const SizedBox(height: 10),
                      Text('Cart is empty',
                          style: TextStyle(color: cs.outline)),
                      const SizedBox(height: 4),
                      Text('Tap a product to add it',
                          style: TextStyle(
                              fontSize: 12, color: cs.outlineVariant)),
                    ]),
              )
            : ListView.separated(
                controller: scrollController,
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: cart.length,
                separatorBuilder: (_, __) => Divider(
                    indent: 16,
                    endIndent: 16,
                    color: cs.outlineVariant.withOpacity(0.4)),
                itemBuilder: (_, i) => _CartTile(
                  item: cart[i],
                  accent: accent,
                  onRemove: () => onRemoveFromCart(cart[i].product.id),
                  onQtyChanged: (d) =>
                      onQtyChanged(cart[i].product.id, d),
                ),
              ),
      ),

      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withOpacity(0.3),
          border: Border(top: BorderSide(color: cs.outlineVariant)),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                Text('Subtotal',
                    style: TextStyle(color: cs.outline, fontSize: 13)),
                Text('₱${total.toStringAsFixed(2)}',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: cs.onSurface)),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: cashCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))
                ],
                onChanged: onCashChanged,
                decoration: InputDecoration(
                  labelText: 'Cash Received',
                  prefixText: '₱ ',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8)),
                  filled: true,
                  isDense: true,
                ),
              ),
              if (cashReceived >= total && cashReceived > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: accent.withOpacity(0.25)),
                  ),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Change',
                            style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w600,
                                fontSize: 13)),
                        Text('₱${change.toStringAsFixed(2)}',
                            style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w800,
                                fontSize: 15)),
                      ]),
                ),
              ] else if (short) ...[
                const SizedBox(height: 6),
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Short by',
                          style: TextStyle(
                              fontSize: 12, color: Colors.redAccent)),
                      Text(
                          '₱${(total - cashReceived).toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontSize: 12,
                              color: Colors.redAccent,
                              fontWeight: FontWeight.w700)),
                    ]),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: canCharge ? onCharge : null,
                icon: const Icon(Icons.check_circle_outline_rounded,
                    size: 18),
                label: Text(
                  cart.isEmpty
                      ? 'Cart is empty'
                      : 'Charge  ₱${total.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: onAccent,
                  disabledBackgroundColor:
                      cs.outlineVariant.withOpacity(0.25),
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ]),
      ),
    ]);
  }
}

// ─── Product Card ─────────────────────────────────────────────
class _ProductCard extends StatelessWidget {
  final Product product;
  final Color accent;
  final bool inCart;
  final int cartQty;
  final VoidCallback onTap;

  const _ProductCard({
    required this.product,
    required this.accent,
    required this.inCart,
    required this.cartQty,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final outOfStock = product.stock <= 0;
    final availMode = _isAvailableMode(product);
    final onAccent =
        accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;

    String categoryValue = 'Other';
    product.customFields.forEach((key, value) {
      if (key.toLowerCase() == 'category') categoryValue = value;
    });

    return GestureDetector(
      onTap: outOfStock ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: outOfStock
              ? cs.surfaceContainerHighest.withOpacity(0.35)
              : inCart
                  ? accent.withOpacity(0.08)
                  : cs.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: outOfStock
                ? cs.outlineVariant.withOpacity(0.4)
                : inCart
                    ? accent
                    : cs.outlineVariant,
            width: inCart ? 1.5 : 1,
          ),
          boxShadow: inCart
              ? [BoxShadow(color: accent.withOpacity(0.15), blurRadius: 8)]
              : [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.03), blurRadius: 4)
                ],
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: outOfStock
                          ? cs.outlineVariant.withOpacity(0.25)
                          : accent.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      categoryValue,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: outOfStock ? cs.outline : accent,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                if (inCart)
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                        color: accent, shape: BoxShape.circle),
                    child: Center(
                      child: Text('$cartQty',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: onAccent)),
                    ),
                  )
                else if (outOfStock)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text('OUT',
                        style: TextStyle(
                            fontSize: 8,
                            color: Colors.redAccent,
                            fontWeight: FontWeight.w700)),
                  ),
              ]),
              const Spacer(),
              Text(
                product.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: outOfStock ? cs.outline : cs.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                Text('₱${product.price.toStringAsFixed(0)}',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: outOfStock ? cs.outline : accent)),
                // ── Stock label adapts to mode ──
                if (availMode)
                  Text(
                    outOfStock ? 'Out' : 'Available',
                    style: TextStyle(
                      fontSize: 10,
                      color: outOfStock
                          ? Colors.redAccent
                          : Colors.green,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  Text(
                    '${product.stock} left',
                    style: TextStyle(
                      fontSize: 10,
                      color: product.stock < 5
                          ? Colors.orangeAccent
                          : cs.outline,
                      fontWeight: product.stock < 5
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
              ]),
            ]),
      ),
    );
  }
}

// ─── Cart Tile ────────────────────────────────────────────────
class _CartTile extends StatelessWidget {
  final CartItem item;
  final Color accent;
  final VoidCallback onRemove;
  final ValueChanged<int> onQtyChanged;

  const _CartTile({
    required this.item,
    required this.accent,
    required this.onRemove,
    required this.onQtyChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final availMode = _isAvailableMode(item.product);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.product.name,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            Text('₱${item.product.price.toStringAsFixed(2)} × ${item.qty}',
                style: TextStyle(fontSize: 11, color: cs.outline)),
          ]),
        ),
        // Hide qty controls for available-mode products
        if (!availMode) ...[
          _QtyBtn(Icons.remove, () => onQtyChanged(-1), accent),
          SizedBox(
            width: 30,
            child: Text('${item.qty}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14)),
          ),
          _QtyBtn(Icons.add, () => onQtyChanged(1), accent),
          const SizedBox(width: 8),
        ] else
          const SizedBox(width: 8),
        SizedBox(
          width: 60,
          child: Text('₱${item.subtotal.toStringAsFixed(0)}',
              textAlign: TextAlign.right,
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: accent,
                  fontSize: 13)),
        ),
        InkWell(
          onTap: onRemove,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child:
                Icon(Icons.close_rounded, size: 15, color: cs.outline),
          ),
        ),
      ]),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color accent;
  const _QtyBtn(this.icon, this.onTap, this.accent);

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
              color: accent.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6)),
          child: Icon(icon, size: 14, color: accent),
        ),
      );
}

// ─── Small widgets ────────────────────────────────────────────
class _Chip extends StatelessWidget {
  final String label, value;
  final Color accent;
  const _Chip(
      {required this.label, required this.value, required this.accent});

  @override
  Widget build(BuildContext context) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
            color: accent.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8)),
        child: Column(children: [
          Text(value,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: accent)),
          Text(label,
              style: TextStyle(
                  fontSize: 9,
                  color: accent.withOpacity(0.65),
                  fontWeight: FontWeight.w500)),
        ]),
      );
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final ColorScheme cs;
  const _EmptyState(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.cs});

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 52, color: cs.outlineVariant),
          const SizedBox(height: 12),
          Text(title,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: cs.outline)),
          const SizedBox(height: 4),
          Text(subtitle,
              style: TextStyle(
                  fontSize: 12,
                  color: cs.outlineVariant,
                  fontStyle: FontStyle.italic)),
        ]),
      );
}

// ─────────────────────────────────────────────────────────────
//  RECEIPT DIALOG
// ─────────────────────────────────────────────────────────────
class _ReceiptDialog extends StatelessWidget {
  final List<CartItem> cart;
  final double total, cash, change;
  final int transactionNo;
  final VoidCallback onDone;

  const _ReceiptDialog({
    required this.cart,
    required this.total,
    required this.cash,
    required this.change,
    required this.transactionNo,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final branding = context.read<BrandingBloc>().state;
    final accent = branding.resolvedAccent;
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final onAccent =
        accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;

    final screenHeight = MediaQuery.of(context).size.height;
    final dialogMaxHeight =
        screenHeight < 600 ? screenHeight * 0.95 : 580.0;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: 360, maxHeight: dialogMaxHeight),
        child: Column(children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: accent,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Column(children: [
              Icon(Icons.check_circle_rounded, size: 44, color: onAccent),
              const SizedBox(height: 8),
              Text(
                branding.businessName.isEmpty
                    ? 'My Store'
                    : branding.businessName,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: onAccent),
              ),
              const SizedBox(height: 2),
              Text(
                'Txn #${transactionNo.toString().padLeft(4, '0')}  ·  '
                '${now.day}/${now.month}/${now.year}  ${now.hour}:${now.minute.toString().padLeft(2, '0')}',
                style: TextStyle(
                    fontSize: 11, color: onAccent.withOpacity(0.7)),
              ),
            ]),
          ),

          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Column(
                  children: cart
                      .map((i) => Padding(
                            padding:
                                const EdgeInsets.symmetric(vertical: 3),
                            child: Row(children: [
                              Expanded(
                                  child: Text(
                                      '${i.product.name} × ${i.qty}',
                                      style:
                                          const TextStyle(fontSize: 13))),
                              Text('₱${i.subtotal.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                            ]),
                          ))
                      .toList()),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(children: [
              const Divider(),
              _RR('Total', '₱${total.toStringAsFixed(2)}', cs,
                  bold: true),
              const SizedBox(height: 2),
              _RR('Cash Received', '₱${cash.toStringAsFixed(2)}', cs),
              const SizedBox(height: 2),
              _RR('Change', '₱${change.toStringAsFixed(2)}', cs,
                  color: accent),
            ]),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: onDone,
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
              label: const Text('New Transaction',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: onAccent,
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _RR extends StatelessWidget {
  final String label, value;
  final ColorScheme cs;
  final bool bold;
  final Color? color;
  const _RR(this.label, this.value, this.cs,
      {this.bold = false, this.color});

  @override
  Widget build(BuildContext context) {
    final s = TextStyle(
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        fontSize: bold ? 15 : 13,
        color: color ?? (bold ? cs.onSurface : cs.outline));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
        Text(label, style: s),
        Text(value, style: s),
      ]),
    );
  }
}