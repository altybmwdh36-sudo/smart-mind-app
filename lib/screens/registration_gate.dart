import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/backend.dart';

/// Require username-only free registration before entering SMART MIND.
class RegistrationGate extends StatefulWidget {
  const RegistrationGate({super.key, required this.child});
  final Widget child;

  @override
  State<RegistrationGate> createState() => _RegistrationGateState();
}

class _RegistrationGateState extends State<RegistrationGate> with WidgetsBindingObserver {
  final _usernameController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _registered = false;
  String? _message;

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkRegistration();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _usernameController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _touchActivity();
  }

  Future<void> _touchActivity() async {
    if (!SmartMindBackend.initialized || _client.auth.currentUser == null) return;
    try {
      await _client.rpc('touch_smart_mind_activity');
    } catch (_) {
      // Activity analytics are optional until the matching SQL migration is applied.
    }
  }

  Future<void> _checkRegistration() async {
    if (!SmartMindBackend.initialized) {
      if (mounted) setState(() {
        _loading = false;
        _message = 'خدمة الاشتراك غير متاحة حالياً. تحقق من الاتصال.';
      });
      return;
    }
    if (mounted) setState(() {
      _loading = true;
      _message = null;
    });
    try {
      var user = _client.auth.currentUser;
      if (user == null) {
        final response = await _client.auth.signInAnonymously();
        user = response.user;
      }
      if (user == null) throw StateError('تعذر إنشاء جلسة مستخدم آمنة.');
      await _touchActivity();

      final profile = await _client.from('profiles')
          .select('username, role').eq('id', user.id).maybeSingle();
      if (profile == null) {
        throw StateError('ملف العضوية غير موجود. تحقق من إعدادات قاعدة البيانات.');
      }

      final username = (profile['username'] ?? '').toString().trim();
      _usernameController.text = username;
      final role = (profile['role'] ?? 'member').toString();
      if (username.length >= 2 &&
          (role == 'owner' || role == 'admin')) {
        if (mounted) setState(() => _registered = true);
        return;
      }
      if (username.length >= 2) {
        final subscription = await _client.from('subscriptions')
            .select('status, plan').eq('user_id', user.id).maybeSingle();
        if (subscription != null && subscription['plan'] == 'free' &&
            subscription['status'] == 'active') {
          if (mounted) setState(() => _registered = true);
          return;
        }
        if (mounted) setState(() => _message =
            'الاشتراك المجاني لهذا الحساب غير نشط. يمكنك إكمال اشتراك جديد باسم المستخدم نفسه.');
      }
    } catch (_) {
      if (mounted) setState(() => _message =
          'تعذر التحقق من الاشتراك. تحقق من الإنترنت وإعدادات الحساب ثم أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _recoverOwnerAccess() async {
    const ownerEmail = 'altybmwdh36@gmail.com';
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة استعادة المالك غير متاحة حالياً.');
      return;
    }
    setState(() {
      _saving = true;
      _message = 'جارٍ إرسال رمز التحقق إلى بريد المالك الموثّق...';
    });
    try {
      // Do not create a new identity: only the pre-existing verified owner account is accepted.
      await _client.auth.signInWithOtp(
        email: ownerEmail,
        shouldCreateUser: false,
      );
      if (!mounted) return;
      final codeController = TextEditingController();
      final code = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('التحقق من ملكية التطبيق'),
          content: TextField(
            controller: codeController,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'رمز التحقق المرسل إلى بريد المالك',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, codeController.text.trim()),
              child: const Text('تأكيد الرمز'),
            ),
          ],
        ),
      );
      codeController.dispose();
      if (code == null || code.isEmpty || !mounted) return;

      await _client.auth.verifyOTP(
        email: ownerEmail,
        token: code,
        type: OtpType.email,
      );
      await _client.rpc('restore_smart_mind_owner_access');
      await _checkRegistration();
      if (mounted && !_registered) {
        setState(() => _message =
            'تم التحقق، لكن ملف المالك لم يكتمل. راجع إعداد قاعدة بيانات SMART MIND.');
      }
    } on AuthException catch (error) {
      if (mounted) setState(() =>
          _message = 'تعذر التحقق من بريد المالك: ' + error.message);
    } on PostgrestException catch (error) {
      if (mounted) setState(() =>
          _message = 'رفضت قاعدة البيانات استعادة الصلاحية: ' + error.message);
    } catch (error) {
      if (mounted) setState(() => _message = 'تعذرت استعادة صلاحية المالك: ' + error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _completeFreeSubscription() async {
    final username = _usernameController.text.trim();
    if (username.length < 2 || username.length > 30) {
      setState(() => _message = 'اكتب اسم مستخدم من حرفين إلى 30 حرفاً.');
      return;
    }
    if (!SmartMindBackend.initialized) {
      setState(() => _message = 'خدمة الاشتراك غير متاحة حالياً.');
      return;
    }

    setState(() {
      _saving = true;
      _message = 'جارٍ إكمال الاشتراك المجاني...';
    });
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw StateError('جلسة العضوية غير موجودة. أعد المحاولة.');

      final updated = await _client.from('profiles')
          .update({'username': username})
          .eq('id', user.id)
          .select('username, role')
          .maybeSingle();
      if (updated == null) throw StateError('تعذر حفظ اسم المستخدم في ملف العضوية.');

      final role = (updated['role'] ?? 'member').toString();
      if (role != 'owner' && role != 'admin') {
        // The database trigger activates the free plan after username registration.
        final subscription = await _client.from('subscriptions')
            .select('status, plan').eq('user_id', user.id).maybeSingle();
        if (subscription == null || subscription['plan'] != 'free' ||
            subscription['status'] != 'active') {
          throw StateError('لم يتم تفعيل الاشتراك المجاني في قاعدة البيانات. تحقق من إعدادات اشتراك SMART MIND.');
        }
      }
      if (mounted) setState(() {
        _registered = true;
        _message = null;
      });
    } on PostgrestException catch (error) {
      if (!mounted) return;
      setState(() {
        _message = 'تعذر حفظ الاشتراك: ${error.message}';
      });
    } catch (error) {
      if (mounted) setState(() => _message =
          'لم يكتمل الاشتراك المجاني. ${error.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_registered) return widget.child;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF071525),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10283A),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: const Color(0xFF00D9D0).withValues(alpha: .65)),
                    boxShadow: [BoxShadow(
                      color: const Color(0xFF00D9D0).withValues(alpha: .12),
                      blurRadius: 28, spreadRadius: 2,
                    )],
                  ),
                  child: _loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF65F5E8)))
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.psychology_alt_rounded,
                                color: Color(0xFF65F5E8), size: 62),
                            const SizedBox(height: 14),
                            const Text('مرحباً بك في الذكاء العقلي',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.white, fontSize: 21,
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 8),
                            const Text(
                              'يمكنك استخدام اسم المستخدم نفسه أكثر من مرة. احتفظ ببيانات التطبيق حتى تستمر جلستك وعضويتك السابقة؛ إدخال الاسم وحده لا يستعيد حساباً أو صلاحيات إدارية سابقة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70, height: 1.6)),
                            const SizedBox(height: 22),
                            TextField(
                              controller: _usernameController,
                              enabled: !_saving,
                              maxLength: 30,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _completeFreeSubscription(),
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                counterStyle: const TextStyle(color: Colors.white54),
                                labelText: 'اسم المشترك',
                                labelStyle: const TextStyle(color: Colors.white70),
                                hintText: 'اكتب اسم المشترك',
                                hintStyle: const TextStyle(color: Colors.white38),
                                prefixIcon: const Icon(Icons.person_outline,
                                    color: Color(0xFF65F5E8)),
                                filled: true,
                                fillColor: const Color(0xFF071525),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(15),
                                  borderSide: const BorderSide(color: Color(0xFF397080))),
                              ),
                            ),
                            const SizedBox(height: 4),
                            TextButton.icon(
                              onPressed: _saving ? null : _recoverOwnerAccess,
                              icon: const Icon(Icons.verified_user_outlined,
                                  color: Color(0xFF65F5E8)),
                              label: const Text(
                                'استعادة صلاحيات المالك بالبريد الموثّق',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Color(0xFF65F5E8),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: _saving ? null : _completeFreeSubscription,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF00D9D0),
                                  foregroundColor: const Color(0xFF071525),
                                  padding: const EdgeInsets.symmetric(vertical: 15),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                                icon: _saving
                                    ? const SizedBox(width: 18, height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2,
                                            color: Color(0xFF071525)))
                                    : const Icon(Icons.workspace_premium_rounded),
                                label: Text(_saving ? 'جارٍ الاشتراك...' : 'اشتراك مجاني',
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                              ),
                            ),
                            if (_message != null) ...[
                              const SizedBox(height: 15),
                              Text(_message!, textAlign: TextAlign.center,
                                  style: const TextStyle(color: Color(0xFFFFD28A), height: 1.5)),
                              TextButton(
                                onPressed: _saving ? null : _checkRegistration,
                                child: const Text('إعادة المحاولة',
                                    style: TextStyle(color: Color(0xFF65F5E8))),
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
