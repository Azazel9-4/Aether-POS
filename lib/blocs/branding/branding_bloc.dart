import 'dart:io';
import 'package:flutter/foundation.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/shop_config.dart';
import 'branding_event.dart';
import 'branding_state.dart';


class BrandingBloc extends Bloc<BrandingEvent, BrandingState> {
  final Isar _isar;
  final String tenantId; // 👈 1. Add tenantId field
  final SupabaseClient _supabase = Supabase.instance.client;

  BrandingBloc(this._isar, {required this.tenantId}) : super(const BrandingState()) {
    on<LoadBranding>(_onLoad);
    on<UpdateBusinessName>(_onUpdateName);
    on<UpdateFont>(_onUpdateFont);
    on<UpdateFontColor>(_onUpdateFontColor);
    on<UpdatePalette>(_onUpdatePalette);
    on<ToggleDarkMode>(_onToggleDarkMode);
    on<UpdateLogo>(_onUpdateLogo);
    on<RemoveLogo>(_onRemoveLogo);
    on<AddCustomPalette>(_onAddCustomPalette);
    on<UpdateCustomPalette>(_onUpdateCustomPalette);
    on<DeleteCustomPalette>(_onDeleteCustomPalette);
  }

  // ── Helpers ──────────────────────────────────────────────────

  Future<ShopConfig> _getConfig() async {
    final cfg = await _isar.shopConfigs.filter().tenantIdEqualTo(tenantId).findFirst();
    return cfg ?? (ShopConfig()..tenantId = tenantId);
  }

  Future<void> _saveConfig(ShopConfig cfg, {bool syncToCloud = true}) async {
    await _isar.writeTxn(() async {
      cfg.tenantId = tenantId;
      await _isar.shopConfigs.put(cfg);
    });
    if (syncToCloud) _syncToSupabase(cfg);
  }

Future<void> _syncToSupabase(ShopConfig cfg) async {
  try {
    // Convert custom palettes to JSON
    final palettesJson = cfg.customPalettes.map((p) => {
      'id': p.id,
      'name': p.name,
      'darkPrimary': p.darkPrimary,
      'darkSecondary': p.darkSecondary,
      'darkAccent': p.darkAccent,
      'lightPrimary': p.lightPrimary,
      'lightSecondary': p.lightSecondary,
      'lightAccent': p.lightAccent,
    }).toList();

    // Convert form fields to JSON
    final fieldsJson = cfg.productFormFields.map((f) => {
      'id': f.id,
      'label': f.label,
      'typeIndex': f.typeIndex,
      'isHalf': f.isHalf,
      'options': f.options,
    }).toList();

    await _supabase.from('tenant_settings').upsert({
      'tenant_id': tenantId,
      'shop_name': cfg.shopName,
      'is_dark_mode': cfg.isDarkMode,
      'font_family': cfg.fontFamily,
      'font_color_value': cfg.fontColorValue,
      'active_palette_id': cfg.activePaletteId,
      'custom_palettes': palettesJson,
      'product_form_fields': fieldsJson,
      'updated_at': DateTime.now().toIso8601String(),
    });
    debugPrint('✅ Synced to Supabase for tenant $tenantId');
  } catch (e) {
    debugPrint('Cloud sync failed: $e');
  }
}

  BrandPalette _fromStored(StoredPalette s) => BrandPalette(
        id: s.id,
        name: s.name,
        darkPrimary: Color(s.darkPrimary),
        darkSecondary: Color(s.darkSecondary),
        darkAccent: Color(s.darkAccent),
        lightPrimary: Color(s.lightPrimary),
        lightSecondary: Color(s.lightSecondary),
        lightAccent: Color(s.lightAccent),
      );

  StoredPalette _toStored(BrandPalette p) => StoredPalette()
    ..id = p.id
    ..name = p.name
    ..darkPrimary = p.darkPrimary.value
    ..darkSecondary = p.darkSecondary.value
    ..darkAccent = p.darkAccent.value
    ..lightPrimary = p.lightPrimary.value
    ..lightSecondary = p.lightSecondary.value
    ..lightAccent = p.lightAccent.value;

  BrandPalette? _resolvePalette(String id, List<BrandPalette> customs) {
    if (id.isEmpty) return null;
    try { return kBuiltInPalettes.firstWhere((p) => p.id == id); } catch (_) {}
    try { return customs.firstWhere((p) => p.id == id); } catch (_) {}
    return null;
  }

  // ── Load ─────────────────────────────────────────────────────

  Future<void> _onLoad(LoadBranding e, Emitter<BrandingState> emit) async {
    // 1. Try to fetch from Supabase first
    try {
      final cloudData = await _supabase.from('tenant_settings')
          .select().eq('tenant_id', tenantId).maybeSingle();
      
if (cloudData != null) {
  final cfg = await _getConfig();
  cfg.shopName = cloudData['shop_name'];
  cfg.isDarkMode = cloudData['is_dark_mode'];
  cfg.fontFamily = cloudData['font_family'];
  cfg.fontColorValue = cloudData['font_color_value'];
  cfg.activePaletteId = cloudData['active_palette_id'];

  // ── Logo sync for new devices ──────────────────────────
  if (cloudData['logo_url'] != null) {
    final dir = await getApplicationDocumentsDirectory();
    final localFile = File('${dir.path}/logo_$tenantId.png');
    if (!await localFile.exists()) {
      try {
        final uri = Uri.parse(cloudData['logo_url'] as String);
        final httpClient = HttpClient();
        final request = await httpClient.getUrl(uri);
        final response = await request.close();
        final bytes = await consolidateHttpClientResponseBytes(response);
        await localFile.writeAsBytes(bytes);
        cfg.logoPath = localFile.path;
        debugPrint('✅ Logo downloaded from cloud');
      } catch (e) {
        debugPrint('❌ Logo download failed: $e');
      }
    } else {
      cfg.logoPath = localFile.path;
    }
  }

  await _saveConfig(cfg, syncToCloud: false);
}
} catch (e) {
  debugPrint("Cloud fetch skipped, using offline: $e");
}

    // 2. Load from Isar
    final cfg = await _getConfig();
    final customs = cfg.customPalettes.map(_fromStored).toList();
    final active = _resolvePalette(cfg.activePaletteId, customs);

    Uint8List? logoBytes;
    if (cfg.logoPath != null) {
      final file = File(cfg.logoPath!);
      if (await file.exists()) logoBytes = await file.readAsBytes();
    }

    emit(BrandingState(
      businessName: cfg.shopName,
      selectedFont: cfg.fontFamily,
      fontColor: Color(cfg.fontColorValue),
      activePalette: active,
      darkMode: cfg.isDarkMode,
      logoBytes: logoBytes,
      customPalettes: customs,
    ));
  }

  // ── Update handlers ──────────────────────────────────────────

  Future<void> _onUpdateName(UpdateBusinessName e, Emitter<BrandingState> emit) async {
    emit(state.copyWith(businessName: e.name));
    final cfg = await _getConfig();
    cfg.shopName = e.name;
    await _saveConfig(cfg);
  }

  Future<void> _onUpdateFont(UpdateFont e, Emitter<BrandingState> emit) async {
    emit(state.copyWith(selectedFont: e.font));
    final cfg = await _getConfig();
    cfg.fontFamily = e.font;
    await _saveConfig(cfg);
  }

  Future<void> _onUpdateFontColor(UpdateFontColor e, Emitter<BrandingState> emit) async {
    emit(state.copyWith(fontColor: e.color));
    final cfg = await _getConfig();
    cfg.fontColorValue = e.color.value;
    await _saveConfig(cfg);
  }

  Future<void> _onUpdatePalette(UpdatePalette e, Emitter<BrandingState> emit) async {
    emit(state.copyWith(activePalette: e.palette));
    final cfg = await _getConfig();
    cfg.activePaletteId = e.palette.id;
    await _saveConfig(cfg);
  }

  Future<void> _onToggleDarkMode(ToggleDarkMode e, Emitter<BrandingState> emit) async {
    emit(state.copyWith(darkMode: e.value));
    final cfg = await _getConfig();
    cfg.isDarkMode = e.value;
    await _saveConfig(cfg);
  }

Future<void> _onUpdateLogo(UpdateLogo e, Emitter<BrandingState> emit) async {
  emit(state.copyWith(logoBytes: e.bytes));

  // 1. Save locally as before
  final dir = await getApplicationDocumentsDirectory();
  final file = File('${dir.path}/logo_$tenantId.png');
  await file.writeAsBytes(e.bytes);
  final cfg = await _getConfig();
  cfg.logoPath = file.path;

  // 2. Upload to Supabase Storage
  try {
    final fileName = 'logo_$tenantId.png';
    await _supabase.storage.from('logos').uploadBinary(
      fileName,
      e.bytes,
      fileOptions: const FileOptions(upsert: true),
    );

    // 3. Get public URL and save to tenant_settings
    final logoUrl = _supabase.storage.from('logos').getPublicUrl(fileName);
    cfg.logoPath = file.path;

    await _saveConfig(cfg);

    // 4. Update logo_url in tenant_settings
    await _supabase.from('tenant_settings').update({
      'logo_url': logoUrl,
    }).eq('tenant_id', tenantId);

    debugPrint('✅ Logo uploaded: $logoUrl');
  } catch (e) {
    debugPrint('❌ Logo upload failed: $e');
    await _saveConfig(cfg);
  }
}

Future<void> _onRemoveLogo(RemoveLogo e, Emitter<BrandingState> emit) async {
  emit(state.copyWith(clearLogo: true));
  final cfg = await _getConfig();
  if (cfg.logoPath != null) {
    final file = File(cfg.logoPath!);
    if (await file.exists()) await file.delete();
  }
  cfg.logoPath = null;
  await _saveConfig(cfg);

  // Remove from Supabase Storage and clear URL
  try {
    await _supabase.storage.from('logos').remove(['logo_$tenantId.png']);
    await _supabase.from('tenant_settings').update({
      'logo_url': null,
    }).eq('tenant_id', tenantId);
    debugPrint('✅ Logo removed from Supabase');
  } catch (e) {
    debugPrint('❌ Logo remove failed: $e');
  }
}

  Future<void> _onAddCustomPalette(AddCustomPalette e, Emitter<BrandingState> emit) async {
    if (state.customPalettes.length >= 3) return;
    final updated = [...state.customPalettes, e.palette];
    emit(state.copyWith(customPalettes: updated));
    final cfg = await _getConfig();
    cfg.customPalettes = updated.map(_toStored).toList();
    await _saveConfig(cfg);
  }

  Future<void> _onUpdateCustomPalette(UpdateCustomPalette e, Emitter<BrandingState> emit) async {
    final updated = state.customPalettes.map((p) => p.id == e.palette.id ? e.palette : p).toList();
    final newActive = state.activePalette?.id == e.palette.id ? e.palette : state.activePalette;
    emit(state.copyWith(customPalettes: updated, activePalette: newActive));
    final cfg = await _getConfig();
    cfg.customPalettes = updated.map(_toStored).toList();
    if (newActive != null) cfg.activePaletteId = newActive.id;
    await _saveConfig(cfg);
  }

  Future<void> _onDeleteCustomPalette(DeleteCustomPalette e, Emitter<BrandingState> emit) async {
    final updated = state.customPalettes.where((p) => p.id != e.paletteId).toList();
    final newActive = state.activePalette?.id == e.paletteId ? kBuiltInPalettes.first : state.activePalette;
    emit(state.copyWith(customPalettes: updated, activePalette: newActive));
    final cfg = await _getConfig();
    cfg.customPalettes = updated.map(_toStored).toList();
    cfg.activePaletteId = newActive?.id ?? '';
    await _saveConfig(cfg);
  }
}