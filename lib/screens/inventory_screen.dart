import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/branding/branding_bloc.dart';
import '../blocs/branding/branding_state.dart';
import '../blocs/inventory/inventory_bloc.dart';
import '../blocs/inventory/inventory_event.dart';
import '../blocs/inventory/inventory_state.dart';
import '../models/product.dart';
import '../models/form_field.dart';

import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

// ── Stock mode key stored as a custom attribute ───────────────
const _kStockModeKey = '__stockMode__';
const _kStockModeQty = 'qty';
const _kStockModeAvailable = 'available';

// ── Helper: read stock mode from a product ────────────────────
String _stockMode(Product p) =>
    p.customFields[_kStockModeKey] ?? _kStockModeQty;

bool _isAvailableMode(Product p) => _stockMode(p) == _kStockModeAvailable;

// ─────────────────────────────────────────────────────────────
//  INVENTORY SCREEN
// ─────────────────────────────────────────────────────────────
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  String _search = '';
  String _sortBy = 'name';
  bool _sortAsc = true;
  String _filterCategory = 'All';
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    context.read<InventoryBloc>().add(const LoadInventory());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<FormFields> _getCustomFields() {
    final state = context.read<InventoryBloc>().state;
    if (state is InventoryLoaded && state.customFields.isNotEmpty) {
      return state.customFields;
    }
    return FormFields.defaults;
  }

  List<String> _getCategories(List<FormFields> fields) {
    final cats = <String>['All'];
    for (final f in fields) {
      if (f.type == FieldType.dropdown && f.label.toLowerCase() == 'category') {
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

  List<Product> _process(List<Product> all, List<FormFields> fields) {
    final barcodeLabel = _findLabelByType(fields, FieldType.barcode);
    final categoryLabel =
        _findLabelByType(fields, FieldType.dropdown, preferLabel: 'category');

    var list = all.where((p) {
      final matchesSearch =
          p.name.toLowerCase().contains(_search.toLowerCase()) ||
              (barcodeLabel != null &&
                  (p.customFields[barcodeLabel] ?? '')
                      .toLowerCase()
                      .contains(_search.toLowerCase()));

      final matchesCat = _filterCategory == 'All' ||
          (categoryLabel != null
              ? (p.customFields[categoryLabel] ?? 'Other') == _filterCategory
              : true);

      return matchesSearch && matchesCat;
    }).toList();

    list.sort((a, b) {
      int cmp;
      switch (_sortBy) {
        case 'price':
          cmp = a.price.compareTo(b.price);
          break;
        case 'stock':
          cmp = a.stock.compareTo(b.stock);
          break;
        default:
          cmp = a.name.compareTo(b.name);
      }
      return _sortAsc ? cmp : -cmp;
    });

    return list;
  }

  @override
  Widget build(BuildContext context) {
    final branding = context.watch<BrandingBloc>().state;
    final cs = Theme.of(context).colorScheme;
    final accent = branding.resolvedAccent;
    final isNarrow = MediaQuery.of(context).size.width < 680;

    return BlocBuilder<InventoryBloc, InventoryState>(
      builder: (context, state) {
        final all = state is InventoryLoaded ? state.products : <Product>[];
        final customFields = _getCustomFields();
        final categories = _getCategories(customFields);
        final processed = _process(all, customFields);

        // Low stock only counts qty-mode products
        final lowStock = all
            .where((p) =>
                !_isAvailableMode(p) && p.stock < 5 && p.stock >= 0)
            .length;

        if (!categories.contains(_filterCategory) &&
            _filterCategory != 'All') {
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => setState(() => _filterCategory = 'All'));
        }

        return Scaffold(
          backgroundColor: cs.surface,
                  body: SafeArea(
            child: Column(children: [
              _buildHeader(cs, accent, all.length, lowStock,
                  isNarrow: isNarrow, categories: categories),
              Expanded(
                child: all.isEmpty
                    ? _buildEmptyState(cs, accent, customFields)
                    : processed.isEmpty
                        ? _buildNoResults(cs)
                        : _buildResponsiveTable(
                            processed, cs, accent, customFields),
              ),
            ]),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showProductDialog(context, branding, cs,
                customFields: customFields),
            backgroundColor: accent,
            foregroundColor:
                accent.computeLuminance() > 0.5 ? Colors.black : Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Product',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        );
      },
    );
  }

  // ── HEADER ─────────────────────────────────────────────────
  Widget _buildHeader(ColorScheme cs, Color accent, int total, int lowStock,
      {required bool isNarrow, required List<String> categories}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Inventory',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: cs.onSurface)),
              Text('$total product${total != 1 ? 's' : ''}',
                  style: TextStyle(fontSize: 12, color: cs.outline)),
            ]),
          ),
          _StatBadge(label: 'Total', value: '$total', accent: accent),
          const SizedBox(width: 6),
          if (lowStock > 0)
            _StatBadge(
                label: 'Low Stock',
                value: '$lowStock',
                accent: Colors.orangeAccent),
        ]),
        const SizedBox(height: 12),

        if (isNarrow) ...[
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: 'Search products…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _search.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _search = '');
                      })
                  : null,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              filled: true,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            PopupMenuButton<String>(
              tooltip: 'Sort',
              initialValue: _sortBy,
              onSelected: (v) => setState(() {
                if (_sortBy == v) {
                  _sortAsc = !_sortAsc;
                } else {
                  _sortBy = v;
                  _sortAsc = true;
                }
              }),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'name', child: Text('Sort by Name')),
                const PopupMenuItem(
                    value: 'price', child: Text('Sort by Price')),
                const PopupMenuItem(
                    value: 'stock', child: Text('Sort by Stock')),
              ],
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: cs.outlineVariant),
                  borderRadius: BorderRadius.circular(10),
                  color: cs.surfaceContainerHighest,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      _sortAsc
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: 16,
                      color: cs.onSurface),
                  const SizedBox(width: 4),
                  Text(
                      _sortBy == 'name'
                          ? 'Name'
                          : _sortBy == 'price'
                              ? 'Price'
                              : 'Stock',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500)),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CategoryFilterButton(
                selected: _filterCategory,
                categories: categories,
                onSelected: (v) => setState(() => _filterCategory = v),
                cs: cs,
              ),
            ),
          ]),
        ] else ...[
          Row(children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                  hintText: 'Search products…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _search.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _search = '');
                          })
                      : null,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                  filled: true,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                ),
              ),
            ),
            const SizedBox(width: 10),
            PopupMenuButton<String>(
              tooltip: 'Sort',
              initialValue: _sortBy,
              onSelected: (v) => setState(() {
                if (_sortBy == v) {
                  _sortAsc = !_sortAsc;
                } else {
                  _sortBy = v;
                  _sortAsc = true;
                }
              }),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'name', child: Text('Sort by Name')),
                const PopupMenuItem(
                    value: 'price', child: Text('Sort by Price')),
                const PopupMenuItem(
                    value: 'stock', child: Text('Sort by Stock')),
              ],
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: cs.outlineVariant),
                  borderRadius: BorderRadius.circular(10),
                  color: cs.surfaceContainerHighest,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      _sortAsc
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: 16,
                      color: cs.onSurface),
                  const SizedBox(width: 4),
                  Text(
                      _sortBy == 'name'
                          ? 'Name'
                          : _sortBy == 'price'
                              ? 'Price'
                              : 'Stock',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500)),
                ]),
              ),
            ),
            const SizedBox(width: 8),
            _CategoryFilterButton(
              selected: _filterCategory,
              categories: categories,
              onSelected: (v) => setState(() => _filterCategory = v),
              cs: cs,
            ),
          ]),
        ]
      ]),
    );
  }

  // ── RESPONSIVE TABLE ───────────────────────────────────────
  Widget _buildResponsiveTable(List<Product> products, ColorScheme cs,
      Color accent, List<FormFields> customFields) {
    final barcodeLabel = _findLabelByType(customFields, FieldType.barcode);
    final categoryLabel = _findLabelByType(customFields, FieldType.dropdown,
        preferLabel: 'category');

    final extraColumns = customFields
        .where((f) => f.label != categoryLabel && f.label != barcodeLabel)
        .toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final double minRequiredWidth = 56.0
            + 160.0
            + (categoryLabel != null ? 110.0 : 0.0)
            + 100.0
            + 100.0 // stock column
            + (barcodeLabel != null ? 110.0 : 0.0)
            + (extraColumns.length * 110.0)
            + 108.0
            + 40.0;

        final bool isScrollable = minRequiredWidth > constraints.maxWidth;

        Widget tableContent = Column(children: [
          // Header
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withOpacity(0.4),
              border: Border(bottom: BorderSide(color: cs.outlineVariant)),
            ),
            child: Row(children: [
              _TableCell(
                  isScrollable: isScrollable,
                  width: 56,
                  flex: 0,
                  child: const SizedBox()),
              _TableCell(
                  isScrollable: isScrollable,
                  width: 160,
                  flex: 3,
                  child: _ColHeader('Product', cs)),
              if (categoryLabel != null)
                _TableCell(
                    isScrollable: isScrollable,
                    width: 110,
                    flex: 2,
                    child: _ColHeader(categoryLabel, cs)),
              _TableCell(
                  isScrollable: isScrollable,
                  width: 100,
                  flex: 2,
                  child: _ColHeader('Price', cs)),
              // ── Stock column header ──
              _TableCell(
                  isScrollable: isScrollable,
                  width: 100,
                  flex: 2,
                  child: _ColHeader('Stock', cs)),
              if (barcodeLabel != null)
                _TableCell(
                    isScrollable: isScrollable,
                    width: 110,
                    flex: 2,
                    child: _ColHeader(barcodeLabel, cs)),
              ...extraColumns.map((f) => _TableCell(
                  isScrollable: isScrollable,
                  width: 110,
                  flex: 2,
                  child: _ColHeader(f.label, cs))),
              _TableCell(
                  isScrollable: isScrollable,
                  width: 68,
                  flex: 0,
                  paddingRight: 0,
                  alignment: Alignment.centerRight,
                  child: const SizedBox()),
            ]),
          ),
          // Rows
          Expanded(
            child: ListView.separated(
              itemCount: products.length,
              separatorBuilder: (_, __) => Divider(
                  height: 0,
                  color: cs.outlineVariant.withOpacity(0.5)),
              itemBuilder: (_, i) => _ResponsiveRow(
                product: products[i],
                accent: accent,
                cs: cs,
                barcodeLabel: barcodeLabel,
                categoryLabel: categoryLabel,
                extraColumns: extraColumns,
                isScrollable: isScrollable,
                onEdit: () => _showProductDialog(context,
                    context.read<BrandingBloc>().state, cs,
                    product: products[i], customFields: customFields),
                onDelete: () => _confirmDelete(context, products[i]),
              ),
            ),
          ),
        ]);

        if (isScrollable) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: minRequiredWidth, child: tableContent),
          );
        } else {
          return tableContent;
        }
      },
    );
  }

  // ── EMPTY / NO RESULTS ────────────────────────────────────
  Widget _buildEmptyState(
      ColorScheme cs, Color accent, List<FormFields> customFields) {
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.inventory_2_outlined, size: 64, color: cs.outlineVariant),
        const SizedBox(height: 16),
        Text('No products yet',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: cs.outline)),
        const SizedBox(height: 6),
        Text('Tap the button below to add your first product',
            style: TextStyle(fontSize: 13, color: cs.outlineVariant)),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => _showProductDialog(
              context, context.read<BrandingBloc>().state, cs,
              customFields: customFields),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Product'),
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor:
                accent.computeLuminance() > 0.5 ? Colors.black : Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ]),
    );
  }

  Widget _buildNoResults(ColorScheme cs) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.search_off_rounded, size: 52, color: cs.outlineVariant),
          const SizedBox(height: 10),
          Text('No products found',
              style: TextStyle(color: cs.outline, fontSize: 15)),
          const SizedBox(height: 4),
          Text('"$_search"',
              style: TextStyle(
                  color: cs.outlineVariant,
                  fontSize: 12,
                  fontStyle: FontStyle.italic)),
        ]),
      );

  void _showProductDialog(
      BuildContext ctx, BrandingState branding, ColorScheme cs,
      {Product? product, required List<FormFields> customFields}) {
    showDialog(
      context: ctx,
      builder: (_) => BlocProvider.value(
        value: ctx.read<InventoryBloc>(),
        child: _ProductDialog(
          product: product,
          customFields: customFields,
          cs: cs,
          accent: branding.resolvedAccent,
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext ctx, Product product) {
    showDialog(
      context: ctx,
      builder: (_) => AlertDialog(
        title: const Text('Delete Product',
            style: TextStyle(fontWeight: FontWeight.w700)),
        content: Text(
            'Are you sure you want to delete "${product.name}"? This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              ctx.read<InventoryBloc>().add(DeleteProduct(product.id));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                content: Text('"${product.name}" removed'),
                behavior: SnackBarBehavior.floating,
              ));
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  PRODUCT DIALOG
// ─────────────────────────────────────────────────────────────
class _ProductDialog extends StatefulWidget {
  final Product? product;
  final List<FormFields> customFields;
  final ColorScheme cs;
  final Color accent;

  const _ProductDialog({
    this.product,
    required this.customFields,
    required this.cs,
    required this.accent,
  });

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  late TextEditingController _nameCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _stockCtrl;
  final Map<String, TextEditingController> _textCtrls = {};
  final Map<String, bool> _toggleValues = {};
  final Map<String, String> _dropdownValues = {};
  Uint8List? _imageBytes;
  final _formKey = GlobalKey<FormState>();

  // ── Stock mode state ──────────────────────────────────────
  late String _stockModeValue; // 'qty' or 'available'
  late bool _isAvailable;      // used when mode = 'available'

  bool get _isQtyMode => _stockModeValue == _kStockModeQty;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _priceCtrl = TextEditingController(
        text: p != null ? p.price.toStringAsFixed(2) : '');

    // Detect existing stock mode
    _stockModeValue = p?.customFields[_kStockModeKey] ?? _kStockModeQty;

    if (_isQtyMode) {
      _stockCtrl =
          TextEditingController(text: p != null ? '${p.stock}' : '');
      _isAvailable = true;
    } else {
      _stockCtrl = TextEditingController(text: '');
      _isAvailable = (p?.stock ?? 1) > 0;
    }

    _imageBytes =
        p?.imageBytes != null ? Uint8List.fromList(p!.imageBytes!) : null;

    for (final f in widget.customFields) {
      if (f.type == FieldType.toggle) {
        _toggleValues[f.label] =
            (p?.customFields[f.label] == 'true') ? true : false;
      } else if (f.type == FieldType.dropdown) {
        _dropdownValues[f.label] = p?.customFields[f.label] ??
            (f.options.isNotEmpty ? f.options.first : '');
      } else {
        _textCtrls[f.label] =
            TextEditingController(text: p?.customFields[f.label] ?? '');
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _stockCtrl.dispose();
    for (final c in _textCtrls.values) c.dispose();
    super.dispose();
  }

  bool get _isEdit => widget.product != null;

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final customFieldsMap = <String, String>{};

    // Save stock mode
    customFieldsMap[_kStockModeKey] = _stockModeValue;

    for (final f in widget.customFields) {
      if (f.type == FieldType.toggle) {
        customFieldsMap[f.label] =
            (_toggleValues[f.label] ?? false).toString();
      } else if (f.type == FieldType.dropdown) {
        customFieldsMap[f.label] = _dropdownValues[f.label] ?? '';
      } else {
        customFieldsMap[f.label] =
            _textCtrls[f.label]?.text.trim() ?? '';
      }
    }

    final attributes = customFieldsMap.entries
        .map((e) => ProductAttribute()
          ..key = e.key
          ..value = e.value)
        .toList();

    // Determine stock value based on mode
    final int stockValue = _isQtyMode
        ? (int.tryParse(_stockCtrl.text) ?? 0)
        : (_isAvailable ? 1 : 0);

    final product = Product()
      ..name = _nameCtrl.text.trim()
      ..price = double.tryParse(_priceCtrl.text) ?? 0.0
      ..stock = stockValue
      ..imageBytes = _imageBytes?.toList()
      ..customAttributes = attributes;

    if (_isEdit) {
      product.id = widget.product!.id;
      product.cloudId = widget.product!.cloudId;
    }

    final bloc = context.read<InventoryBloc>();
    if (_isEdit) {
      bloc.add(UpdateProduct(product));
    } else {
      bloc.add(AddProduct(product));
    }
    Navigator.pop(context);
  }

  Future<void> _pickImage() async {
    Uint8List? bytes;
    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final picker = ImagePicker();
        final picked = await picker.pickImage(
            source: ImageSource.gallery, maxWidth: 512, maxHeight: 512);
        if (picked != null) bytes = await picked.readAsBytes();
      } else {
        final result = await FilePicker.platform.pickFiles(
            type: FileType.image, allowMultiple: false, withData: true);
        if (result != null && result.files.isNotEmpty) {
          bytes = result.files.first.bytes;
        }
      }
      if (bytes != null && mounted) setState(() => _imageBytes = bytes);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not pick image: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.cs;
    final accent = widget.accent;
    final onAccent =
        accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    final screenHeight = MediaQuery.of(context).size.height;
    final dialogMaxHeight =
        screenHeight < 750 ? screenHeight * 0.95 : 720.0;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: 560, maxHeight: dialogMaxHeight),
        child: Column(children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 20, 16, 20),
            decoration: BoxDecoration(
              color: accent,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(children: [
              Icon(_isEdit ? Icons.edit_rounded : Icons.add_box_rounded,
                  color: onAccent, size: 22),
              const SizedBox(width: 10),
              Text(_isEdit ? 'Edit Product' : 'Add New Product',
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: onAccent)),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.close_rounded,
                    color: onAccent.withOpacity(0.7)),
                onPressed: () => Navigator.pop(context),
              ),
            ]),
          ),

          // Form
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Image + Name + Price ──────────────
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            GestureDetector(
                              onTap: _pickImage,
                              child: Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: cs.outlineVariant),
                                ),
                                child: _imageBytes != null
                                    ? ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(11),
                                        child: Image.memory(_imageBytes!,
                                            fit: BoxFit.cover))
                                    : Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                              Icons
                                                  .add_photo_alternate_outlined,
                                              color: accent,
                                              size: 30),
                                          const SizedBox(height: 4),
                                          Text('Add Photo',
                                              style: TextStyle(
                                                  fontSize: 10,
                                                  color: accent,
                                                  fontWeight:
                                                      FontWeight.w600)),
                                        ]),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(children: [
                                _Field(
                                  controller: _nameCtrl,
                                  label: 'Product Name *',
                                  hint: 'e.g. Coca-Cola 1.5L',
                                  validator: (v) =>
                                      (v == null || v.trim().isEmpty)
                                          ? 'Name is required'
                                          : null,
                                ),
                                const SizedBox(height: 12),
                                _Field(
                                  controller: _priceCtrl,
                                  label: 'Price (₱) *',
                                  hint: '0.00',
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                          decimal: true),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                        RegExp(r'[\d.]'))
                                  ],
                                  prefixText: '₱ ',
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty)
                                      return 'Required';
                                    if (double.tryParse(v) == null)
                                      return 'Invalid';
                                    return null;
                                  },
                                ),
                              ]),
                            ),
                          ]),

                      // ── STOCK SECTION ─────────────────────
                      const SizedBox(height: 20),
                      Divider(color: cs.outlineVariant),
                      const SizedBox(height: 8),

                      // Mode toggle header
                      Row(children: [
                        Icon(Icons.inventory_2_outlined,
                            size: 15, color: cs.outline),
                        const SizedBox(width: 6),
                        Text('Stock',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: cs.outline,
                                letterSpacing: 0.5)),
                        const Spacer(),
                        // ── Qty / Available chip toggle ──
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            _ModeChip(
                              label: 'Qty',
                              icon: Icons.pin_outlined,
                              selected: _isQtyMode,
                              accent: accent,
                              onTap: () => setState(
                                  () => _stockModeValue = _kStockModeQty),
                            ),
                            _ModeChip(
                              label: 'Available',
                              icon: Icons.toggle_on_outlined,
                              selected: !_isQtyMode,
                              accent: accent,
                              onTap: () => setState(() =>
                                  _stockModeValue = _kStockModeAvailable),
                            ),
                          ]),
                        ),
                      ]),
                      const SizedBox(height: 12),

                      // ── Qty mode: number input ──
                      if (_isQtyMode)
                        _Field(
                          controller: _stockCtrl,
                          label: 'Stock Quantity *',
                          hint: '0',
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          validator: (v) {
                            if (v == null || v.trim().isEmpty)
                              return 'Required';
                            if (int.tryParse(v) == null) return 'Invalid';
                            return null;
                          },
                        )
                      // ── Available mode: In Stock / Out of Stock toggle ──
                      else
                        Container(
                          decoration: BoxDecoration(
                            border: Border.all(color: cs.outlineVariant),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: SwitchListTile(
                            title: Text(
                              _isAvailable ? 'In Stock' : 'Out of Stock',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _isAvailable
                                    ? Colors.green
                                    : Colors.redAccent,
                              ),
                            ),
                            subtitle: Text(
                              _isAvailable
                                  ? 'Product is available for sale'
                                  : 'Product is not available for sale',
                              style: TextStyle(
                                  fontSize: 11, color: cs.outline),
                            ),
                            value: _isAvailable,
                            onChanged: (v) =>
                                setState(() => _isAvailable = v),
                            activeColor: Colors.green,
                            inactiveThumbColor: Colors.redAccent,
                            dense: true,
                          ),
                        ),

                      // ── Custom fields ─────────────────────
                      if (widget.customFields.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Divider(color: cs.outlineVariant),
                        const SizedBox(height: 8),
                        Text('Additional Details',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: cs.outline,
                                letterSpacing: 0.5)),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (_, constraints) {
                            final widgets = <Widget>[];
                            int i = 0;
                            while (i < widget.customFields.length) {
                              final f = widget.customFields[i];
                              if (f.isHalf &&
                                  i + 1 < widget.customFields.length &&
                                  widget.customFields[i + 1].isHalf) {
                                widgets.add(Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                        child: _buildCustomField(
                                            widget.customFields[i],
                                            cs,
                                            accent)),
                                    const SizedBox(width: 12),
                                    Expanded(
                                        child: _buildCustomField(
                                            widget.customFields[i + 1],
                                            cs,
                                            accent)),
                                  ],
                                ));
                                i += 2;
                              } else {
                                widgets.add(
                                    _buildCustomField(f, cs, accent));
                                i++;
                              }
                              widgets.add(const SizedBox(height: 12));
                            }
                            return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: widgets);
                          },
                        ),
                      ],
                    ]),
              ),
            ),
          ),

          // Footer
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: widget.cs.outlineVariant)),
            ),
            child: Row(children: [
              if (_isEdit)
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel')),
              const Spacer(),    
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: onAccent,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 12),
                ),
                child: Text(_isEdit ? 'Save Changes' : 'Add Product',
                    style:
                        const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _buildCustomField(FormFields f, ColorScheme cs, Color accent) {
    switch (f.type) {
      case FieldType.toggle:
        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: SwitchListTile(
            title: Text(f.label,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w500)),
            value: _toggleValues[f.label] ?? false,
            onChanged: (v) => setState(() => _toggleValues[f.label] = v),
            activeColor: accent,
            dense: true,
          ),
        );

      case FieldType.dropdown:
        if (f.options.isEmpty) {
          return TextFormField(
            enabled: false,
            decoration: InputDecoration(
              labelText: f.label,
              hintText: 'No options defined',
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8)),
              filled: true,
              isDense: true,
            ),
          );
        }
        return DropdownButtonFormField<String>(
          value: _dropdownValues[f.label]?.isNotEmpty == true &&
                  f.options.contains(_dropdownValues[f.label])
              ? _dropdownValues[f.label]
              : f.options.first,
          decoration: InputDecoration(
            labelText: f.label,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            filled: true,
            isDense: true,
          ),
          items: f.options
              .map((o) => DropdownMenuItem(value: o, child: Text(o)))
              .toList(),
          onChanged: (v) =>
              setState(() => _dropdownValues[f.label] = v ?? ''),
        );

      case FieldType.multiline:
        return TextFormField(
          controller: _textCtrls[f.label],
          maxLines: 3,
          decoration: InputDecoration(
            labelText: f.label,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            filled: true,
            isDense: true,
          ),
        );

      case FieldType.barcode:
        return TextFormField(
          controller: _textCtrls[f.label],
          decoration: InputDecoration(
            labelText: f.label,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            filled: true,
            isDense: true,
            suffixIcon: IconButton(
              icon:
                  const Icon(Icons.qr_code_scanner_outlined, size: 20),
              tooltip: 'Scan barcode',
              onPressed: () {},
            ),
          ),
        );

      case FieldType.number:
        return TextFormField(
          controller: _textCtrls[f.label],
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))
          ],
          decoration: InputDecoration(
            labelText: f.label,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            filled: true,
            isDense: true,
          ),
        );

      default:
        return TextFormField(
          controller: _textCtrls[f.label],
          decoration: InputDecoration(
            labelText: f.label,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            filled: true,
            isDense: true,
          ),
        );
    }
  }
}

// ── Mode chip widget ──────────────────────────────────────────
class _ModeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: selected
              ? [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 4)
                ]
              : [],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon,
              size: 13,
              color: selected
                  ? (accent.computeLuminance() > 0.5
                      ? Colors.black
                      : Colors.white)
                  : cs.outline),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? (accent.computeLuminance() > 0.5
                          ? Colors.black
                          : Colors.white)
                      : cs.outline)),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  RESPONSIVE TABLE ROW
// ─────────────────────────────────────────────────────────────
class _ResponsiveRow extends StatelessWidget {
  final Product product;
  final Color accent;
  final ColorScheme cs;
  final String? barcodeLabel;
  final String? categoryLabel;
  final List<FormFields> extraColumns;
  final bool isScrollable;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ResponsiveRow({
    required this.product,
    required this.accent,
    required this.cs,
    this.barcodeLabel,
    this.categoryLabel,
    this.extraColumns = const [],
    required this.isScrollable,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final availableMode = _isAvailableMode(product);
    final outOfStock = product.stock <= 0;
    final lowStock = !availableMode && product.stock > 0 && product.stock < 5;

    return InkWell(
      onTap: onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(children: [
          // Image
          _TableCell(
            isScrollable: isScrollable,
            width: 56,
            flex: 0,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: accent.withOpacity(0.15)),
              ),
              child: product.imageBytes != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: Image.memory(
                          Uint8List.fromList(product.imageBytes!),
                          fit: BoxFit.cover))
                  : Icon(Icons.inventory_2_outlined,
                      color: accent.withOpacity(0.6), size: 20),
            ),
          ),

          // Name
          _TableCell(
            isScrollable: isScrollable,
            width: 160,
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(product.name.isEmpty ? 'Unnamed' : product.name,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                if (barcodeLabel != null &&
                    product.customFields[barcodeLabel]?.isNotEmpty == true)
                  Text(product.customFields[barcodeLabel]!,
                      style: TextStyle(
                          fontSize: 10,
                          color: cs.outline,
                          fontFamily: 'monospace')),
              ],
            ),
          ),

          // Category
          if (categoryLabel != null)
            _TableCell(
              isScrollable: isScrollable,
              width: 110,
              flex: 2,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  product.customFields[categoryLabel!] ?? 'Other',
                  style: TextStyle(
                      fontSize: 11,
                      color: accent,
                      fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),

          // Price
          _TableCell(
            isScrollable: isScrollable,
            width: 100,
            flex: 2,
            child: Text('₱${product.price.toStringAsFixed(2)}',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface)),
          ),

          // ── Stock column — adapts to mode ──
          _TableCell(
            isScrollable: isScrollable,
            width: 100,
            flex: 2,
            child: availableMode
                ? _AvailableBadge(inStock: !outOfStock)
                : _QtyBadge(
                    stock: product.stock,
                    outOfStock: outOfStock,
                    lowStock: lowStock),
          ),

          // Barcode
          if (barcodeLabel != null)
            _TableCell(
              isScrollable: isScrollable,
              width: 110,
              flex: 2,
              child: Text(
                product.customFields[barcodeLabel!]?.isNotEmpty == true
                    ? product.customFields[barcodeLabel!]!
                    : '—',
                style: TextStyle(
                    fontSize: 11,
                    color: cs.outline,
                    fontFamily: 'monospace'),
                overflow: TextOverflow.ellipsis,
              ),
            ),

          // Extra custom columns
          ...extraColumns.map((f) => _TableCell(
                isScrollable: isScrollable,
                width: 110,
                flex: 2,
                child: Text(
                  product.customFields[f.label] ?? '—',
                  style:
                      TextStyle(fontSize: 12, color: cs.onSurface),
                  overflow: TextOverflow.ellipsis,
                ),
              )),

          // Actions
          _TableCell(
            isScrollable: isScrollable,
            width: 108,
            flex: 0,
            paddingRight: 0,
            alignment: Alignment.centerRight,
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              IconButton(
                  icon: Icon(Icons.edit_outlined,
                      size: 18, color: cs.outline),
                  onPressed: onEdit,
                  tooltip: 'Edit',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  splashRadius: 20),
              const SizedBox(width: 12),
              IconButton(
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: Colors.redAccent),
                  onPressed: onDelete,
                  tooltip: 'Delete',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                  splashRadius: 20),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ── Stock badge widgets ───────────────────────────────────────
class _QtyBadge extends StatelessWidget {
  final int stock;
  final bool outOfStock, lowStock;
  const _QtyBadge(
      {required this.stock,
      required this.outOfStock,
      required this.lowStock});

  @override
  Widget build(BuildContext context) {
    final color = outOfStock
        ? Colors.redAccent
        : lowStock
            ? Colors.orangeAccent
            : Colors.green;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text('$stock',
          style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color)),
    );
  }
}

class _AvailableBadge extends StatelessWidget {
  final bool inStock;
  const _AvailableBadge({required this.inStock});

  @override
  Widget build(BuildContext context) {
    final color = inStock ? Colors.green : Colors.redAccent;
    final label = inStock ? 'In Stock' : 'Out';
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 90),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              inStock ? Icons.check_circle_outline : Icons.cancel_outlined,
              size: 12,
              color: color,
            ),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                softWrap: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shared small widgets ─────────────────────────────────────
class _TableCell extends StatelessWidget {
  final bool isScrollable;
  final double width;
  final int flex;
  final Widget child;
  final Alignment alignment;
  final double paddingRight;

  const _TableCell({
    required this.isScrollable,
    required this.width,
    required this.flex,
    required this.child,
    this.alignment = Alignment.centerLeft,
    this.paddingRight = 12.0,
  });

  @override
  Widget build(BuildContext context) {
    final inner = Container(
      alignment: alignment,
      padding: EdgeInsets.only(right: paddingRight),
      child: child,
    );
    if (isScrollable || flex == 0) {
      return SizedBox(width: width, child: inner);
    } else {
      return Expanded(flex: flex, child: inner);
    }
  }
}

class _StatBadge extends StatelessWidget {
  final String label, value;
  final Color accent;
  const _StatBadge(
      {required this.label, required this.value, required this.accent});

  @override
  Widget build(BuildContext context) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
            color: accent.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8)),
        child: Column(children: [
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: accent)),
          Text(label,
              style: TextStyle(
                  fontSize: 9,
                  color: accent.withOpacity(0.7),
                  fontWeight: FontWeight.w500)),
        ]),
      );
}

class _ColHeader extends StatelessWidget {
  final String text;
  final ColorScheme cs;
  const _ColHeader(this.text, this.cs);

  @override
  Widget build(BuildContext context) => Text(text,
      style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: cs.outline,
          letterSpacing: 0.4),
      maxLines: 1,
      overflow: TextOverflow.ellipsis);
}

class _CategoryFilterButton extends StatelessWidget {
  final String selected;
  final List<String> categories;
  final ValueChanged<String> onSelected;
  final ColorScheme cs;
  const _CategoryFilterButton({
    required this.selected,
    required this.categories,
    required this.onSelected,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Filter by category',
        initialValue: selected,
        onSelected: onSelected,
        itemBuilder: (_) => categories
            .map((c) => PopupMenuItem(value: c, child: Text(c)))
            .toList(),
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant),
            borderRadius: BorderRadius.circular(10),
            color: cs.surfaceContainerHighest,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.filter_list_rounded,
                size: 16, color: cs.onSurface),
            const SizedBox(width: 4),
            Flexible(
              child: Text(selected,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1, softWrap: false,),
                  
            ),
            
            const SizedBox(width: 2),
            Icon(Icons.keyboard_arrow_down_rounded,
                size: 16, color: cs.outline),
          ]),
        ),
      );
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label, hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final String? prefixText;
  final String? Function(String?)? validator;

  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.prefixText,
    this.validator,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        validator: validator,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixText: prefixText,
          border:
              OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          filled: true,
          isDense: true,
        ),
      );
}