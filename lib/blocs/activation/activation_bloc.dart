import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:isar/isar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/shop_config.dart';
import 'activation_event.dart';
import 'activation_state.dart';
import 'package:flutter/foundation.dart';

class ActivationBloc extends Bloc<ActivationEvent, ActivationState> {
  final Isar isar;
  final _supabase = Supabase.instance.client;

  ActivationBloc(this.isar) : super(ActivationLoading()) {
    
    // Check if tablet is already activated on startup
on<CheckActivationStatus>((event, emit) async {
  final config = await isar.shopConfigs
      .filter()
      .isCurrentEqualTo(true)
      .findFirst();
  if (config != null && config.isActivated) {
    emit(ActivationSuccess());
  } else {
    emit(ActivationStep1Initial());
  }
});

    // Handle back button
    on<ResetToStep1>((event, emit) => emit(ActivationStep1Initial()));

    // STEP 1: Submit Email & Store Name to Supabase
on<SubmitActivationRequest>((event, emit) async {
  emit(ActivationLoading());
  try {
    // ── 1. Check if already activated ──────────────────────────
final activated = await _supabase
    .from('activation_requests')
    .select()
    .eq('email', event.email)
    .eq('request_type', 'activation')
    .eq('status', 'activated')
    .limit(1)
    .then((list) => list.isNotEmpty ? list.first : null);

debugPrint('🔍 activated row: $activated');

    if (activated != null) {
      final tenant = await _supabase
          .from('tenants')
          .select()
          .eq('id', activated['tenant_id'])
          .maybeSingle();

      if (tenant != null && tenant['is_active'] == false) {
        emit(ActivationFailed("Account suspended. Contact your Super Admin."));
        emit(ActivationStep1Initial());
        return;
      }

      emit(ActivationStep2HasCode(email: event.email));
      return;
    }

    // ── 2. Check approved ──────────────────────────────────────
final approved = await _supabase
    .from('activation_requests')
    .select()
    .eq('email', event.email)
    .eq('request_type', 'activation')
    .eq('status', 'approved')
    .limit(1)
    .then((list) => list.isNotEmpty ? list.first : null);

debugPrint('🔍 approved row: $approved');

    if (approved != null) {
      emit(ActivationStep2HasCode(email: event.email));
      return;
    }

    // ── 3. Check pending ───────────────────────────────────────
final pending = await _supabase
    .from('activation_requests')
    .select()
    .eq('email', event.email)
    .eq('request_type', 'activation')
    .eq('status', 'pending')
    .limit(1)
    .then((list) => list.isNotEmpty ? list.first : null);

debugPrint('🔍 pending row: $pending');

    if (pending != null) {
      emit(ActivationStep2Pending());
      return;
    }

    // ── 4. Truly new — safe upsert, NOT insert ─────────────────
    debugPrint('🔍 No existing row found — upserting new request');
    await _supabase.from('activation_requests').upsert({
      'email': event.email,
      'status': 'pending',
      'request_type': 'activation',
    }, onConflict: 'email, request_type');  // ← upsert not insert

    emit(ActivationStep2Pending());
  } catch (e) {
    debugPrint('❌ SubmitActivationRequest error: $e');
    emit(ActivationFailed("Failed to send request: $e"));
    emit(ActivationStep1Initial());
  }
});

    // STEP 2: Verify the 8-char Code from Supabase
on<SubmitActivationCode>((event, emit) async {
  emit(ActivationLoading());
  debugPrint('🔑 Submitting code: "${event.code}"');
  try {
    final code = event.code.trim().toUpperCase();

    // ── Check approved OR activated ────────────────────────────
    final response = await _supabase
        .from('activation_requests')
        .select()
        .eq('activation_code', code)
        .inFilter('status', ['approved', 'activated']) // ← was only 'approved'
        .limit(1)
        .then((list) => list.isNotEmpty ? list.first : null);

    debugPrint('🔍 code match response: $response');

    if (response != null) {
      // Only update to activated if it's still approved
      if (response['status'] == 'approved') {
        await _supabase.from('activation_requests').update({
          'status': 'activated'
        }).eq('id', response['id']);
      }

      final tenant = await _supabase
          .from('tenants')
          .select()
          .eq('id', response['tenant_id'])
          .maybeSingle();
      final passkey = tenant?['store_passkey'];

      await isar.writeTxn(() async {
        final all = await isar.shopConfigs.where().findAll();
        for (final c in all) {
          c.isCurrent = false;
          await isar.shopConfigs.put(c);
        }
        final existing = await isar.shopConfigs
            .filter()
            .tenantIdEqualTo(response['tenant_id'])
            .findFirst();
        final config = existing ?? ShopConfig();
        config.isActivated = true;
        config.isCurrent = true;
        config.storePasskey = passkey;
        config.tenantId = response['tenant_id'];
        config.shopName = response['store_name'] ?? '';
        config.activationCode = event.code;
        await isar.shopConfigs.put(config);
      });

      // Verify it was saved correctly
final saved = await isar.shopConfigs.filter().isCurrentEqualTo(true).findFirst();
debugPrint('✅ Saved config - tenantId: ${saved?.tenantId}, isActivated: ${saved?.isActivated}, isCurrent: ${saved?.isCurrent}');

debugPrint('🔑 tenant_id from response: ${response['tenant_id']}');

try {
  final existing = await _supabase
      .from('tenant_settings')
      .select('tenant_id')
      .eq('tenant_id', response['tenant_id'])
      .maybeSingle();

  if (existing == null) {
    await _supabase.from('tenant_settings').insert({
      'tenant_id': response['tenant_id'],
      'shop_name': 'My Store',
      'is_dark_mode': true,
      'font_family': 'Default',
      'font_color_value': 4294967295,
      'active_palette_id': '',
      'custom_palettes': [],
      'product_form_fields': [],
      'updated_at': DateTime.now().toIso8601String(),
    });
    debugPrint('✅ tenant_settings created for ${response['tenant_id']}');
  } else {
    debugPrint('✅ tenant_settings already exists, skipping defaults');
  }
} catch (e) {
  debugPrint('❌ tenant_settings failed: $e');
}

      emit(ActivationSuccess());
    } else {
      emit(ActivationFailed("Invalid or unapproved code. Check with Super Admin."));
      emit(ActivationStep2HasCode(email: event.email));
    }
  } catch (e) {
    debugPrint('❌ SubmitActivationCode error: $e');
    emit(ActivationFailed("Connection error: $e"));
    emit(ActivationStep2HasCode(email: event.email));
  }
});
  }
}