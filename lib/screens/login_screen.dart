import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/supabase_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../app.dart';

class _UserEntry {
  final String pin;
  final String email;
  final String supaPass;
  const _UserEntry(this.pin, this.email, this.supaPass);
}

const _users = <String, _UserEntry>{
  'igor': _UserEntry('0000', 'igor@multisynk.app', 'Multi2026!'),
  'regina': _UserEntry('0000', 'esposa@multisynk.app', 'Multi2026!'),
};

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  static Future<String?> loggedUser() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('logged_user');
  }

  static Future<void> logout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('logged_user');
    try {
      await SyncService.onSignedOut();
      await SupabaseService.signOut();
    } catch (_) {}
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    }
  }

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _userCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    final user = _userCtrl.text.trim().toLowerCase();
    final pin = _pinCtrl.text.trim();
    if (user.isEmpty || pin.isEmpty) {
      setState(() => _error = 'Preencha usuário e senha.');
      return;
    }
    final entry = _users[user];
    if (entry == null || entry.pin != pin) {
      setState(() => _error = 'Usuário ou senha incorretos.');
      return;
    }
    setState(() { _loading = true; _error = null; });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('logged_user', user);

    if (SupabaseService.isAvailable) {
      try {
        await SupabaseService.signInWithEmail(entry.email, entry.supaPass);
        SyncService.syncAll();
      } catch (e) {
        debugPrint('[Login] Supabase sign-in failed: $e');
      }
    }

    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MultiSynkApp()),
        (_) => false,
      );
    }
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _userCtrl.text.trim().toLowerCase();
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset('assets/images/multisynk_logo.png', height: 30, alignment: Alignment.centerLeft,
                      errorBuilder: (_, __, ___) => Text('MultiSynk', style: AppText.title(size: 24))),
                  const SizedBox(height: 28),
                  Text('Quem está entrando?', style: AppText.title(size: 26)),
                  const SizedBox(height: 6),
                  Text('Controle financeiro do casal: contas, cartões, Fiorino e Studio.',
                      style: AppText.body(size: 14, color: AppColors.textMuted)),
                  const SizedBox(height: 24),
                  // Quick pick: one tap fills the user, then only the PIN is typed.
                  Row(
                    children: [
                      for (final entry in _users.entries) ...[
                        if (entry.key != _users.keys.first) const SizedBox(width: AppSpace.md),
                        Expanded(
                          child: Material(
                            color: selected == entry.key ? AppColors.primary.withOpacity(0.14) : AppColors.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(AppRadius.panel),
                              side: BorderSide(
                                color: selected == entry.key ? AppColors.primary.withOpacity(0.6) : AppColors.surfaceBorder,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(AppRadius.panel),
                              onTap: () => setState(() {
                                _userCtrl.text = entry.key;
                                _error = null;
                              }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                child: Column(
                                  children: [
                                    CircleAvatar(
                                      radius: 22,
                                      backgroundColor: AppColors.surfaceLight,
                                      child: Text(entry.key[0].toUpperCase(),
                                          style: AppText.money(18, color: AppColors.primaryLight)),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(entry.key[0].toUpperCase() + entry.key.substring(1),
                                        style: AppText.body(size: 14, color: AppColors.textPrimary, weight: FontWeight.w700)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _userCtrl,
                    textInputAction: TextInputAction.next,
                    textCapitalization: TextCapitalization.none,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(labelText: 'Usuário', prefixIcon: Icon(Icons.person_rounded)),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pinCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                    decoration: const InputDecoration(labelText: 'PIN de 4 dígitos', prefixIcon: Icon(Icons.pin_rounded)),
                    onSubmitted: (_) => _submit(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 16),
                        const SizedBox(width: 6),
                        Expanded(child: Text(_error!, style: AppText.body(color: AppColors.danger))),
                      ],
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _loading ? null : _submit,
                      child: _loading
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Entrar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
