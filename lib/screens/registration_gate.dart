import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/backend.dart';

/// Require username-only free registration before entering SMART MIND.
class RegistrationGate extends StatefulWidget {
  const RegistrationGate({super.key, required this.child});
  final Widget child;

  @override
  State<RegistrationGate> createState() => _RegistrationGateState();
}

class _RegistrationGateState extends State<RegistrationGate> {
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _registered = false;
  String? _message;

  SupabaseClient get _client => Supabase.instance.client;

  static const _savedUsernameKey = 'smart_mind_last_username';

  @override
  void initState() {
    super.initState();
    _restoreRememberedUsername();
    _client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedIn && mounted) {
        _checkRegistration();
      }
    });
    _checkRegistration();
  }

  Future<void> _restoreRememberedUsername() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = (prefs.getString(_savedUsernameKey) ?? '').trim();
      if (mounted && _usernameController.text.trim().isEmpty && saved.isNotEmpty) {
        _usernameController.text = saved;
        setState(() {});
      }
    } catch (_) {
      // Remembering a display name is best-effort; authentication remains server-controlled.
    }
  }

  Future<void> _rememberUsername(String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final normalized = value.trim();
      if (normalized.isEmpty) {
        await prefs.remove(_savedUsernameKey);
      } else {
        await prefs.setString(_savedUsernameKey, normalized);
      }
    } catch (_) {
      // A local preference failure must not block registration.
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    super.dispose();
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

      final profile = await _client.from('profiles')
          .select('username, role').eq('id', user.id).maybeSingle();
      if (profile == null) {
        throw StateError('ملف العضوية غير موجود. تحقق من إعدادات قاعدة البيانات.');
      }

      final username = (profile['username'] ?? '').toString().trim();
      if (username.isNotEmpty) {
        _usernameController.text = username;
        await _rememberUsername(username);
      }
      final role = (profile['role'] ?? 'member').toString();
      if (username.length >= 2 &&
          (role == 'owner' || role == 'admin' || role == 'super_admin')) {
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
            'اسم المستخدم مسجل، لكن الاشتراك المجاني غير نشط. يرجى مراجعة إدارة التطبيق.');
      }
    } catch (_) {
      if (mounted) setState(() => _message =
          'تعذر التحقق من الاشتراك. تحقق من الإنترنت وإعدادات الحساب ثم أعد المحاولة.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _recoverOwnerAccount() async {
    final emailController = TextEditingController(text: 'altybmwdh36@gmail.com');
    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('استعادة حساب المالك'),
        content: TextField(
          controller: emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'البريد الإلكتروني للمالك',
            hintText: 'أدخل البريد الموثّق',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, emailController.text.trim()), child: const Text('إرسال رمز التحقق')),
        ],
      ),
    );
    emailController.dispose();
    if (email == null || email.isEmpty || !mounted) return;

    setState(() {
      _saving = true;
      _message = 'جارٍ إرسال رمز التحقق إلى البريد الإلكتروني...';
    });
    try {
      await _client.auth.signInWithOtp(email: email, shouldCreateUser: true);
      if (!mounted) return;
      final codeController = TextEditingController();
      final code = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تأكيد ملكية الحساب'),
          content: TextField(
            controller: codeController,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'رمز التحقق المرسل إلى بريدك'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, codeController.text.trim()), child: const Text('تأكيد')),
          ],
        ),
      );
      codeController.dispose();
      if (code == null || code.isEmpty || !mounted) return;

      await _client.auth.verifyOTP(
        email: email,
        token: code,
        type: OtpType.email,
      );
      await _client.rpc('claim_smart_mind_owner_account');
      await _rememberUsername('أبو الطيب معوضه');
      if (mounted) {
        setState(() {
          _message = 'تم التحقق من حساب المالك واستعادته. جارٍ فتح التطبيق...';
        });
        await _checkRegistration();
      }
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message =
          'تعذرت استعادة الحساب: ${error.message}. تأكد من تنفيذ تحديث استعادة المالك في قاعدة بيانات SMART MIND.');
    } on AuthException catch (error) {
      if (mounted) setState(() => _message =
          'تعذر التحقق من البريد: ${error.message}. تأكد من صحة البريد وإعداد إرسال رموز التحقق في Supabase.');
    } catch (error) {
      if (mounted) setState(() => _message = 'تعذرت استعادة الحساب. $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  Future<bool> _hasEstablishedMembership(String userId) async {
    final profile = await _client.from('profiles')
        .select('username, role').eq('id', userId).maybeSingle();
    if (profile == null) return false;
    final username = (profile['username'] ?? '').toString().trim();
    final role = (profile['role'] ?? 'member').toString();
    if (role == 'owner' || role == 'admin' || role == 'super_admin') {
      return true;
    }
    if (username.length < 2) return false;
    final subscription = await _client.from('subscriptions')
        .select('plan, status').eq('user_id', userId).maybeSingle();
    return subscription != null &&
        subscription['plan'] == 'free' &&
        subscription['status'] == 'active';
  }

  Future<String?> _requestEmailCode({required String title}) async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'رمز التحقق المرسل إلى بريدك',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    controller.dispose();
    return code;
  }

  Future<void> _continueWithEmail() async {
    final email = _emailController.text.trim().toLowerCase();
    if (!RegExp(r'^[^\\s@]+@[^\\s@]+\\.[^\\s@]+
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
      await _rememberUsername(username);

      final role = (updated['role'] ?? 'member').toString();
      if (role != 'owner' && role != 'admin' && role != 'super_admin') {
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
        _message = error.code == '23505'
            ? 'هذا الاسم مرتبط بعضوية سابقة، لكن التطبيق لم يتعرف على جلسة تلك العضوية. لا تنشئ اسمًا جديدًا ولا تغيّر اسمك؛ يلزم استعادة الحساب بالتحقق من وسيلة دخول موثقة.'
            : 'تعذر حفظ الاشتراك: ${error.message}';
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
                              'أكمل اشتراكك المجاني باسم المستخدم فقط، ثم ابدأ المشاهدة والنشر. عند عودتك من الجهاز نفسه ستُستعاد عضويتك تلقائيًا ما دامت جلسة التطبيق محفوظة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70, height: 1.6)),
                            const SizedBox(height: 22),
                            TextField(
                              controller: _usernameController,
                              enabled: !_saving,
                              maxLength: 30,
                              textInputAction: TextInputAction.done,
                              onChanged: _rememberUsername,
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
                            const SizedBox(height: 12),
                            TextField(
                              controller: _emailController,
                              enabled: !_saving,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.done,
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                labelText: 'البريد الإلكتروني (اختياري)',
                                labelStyle: const TextStyle(color: Colors.white70),
                                hintText: 'name@gmail.com',
                                hintStyle: const TextStyle(color: Colors.white38),
                                prefixIcon: const Icon(Icons.email_outlined,
                                    color: Color(0xFF65F5E8)),
                                filled: true,
                                fillColor: const Color(0xFF071525),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(15)),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(15),
                                  borderSide: const BorderSide(color: Color(0xFF397080)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: _saving ? null : _continueWithEmail,
                                icon: const Icon(Icons.mail_outline_rounded),
                                label: const Text('المتابعة بالبريد الإلكتروني'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF65F5E8),
                                  side: const BorderSide(color: Color(0xFF397080)),
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: _saving ? null : _continueWithGoogle,
                                icon: const Icon(Icons.account_circle_outlined),
                                label: const Text('المتابعة باستخدام Google'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Color(0xFF397080)),
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: _saving ? null : _recoverOwnerAccount,
                              icon: const Icon(Icons.verified_user_outlined, color: Color(0xFF65F5E8)),
                              label: const Text('استعادة حساب المالك بعد تغيير الجهاز أو إعادة التثبيت',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Color(0xFF65F5E8), fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(height: 8),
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
).hasMatch(email)) {
      setState(() => _message = 'أدخل بريدًا إلكترونيًا صحيحًا أولاً.');
      return;
    }
    setState(() {
      _saving = true;
      _message = 'جارٍ تجهيز الدخول الآمن بالبريد الإلكتروني...';
    });
    try {
      final current = _client.auth.currentUser;
      var linkingExistingAnonymous = false;
      if (current != null && current.isAnonymous) {
        linkingExistingAnonymous = await _hasEstablishedMembership(current.id);
      }

      if (linkingExistingAnonymous) {
        // Attach the verified email to the current anonymous account so its
        // UUID, username, subscription and owner role remain unchanged.
        await _client.auth.updateUser(UserAttributes(email: email));
        if (mounted) {
          setState(() => _message = 'أرسلنا رمز تأكيد ربط البريد بحسابك الحالي.');
        }
        final code = await _requestEmailCode(title: 'تأكيد ربط البريد الإلكتروني');
        if (code == null || code.isEmpty) return;
        await _client.auth.verifyOTP(
          email: email,
          token: code,
          type: OtpType.emailChange,
        );
      } else {
        // A fresh installation can use the same verified email to recover
        // the permanent account created on an earlier installation.
        if (current != null) await _client.auth.signOut();
        await _client.auth.signInWithOtp(
          email: email,
          shouldCreateUser: true,
        );
        if (mounted) {
          setState(() => _message = 'أرسلنا رمز دخول إلى بريدك الإلكتروني.');
        }
        final code = await _requestEmailCode(title: 'الدخول بالبريد الإلكتروني');
        if (code == null || code.isEmpty) return;
        await _client.auth.verifyOTP(
          email: email,
          token: code,
          type: OtpType.email,
        );
      }

      await _checkRegistration();
      if (mounted && !_registered) {
        setState(() => _message =
            'تم التحقق من البريد. اكتب اسم المستخدم ثم اضغط «اشتراك مجاني» لإكمال العضوية.');
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message =
          'تعذر إكمال الدخول بالبريد: ${error.message}');
    } catch (error) {
      if (mounted) setState(() => _message = 'تعذر إكمال الدخول بالبريد: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _continueWithGoogle() async {
    setState(() {
      _saving = true;
      _message = 'جارٍ فتح تسجيل الدخول الآمن باستخدام Google...';
    });
    try {
      final current = _client.auth.currentUser;
      if (current != null && current.isAnonymous &&
          await _hasEstablishedMembership(current.id)) {
        // Preserve an existing member's identity and all data by linking
        // Google to the current anonymous Supabase user.
        await _client.auth.linkIdentity(
          OAuthProvider.google,
          redirectTo: 'smartmind://login-callback',
        );
      } else {
        // On a fresh install, Google sign-in restores the same permanent
        // Supabase user associated with this Google account.
        if (current != null && current.isAnonymous) {
          await _client.auth.signOut();
        }
        final launched = await _client.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: 'smartmind://login-callback',
        );
        if (!launched) {
          throw StateError('تعذر فتح صفحة Google لتسجيل الدخول.');
        }
      }
      if (mounted) {
        setState(() => _message =
            'أكمل اختيار حساب Google ثم ارجع إلى التطبيق. سيتم التحقق من عضويتك تلقائيًا.');
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _message =
          'تعذر تسجيل الدخول باستخدام Google: ${error.message}');
    } catch (error) {
      if (mounted) setState(() => _message = 'تعذر تسجيل الدخول باستخدام Google: $error');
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
      await _rememberUsername(username);

      final role = (updated['role'] ?? 'member').toString();
      if (role != 'owner' && role != 'admin' && role != 'super_admin') {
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
        _message = error.code == '23505'
            ? 'هذا الاسم مرتبط بعضوية سابقة، لكن التطبيق لم يتعرف على جلسة تلك العضوية. لا تنشئ اسمًا جديدًا ولا تغيّر اسمك؛ يلزم استعادة الحساب بالتحقق من وسيلة دخول موثقة.'
            : 'تعذر حفظ الاشتراك: ${error.message}';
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
                              'أكمل اشتراكك المجاني باسم المستخدم فقط، ثم ابدأ المشاهدة والنشر. عند عودتك من الجهاز نفسه ستُستعاد عضويتك تلقائيًا ما دامت جلسة التطبيق محفوظة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70, height: 1.6)),
                            const SizedBox(height: 22),
                            TextField(
                              controller: _usernameController,
                              enabled: !_saving,
                              maxLength: 30,
                              textInputAction: TextInputAction.done,
                              onChanged: _rememberUsername,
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
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: _saving ? null : _recoverOwnerAccount,
                              icon: const Icon(Icons.verified_user_outlined, color: Color(0xFF65F5E8)),
                              label: const Text('استعادة حساب المالك بعد تغيير الجهاز أو إعادة التثبيت',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: Color(0xFF65F5E8), fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(height: 8),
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
