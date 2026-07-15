import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:isar/isar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../models/product.dart';
import '../../models/form_field.dart';
import '../../models/shop_config.dart';
import 'inventory_event.dart';
import 'inventory_state.dart';

const _uuid = Uuid();

class InventoryBloc extends Bloc<InventoryEvent, InventoryState> {
  final Isar _isar;
  final String tenantId;

  InventoryBloc(this._isar, {required this.tenantId}) : super(const InventoryInitial()) {
    on<LoadInventory>(_onLoad);
    on<AddProduct>(_onAdd);
    on<UpdateProduct>(_onUpdate);
    on<DeleteProduct>(_onDelete);
    on<UpdateCustomFields>(_onUpdateCustomFields);
  }

  Future<ShopConfig> _getConfig() async {
    final allConfigs = await _isar.shopConfigs
        .filter()
        .tenantIdEqualTo(tenantId)
        .findAll();
    return allConfigs.isNotEmpty ? allConfigs.last : (ShopConfig()..tenantId = tenantId);
  }

  Future<void> _saveConfig(ShopConfig cfg) async {
    await _isar.writeTxn(() async {
      await _isar.shopConfigs.put(cfg);
    });
  }

  FormFields _fromStored(StoredFormField s) => FormFields(
        id: s.id,
        label: s.label,
        type: FieldType.values[s.typeIndex.clamp(0, FieldType.values.length - 1)],
        isHalf: s.isHalf,
        options: List.from(s.options),
      );

  StoredFormField _toStored(FormFields f) => StoredFormField()
    ..id = f.id
    ..label = f.label
    ..typeIndex = f.type.index
    ..isHalf = f.isHalf
    ..options = List.from(f.options);

  Future<void> _onLoad(LoadInventory e, Emitter<InventoryState> emit) async {
    // 1. Pull products from Supabase → seed Isar
    try {
      final rows = await Supabase.instance.client
          .from('tenant_products')
          .select()
          .eq('tenant_id', tenantId);

      await _isar.writeTxn(() async {
        for (final row in rows) {
          final supabaseId = row['id']?.toString() ?? '';

          final existing = await _isar.products
              .filter().cloudIdEqualTo(supabaseId).findFirst();

          if (existing != null) {
            // ✅ CHANGED: only overwrite stock from Supabase if local record is already synced.
            // If isSynced == false, local changes are newer — don't clobber them.
            if (existing.isSynced) {
              existing.stock = (row['stock'] as num?)?.toInt() ?? existing.stock;
              await _isar.products.put(existing);
            }
          } else {
            final product = Product()
              ..tenantId = tenantId
              ..cloudId = supabaseId
              ..name = row['name'] ?? ''
              ..category = row['category'] ?? 'General'
              ..price = (row['price'] as num).toDouble()
              ..stock = (row['stock'] as num?)?.toInt() ?? 0
              ..isSynced = true // ✅ NEW: records seeded from Supabase are already synced
              ..customAttributes = ((row['custom_attributes'] ?? []) as List)
                  .map((a) => ProductAttribute()
                    ..key = a['key'] ?? ''
                    ..value = a['value'] ?? '')
                  .toList();
            await _isar.products.put(product);
          }
        }
      });
    } catch (err) {
      debugPrint('⚠️ Products Supabase fetch failed, using local: $err');
    }

    // 2. Pull form fields from Supabase → seed ShopConfig
    try {
      final row = await Supabase.instance.client
          .from('tenant_settings')
          .select('product_form_fields')
          .eq('tenant_id', tenantId)
          .maybeSingle();

      if (row != null && row['product_form_fields'] != null) {
        final cfg = await _getConfig();
        cfg.productFormFields = (row['product_form_fields'] as List).map((f) {
          return StoredFormField()
            ..id = f['id'] ?? ''
            ..label = f['label'] ?? ''
            ..typeIndex = (f['typeIndex'] as num?)?.toInt() ?? 0
            ..isHalf = f['isHalf'] ?? false
            ..options = List<String>.from(f['options'] ?? []);
        }).toList();
        await _saveConfig(cfg);
      }
    } catch (err) {
      debugPrint('⚠️ Form fields Supabase fetch failed, using local: $err');
    }

    // ✅ NEW — STEP 2.5: Flush any dirty local records to Supabase (offline backlog)
    // This runs every time the app loads with a connection, retrying anything that
    // failed to sync while the device was offline.
    final dirty = await _isar.products
        .filter()
        .tenantIdEqualTo(tenantId)
        .isSyncedEqualTo(false)
        .findAll();

    for (final p in dirty) {
      try {
        if (p.isDeleted) {
          // Soft-deleted offline → now finish the remote delete
          if (p.cloudId != null && p.cloudId!.isNotEmpty) {
            await Supabase.instance.client
                .from('tenant_products')
                .delete()
                .eq('id', p.cloudId!)
                .eq('tenant_id', tenantId);
          }
          // Remote confirmed → hard-delete locally
          await _isar.writeTxn(() async => await _isar.products.delete(p.id));
        } else {
          // Created or updated offline → upsert to Supabase
          await Supabase.instance.client.from('tenant_products').upsert({
            'id': p.cloudId,
            'uid': p.cloudId,
            'tenant_id': tenantId,
            'name': p.name,
            'category': p.category,
            'price': p.price,
            'stock': p.stock,
            'custom_attributes': p.customAttributes
                .map((a) => {'key': a.key, 'value': a.value})
                .toList(),
          }, onConflict: 'id');
          // Mark synced in Isar
          await _isar.writeTxn(() async {
            p.isSynced = true;
            await _isar.products.put(p);
          });
        }
        debugPrint('✅ Flushed offline record: ${p.cloudId}');
      } catch (err) {
        debugPrint('⚠️ Retry sync failed for ${p.cloudId}: $err');
        // Still offline or error — leave isSynced = false, will retry next load
      }
    }
    // ✅ END STEP 2.5

    // 3. Read from Isar (now populated), excluding soft-deleted records
    final products = await _isar.products
        .filter()
        .tenantIdEqualTo(tenantId)
        .isDeletedEqualTo(false) // ✅ NEW: hide soft-deleted products from UI
        .findAll();

    final cfg = await _getConfig();
    final fields = cfg.productFormFields.isNotEmpty
        ? cfg.productFormFields.map(_fromStored).toList()
        : FormFields.defaults;

    emit(InventoryLoaded(products, fields));
  }

  Future<void> _onAdd(AddProduct e, Emitter<InventoryState> emit) async {
    e.product.tenantId = tenantId;
    e.product.cloudId ??= _uuid.v4();
    e.product.isSynced = false; // ✅ NEW: mark dirty before saving

    await _isar.writeTxn(() async => await _isar.products.put(e.product));

    try {
      await Supabase.instance.client.from('tenant_products').upsert({
        'id': e.product.cloudId,
        'uid': e.product.cloudId,
        'tenant_id': tenantId,
        'name': e.product.name,
        'category': e.product.category,
        'price': e.product.price,
        'stock': e.product.stock,
        'custom_attributes': e.product.customAttributes.map((a) => {
          'key': a.key,
          'value': a.value,
        }).toList(),
      }, onConflict: 'id');

      // ✅ NEW: Supabase confirmed → mark synced
      await _isar.writeTxn(() async {
        e.product.isSynced = true;
        await _isar.products.put(e.product);
      });
    } catch (err) {
      debugPrint('❌ Product insert sync failed (offline — will retry on next load): $err');
      // isSynced stays false → Step 2.5 in _onLoad will retry it
    }

    await _reload(emit);
  }

  Future<void> _onUpdate(UpdateProduct e, Emitter<InventoryState> emit) async {
    e.product.tenantId = tenantId;
    e.product.isSynced = false; // ✅ NEW: mark dirty before saving

    await _isar.writeTxn(() async => await _isar.products.put(e.product));

    try {
      final cloudId = e.product.cloudId;
      if (cloudId != null && cloudId.isNotEmpty) {
        await Supabase.instance.client
            .from('tenant_products')
            .update({
              'stock': e.product.stock,
              'name': e.product.name,
              'category': e.product.category,
              'price': e.product.price,
              'custom_attributes': e.product.customAttributes.map((a) => {
                'key': a.key,
                'value': a.value,
              }).toList(),
            })
            .eq('id', cloudId)
            .eq('tenant_id', tenantId);

        // ✅ NEW: Supabase confirmed → mark synced
        await _isar.writeTxn(() async {
          e.product.isSynced = true;
          await _isar.products.put(e.product);
        });
      } else {
        debugPrint('⚠️ Skipping Supabase update — cloudId is null');
      }
    } catch (err) {
      debugPrint('❌ Product update sync failed (offline — will retry on next load): $err');
      // isSynced stays false → Step 2.5 in _onLoad will retry it
    }

    await _reload(emit);
  }

  Future<void> _onDelete(DeleteProduct e, Emitter<InventoryState> emit) async {
    final product = await _isar.products.get(e.productId);
    if (product == null) return;

    // ✅ CHANGED: soft-delete first — keeps cloudId alive for the remote call
    // Old code hard-deleted from Isar BEFORE calling Supabase, losing cloudId forever if offline
    await _isar.writeTxn(() async {
      product.isDeleted = true;
      product.isSynced = false; // ✅ NEW: mark dirty
      await _isar.products.put(product);
    });

    try {
      if (product.cloudId != null && product.cloudId!.isNotEmpty) {
        await Supabase.instance.client
            .from('tenant_products')
            .delete()
            .eq('id', product.cloudId!)
            .eq('tenant_id', tenantId);
      }
      // ✅ CHANGED: only hard-delete locally AFTER Supabase confirms
      await _isar.writeTxn(() async => await _isar.products.delete(e.productId));
    } catch (err) {
      debugPrint('❌ Product delete sync failed (offline — will retry on next load): $err');
      // isDeleted = true, isSynced = false → Step 2.5 in _onLoad will finish the delete
    }

    await _reload(emit);
  }

  Future<void> _onUpdateCustomFields(
      UpdateCustomFields e, Emitter<InventoryState> emit) async {
    debugPrint('Event received with ${e.customFields.length} fields');
    final cfg = await _getConfig();
    cfg.productFormFields = e.customFields.map(_toStored).toList();
    await _saveConfig(cfg);

    try {
      if (tenantId.isNotEmpty) {
        final fieldsJson = e.customFields.map((f) => {
          'id': f.id,
          'label': f.label,
          'typeIndex': f.type.index,
          'isHalf': f.isHalf,
          'options': f.options,
        }).toList();

        await Supabase.instance.client
            .from('tenant_settings')
            .update({'product_form_fields': fieldsJson})
            .eq('tenant_id', tenantId);

        debugPrint('✅ Form fields synced to Supabase for $tenantId');
      }
    } catch (e) {
      debugPrint('❌ Form fields sync failed: $e');
    }

    await _reload(emit);
  }

  Future<void> _reload(Emitter<InventoryState> emit) async {
    final products = await _isar.products
        .filter()
        .tenantIdEqualTo(tenantId)
        .isDeletedEqualTo(false) // ✅ NEW: exclude soft-deleted from UI
        .findAll();
    final cfg = await _getConfig();
    final fields = cfg.productFormFields.isNotEmpty
        ? cfg.productFormFields.map(_fromStored).toList()
        : FormFields.defaults;
    emit(InventoryLoaded(products, fields));
  }
}