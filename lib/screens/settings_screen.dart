import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/branding/branding_bloc.dart';
import '../blocs/branding/branding_event.dart';
import '../blocs/branding/branding_state.dart';
import '../blocs/inventory/inventory_bloc.dart';   // ── NEW
import '../blocs/inventory/inventory_event.dart';  // ── NEW
import '../blocs/inventory/inventory_state.dart';  // ── NEW
import '../models/form_field.dart';                // ── NEW

import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';


// ─── Google Fonts ─────────────────────────────────────────────
const _kFonts = [
  'Default', 'Playfair Display', 'Montserrat', 'Raleway',
  'Oswald', 'Lora', 'Nunito', 'Josefin Sans',
  'Bebas Neue', 'DM Serif Display', 'Syne', 'Space Grotesk',
];

// ─── Font color swatches ───────────────────────────────────────
const _kFontSwatches = [
  Colors.white,       Color(0xFFF0F0F0), Color(0xFFCCCCCC),
  Colors.black87,     Color(0xFF1A1A2E), Color(0xFF2D4A3E),
  Color(0xFFE94560),  Color(0xFFD4A017), Color(0xFF00B4D8),
];

// ─────────────────────────────────────────────────────────────
//  SETTINGS SCREEN
// ─────────────────────────────────────────────────────────────
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with TickerProviderStateMixin {
  late TabController _tabs;

  // ── Form-builder fields live here; initialised from the bloc state ──
  late List<FormFields> _fields;


@override
void initState() {
  super.initState();
  _tabs = TabController(length: 2, vsync: this);
  _fields = []; // safe default
}

@override
void didChangeDependencies() {
  super.didChangeDependencies();
  final invState = context.read<InventoryBloc>().state;
  if (invState is InventoryLoaded) {
    _fields = invState.customFields.map((f) => f.copyWith()).toList();
  } else {
    _fields = FormFields.defaults;
  }
}

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// Called by _FormBuilderTab whenever any field changes.
  /// Pushes the current list into the InventoryBloc.
void _onFieldsChanged() {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) {
      print('Sending ${_fields.length} fields to bloc');
      context.read<InventoryBloc>().add(UpdateCustomFields(List.from(_fields)));
    }
  });
}

@override
Widget build(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return Scaffold(
    backgroundColor: cs.surface,
    resizeToAvoidBottomInset: true,
    appBar: AppBar(
      backgroundColor: cs.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      title: const Text('Store Settings',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.4)),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(46),
        child: Container(
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: cs.outlineVariant))),
          child: TabBar(
            controller: _tabs,
            indicatorColor: cs.primary,
            indicatorWeight: 2,
            indicatorSize: TabBarIndicatorSize.tab,
            labelStyle:
                const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            unselectedLabelStyle:
                const TextStyle(fontWeight: FontWeight.w400, fontSize: 13),
            tabs: const [
              Tab(text: 'Branding & Theme'),
              Tab(text: 'Form Builder'),
            ],
          ),
        ),
      ),
    ),
    // ↓ CHANGED: wrapped TabBarView in BlocListener
    body: BlocListener<InventoryBloc, InventoryState>(
      listenWhen: (_, s) => s is InventoryLoaded,
      listener: (context, state) {
        if (state is InventoryLoaded && mounted) {
          setState(() {
            _fields = state.customFields.map((f) => f.copyWith()).toList();
          });
        }
      },
      child: TabBarView(
        controller: _tabs,
        children: [
          _BrandingTab(),
          _FormBuilderTab(
            fields: _fields,
            onChanged: _onFieldsChanged,
          ),
        ],
      ),
    ),
  );
}
}

// ─────────────────────────────────────────────────────────────
//  TAB 1 — BRANDING  (unchanged)
// ─────────────────────────────────────────────────────────────
class _BrandingTab extends StatefulWidget {
  @override
  State<_BrandingTab> createState() => _BrandingTabState();
}

class _BrandingTabState extends State<_BrandingTab> {
  late TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl =
        TextEditingController(text: context.read<BrandingBloc>().state.businessName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  BrandingBloc get _bloc => context.read<BrandingBloc>();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BrandingBloc, BrandingState>(
      builder: (context, branding) {
        final cs = Theme.of(context).colorScheme;
        final allPalettes = [...kBuiltInPalettes, ...branding.customPalettes];

        return LayoutBuilder(builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 720;
          final form = _buildForm(context, cs, branding, allPalettes);
          final preview = _buildPreview(branding);

          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.all(28), child: form),
                ),
                Container(width: 1, color: cs.outlineVariant),
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Live Preview', cs),
                        const SizedBox(height: 12),
                        Expanded(child: preview),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              form,
              const SizedBox(height: 24),
              _label('Live Preview', cs),
              const SizedBox(height: 12),
              SizedBox(height: 320, child: preview),
            ]),
          );
        });
      },
    );
  }

  Widget _buildForm(
    BuildContext context,
    ColorScheme cs,
    BrandingState branding,
    List<BrandPalette> allPalettes,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Business Identity', cs),
        const SizedBox(height: 12),
        _Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label('Business Name', cs),
            const SizedBox(height: 8),
            TextField(
              controller: _nameCtrl,
              onChanged: (v) => _bloc.add(UpdateBusinessName(v)),
              decoration: _deco('e.g. Mini Stop'),
            ),
          ]),
        ),

        const SizedBox(height: 12),

        _Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label('Store Logo', cs),
            const SizedBox(height: 12),
            Row(children: [
              Container(
                width: 72, height: 72,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: branding.logoBytes != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Image.memory(branding.logoBytes!, fit: BoxFit.cover))
                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.store_outlined, color: cs.outline, size: 26),
                        const SizedBox(height: 2),
                        Text('No logo', style: TextStyle(fontSize: 9, color: cs.outline)),
                      ]),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: double.infinity, // ← Forces button to constrain to available width
                    child: OutlinedButton.icon(
                      onPressed: () => _pickLogo(context),
                      icon: const Icon(Icons.upload_outlined, size: 16),
                      label: const Text('Upload Logo', overflow: TextOverflow.ellipsis),
                      style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8))),
                    ),
                  ),
                  if (branding.logoBytes != null) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: () => _bloc.add(const RemoveLogo()),
                      icon: const Icon(Icons.delete_outline, size: 14),
                      label: const Text('Remove'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text('PNG or SVG, max 2 MB',
                      style: TextStyle(fontSize: 11, color: cs.outline)),
                ]),
              ),
            ]),
          ]),
        ),

        const SizedBox(height: 24),

        _sectionHeader('Typography', cs),
        const SizedBox(height: 12),
        _Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label('Business Name Font', cs),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: branding.selectedFont,
              isExpanded: true, // ← Prevents right-side overflow
              decoration: _deco('Font Family'),
              items: _kFonts
                  .map((f) => DropdownMenuItem(
                        value: f,
                        child: Text(f,
                            overflow: TextOverflow.ellipsis, // ← Truncates long names
                            style: TextStyle(fontFamily: f == 'Default' ? null : f)),
                      ))
                  .toList(),
              onChanged: (v) => _bloc.add(UpdateFont(v!)),
            ),
            const SizedBox(height: 20),
            _label('Name Text Color', cs),
            const SizedBox(height: 10),
            _ColorSwatch(
              swatches: _kFontSwatches,
              selected: branding.fontColor,
              onSelected: (c) => _bloc.add(UpdateFontColor(c)),
              allowHex: true,
            ),
          ]),
        ),

        const SizedBox(height: 24),

        _sectionHeader('Color Palette', cs),
        const SizedBox(height: 4),
        Text(
          'Each palette has a Dark and Light variant. Switch between them using the Color Mode toggle below.',
          style: TextStyle(fontSize: 12, color: cs.outline),
        ),
        const SizedBox(height: 14),

        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260,
            mainAxisExtent: 72,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: allPalettes.length +
              (branding.customPalettes.length < 3 ? 1 : 0),
          itemBuilder: (_, i) {
            if (i == allPalettes.length) {
              return _AddPaletteTile(onTap: () => _showPaletteEditor(context));
            }
            final p = allPalettes[i];
            final isCustom = branding.customPalettes.any((cp) => cp.id == p.id);
            return _PaletteTile(
              palette: p,
              darkMode: branding.darkMode,
              isSelected: branding.activePalette?.id == p.id,
              isCustom: isCustom,
              onTap: () => _bloc.add(UpdatePalette(p)),
              onEdit: isCustom ? () => _showPaletteEditor(context, existing: p) : null,
              onDelete: isCustom ? () => _bloc.add(DeleteCustomPalette(p.id)) : null,
            );
          },
        ),

        const SizedBox(height: 24),

        _sectionHeader('Color Mode', cs),
        const SizedBox(height: 4),
        Text(
          'Switches between the Dark and Light variant of your chosen palette.',
          style: TextStyle(fontSize: 12, color: cs.outline),
        ),
        const SizedBox(height: 12),
        _Card(
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(branding.darkMode ? 'Dark Mode' : 'Light Mode',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  branding.darkMode
                      ? 'Using the dark variant of the palette'
                      : 'Using the light variant of the palette',
                  style: TextStyle(fontSize: 12, color: cs.outline),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            _ModeToggle(
              value: branding.darkMode,
              onChanged: (v) => _bloc.add(ToggleDarkMode(v)),
            ),
          ]),
        ),
      ],
    );
  }

  Widget _buildPreview(BrandingState branding) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: _AppPreview(branding: branding),
    );
  }

  Future<void> _pickLogo(BuildContext context) async {
    Uint8List? bytes;

    try {
      if (Platform.isAndroid || Platform.isIOS) {
        // Mobile: use image_picker (camera roll, gallery)
        final picker = ImagePicker();
        final picked = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 512,
          maxHeight: 512,
        );
        if (picked != null) bytes = await picked.readAsBytes();
      } else {
        // Desktop/tablet: use file_picker
        final result = await FilePicker.platform.pickFiles(
          type: FileType.image,
          allowMultiple: false,
          withData: true,
        );
        if (result != null && result.files.isNotEmpty) {
          bytes = result.files.first.bytes;
        }
      }

      if (bytes != null && context.mounted) {
        context.read<BrandingBloc>().add(UpdateLogo(bytes));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  void _showPaletteEditor(BuildContext context, {BrandPalette? existing}) {
    showDialog(
      context: context,
      builder: (_) => BlocProvider.value(
        value: _bloc,
        child: _PaletteEditorDialog(existing: existing),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  LIVE APP PREVIEW
// ─────────────────────────────────────────────────────────────
class _AppPreview extends StatelessWidget {
  final BrandingState branding;
  const _AppPreview({required this.branding});

  Color get _bg      => branding.resolvedPrimary;
  Color get _sidebar => branding.resolvedSecondary;
  Color get _accent  => branding.resolvedAccent;
  bool  get _isLight => _bg.computeLuminance() > 0.4;
  Color get _text    => _isLight ? Colors.black87 : Colors.white;
  Color get _dim     => _isLight ? Colors.black38 : Colors.white38;
  Color get _card    => _isLight
      ? Colors.white.withOpacity(0.8)
      : Colors.white.withOpacity(0.06);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _bg,
      child: Row(children: [
        Container(
          width: 54,
          color: _sidebar,
          child: Column(children: [
            const SizedBox(height: 16),
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: _accent.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _accent.withOpacity(0.4)),
              ),
              child: branding.logoBytes != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: Image.memory(branding.logoBytes!, fit: BoxFit.cover))
                  : Icon(Icons.storefront_outlined, size: 16, color: _accent),
            ),
            const SizedBox(height: 20),
            _navIcon(Icons.point_of_sale, active: true),
            _navIcon(Icons.inventory_2_outlined),
            _navIcon(Icons.receipt_long_outlined),
            _navIcon(Icons.settings_outlined),
          ]),
        ),
        Expanded(
          child: Column(children: [
            Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _bg,
                border: Border(
                    bottom: BorderSide(
                        color: _isLight
                            ? Colors.black.withOpacity(0.08)
                            : Colors.white.withOpacity(0.08))),
              ),
              child: Row(children: [
                Text(
                  branding.businessName.isEmpty ? 'My Store' : branding.businessName,
                  style: branding.selectedFont == 'Default'
                    ? TextStyle(color: branding.fontColor, fontWeight: FontWeight.w800, fontSize: 12)
                    : GoogleFonts.getFont(
                        branding.selectedFont,
                        color: branding.fontColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                ),
                const Spacer(),
                Container(
                  width: 22, height: 22,
                  decoration: BoxDecoration(
                      color: _accent.withOpacity(0.2), shape: BoxShape.circle),
                  child: Icon(Icons.person_outline, size: 13, color: _accent),
                ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Row(children: [
                    _previewItemCard('Coca-Cola', '₱85'),
                    const SizedBox(width: 6),
                    _previewItemCard('Lay\'s', '₱55'),
                    const SizedBox(width: 6),
                    _previewItemCard('Milo', '₱130'),
                  ]),
                  const SizedBox(height: 6),
                  Row(children: [
                    _previewItemCard('Safeguard', '₱42'),
                    const SizedBox(width: 6),
                    _previewItemCard('Tide', '₱99'),
                    const SizedBox(width: 6),
                    _previewItemCard('Eden', '₱110'),
                  ]),
                ]),
              ),
            ),
            Container(
              height: 36, margin: const EdgeInsets.all(10),
              decoration:
                  BoxDecoration(color: _accent, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.check_circle_outline, size: 13,
                    color: _accent.computeLuminance() > 0.5 ? Colors.black : Colors.white),
                const SizedBox(width: 6),
                Text(
                  'Charge  ₱240.00',
                  style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w800,
                    color: _accent.computeLuminance() > 0.5 ? Colors.black : Colors.white,
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _navIcon(IconData icon, {bool active = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Icon(icon, size: 18, color: active ? _accent : _dim),
      );

  Widget _previewItemCard(String name, String price) => Expanded(
        child: Container(
          height: 58,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(6)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(name,
                  style: TextStyle(
                      fontSize: 8, color: _text, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              Text(price,
                  style: TextStyle(
                      fontSize: 9, color: _accent, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      );
}

// ─────────────────────────────────────────────────────────────
//  PALETTE TILE
// ─────────────────────────────────────────────────────────────
class _PaletteTile extends StatelessWidget {
  final BrandPalette palette;
  final bool darkMode;
  final bool isSelected;
  final bool isCustom;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _PaletteTile({
    required this.palette, required this.darkMode, required this.isSelected,
    required this.isCustom, required this.onTap, this.onEdit, this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isSelected ? palette.accent(darkMode) : Colors.white.withOpacity(0.12);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? palette.accent(darkMode).withOpacity(0.15)
              : const Color(0xFF232333),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: isSelected ? 2 : 1),
        ),
        child: Row(children: [
          _dot(palette.darkPrimary),
          const SizedBox(width: 1),
          _dot(palette.darkSecondary),
          const SizedBox(width: 1),
          _dot(palette.darkAccent),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Container(width: 1, height: 16, color: Colors.white12),
          ),
          _dot(palette.lightPrimary),
          const SizedBox(width: 2),
          _dot(palette.lightSecondary),
          const SizedBox(width: 2),
          _dot(palette.lightAccent),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  palette.name,
                  style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w700,
                    color: isSelected ? palette.accent(darkMode) : Colors.white,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (isCustom)
                  Text('Custom',
                      style: TextStyle(fontSize: 9, color: Colors.white.withOpacity(0.45))),
              ],
            ),
          ),
          if (isSelected)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(Icons.check_circle, size: 14, color: palette.accent(darkMode)),
            ),
          if (isCustom) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: GestureDetector(
                onTap: onEdit,
                child: Icon(Icons.edit_outlined, size: 13, color: Colors.white.withOpacity(0.5)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: GestureDetector(
                onTap: onDelete,
                child: const Icon(Icons.delete_outline, size: 13, color: Colors.redAccent),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _dot(Color c) => Container(
        width: 14, height: 14,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withOpacity(0.25), width: 1.5),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 2)],
        ),
      );
}

class _AddPaletteTile extends StatelessWidget {
  final VoidCallback onTap;
  const _AddPaletteTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white.withOpacity(0.15)),
          color: const Color(0xFF232333),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.add_circle_outline, size: 16, color: Colors.white.withOpacity(0.4)),
          const SizedBox(width: 6),
          Text('Create palette',
              style: TextStyle(
                  fontSize: 12, color: Colors.white.withOpacity(0.5),
                  fontWeight: FontWeight.w500)),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  PALETTE EDITOR DIALOG
// ─────────────────────────────────────────────────────────────
class _PaletteEditorDialog extends StatefulWidget {
  final BrandPalette? existing;
  const _PaletteEditorDialog({this.existing});

  @override
  State<_PaletteEditorDialog> createState() => _PaletteEditorDialogState();
}

class _PaletteEditorDialogState extends State<_PaletteEditorDialog>
    with SingleTickerProviderStateMixin {
  late TextEditingController _nameCtrl;
  late TabController _variantTabs;

  late Color _darkPrimary;
  late Color _darkSecondary;
  late Color _darkAccent;
  late Color _lightPrimary;
  late Color _lightSecondary;
  late Color _lightAccent;

  @override
  void initState() {
    super.initState();
    _variantTabs = TabController(length: 2, vsync: this);
    final e = widget.existing;
    _nameCtrl       = TextEditingController(text: e?.name ?? '');
    _darkPrimary    = e?.darkPrimary    ?? const Color(0xFF1A1A2E);
    _darkSecondary  = e?.darkSecondary  ?? const Color(0xFF16213E);
    _darkAccent     = e?.darkAccent     ?? const Color(0xFFE94560);
    _lightPrimary   = e?.lightPrimary   ?? const Color(0xFFF5F4FF);
    _lightSecondary = e?.lightSecondary ?? const Color(0xFFE8E6FF);
    _lightAccent    = e?.lightAccent    ?? const Color(0xFFE94560);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _variantTabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isEditing = widget.existing != null;
    final screenHeight = MediaQuery.of(context).size.height;
    final dialogMaxHeight = screenHeight < 650 ? screenHeight * 0.92 : 700.0;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: dialogMaxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEditing ? 'Edit Palette' : 'Create Custom Palette',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Define separate colors for the Dark and Light mode variants of this palette.',
                    style: TextStyle(fontSize: 12, color: cs.outline),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _nameCtrl,
                    decoration: _deco('Palette Name (e.g. Tropical Sunset)'),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: TabBar(
                      controller: _variantTabs,
                      indicatorSize: TabBarIndicatorSize.tab,
                      dividerColor: Colors.transparent,
                      indicator: BoxDecoration(
                        color: cs.surface,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4)
                        ],
                      ),
                      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      unselectedLabelStyle:
                          const TextStyle(fontWeight: FontWeight.w400, fontSize: 13),
                      tabs: const [
                        Tab(text: '🌙  Dark Variant'),
                        Tab(text: '☀️  Light Variant'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _variantTabs,
                children: [
                  _VariantPickerPanel(
                    bgHint: 'Dark background (e.g. #1A1A2E)',
                    sidebarHint: 'Dark sidebar (e.g. #16213E)',
                    accentHint: 'Dark accent (e.g. #E94560)',
                    primary: _darkPrimary, secondary: _darkSecondary, accent: _darkAccent,
                    onPrimaryChanged:   (c) => setState(() => _darkPrimary   = c),
                    onSecondaryChanged: (c) => setState(() => _darkSecondary = c),
                    onAccentChanged:    (c) => setState(() => _darkAccent    = c),
                  ),
                  _VariantPickerPanel(
                    bgHint: 'Light background (e.g. #F5F4FF)',
                    sidebarHint: 'Light sidebar (e.g. #E8E6FF)',
                    accentHint: 'Light accent (e.g. #E94560)',
                    primary: _lightPrimary, secondary: _lightSecondary, accent: _lightAccent,
                    onPrimaryChanged:   (c) => setState(() => _lightPrimary   = c),
                    onSecondaryChanged: (c) => setState(() => _lightSecondary = c),
                    onAccentChanged:    (c) => setState(() => _lightAccent    = c),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: _CombinedMiniPreview(
                darkPrimary: _darkPrimary, darkSecondary: _darkSecondary, darkAccent: _darkAccent,
                lightPrimary: _lightPrimary, lightSecondary: _lightSecondary, lightAccent: _lightAccent,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: Text(isEditing ? 'Save Changes' : 'Create Palette'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _save() {
    final name = _nameCtrl.text.trim().isEmpty ? 'My Palette' : _nameCtrl.text.trim();
    final bloc = context.read<BrandingBloc>();
    final newPalette = BrandPalette(
      id: widget.existing?.id ?? 'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      darkPrimary: _darkPrimary, darkSecondary: _darkSecondary, darkAccent: _darkAccent,
      lightPrimary: _lightPrimary, lightSecondary: _lightSecondary, lightAccent: _lightAccent,
    );
    if (widget.existing != null) {
      bloc.add(UpdateCustomPalette(newPalette));
    } else {
      bloc.add(AddCustomPalette(newPalette));
    }
    Navigator.pop(context);
  }
}

class _VariantPickerPanel extends StatelessWidget {
  final String bgHint, sidebarHint, accentHint;
  final Color primary, secondary, accent;
  final ValueChanged<Color> onPrimaryChanged, onSecondaryChanged, onAccentChanged;

  const _VariantPickerPanel({
    required this.bgHint, required this.sidebarHint, required this.accentHint,
    required this.primary, required this.secondary, required this.accent,
    required this.onPrimaryChanged, required this.onSecondaryChanged,
    required this.onAccentChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 12),
      child: Column(children: [
        _ColorPickerRow(label: 'Background', subtitle: bgHint, color: primary, onChanged: onPrimaryChanged),
        const SizedBox(height: 12),
        _ColorPickerRow(label: 'Sidebar', subtitle: sidebarHint, color: secondary, onChanged: onSecondaryChanged),
        const SizedBox(height: 12),
        _ColorPickerRow(label: 'Accent / CTA', subtitle: accentHint, color: accent, onChanged: onAccentChanged),
      ]),
    );
  }
}

class _CombinedMiniPreview extends StatelessWidget {
  final Color darkPrimary, darkSecondary, darkAccent;
  final Color lightPrimary, lightSecondary, lightAccent;

  const _CombinedMiniPreview({
    required this.darkPrimary, required this.darkSecondary, required this.darkAccent,
    required this.lightPrimary, required this.lightSecondary, required this.lightAccent,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Preview',
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.outline, letterSpacing: 0.8)),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Column(children: [
              Text('🌙 Dark',
                  style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.outline)),
              const SizedBox(height: 4),
              _MiniVariantPreview(primary: darkPrimary, secondary: darkSecondary, accent: darkAccent),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(children: [
              Text('☀️ Light',
                  style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.outline)),
              const SizedBox(height: 4),
              _MiniVariantPreview(primary: lightPrimary, secondary: lightSecondary, accent: lightAccent),
            ]),
          ),
        ]),
      ],
    );
  }
}

class _MiniVariantPreview extends StatelessWidget {
  final Color primary, secondary, accent;
  const _MiniVariantPreview({required this.primary, required this.secondary, required this.accent});

  @override
  Widget build(BuildContext context) {
    final onAccent = accent.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 56,
        child: Row(children: [
          Container(
            width: 36, color: secondary,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.grid_view, size: 12, color: accent),
              const SizedBox(height: 5),
              Icon(Icons.receipt_long, size: 12, color: Colors.white.withOpacity(0.25)),
              const SizedBox(height: 5),
              Icon(Icons.settings, size: 12, color: Colors.white.withOpacity(0.25)),
            ]),
          ),
          Expanded(
            child: Container(
              color: primary,
              padding: const EdgeInsets.all(6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                    height: 7,
                    decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(3))),
                const Spacer(),
                Container(
                  height: 14,
                  decoration:
                      BoxDecoration(color: accent, borderRadius: BorderRadius.circular(4)),
                  child: Center(
                    child: Text('Charge',
                        style: TextStyle(
                            color: onAccent, fontSize: 7, fontWeight: FontWeight.w800)),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ColorPickerRow extends StatelessWidget {
  final String label, subtitle;
  final Color color;
  final ValueChanged<Color> onChanged;

  const _ColorPickerRow({
    required this.label, required this.subtitle,
    required this.color, required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      GestureDetector(
        onTap: () => _showPicker(context),
        child: Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: cs.outlineVariant),
            boxShadow: [BoxShadow(color: color.withOpacity(0.45), blurRadius: 6, spreadRadius: 1)],
          ),
          child: const Icon(Icons.colorize_outlined, size: 16, color: Colors.white70),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          Text(subtitle, style: TextStyle(fontSize: 11, color: cs.outline)),
        ]),
      ),
      GestureDetector(
        onTap: () => _showPicker(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
              color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(6)),
          child: Text(
            '#${color.value.toRadixString(16).substring(2).toUpperCase()}',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, fontFamily: 'monospace'),
          ),
        ),
      ),
    ]);
  }

  void _showPicker(BuildContext context) {
    final ctrl = TextEditingController(
        text: color.value.toRadixString(16).substring(2).toUpperCase());

    const darkSwatches = [
      Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0D2137),
      Color(0xFF2D4A3E), Color(0xFF1A2E25), Color(0xFF2C2C2C),
      Color(0xFF3D1A26), Color(0xFF1C1C1C), Color(0xFF121212),
    ];
    const lightSwatches = [
      Color(0xFFF5F4FF), Color(0xFFE8E6FF), Color(0xFFF2F8F5),
      Color(0xFFDEF0E8), Color(0xFFF0F8FF), Color(0xFFD6EEFF),
      Color(0xFFFFF0F3), Color(0xFFFFD6E0), Color(0xFFFFFDE7),
    ];
    const accentSwatches = [
      Color(0xFFE94560), Color(0xFFD4A017), Color(0xFF00B4D8),
      Color(0xFFB5446E), Color(0xFFFF6B9D), Color(0xFFFFD600),
      Color(0xFF2D7A50), Color(0xFF0077B6), Color(0xFFF9A825),
    ];

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Set $label'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _swatchRow('Dark tones', darkSwatches, onChanged, context),
              const SizedBox(height: 8),
              _swatchRow('Light tones', lightSwatches, onChanged, context),
              const SizedBox(height: 8),
              _swatchRow('Accent colors', accentSwatches, onChanged, context),
              const SizedBox(height: 16),
              TextField(
                controller: ctrl,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  labelText: 'Custom Hex',
                  prefixText: '#  ',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              try {
                final hex = ctrl.text.replaceAll('#', '');
                if (hex.length == 6) {
                  onChanged(Color(int.parse('FF$hex', radix: 16)));
                }
              } catch (_) {}
              Navigator.pop(context);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }

  Widget _swatchRow(String title, List<Color> swatches,
      ValueChanged<Color> onChanged, BuildContext ctx) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w600,
                color: Theme.of(ctx).colorScheme.outline)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6, runSpacing: 6,
          children: swatches
              .map((c) => GestureDetector(
                    onTap: () {
                      onChanged(c);
                      Navigator.pop(ctx);
                    },
                    child: Container(
                      width: 30, height: 30,
                      decoration: BoxDecoration(
                        color: c, shape: BoxShape.circle,
                        border: Border.all(color: Colors.grey.withOpacity(0.35)),
                        boxShadow: [BoxShadow(color: c.withOpacity(0.4), blurRadius: 4)],
                      ),
                    ),
                  ))
              .toList(),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  TAB 2 — FORM BUILDER
//  Uses FormField / FieldType from models/form_field.dart
// ─────────────────────────────────────────────────────────────
class _FormBuilderTab extends StatefulWidget {
  final List<FormFields> fields;
  final VoidCallback onChanged;
  const _FormBuilderTab({required this.fields, required this.onChanged});

  @override
  State<_FormBuilderTab> createState() => _FormBuilderTabState();
}

class _FormBuilderTabState extends State<_FormBuilderTab> {
  List<FormFields> get _f => widget.fields;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0; // ← add this

    return LayoutBuilder(builder: (context, constraints) {
      final isWide = constraints.maxWidth >= 720;
      final editor = _buildEditor(cs);
      if (isWide) {
        return Row(children: [
          Expanded(flex: 5, child: editor),
          Container(width: 1, color: cs.outlineVariant),
          Expanded(flex: 4, child:_buildPreview(cs)),
        ]);
      }
      if (keyboardOpen) {
        return editor;
      }
      return Column(children: [
        Expanded(flex: 3, child: editor),
        Container(height: 1, color: cs.outlineVariant),
        Expanded(flex: 2, child: _buildPreview(cs)),
      ]);
    });
  }

Widget _buildEditor(ColorScheme cs) {
  return CustomScrollView(
    slivers: [
      // ── Header ──
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Form Fields',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                Text('Drag to reorder · Tap ½ to toggle width',
                    style: TextStyle(fontSize: 11, color: cs.outline)),
              ]),
            ),
            FilledButton.icon(
              onPressed: _addField,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Field'),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
            ),
          ]),
        ),
      ),

      // ── Locked rows ──
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(children: [
            _LockedRow(icon: Icons.label_outline, label: 'Product Name'),
            const SizedBox(height: 4),
            _LockedRow(icon: Icons.attach_money_outlined, label: 'Price (₱)'),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                  color: cs.primaryContainer.withOpacity(0.35),
                  borderRadius: BorderRadius.circular(6)),
              child: Text('↓  Custom fields',
                  style: TextStyle(
                      fontSize: 11, color: cs.primary, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 4),
          ]),
        ),
      ),

      // ── Custom fields list or empty state ──
      if (_f.isEmpty)
        SliverFillRemaining(
          child: Center(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.widgets_outlined, size: 40, color: cs.outlineVariant),
              const SizedBox(height: 10),
              Text('No custom fields yet', style: TextStyle(color: cs.outline)),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _addField, child: const Text('Add a field')),
            ]),
          ),
        )
      else
        SliverReorderableList(
  itemCount: _f.length,
  onReorder: (o, n) {
    setState(() {
      if (n > o) n--;
      _f.insert(n, _f.removeAt(o));
    });
    widget.onChanged();
  },
  proxyDecorator: (child, _, anim) => Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(10),
      child: child),
  itemBuilder: (_, i) => _FieldBlock(
    key: ValueKey(_f[i].id),   // ← key stays here
    index: i,
    field: _f[i],
    onEdit: () => _editField(i),
    onDelete: () {
      setState(() => _f.removeAt(i));
      widget.onChanged();
    },
    onToggleWidth: () {
      setState(() => _f[i].isHalf = !_f[i].isHalf);
      widget.onChanged();
    },
  ),
),

      // ── Bottom padding for keyboard ──
      SliverToBoxAdapter(
        child: SizedBox(height: MediaQuery.of(context).viewInsets.bottom + 16),
      ),
    ],
  );
}
  Widget _buildPreview(ColorScheme cs) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Text('Live Preview',
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700,
                letterSpacing: 1.1, color: cs.outline)),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Add New Product',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const Divider(height: 24),
                _previewField('Product Name'),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: _previewField('Price (₱)')),
                  const SizedBox(width: 10),
                ]),
                if (_f.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  LayoutBuilder(
                      builder: (_, c) => Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: _f
                                .map((field) => SizedBox(
                                      width: field.isHalf
                                          ? (c.maxWidth / 2) - 5
                                          : c.maxWidth,
                                      child: _renderWidget(field),
                                    ))
                                .toList(),
                          )),
                ],
                const SizedBox(height: 20),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  OutlinedButton(
                    onPressed: () {},
                    style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8))),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {},
                    style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8))),
                    child: const Text('Save Product'),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
    ]);
  }

  Widget _previewField(String label) => TextField(
        enabled: false,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
          filled: true,
          fillColor: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest
              .withOpacity(0.3),
        ),
      );

  Widget _renderWidget(FormFields field) {
    final cs = Theme.of(context).colorScheme;
    final lbl = field.label.isEmpty ? 'Label…' : field.label;
    switch (field.type) {
      case FieldType.toggle:
        return Container(
          decoration: BoxDecoration(
              border: Border.all(color: cs.outline.withOpacity(0.3)),
              borderRadius: BorderRadius.circular(8)),
          child: SwitchListTile(
              title: Text(lbl, style: const TextStyle(fontSize: 13)),
              value: false,
              onChanged: null,
              dense: true),
        );
      case FieldType.dropdown:
        return DropdownButtonFormField<String>(
          value: field.options.isNotEmpty ? field.options.first : null,
          decoration: InputDecoration(
              labelText: lbl,
              border: const OutlineInputBorder(),
              isDense: true,
              filled: true,
              fillColor: cs.surfaceContainerHighest.withOpacity(0.3)),
          items: (field.options.isEmpty ? ['Option 1'] : field.options)
              .map((o) => DropdownMenuItem(value: o, child: Text(o)))
              .toList(),
          onChanged: null,
        );
      case FieldType.multiline:
        return TextField(
            enabled: false,
            maxLines: 3,
            decoration: InputDecoration(
                labelText: lbl,
                border: const OutlineInputBorder(),
                isDense: true,
                filled: true,
                fillColor: cs.surfaceContainerHighest.withOpacity(0.3)));
      default:
        return TextField(
          enabled: false,
          decoration: InputDecoration(
            labelText: lbl,
            border: const OutlineInputBorder(),
            isDense: true,
            filled: true,
            fillColor: cs.surfaceContainerHighest.withOpacity(0.3),
            suffixIcon: field.type == FieldType.barcode
                ? const Icon(Icons.qr_code_scanner, size: 18)
                : null,
          ),
        );
    }
  }

  void _addField() => _showFieldDialog();
  void _editField(int i) => _showFieldDialog(field: _f[i], index: i);

  void _showFieldDialog({FormFields? field, int? index}) {
    final isEdit = field != null;
    final lblCtrl = TextEditingController(text: field?.label ?? '');
    var options = List<String>.from(field?.options ?? []);
    final optCtrl = TextEditingController();
    var type   = field?.type   ?? FieldType.text;
    var isHalf = field?.isHalf ?? false;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDS) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(isEdit ? 'Edit Field' : 'Add Field',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    TextField(
                        controller: lblCtrl,
                        decoration: _deco('Field Label'),
                        autofocus: true),
                    const SizedBox(height: 14),
                    const Text('Field Type',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6, runSpacing: 6,
                      children: FieldType.values.map((t) {
                        final sel = type == t;
                        final cs = Theme.of(context).colorScheme;
                        return GestureDetector(
                          onTap: () => setDS(() => type = t),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                            decoration: BoxDecoration(
                              color: sel ? cs.primary : cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(_fTypeIcon(t), size: 13,
                                  color: sel ? Colors.white : cs.onSurface),
                              const SizedBox(width: 5),
                              Text(_fTypeLabel(t),
                                  style: TextStyle(
                                      fontSize: 11, fontWeight: FontWeight.w600,
                                      color: sel ? Colors.white : cs.onSurface)),
                            ]),
                          ),
                        );
                      }).toList(),
                    ),

                    // ── CHIP-BASED OPTIONS INPUT ──────────────────
                    if (type == FieldType.dropdown) ...[
                      const SizedBox(height: 16),
                      _OptionsChipField(
                        options: options,
                        controller: optCtrl,
                        onOptionsChanged: (updated) {
                          setDS(() => options = updated);
                        },
                      ),
                    ],

                    const SizedBox(height: 14),
                    Container(
                      decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withOpacity(0.5),
                          borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                      child: Row(children: [
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('Half-Width',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w600, fontSize: 13)),
                              Text(
                                  isHalf
                                      ? 'Side by side with next field'
                                      : 'Spans full width',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: Theme.of(context).colorScheme.outline)),
                            ])),
                        Switch(value: isHalf, onChanged: (v) => setDS(() => isHalf = v)),
                      ]),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Cancel')),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () {
                            final opts = type == FieldType.dropdown
                                ? options
                                : <String>[];
                            setState(() {
                              if (isEdit) {
                                _f[index!]
                                  ..label   = lblCtrl.text.trim().isEmpty ? 'Untitled' : lblCtrl.text.trim()
                                  ..type    = type
                                  ..isHalf  = isHalf
                                  ..options = opts;
                              } else {
                                _f.add(FormFields(
                                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                                  label: lblCtrl.text.trim().isEmpty ? 'Untitled' : lblCtrl.text.trim(),
                                  type: type,
                                  isHalf: isHalf,
                                  options: opts,
                                ));
                              }
                            });
                            widget.onChanged();
                            Navigator.pop(ctx);
                          },
                          style: FilledButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8))),
                          child: Text(isEdit ? 'Save' : 'Add Field'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}



// ─── Field block ───────────────────────────────────────────────
class _FieldBlock extends StatelessWidget {
  final FormFields field;
  final int index;
  final VoidCallback onEdit, onDelete, onToggleWidth;

  const _FieldBlock({
    super.key, 
    required this.field, 
    required this.index,
    required this.onEdit, 
    required this.onDelete, 
    required this.onToggleWidth,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tc = _fTypeColor(field.type);
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: cs.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onEdit,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: cs.outlineVariant)),
            child: Row(children:[
              
              // ── Custom Drag Handle ──
              ReorderableDragStartListener(
                index: index,
                child: Container(
                  color: Colors.transparent, 
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  child: Icon(Icons.drag_indicator, color: cs.outlineVariant, size: 18),
                ),
              ),

              // ── Type icon ──
              Container(
                width: 28, height: 28, 
                decoration: BoxDecoration(
                    color: tc.withOpacity(0.12), borderRadius: BorderRadius.circular(7)),
                child: Icon(_fTypeIcon(field.type), size: 14, color: tc), 
              ),
              const SizedBox(width: 10), 

              // ── Label & subtitle ──
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10), 
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, 
                    mainAxisAlignment: MainAxisAlignment.center,
                    children:[
                      Text(field.label.isEmpty ? 'Untitled' : field.label,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          maxLines: 1, 
                          overflow: TextOverflow.ellipsis), 
                      const SizedBox(height: 2),
                      Text(
                          _fTypeLabel(field.type) +
                              (field.isHalf ? ' · ½ width' : ' · full width'),
                          style: TextStyle(fontSize: 10, color: cs.outline),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // ── Width toggle ──
              GestureDetector(
                onTap: onToggleWidth,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), 
                  decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(5)),
                  child: Text(field.isHalf ? '½' : '1',
                      style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800, color: cs.outline)), 
                ),
              ),
              const SizedBox(width: 6),

              // ── Edit Button (Fixed) ──
              InkWell(
                onTap: onEdit,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Icon(Icons.edit_outlined, size: 18, color: cs.outline),
                ),
              ),

              // ── Delete Button (Fixed) ──
              InkWell(
                onTap: onDelete,
                borderRadius: BorderRadius.circular(16),
                child: const Padding(
                  padding: EdgeInsets.all(8.0),
                  child: Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                ),
              ),
              const SizedBox(width: 6), 
              
            ]),
          ),
        ),
      ),
    );
  }
}

// ─── Locked row ────────────────────────────────────────────────
class _LockedRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _LockedRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withOpacity(0.35),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.4)),
      ),
      child: Row(children: [
        Icon(Icons.lock_outline, size: 13, color: cs.outline),
        const SizedBox(width: 8),
        Icon(icon, size: 14, color: cs.outline),
        const SizedBox(width: 7),
        Text(label, style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.65))),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
              color: cs.outlineVariant.withOpacity(0.3),
              borderRadius: BorderRadius.circular(3)),
          child: Text('Required',
              style: TextStyle(
                  fontSize: 9, color: cs.outline, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }
}

// ─── Color swatch ──────────────────────────────────────────────
class _ColorSwatch extends StatelessWidget {
  final List<Color> swatches;
  final Color selected;
  final ValueChanged<Color> onSelected;
  final bool allowHex;

  const _ColorSwatch({
    required this.swatches, required this.selected,
    required this.onSelected, this.allowHex = false,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8, runSpacing: 8,
      children: [
        ...swatches.map((c) => _Dot(
            color: c, isSelected: selected == c, onTap: () => onSelected(c))),
        if (allowHex)
          GestureDetector(
            onTap: () => _hexDialog(context),
            child: Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.grey.shade500, width: 1.5)),
              child: const Icon(Icons.colorize_outlined, size: 14, color: Colors.grey),
            ),
          ),
      ],
    );
  }

  void _hexDialog(BuildContext context) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Custom Hex Color'),
        content: TextField(
          controller: ctrl,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F#]')),
            LengthLimitingTextInputFormatter(7),
          ],
          decoration: InputDecoration(
              labelText: '#RRGGBB',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              isDense: true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              try {
                final hex = ctrl.text.replaceAll('#', '');
                if (hex.length == 6) {
                  onSelected(Color(int.parse('FF$hex', radix: 16)));
                }
              } catch (_) {}
              Navigator.pop(context);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;
  const _Dot({required this.color, required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 32, height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle, color: color,
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
            width: 2.5,
          ),
          boxShadow: isSelected
              ? [BoxShadow(color: color.withOpacity(0.5), blurRadius: 8, spreadRadius: 1)]
              : [],
        ),
        child: isSelected ? const Icon(Icons.check, size: 13, color: Colors.white) : null,
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _ModeToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
          color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _chip('Light', !value, cs, () => onChanged(false)),
        _chip('Dark', value, cs, () => onChanged(true)),
      ]),
    );
  }

  Widget _chip(String label, bool active, ColorScheme cs, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: active ? cs.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: active
              ? [BoxShadow(color: Colors.black.withOpacity(0.07), blurRadius: 4)]
              : [],
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 13,
                fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                color: active ? cs.onSurface : cs.outline)),
      ),
    );
  }
}

// ─── Shared card ───────────────────────────────────────────────
class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: child,
    );
  }
}
// ─── Options chip input (replaces multiline textfield for dropdowns) ──
class _OptionsChipField extends StatefulWidget {
  final List<String> options;
  final TextEditingController controller;
  final ValueChanged<List<String>> onOptionsChanged;

  const _OptionsChipField({
    required this.options,
    required this.controller,
    required this.onOptionsChanged,
  });

  @override
  State<_OptionsChipField> createState() => _OptionsChipFieldState();
}

class _OptionsChipFieldState extends State<_OptionsChipField> {
  final _focusNode = FocusNode();

  void _addOption() {
    final text = widget.controller.text.trim();
    if (text.isEmpty) return;
    if (widget.options.contains(text)) {
      // Flash duplicate — just clear, no add
      widget.controller.clear();
      return;
    }
    final updated = List<String>.from(widget.options)..add(text);
    widget.onOptionsChanged(updated);
    widget.controller.clear();
    // Keep focus so user can rapidly add multiple options
    _focusNode.requestFocus();
  }

  void _removeOption(int index) {
    final updated = List<String>.from(widget.options)..removeAt(index);
    widget.onOptionsChanged(updated);
  }

//  void _reorderOption(int oldIndex, int newIndex) {
//    final updated = List<String>.from(widget.options);
//    if (newIndex > oldIndex) newIndex--;
//    final item = updated.removeAt(oldIndex);
//    updated.insert(newIndex, item);
//    widget.onOptionsChanged(updated);
//  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final typeColor = _fTypeColor(FieldType.dropdown); // teal

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header row
        Row(children: [
          Icon(Icons.list_alt_outlined, size: 14, color: typeColor),
          const SizedBox(width: 6),
          Text('Options',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface)),
          const Spacer(),
          if (widget.options.isNotEmpty)
            Text('${widget.options.length} item${widget.options.length != 1 ? 's' : ''}',
                style: TextStyle(fontSize: 10, color: cs.outline)),
        ]),
        const SizedBox(height: 4),
        Text('Type an option and press Enter or + to add it',
            style: TextStyle(fontSize: 10, color: cs.outline)),

        // ── Existing options as reorderable chips ────────────
        if (widget.options.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withOpacity(0.35),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cs.outlineVariant.withOpacity(0.5)),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: widget.options.asMap().entries.map((entry) {
                final idx = entry.key;
                final val = entry.value;
                return InputChip(
                  label: Text(val, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                  deleteIcon: const Icon(Icons.close, size: 14),
                  onDeleted: () => _removeOption(idx),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  backgroundColor: typeColor.withOpacity(0.08),
                  side: BorderSide(color: typeColor.withOpacity(0.25)),
                  labelStyle: TextStyle(color: cs.onSurface),
                  deleteIconColor: cs.outline,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                );
              }).toList(),
            ),
          ),
        ],

        // ── Add new option input ─────────────────────────────
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focusNode,
              onSubmitted: (_) => _addOption(),
              decoration: InputDecoration(
                labelText: 'Add option',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                filled: true,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                prefixIcon: Icon(Icons.add_circle_outline, size: 16, color: typeColor.withOpacity(0.6)),
              ),
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: _addOption,
            style: FilledButton.styleFrom(
              backgroundColor: typeColor,
              foregroundColor: Colors.white,
              minimumSize: const Size(40, 40),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Icon(Icons.add, size: 18),
          ),
        ]),

        // ── Quick-add presets ────────────────────────────────
        if (widget.options.isEmpty) ...[
          const SizedBox(height: 10),
          Text('Quick add:', style: TextStyle(fontSize: 10, color: cs.outline)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _quickPreset('S  M  L  XL', ['S', 'M', 'L', 'XL'], cs, typeColor),
              _quickPreset('XS  S  M  L  XL  XXL', ['XS', 'S', 'M', 'L', 'XL', 'XXL'], cs, typeColor),
              _quickPreset('Small  Med  Large', ['Small', 'Medium', 'Large'], cs, typeColor),
            ],
          ),
        ],
      ],
    );
  }

  Widget _quickPreset(String label, List<String> values, ColorScheme cs, Color typeColor) {
    return GestureDetector(
      onTap: () => widget.onOptionsChanged(values),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: typeColor.withOpacity(0.06),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: typeColor.withOpacity(0.2)),
        ),
        child: Text(label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: typeColor)),
      ),
    );
  }
}

// ─── Shared helpers ────────────────────────────────────────────
Widget _sectionHeader(String text, ColorScheme cs) => Text(text,
    style: TextStyle(
        fontSize: 15, fontWeight: FontWeight.w800,
        letterSpacing: -0.3, color: cs.onSurface));

Widget _label(String text, ColorScheme cs) => Text(text,
    style: TextStyle(
        fontSize: 11, fontWeight: FontWeight.w700,
        letterSpacing: 0.3, color: cs.outline));

InputDecoration _deco(String hint) => InputDecoration(
      labelText: hint,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      filled: true,
      isDense: true,
    );

IconData _fTypeIcon(FieldType t) {
  switch (t) {
    case FieldType.text:      return Icons.text_fields_outlined;
    case FieldType.number:    return Icons.pin_outlined;
    case FieldType.barcode:   return Icons.qr_code_scanner_outlined;
    case FieldType.toggle:    return Icons.toggle_on_outlined;
    case FieldType.dropdown:  return Icons.arrow_drop_down_circle_outlined;
    case FieldType.multiline: return Icons.notes_outlined;
  }
}

String _fTypeLabel(FieldType t) {
  switch (t) {
    case FieldType.text:      return 'Text';
    case FieldType.number:    return 'Number';
    case FieldType.barcode:   return 'Barcode';
    case FieldType.toggle:    return 'Toggle';
    case FieldType.dropdown:  return 'Dropdown';
    case FieldType.multiline: return 'Multiline';
  }
}

Color _fTypeColor(FieldType t) {
  switch (t) {
    case FieldType.text:      return Colors.blue;
    case FieldType.number:    return Colors.orange;
    case FieldType.barcode:   return Colors.purple;
    case FieldType.toggle:    return Colors.green;
    case FieldType.dropdown:  return Colors.teal;
    case FieldType.multiline: return Colors.indigo;
  }
}