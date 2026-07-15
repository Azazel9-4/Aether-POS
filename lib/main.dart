import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:isar/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/shop_config.dart';
import 'models/product.dart';
import 'blocs/activation/activation_bloc.dart';
import 'blocs/activation/activation_event.dart';
import 'blocs/activation/activation_state.dart';
import 'blocs/branding/branding_bloc.dart';
import 'blocs/branding/branding_state.dart';
import 'blocs/inventory/inventory_bloc.dart';
import 'blocs/branding/branding_event.dart';
import 'blocs/inventory/inventory_event.dart';

import 'screens/register_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/inventory_screen.dart'; 
import 'screens/dashboard_screen.dart'; // ── Import where SalesBloc is currently defined
import 'screens/expenses_screen.dart'; // ── ADD THIS LINE

import 'models/transaction_record.dart';
import 'models/expense_record.dart';

import 'blocs/auth/lock_cubit.dart';
import 'screens/lock_screen.dart';
import 'screens/history_screen.dart';
late Isar isar;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  debugPrint("🚀 Main started");

  // 1. Initialize Supabase safely
  try {
    await Supabase.initialize(
      url: 'https://bsxjtmtxrnqyxtoxdcsh.supabase.co',
      anonKey: 'sb_publishable_zklTN4xYyo9pACSuBkfcEQ_PYe5yrmW',
    );
    debugPrint("✅ Supabase initialized");
  } catch (e) {
    debugPrint("❌ NETWORK ERROR DETAILED: $e");
    debugPrint("❌ CRITICAL: Supabase failed to initialize: $e");
  }

  // 2. Open Isar
  try {
    final dir = await getApplicationDocumentsDirectory();
    debugPrint("📂 App directory: ${dir.path}");
    
    isar = await Isar.open([
      ShopConfigSchema, 
      ProductSchema, 
      IsarTransactionSchema,
      IsarBusinessExpenseSchema, 
      IsarProcurementSchema, 
      IsarPayrollSchema
    ],
    directory: dir.path,
    );
    debugPrint("💾 Isar opened successfully");
        // 👇 TEMPORARY - REMOVE AFTER RUNNING ONCE
    //await isar.writeTxn(() async => await isar.shopConfigs.clear());
    //debugPrint('🧹 Cleared all ShopConfigs');
    // 👆 REMOVE AFTER RUNNING ONCE
  } catch (e) {
    debugPrint("❌ Isar failed to open: $e");
  }


  // 3. Debug tenant data
  final configs = await isar.shopConfigs.where().findAll();
  debugPrint("🔍 Total ShopConfigs in Isar: ${configs.length}");
  for (var c in configs) {
    debugPrint("🔍 Found Config: TenantID=${c.tenantId}, Activated=${c.isActivated}");
  }

  // 4. Set initial tenant
// 4. Set initial tenant
final allConfigs = await isar.shopConfigs
    .filter()
    .isCurrentEqualTo(true)
    .findAll();
final config = allConfigs.isNotEmpty ? allConfigs.last : null;
final initialTenantId = config?.tenantId ?? '';
debugPrint("🎯 Initializing app with TenantID: $initialTenantId");

  runApp(POSApp(tenantId: initialTenantId));
}
Future<void> switchTenant(Isar isar) async {
  await isar.writeTxn(() async {
    final all = await isar.shopConfigs.where().findAll();
    for (final c in all) {
      c.isCurrent = false;
      await isar.shopConfigs.put(c);
    }
  });
  // Then navigate back to ActivationScreen
}
// ─────────────────────────────────────────────────────────────
//  ROOT APP 
// ─────────────────────────────────────────────────────────────
class POSApp extends StatelessWidget {
  final String tenantId;
  const POSApp({super.key, required this.tenantId});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ActivationBloc(isar)..add(CheckActivationStatus())),
        BlocProvider(create: (_) => LockCubit(isar)),
      ],
      child: const AppNavigator(),
    );
  }
}

class AppNavigator extends StatelessWidget {
  const AppNavigator({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ActivationBloc, ActivationState>(
      builder: (context, state) {
        if (state is ActivationSuccess) {
          return BlocBuilder<LockCubit, bool>(
            builder: (context, isLocked) {
              if (isLocked) return MaterialApp(
                debugShowCheckedModeBanner: false,
                home: LockScreen(isar: isar),
              );

              return FutureBuilder<ShopConfig?>(
                key: const ValueKey('tenant_future'), // ← add this key

                future: isar.shopConfigs
                    .filter()
                    .isCurrentEqualTo(true)
                    .findFirst(),
                builder: (context, snapshot) {
                  debugPrint('🔍 FutureBuilder tenantId: ${snapshot.data?.tenantId}'); // ← add this

                  if (!snapshot.hasData) {
                    return const MaterialApp(
                      home: Scaffold(
                        body: Center(child: CircularProgressIndicator()),
                      ),
                    );
                  }
                  final currentTenantId = snapshot.data?.tenantId ?? '';
                  debugPrint('🔍 FutureBuilder tenantId: "$currentTenantId"'); // ← add


                  // ✅ Rebuild ALL blocs when tenant changes
                  return MultiBlocProvider(
                    key: ValueKey(currentTenantId),
                    providers: [
                      BlocProvider(
                        create: (_) => BrandingBloc(isar, tenantId: currentTenantId)
                          ..add(const LoadBranding()),
                      ),
                      BlocProvider(
                        create: (_) => InventoryBloc(isar, tenantId: currentTenantId)
                          ..add(const LoadInventory()),
                      ),
                      BlocProvider(
                        create: (_) => SalesBloc(isar, tenantId: currentTenantId)
                          ..add(LoadTransactions()),
                      ),
                      BlocProvider(
                        create: (_) => ExpensesBloc(isar, tenantId: currentTenantId)
                          ..add(LoadExpenses()),
                      ),
                    ],
                    child: BlocBuilder<BrandingBloc, BrandingState>(
                      builder: (context, branding) {
                        return MaterialApp(
                          debugShowCheckedModeBanner: false,
                          title: branding.businessName.isEmpty ? 'POS' : branding.businessName,
                          theme: branding.themeData,
                          home: const MainPOSScreen(),
                        );
                      },
                    ),
                  );
                },
              );
            },
          );
        }

        // NEW
        if (state is ActivationLoading) {
          return const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        return MaterialApp(
          debugShowCheckedModeBanner: false,
          home: const ActivationScreen(),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  ACTIVATION SCREEN 
// ─────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────
//  ACTIVATION SCREEN (2-Step Flow)
// ─────────────────────────────────────────────────────────────
class ActivationScreen extends StatefulWidget {
  const ActivationScreen({super.key});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final emailCtrl = TextEditingController();
  //final storeNameCtrl = TextEditingController();
  final codeCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: BlocConsumer<ActivationBloc, ActivationState>(
        listener: (context, state) {
          if (state is ActivationFailed) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.error), backgroundColor: Colors.red),
            );
          }
        },
builder: (context, state) {
  return SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 80, height: 80,
                  decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(20)),
                  child: Icon(Icons.storefront, size: 44, color: cs.primary),
                ),
              ),
              const SizedBox(height: 28),

              if (state is ActivationLoading)
                const Center(child: CircularProgressIndicator())
              else if (state is ActivationStep2Pending)
                _buildStep2Code(context, cs, hasCode: false)
              else if (state is ActivationStep2HasCode)         // ← ADD THIS
                _buildStep2Code(context, cs, hasCode: true)     // ← ADD THIS
              else
                _buildStep1Form(context, cs),
            ],
          ),
        ),
      ),
    ),
  );
},
      ),
    );
  }

Widget _buildStep1Form(BuildContext context, ColorScheme cs) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children:[
      Text('Register your POS', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: cs.onSurface), textAlign: TextAlign.center),
      const SizedBox(height: 6),
      Text('Submit a request to the Super Admin.', style: TextStyle(color: cs.outline, fontSize: 14), textAlign: TextAlign.center),
      const SizedBox(height: 36),
      TextField(
        controller: emailCtrl,
        decoration: const InputDecoration(labelText: 'Gmail', border: OutlineInputBorder(), prefixIcon: Icon(Icons.email)),
      ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: () {
          if (emailCtrl.text.isNotEmpty) {
            context.read<ActivationBloc>().add(SubmitActivationRequest(emailCtrl.text, ''));
          }
        },
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: const Text('Request Activation', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    ],
  );
}

Widget _buildStep2Code(BuildContext context, ColorScheme cs, {required bool hasCode}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        hasCode ? 'Welcome Back!' : 'Request Sent!',        // ← different title
        style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: cs.primary),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 6),
      Text(
        hasCode
            ? 'Enter your existing activation code to continue.'   // ← different subtitle
            : 'Enter the 10-character code from your Super Admin to activate.',
        style: TextStyle(color: cs.outline, fontSize: 14),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 36),
      TextField(
        controller: codeCtrl,
        textAlign: TextAlign.center,
        maxLength: 10,
        textCapitalization: TextCapitalization.characters,
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 8),
        decoration: InputDecoration(
          counterText: '',
          hintText: 'XXXXXXXX',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: () => context.read<ActivationBloc>().add(
            SubmitActivationCode(codeCtrl.text.toUpperCase(), emailCtrl.text)),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: const Text('Activate Device',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      TextButton(
        onPressed: () => context.read<ActivationBloc>().add(ResetToStep1()),
        child: const Text('Go back to request form'),
      ),
    ],
  );
}
}

// ─────────────────────────────────────────────────────────────
//  MAIN POS SCREEN — Adaptive Sidebar
// ─────────────────────────────────────────────────────────────

enum _NavDest { dashboard, register, inventory, expenses, history, settings }

class MainPOSScreen extends StatefulWidget {
  const MainPOSScreen({super.key});

  @override
  State<MainPOSScreen> createState() => _MainPOSScreenState();
}

class _MainPOSScreenState extends State<MainPOSScreen> {
  _NavDest _selected = _NavDest.dashboard; 
  bool _railExpanded = false; 

  static const _destinations =[
    (dest: _NavDest.dashboard, icon: Icons.dashboard_outlined,             activeIcon: Icons.dashboard,              label: 'Dashboard'),
    (dest: _NavDest.register,  icon: Icons.point_of_sale_outlined,         activeIcon: Icons.point_of_sale,          label: 'Register'),
    (dest: _NavDest.inventory, icon: Icons.inventory_2_outlined,           activeIcon: Icons.inventory,              label: 'Inventory'),
    (dest: _NavDest.expenses,  icon: Icons.account_balance_wallet_outlined,activeIcon: Icons.account_balance_wallet, label: 'Expenses'),
    (dest: _NavDest.history,   icon: Icons.receipt_long_outlined,          activeIcon: Icons.receipt_long,           label: 'History'),
    (dest: _NavDest.settings,  icon: Icons.settings_outlined,              activeIcon: Icons.settings,               label: 'Settings'),
  ];

  Widget _buildScreen(_NavDest dest) {
    switch (dest) {
      case _NavDest.dashboard: return const DashboardScreen(); 
      case _NavDest.register:  return const RegisterScreen();
      case _NavDest.inventory: return const InventoryScreen();
      case _NavDest.expenses: return const ExpensesScreen();
      case _NavDest.history:  return const HistoryScreen();
      case _NavDest.settings:  return const SettingsScreen();
      
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isPhone = width < 600;
    final isDesktop = width >= 900;

    if (isPhone) return _buildPhoneLayout();
    if (isDesktop) return _buildDesktopLayout();
    return _buildTabletLayout();
  }

  // ── PHONE: Custom Scrollable Bottom Navigation Bar ──
Widget _buildPhoneLayout() {
  final branding = context.watch<BrandingBloc>().state;
  final accent = branding.resolvedAccent;
  final cs = Theme.of(context).colorScheme;
  final screenWidth = MediaQuery.of(context).size.width;

  final double itemWidth = (screenWidth / 4.5).clamp(72.0, 90.0);

  Widget navItem(_NavDest dest, IconData icon, IconData activeIcon, String label) {
    final isSelected = _selected == dest;
    return InkWell(
      onTap: () => setState(() => _selected = dest),
      child: SizedBox(
        width: itemWidth,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected ? accent.withOpacity(0.2) : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(isSelected ? activeIcon : icon,
                  color: isSelected ? accent : cs.onSurface.withOpacity(0.6), size: 24),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? cs.onSurface : cs.onSurface.withOpacity(0.6),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  return Scaffold(
    body: _buildScreen(_selected),
    bottomNavigationBar: Container(
      height: 80 + MediaQuery.of(context).padding.bottom,
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: cs.surface,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, -4))
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        child: Row(
          children: [
            // ── All nav destinations ──
            ..._destinations.map((d) => navItem(d.dest, d.icon, d.activeIcon, d.label)),

            // ── Lock button ──
            InkWell(
              onTap: () {
                context.read<LockCubit>().lock();
                setState(() => _selected = _NavDest.dashboard);
              },
              child: SizedBox(
                width: itemWidth,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.lock_outline,
                          color: Colors.redAccent, size: 24),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Lock',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Colors.redAccent,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  Widget _buildTabletLayout() => Scaffold(body: Row(children:[_buildRail(extended: false), const VerticalDivider(width: 1, thickness: 1), Expanded(child: _buildScreen(_selected))]));
  Widget _buildDesktopLayout() => Scaffold(body: Row(children:[_buildRail(extended: _railExpanded), const VerticalDivider(width: 1, thickness: 1), Expanded(child: _buildScreen(_selected))]));

  Widget _buildRail({required bool extended}) {
    final branding = context.watch<BrandingBloc>().state;
    final accent = branding.resolvedAccent;
    final sidebarBg = branding.resolvedSecondary;
    final isDesktop = MediaQuery.of(context).size.width >= 900;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      width: extended ? 200 : 72,
      child: Container(
        color: sidebarBg,
        child: Column(
          children:[
            const SafeArea(bottom: false, child: SizedBox(height: 24)),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: _destinations.map((d) {
                  final isSelected = _selected == d.dest;
                  return _SidebarItem(
                    icon: isSelected ? d.activeIcon : d.icon,
                    label: d.label,
                    isSelected: isSelected,
                    extended: extended,
                    accent: accent,
                    sidebarBg: sidebarBg,
                    onTap: () => setState(() => _selected = d.dest),
                  );
                }).toList(),
              ),
            ),

                        // 👈 NEW: The Lock Button below the tabs!
            const Divider(height: 1),
            _SidebarItem(
              icon: Icons.lock_outline,
              label: 'Lock System',
              isSelected: false,
              extended: extended,
              accent: Colors.redAccent, // Red to stand out
              sidebarBg: sidebarBg,
              onTap: () {
                context.read<LockCubit>().lock(); // Locks the app!
                setState(() => _selected = _NavDest.dashboard); // Reset view for next unlock
              },
            ),
            if (isDesktop) ...[
              const Divider(height: 1),
              _SidebarItem(
                icon: extended ? Icons.chevron_left : Icons.chevron_right,
                label: 'Collapse',
                isSelected: false,
                extended: extended,
                accent: accent.withOpacity(0.5),
                sidebarBg: sidebarBg,
                onTap: () => setState(() => _railExpanded = !_railExpanded),
              ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected, extended;
  final Color accent, sidebarBg;
  final VoidCallback onTap;

  const _SidebarItem({
    required this.icon, required this.label, required this.isSelected,
    required this.extended, required this.accent, required this.sidebarBg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220), 
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: isSelected ? accent.withOpacity(0.15) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: isSelected ? Border.all(color: accent.withOpacity(0.25), width: 1) : null,
            ),
            child: Row(
              children:[
Icon(icon, size: 20, color: isSelected ? accent : (sidebarBg.computeLuminance() > 0.4 ? Colors.black54 : Colors.white54)),
                const Flexible(child: SizedBox(width: 12)),
                Expanded(
                  child: AnimatedOpacity(
                    opacity: extended ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 150),
                    child: Text(
                      label,
                      style: TextStyle(
color: isSelected ? accent : (sidebarBg.computeLuminance() > 0.4 ? Colors.black54 : Colors.white60),
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.clip, 
                      maxLines: 1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

