import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

/// Free, no-OTP registration. Phone numbers are contact labels, not verified identities.
class RegistrationGate extends StatefulWidget {
  const RegistrationGate({super.key, required this.child});
  final Widget child;

  @override
  State<RegistrationGate> createState() => _RegistrationGateState();
}

class _RegistrationGateState extends State<RegistrationGate> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  StreamSubscription<AuthState>? _authSubscription;
  bool _checking = true;
  bool _saving = false;
  bool _allowed = false;
  String? _message;
  String? _notice;

  SupabaseClient get _client => Supabase.instance.client;

  bool _isOwner(String role) => role == 'owner' || role == 'super_admin';
  bool _isAdmin(String role) => role == 'admin' || _isOwner(role);

  @override
  void initState() {
    super.initState();
    _checkAccess();
    if (SmartMindBackend.initialized) {
      _authSubscription = _client.auth.onAuthStateChange.listen((state) {
        if (state.event == AuthChangeEvent.signedIn ||
            state.event == AuthChangeEvent.userUpdated) {
          _checkAccess();
        } else if (state.event == AuthChangeEvent.signedOut && mounted) {
          setState(() {
            _allowed = false;
            _checking = false;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool _validName(String value) => value.trim().length >= 2 && value.trim().length <= 80;
  bool _validPhone(String value) =>
      RegExp(r'^\+?[0-9٠-٩۰-۹][0-9٠-٩۰-۹ ()-]{5,19}$').hasMatch(value.trim());

  Future<void> _checkAccess() async {
    if (!SmartMindBackend.initialized) {
      if (mounted) setState(() {
        _checking = false;
        _message = 'تعذر الاتصال بخدمة الحسابات. تحقق من إعداد الاتصال ثم أعد المحاولة.';
      });
      return;
    }
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        if (mounted) setState(() {
          _checking = false;
          _allowed = false;
        });
        return;
      }
      final profile = await _client.from('profiles')
          .select('username,phone,role')
          .eq('id', user.id)
          .maybeSingle();
      final name = (profile?['username'] ?? '').toString().trim();
      final phone = (profile?['phone'] ?? '').toString().trim();
      final role = (profile?['role'] ?? 'member').toString();
      if (name.isNotEmpty) _name.text = name;
      if (phone.isNotEmpty) _phone.text = phone;

      final subscription = await _client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      final active = (subscription?['status'] ?? '') == 'active';
      final owner = _isOwner(role);
      if (!mounted) return;
      setState(() {
        _allowed = _isAdmin(role) || (name.length >= 2 && phone.isNotEmpty && active);
        _checking = false;
        _message = null;
        if (!_allowed && name.isNotEmpty && !active && !_isAdmin(role)) {
          _notice = 'أكمل بياناتك واضغط «اشتراك مجاني» لتفعيل اشتراكك.';
        } else {
          _notice = null;
        }
      });
    } catch (_) {
      if (mounted) setState(() {
        _checking = false;
        _message = 'تعذر التحقق من الحساب. تأكد من تطبيق تحديث قاعدة البيانات ثم أعد المحاولة.';
      });
    }
  }

  Future<void> _subscribeFree() async {
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final phone = _phone.text.trim();
    if (!_validName(name)) {
      setState(() => _message = 'اكتب اسم المشترك (حرفان على الأقل).');
      return;
    }
    if (!_validPhone(phone)) {
      setState(() => _message = 'أدخل رقم هاتف صحيحاً.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة الحسابات غير متاحة حالياً.');
      return;
    }

    setState(() {
      _saving = true;
      _message = null;
      _notice = null;
    });
    try {
      var user = _client.auth.currentUser;
      if (user == null) {
        // Anonymous Auth creates a private app session; no SMS/email/password is sent.
        final response = await _client.auth.signInAnonymously();
        user = response.user;
      }
      if (user == null) throw StateError('لم يتم إنشاء جلسة الحساب. تحقق من تفعيل Anonymous Sign-ins في Supabase.');

      // The database trigger creates the free subscription after the username is saved.
      // Phone is stored as unverified contact information only.
      await _client.from('profiles').update({
        'username': name,
        'phone': phone,
      }).eq('id', user.id);

      final profile = await _client.from('profiles')
          .select('username,phone,role')
          .eq('id', user.id)
          .maybeSingle();
      final savedName = (profile?['username'] ?? '').toString().trim();
      final savedPhone = (profile?['phone'] ?? '').toString().trim();
      final role = (profile?['role'] ?? 'member').toString();
      final subscription = await _client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      final active = (subscription?['status'] ?? '') == 'active';

      if (savedName != name || savedPhone != phone || !(active || _isAdmin(role))) {
        throw StateError('لم يتم تأكيد بيانات الاشتراك المجاني. تأكد من تطبيق تحديث قاعدة البيانات.');
      }
      if (!mounted) return;
      setState(() {
        _allowed = _isAdmin(role) || (active && savedName.length >= 2 && savedPhone.isNotEmpty);
        _name.text = savedName;
        _phone.text = savedPhone;
        _notice = 'تم تفعيل اشتراكك المجاني. رقم الهاتف غير موثّق ولا يُستخدم للتحقق من الهوية.';
      });
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = e.code == '23505'
          ? 'رقم الهاتف مسجل مسبقاً. استخدم رقماً آخر.'
          : 'تعذر حفظ بيانات الاشتراك: ${e.message}');
    } catch (e) {
      if (mounted) setState(() => _message = 'تعذر إكمال الاشتراك: ${e.toString()}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_allowed) return widget.child;
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F5FC),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.psychology_alt_rounded, size: 76, color: Color(0xFF51258A)),
                    const SizedBox(height: 12),
                    const Text('الذكاء العقلي',
                      style: TextStyle(fontSize: 29, fontWeight: FontWeight.w900, color: Color(0xFF24113F))),
                    const SizedBox(height: 8),
                    const Text('سجّل بياناتك واشترك مجاناً للدخول إلى التطبيق.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.black87)),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'اسم المشترك',
                        hintText: 'اكتب اسمك',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'رقم الهاتف',
                        hintText: '+967...',
                        prefixIcon: Icon(Icons.phone_outlined),
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _subscribeFree,
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(_saving ? 'جارٍ تفعيل الاشتراك...' : 'اشتراك مجاني'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF51258A),
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('لا يوجد رمز تحقق أو بريد إلكتروني أو كلمة مرور.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
                    const Text('رقم الهاتف غير موثّق، والحساب المؤقت مرتبط بهذا التثبيت ولا يمكن استعادته بمجرد الرقم.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.black54)),
                    if (_notice != null) ...[
                      const SizedBox(height: 14),
                      Text(_notice!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF276749))),
                    ],
                    if (_message != null) ...[
                      const SizedBox(height: 14),
                      Text(_message!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.redAccent)),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _checking = true;
                            _message = null;
                          });
                          _checkAccess();
                        },
                        child: const Text('إعادة المحاولة'),
                      ),
                    ],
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
