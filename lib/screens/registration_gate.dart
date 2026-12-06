import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

/// Blocks access to the app until a username and free subscription are verified.
class RegistrationGate extends StatefulWidget {
  const RegistrationGate({super.key, required this.child});
  final Widget child;

  @override
  State<RegistrationGate> createState() => _RegistrationGateState();
}

class _RegistrationGateState extends State<RegistrationGate> {
  final _username = TextEditingController();
  bool _checking = true;
  bool _saving = false;
  bool _allowed = false;
  String? _message;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _checkAccess() async {
    if (!SmartMindBackend.initialized) {
      if (mounted) {
        setState(() {
          _checking = false;
          _message = 'تعذر الاتصال بخدمة الاشتراك. تحقق من إعداد الاتصال ثم أعد المحاولة.';
        });
      }
      return;
    }

    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        if (mounted) setState(() => _checking = false);
        return;
      }

      final profile = await _client.from('profiles')
          .select('username,role')
          .eq('id', user.id)
          .maybeSingle();
      final username = (profile?['username'] ?? '').toString().trim();
      if (username.isNotEmpty) _username.text = username;

      final role = (profile?['role'] ?? 'member').toString();
      final subscription = await _client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      final active = (subscription?['status'] ?? '') == 'active';

      if (!mounted) return;
      setState(() {
        _allowed = username.length >= 2 && (active || role == 'admin' || role == 'owner');
        _checking = false;
        if (!_allowed && username.length >= 2) {
          _message = 'اشتراك هذا الحساب غير نشط. لا يمكن فتح التطبيق قبل تفعيل الاشتراك.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _checking = false;
          _message = 'تعذر التحقق من الاشتراك. تحقق من اتصال الإنترنت وإعداد قاعدة البيانات ثم أعد المحاولة.';
        });
      }
    }
  }

  Future<void> _joinFree() async {
    final username = _username.text.trim();
    if (username.length < 2 || username.length > 40) {
      setState(() => _message = 'اكتب اسم مستخدم من حرفين إلى 40 حرفاً.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة الاشتراك غير متاحة حالياً.');
      return;
    }

    setState(() {
      _saving = true;
      _message = null;
    });

    try {
      if (_client.auth.currentUser == null) {
        await _client.auth.signInAnonymously();
      }
      final user = _client.auth.currentUser;
      if (user == null) throw const AuthException('تعذر إنشاء جلسة المستخدم.');

      await _client.from('profiles')
          .update({'username': username})
          .eq('id', user.id);

      final profile = await _client.from('profiles')
          .select('username,role')
          .eq('id', user.id)
          .maybeSingle();
      final savedName = (profile?['username'] ?? '').toString().trim();
      final role = (profile?['role'] ?? 'member').toString();
      final subscription = await _client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      final active = (subscription?['status'] ?? '') == 'active';

      if (savedName.length < 2 || !(active || role == 'admin' || role == 'owner')) {
        throw const AuthException('لم يتم تفعيل الاشتراك المجاني في قاعدة البيانات. تحقق من تطبيق ملف SQL الخاص بالحسابات.');
      }
      if (mounted) setState(() => _allowed = true);
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر حفظ اسم المستخدم: ${e.message}');
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'تعذر إكمال الاشتراك. تحقق من الإنترنت وإعدادات قاعدة البيانات.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_allowed) return widget.child;
    if (_checking) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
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
                    const Icon(Icons.psychology_alt_rounded,
                        size: 76, color: Color(0xFF51258A)),
                    const SizedBox(height: 12),
                    const Text('الذكاء العقلي',
                        style: TextStyle(fontSize: 29, fontWeight: FontWeight.w900,
                            color: Color(0xFF24113F))),
                    const SizedBox(height: 8),
                    const Text('أهلاً بك! أنشئ اشتراكك المجاني أولاً للدخول إلى التطبيق.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, color: Colors.black87)),
                    const SizedBox(height: 26),
                    TextField(
                      controller: _username,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 40,
                      decoration: const InputDecoration(
                        labelText: 'اسم المستخدم',
                        hintText: 'أدخل اسم المستخدم',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.card_giftcard, color: Color(0xFF51258A)),
                        title: Text('الاشتراك مجاني'),
                        subtitle: Text('لا نطلب رقم هاتف أو بريدًا إلكترونيًا أو كلمة مرور.'),
                        trailing: Text('مجاناً',
                            style: TextStyle(fontWeight: FontWeight.bold,
                                color: Color(0xFF51258A))),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _saving ? null : _joinFree,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF51258A),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                        child: Text(_saving ? 'جارٍ إنشاء الاشتراك...' : 'الاشتراك المجاني والدخول',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    if (_message != null) ...[
                      const SizedBox(height: 14),
                      Text(_message!, textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.redAccent)),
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
