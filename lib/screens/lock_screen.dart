import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../blocs/auth/lock_cubit.dart';
import 'package:isar/isar.dart';
import '../models/shop_config.dart';

// Auto-formats passkey input to XX-XX-XX-XX-XX
class PasskeyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    String text =
        newValue.text.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
    if (text.length > 10) text = text.substring(0, 10);

    StringBuffer buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      buffer.write(text[i]);
      if ((i + 1) % 2 == 0 && i != text.length - 1) buffer.write('-');
    }

    String string = buffer.toString();
    return newValue.copyWith(
        text: string,
        selection: TextSelection.collapsed(offset: string.length));
  }
}

// ─────────────────────────────────────────────────────────────
//  LOCK SCREEN — Gmail → check existing code or request new one
// ─────────────────────────────────────────────────────────────
class LockScreen extends StatefulWidget {
  final Isar isar;
  const LockScreen({super.key, required this.isar});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _emailCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  int _step = 1;
  bool _hasExistingCode = false;
  bool _isLoading = false;
  bool _isAccountLocked = false; // ← subscription lock flag
  String? _errorText;

  final _supabase = Supabase.instance.client;

  // ── STEP 1: Check Gmail → existing activation or request new unlock ──
  Future<void> _submitEmail() async {
    final email = _emailCtrl.text.trim();

    final emailRegex = RegExp(r'^[\w\.\+\-]+@[\w\-]+\.[a-zA-Z]{2,}$');
    if (!emailRegex.hasMatch(email)) {
      setState(() => _errorText = 'Please enter a valid email address.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
      _isAccountLocked = false;
    });

    try {
      // ── 1. Check original activation ──────────────────────────
      final activated = await _supabase
          .from('activation_requests')
          .select()
          .eq('email', email)
          .eq('request_type', 'activation')
          .eq('status', 'activated')
          .maybeSingle();

      if (!mounted) return;

      if (activated != null) {
        final tenant = await _supabase
            .from('tenants')
            .select()
            .eq('id', activated['tenant_id'])
            .maybeSingle();

        if (!mounted) return;

        if (tenant != null) {
          // ── SUBSCRIPTION LOCK CHECK ───────────────────────────
          if (tenant['is_active'] == false) {
            setState(() {
              _isLoading = false;
              _isAccountLocked = true;
              _step = 2; // show the lock message screen
            });
            return;
          }

          if (tenant['store_passkey'] != null) {
            setState(() {
              _isLoading = false;
              _hasExistingCode = true;
              _step = 2;
            });
            return;
          }
        }
      }

      // ── 2. Check approved unlock request ─────────────────────
      final approvedUnlock = await _supabase
          .from('activation_requests')
          .select()
          .eq('email', email)
          .eq('request_type', 'unlock')
          .eq('status', 'approved')
          .maybeSingle();

      if (!mounted) return;

      if (approvedUnlock != null &&
          approvedUnlock['activation_code'] != null) {
        // Also verify the tenant isn't locked
        if (approvedUnlock['tenant_id'] != null) {
          final tenant = await _supabase
              .from('tenants')
              .select('is_active')
              .eq('id', approvedUnlock['tenant_id'])
              .maybeSingle();

          if (!mounted) return;

          if (tenant != null && tenant['is_active'] == false) {
            setState(() {
              _isLoading = false;
              _isAccountLocked = true;
              _step = 2;
            });
            return;
          }
        }

        setState(() {
          _isLoading = false;
          _hasExistingCode = true;
          _step = 2;
        });
        return;
      }

      // ── 3. No existing code — check / create pending unlock ───
      final pending = await _supabase
          .from('activation_requests')
          .select()
          .eq('email', email)
          .eq('request_type', 'unlock')
          .eq('status', 'pending')
          .maybeSingle();

      if (pending == null) {
        final config = await widget.isar.shopConfigs.where().findFirst();
        final tenantId = config?.tenantId;

        await _supabase.from('activation_requests').upsert({
          'email': email,
          'status': 'pending',
          'request_type': 'unlock',
          'tenant_id': tenantId,
        }, onConflict: 'email, request_type');
      }

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hasExistingCode = false;
        _step = 2;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorText = 'Database error: ${e.toString().split(':').last}';
      });
    }
  }

  // ── STEP 2: Verify the code ──
  Future<void> _tryUnlock() async {
    // Block attempt entirely if account is locked
    if (_isAccountLocked) return;

    final enteredCode = _codeCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    if (enteredCode.length != 14) {
      setState(() => _errorText = 'Enter the full XX-XX-XX-XX-XX code.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      final codeStripped = enteredCode.replaceAll('-', '');

      // Check original activation
      final activationResponse = await _supabase
          .from('activation_requests')
          .select()
          .eq('email', email)
          .eq('request_type', 'activation')
          .eq('status', 'activated')
          .maybeSingle();

      if (activationResponse != null) {
        final tenant = await _supabase
            .from('tenants')
            .select()
            .eq('id', activationResponse['tenant_id'])
            .maybeSingle();

        // Double-check lock before accepting code
        if (tenant != null && tenant['is_active'] == false) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _isAccountLocked = true;
          });
          return;
        }

        final passkey = tenant?['store_passkey'] as String?;
        final passkeyStripped = passkey?.replaceAll('-', '');

        if (passkeyStripped != null && passkeyStripped == codeStripped) {
          if (!mounted) return;
          await widget.isar.writeTxn(() async {
            final allConfigs = await widget.isar.shopConfigs
                .filter()
                .isActivatedEqualTo(true)
                .findAll();
            final config = allConfigs.isNotEmpty
                ? allConfigs.last
                : ShopConfig()..isActivated = true;
            config.tenantId = activationResponse['tenant_id'];
            await widget.isar.shopConfigs.put(config);
          });
          await context.read<LockCubit>().updatePasskeyAndUnlock(passkey!);
          return;
        }
      }

      // Check unlock request
      final unlockResponse = await _supabase
          .from('activation_requests')
          .select()
          .eq('email', email)
          .eq('request_type', 'unlock')
          .eq('status', 'approved')
          .eq('activation_code', codeStripped)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (!mounted) return;

      if (unlockResponse != null) {
        // Double-check lock before accepting unlock code
        if (unlockResponse['tenant_id'] != null) {
          final tenant = await _supabase
              .from('tenants')
              .select('is_active')
              .eq('id', unlockResponse['tenant_id'])
              .maybeSingle();

          if (!mounted) return;

          if (tenant != null && tenant['is_active'] == false) {
            setState(() {
              _isLoading = false;
              _isAccountLocked = true;
            });
            return;
          }
        }

        final tenantId = unlockResponse['tenant_id'];
        if (tenantId != null) {
          await widget.isar.writeTxn(() async {
            final allConfigs = await widget.isar.shopConfigs
                .filter()
                .isActivatedEqualTo(true)
                .findAll();
            final config = allConfigs.isNotEmpty
                ? allConfigs.last
                : ShopConfig()..isActivated = true;
            config.tenantId = tenantId;
            await widget.isar.shopConfigs.put(config);
          });
        }
        await context.read<LockCubit>().updatePasskeyAndUnlock(enteredCode);
      } else {
        setState(() {
          _isLoading = false;
          _errorText =
              'Incorrect code. Check your email or contact your Super Admin.';
          _codeCtrl.clear();
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorText = 'Database error: ${e.toString().split(':').last}';
      });
    }
  }

  void _goBack() {
    setState(() {
      _step = 1;
      _errorText = null;
      _hasExistingCode = false;
      _isAccountLocked = false;
      _codeCtrl.clear();
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surface,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Icon(
                    _isAccountLocked
                        ? Icons.block_rounded
                        : _step == 1
                            ? Icons.lock_outline
                            : Icons.mark_email_read_outlined,
                    key: ValueKey('$_step$_isAccountLocked'),
                    size: 64,
                    color: _isAccountLocked
                        ? const Color(0xFFEF4444)
                        : _errorText != null
                            ? const Color(0xFFEF4444)
                            : cs.primary,
                  ),
                ),
                const SizedBox(height: 24),

                Text(
                  _isAccountLocked ? 'Account Suspended' : 'System Locked',
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: _isAccountLocked
                          ? const Color(0xFFEF4444)
                          : cs.onSurface),
                ),
                const SizedBox(height: 8),

                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    _isAccountLocked
                        ? 'Your account has been suspended.\nPlease contact your Super Admin.'
                        : _step == 1
                            ? 'Enter your Gmail to continue.'
                            : _hasExistingCode
                                ? 'Welcome back! Enter your unlock code.'
                                : 'Request sent! Check your Gmail inbox\nfor the code from your Super Admin.',
                    key: ValueKey('$_step$_hasExistingCode$_isAccountLocked'),
                    style: TextStyle(
                        color: _isAccountLocked
                            ? const Color(0xFFEF4444).withOpacity(0.7)
                            : cs.outline),
                    textAlign: TextAlign.center,
                  ),
                ),

                // Step dots — hide when locked
                if (!_isAccountLocked) ...[
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(2, (i) {
                      final active = _step == i + 1;
                      final done = _step > i + 1;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: done || active
                              ? cs.primary
                              : cs.outline.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                ],

                const SizedBox(height: 32),

                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                              begin: const Offset(0.08, 0), end: Offset.zero)
                          .animate(anim),
                      child: child,
                    ),
                  ),
                  child: _isAccountLocked
                      ? _buildSuspendedView(cs)
                      : _step == 1
                          ? _buildStep1(cs)
                          : _buildStep2(cs),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Suspended state — no code entry, just a back button ──
  Widget _buildSuspendedView(ColorScheme cs) {
    return Column(
      key: const ValueKey('suspended'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFEF4444).withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: const Color(0xFFEF4444).withOpacity(0.25)),
          ),
          child: const Column(
            children: [
              Icon(Icons.info_outline,
                  color: Color(0xFFEF4444), size: 22),
              SizedBox(height: 10),
              Text(
                'Your subscription may have expired or your account was disabled by the Super Admin. '
                'Please reach out to resolve this.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Color(0xFFEF4444),
                    fontSize: 13,
                    height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: _goBack,
          style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Use a different email'),
        ),
      ],
    );
  }

  // ── Step 1: Gmail input ──
  Widget _buildStep1(ColorScheme cs) {
    return Column(
      key: const ValueKey('step1'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          onSubmitted: (_) => _isLoading ? null : _submitEmail(),
          decoration: InputDecoration(
            labelText: 'Gmail / Email Address',
            prefixIcon: const Icon(Icons.email_outlined),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12)),
            filled: true,
            errorText: _errorText,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _isLoading ? null : _submitEmail,
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56)),
          icon: _isLoading
              ? const SizedBox(
                  width: 20, height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.arrow_forward),
          label: Text(_isLoading ? 'Checking...' : 'Continue',
              style: const TextStyle(fontSize: 16)),
        ),
      ],
    );
  }

  // ── Step 2: Code entry ──
  Widget _buildStep2(ColorScheme cs) {
    return Column(
      key: const ValueKey('step2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _hasExistingCode
                ? cs.primaryContainer.withOpacity(0.3)
                : Colors.orange.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _hasExistingCode
                  ? cs.primary.withOpacity(0.3)
                  : Colors.orange.withOpacity(0.3),
            ),
          ),
          child: Row(
            children: [
              Icon(
                _hasExistingCode
                    ? Icons.vpn_key_outlined
                    : Icons.hourglass_empty,
                color:
                    _hasExistingCode ? cs.primary : Colors.orange,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _hasExistingCode
                      ? 'Enter your unlock code for\n${_emailCtrl.text.trim()}'
                      : 'Waiting for Super Admin to approve.\nCheck your inbox once approved.',
                  style: TextStyle(
                    fontSize: 13,
                    color: _hasExistingCode
                        ? cs.onSurface
                        : Colors.orange,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        TextField(
          controller: _codeCtrl,
          textAlign: TextAlign.center,
          autofocus: true,
          style: const TextStyle(
              fontSize: 26,
              letterSpacing: 4,
              fontWeight: FontWeight.bold),
          inputFormatters: [PasskeyFormatter()],
          onChanged: (val) {
            setState(() => _errorText = null);
            if (val.length == 14) _tryUnlock();
          },
          decoration: InputDecoration(
            hintText: 'XX-XX-XX-XX-XX',
            errorText: _errorText,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12)),
            filled: true,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _isLoading ? null : _tryUnlock,
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56)),
          icon: _isLoading
              ? const SizedBox(
                  width: 20, height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.key),
          label: Text(_isLoading ? 'Verifying...' : 'Unlock POS',
              style: const TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: _goBack,
          icon: const Icon(Icons.arrow_back, size: 16),
          label: const Text('Use a different email'),
        ),
      ],
    );
  }
}