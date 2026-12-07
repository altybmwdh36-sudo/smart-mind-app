import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/backend.dart';

/// Requires a permanent, recoverable identity and a verified three-part name.
class RegistrationGate extends StatefulWidget {
  const RegistrationGate({super.key, required this.child});
  final Widget child;

  @override
  State<RegistrationGate> createState() => _RegistrationGateState();
}

class _RegistrationGateState extends State<RegistrationGate> {
  static const _redirectUrl = 'smartmind://login-callback';

  final _fullName = TextEditingController();
  final _email = TextEditingController(text: 'altybmwdh36@gmail.com');
  StreamSubscription<AuthState>? _authSubscription;

  bool _checking = true;
  bool _saving = false;
  bool _allowed = false;
  bool _showEmailField = false;
  String? _message;
  String? _notice;

  SupabaseClient get _client => Supabase.instance.client;

  bool _isThreePartName(String value) =>
      value.trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty).length >= 3;

  bool _isPrivilegedRole(String role) =>
      role == 'admin' || role == 'owner' || role == 'super_admin';

  @override
  void initState() {
    super.initState();
    _checkAccess();
    if (SmartMindBackend.initialized) {
      _authSubscription = _client.auth.onAuthStateChange.listen((state) {
        if (state.event == AuthChangeEvent.signedIn ||
            state.event == AuthChangeEvent.userUpdated) {
          _reloadAfterAuthentication();
        } else if (state.event == AuthChangeEvent.signedOut && mounted) {
          setState(() {
            _allowed = false;
            _checking = false;
            _message = null;
          });
        }
      });
    }
  }

  Future<void> _reloadAfterAuthentication() async {
    try {
      // Refresh after identity linking so RLS sees the permanent-user claim.
      if (_client.auth.currentSession != null) {
        await _client.auth.refreshSession();
      }
    } catch (_) {
      // The normal access check below will display a useful recovery message.
    }
    await _checkAccess();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _fullName.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _checkAccess() async {
    if (!SmartMindBackend.initialized) {
      if (mounted) {
        setState(() {
          _checking = false;
          _message = 'تعذر الاتصال بخدمة الحسابات. تحقق من إعداد الاتصال ثم أعد المحاولة.';
        });
      }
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
          .select('username,role')
          .eq('id', user.id)
          .maybeSingle();
      final fullName = (profile?['username'] ?? '').toString().trim();
      if (fullName.isNotEmpty) _fullName.text = fullName;

      final role = (profile?['role'] ?? 'member').toString();
      final subscription = await _client.from('subscriptions')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();
      final active = (subscription?['status'] ?? '') == 'active';
      final privileged = _isPrivilegedRole(role);
      final nameValid = _isThreePartName(fullName);

      if (!mounted) return;
      setState(() {
        _allowed = (role == 'owner' || role == 'super_admin') ||
            (nameValid && (active || role == 'admin') && !user.isAnonymous);
        _checking = false;
        if (!nameValid) {
          _message = null;
          _notice = user.isAnonymous
              ? 'اربط حسابك أولاً حتى لا تفقد بياناتك عند حذف التطبيق، ثم احفظ اسمك الثلاثي.'
              : 'أكمل اسمك الثلاثي الحقيقي للمتابعة.';
        } else if (!active && !privileged) {
          _message = 'اشتراك هذا الحساب غير نشط. لا يمكن فتح التطبيق قبل تفعيل الاشتراك.';
          _notice = null;
        } else if (user.isAnonymous) {
          _notice = 'هذا الحساب مؤقت. اربطه ببريدك أو Google أو Facebook لحفظه واستعادته بعد إعادة التثبيت.';
        } else {
          _notice = null;
        }
      });
    } catch (_) {
      if (mounted) setState(() {
        _checking = false;
        _message = 'تعذر التحقق من الحساب والاشتراك. تحقق من الإنترنت وإعدادات قاعدة البيانات ثم أعد المحاولة.';
      });
    }
  }

  Future<void> _saveFullName() async {
    final fullName = _fullName.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (!_isThreePartName(fullName) || fullName.length > 80) {
      setState(() => _message = 'يرجى كتابة الاسم الثلاثي الحقيقي، بثلاث كلمات على الأقل.');
      return;
    }
    final user = _client.auth.currentUser;
    if (user == null) {
      setState(() => _message = 'ابدأ بتسجيل الدخول عبر Google أو Facebook أو البريد الإلكتروني أولاً.');
      return;
    }

    setState(() {
      _saving = true;
      _message = null;
      _notice = null;
    });

    try {
      await _client.from('profiles')
          .update({'username': fullName})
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
      final privileged = _isPrivilegedRole(role);

      if (!_isThreePartName(savedName) || !(active || privileged)) {
        throw const AuthException('لم يتم تأكيد الاسم أو الاشتراك المجاني في قاعدة البيانات. تحقق من إعدادات الاشتراك.');
      }
      if (user.isAnonymous) {
        setState(() => _notice = role == 'owner'
            ? 'تم التحقق من صلاحية المالك. يمكنك الدخول الآن، ويُنصح بربط الحساب لاحقاً لحفظه واستعادته.'
            : 'تم حفظ الاسم. أكمل ربط الحساب ببريدك أو Google أو Facebook ليصبح قابلاً للاستعادة.');
      }
      if (mounted) {
        setState(() {
          _allowed = role == 'owner' || role == 'super_admin' || !user.isAnonymous;
          _fullName.text = savedName;
        });
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _message = 'تعذر حفظ الاسم: ${e.message}');
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = e.message);
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر إكمال التسجيل. تحقق من الاتصال وقاعدة البيانات.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _continueWithProvider(OAuthProvider provider) async {
    if (!SmartMindBackend.initialized) return;
    final user = _client.auth.currentUser;
    if (user != null && !_isThreePartName(_fullName.text.trim())) {
      setState(() => _message = 'اكتب اسمك الثلاثي واحفظه أولاً قبل ربط وسيلة الدخول.');
      return;
    }

    setState(() {
      _saving = true;
      _message = null;
      _notice = null;
    });
    try {
      final started = user == null
          ? await _client.auth.signInWithOAuth(
              provider,
              redirectTo: _redirectUrl,
            )
          : await _client.auth.linkIdentity(
              provider,
              redirectTo: _redirectUrl,
            );
      if (!started) {
        throw const AuthException('لم يبدأ تسجيل الدخول. تحقق من إعدادات مزود الخدمة.');
      }
      if (mounted) {
        setState(() => _notice = 'أكمل التحقق في صفحة ${provider == OAuthProvider.google ? 'Google' : 'Facebook'}، وسيعود التطبيق تلقائياً.');
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _message = '${e.message} إذا كان الحساب مرتبطاً بحساب آخر، سجّل الخروج ثم ادخل بالحساب الأصلي.');
    } catch (_) {
      if (mounted) setState(() => _message = 'تعذر بدء تسجيل الدخول. تأكد من تفعيل المزود وإعداد رابط العودة في Supabase.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _continueWithEmail() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+
      setState(() => _message = 'أدخل بريداً إلكترونياً صحيحاً.');
      return;
    }

    setState(() {
      _saving = true;
      _message = null;
      _notice = null;
    });
    try {
      // Do not try to attach the owner's already-registered email to a fresh
      // anonymous test account. Sign out of that temporary identity, then
      // authenticate the existing email account without creating another user.
      if (_client.auth.currentUser != null) {
        await _client.auth.signOut();
      }
      await _client.auth.signInWithOtp(
        email: email,
        emailRedirectTo: _redirectUrl,
        shouldCreateUser: false,
      );
      if (mounted) {
        setState(() => _notice =
            'أرسلنا رابط الدخول إلى $email. افتحه من الهاتف نفسه؛ سيدخل التطبيق بالحساب الأصلي وتُحمّل صلاحياته من قاعدة البيانات.');
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _message =
            'تعذر تسجيل الدخول بالبريد الحالي: ${e.message}. تأكد أن البريد موجود في Authentication → Users وأن إعداد رابط العودة smartmind://login-callback صحيح.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'تعذر إرسال رابط الدخول. تحقق من اتصال الإنترنت وإعدادات البريد ورابط العودة في Supabase.');
      }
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

    final user = SmartMindBackend.initialized ? _client.auth.currentUser : null;
    final needsName = user != null && !_isThreePartName(_fullName.text.trim());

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
                    const Text('حساب واحد يحفظ اسمك واشتراكك ومنشوراتك حتى بعد إعادة تثبيت التطبيق.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.black87)),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _fullName,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الثلاثي الحقيقي',
                        hintText: 'الاسم الأول والثاني والثالث',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    if (needsName) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _saveFullName,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF51258A), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الاسم الثلاثي'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(),
                      const Text('بعد حفظ الاسم، اربط حسابك بإحدى وسائل الدخول التالية:', textAlign: TextAlign.center),
                    ] else if (user == null) ...[
                      const SizedBox(height: 6),
                      const Text('اختر وسيلة الدخول أو استعادة حسابك:', textAlign: TextAlign.center),
                    ] else ...[
                      const SizedBox(height: 6),
                      const Text('اربط حسابك الآن حتى لا تفقده عند حذف التطبيق:', textAlign: TextAlign.center),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _continueWithProvider(OAuthProvider.google),
                        icon: const Icon(Icons.g_mobiledata, size: 28, color: Color(0xFF4285F4)),
                        label: const Text('المتابعة باستخدام حساب Google'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _continueWithProvider(OAuthProvider.facebook),
                        icon: const Icon(Icons.facebook, size: 23, color: Color(0xFF1877F2)),
                        label: const Text('المتابعة باستخدام Facebook'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => setState(() => _showEmailField = !_showEmailField),
                        icon: const Icon(Icons.email_outlined, color: Color(0xFF51258A)),
                        label: const Text('الدخول ببريد إلكتروني آخر'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    if (_showEmailField) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'البريد الإلكتروني',
                          hintText: 'name@example.com',
                          prefixIcon: Icon(Icons.alternate_email),
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _continueWithEmail,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF51258A), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: Text(_saving ? 'جارٍ الإرسال...' : 'إرسال رابط الدخول والتحقق'),
                        ),
                      ),
                    ],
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
                    const SizedBox(height: 12),
                    const Text('الاشتراك مجاني • لا نطلب رقم هاتف أو كلمة مرور',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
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
).hasMatch(email)) {
      setState(() => _message = 'أدخل بريداً إلكترونياً صحيحاً.');
      return;
    }

    setState(() {
      _saving = true;
      _message = null;
      _notice = null;
    });
    try {
      // Do not try to attach the owner's already-registered email to a fresh
      // anonymous test account. Sign out of that temporary identity, then
      // authenticate the existing email account without creating another user.
      if (_client.auth.currentUser != null) {
        await _client.auth.signOut();
      }
      await _client.auth.signInWithOtp(
        email: email,
        emailRedirectTo: _redirectUrl,
        shouldCreateUser: false,
      );
      if (mounted) {
        setState(() => _notice =
            'أرسلنا رابط الدخول إلى $email. افتحه من الهاتف نفسه؛ سيدخل التطبيق بالحساب الأصلي وتُحمّل صلاحياته من قاعدة البيانات.');
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _message =
            'تعذر تسجيل الدخول بالبريد الحالي: ${e.message}. تأكد أن البريد موجود في Authentication → Users وأن إعداد رابط العودة smartmind://login-callback صحيح.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'تعذر إرسال رابط الدخول. تحقق من اتصال الإنترنت وإعدادات البريد ورابط العودة في Supabase.');
      }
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

    final user = SmartMindBackend.initialized ? _client.auth.currentUser : null;
    final needsName = user != null && !_isThreePartName(_fullName.text.trim());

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
                    const Text('حساب واحد يحفظ اسمك واشتراكك ومنشوراتك حتى بعد إعادة تثبيت التطبيق.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.black87)),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _fullName,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الثلاثي الحقيقي',
                        hintText: 'الاسم الأول والثاني والثالث',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    if (needsName) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _saveFullName,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF51258A), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الاسم الثلاثي'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(),
                      const Text('بعد حفظ الاسم، اربط حسابك بإحدى وسائل الدخول التالية:', textAlign: TextAlign.center),
                    ] else if (user == null) ...[
                      const SizedBox(height: 6),
                      const Text('اختر وسيلة الدخول أو استعادة حسابك:', textAlign: TextAlign.center),
                    ] else ...[
                      const SizedBox(height: 6),
                      const Text('اربط حسابك الآن حتى لا تفقده عند حذف التطبيق:', textAlign: TextAlign.center),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _continueWithProvider(OAuthProvider.google),
                        icon: const Icon(Icons.g_mobiledata, size: 28, color: Color(0xFF4285F4)),
                        label: const Text('المتابعة باستخدام حساب Google'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _continueWithProvider(OAuthProvider.facebook),
                        icon: const Icon(Icons.facebook, size: 23, color: Color(0xFF1877F2)),
                        label: const Text('المتابعة باستخدام Facebook'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => setState(() => _showEmailField = !_showEmailField),
                        icon: const Icon(Icons.email_outlined, color: Color(0xFF51258A)),
                        label: const Text('الدخول ببريد إلكتروني آخر'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    if (_showEmailField) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'البريد الإلكتروني',
                          hintText: 'name@example.com',
                          prefixIcon: Icon(Icons.alternate_email),
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _continueWithEmail,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF51258A), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: Text(_saving ? 'جارٍ الإرسال...' : 'إرسال رابط الدخول والتحقق'),
                        ),
                      ),
                    ],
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
                    const SizedBox(height: 12),
                    const Text('الاشتراك مجاني • لا نطلب رقم هاتف أو كلمة مرور',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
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
).hasMatch(email)) {
      setState(() => _message = 'أدخل بريداً إلكترونياً صحيحاً.');
      return;
    }

    setState(() {
      _saving = true;
      _message = null;
      _notice = null;
    });
    try {
      // Do not try to attach the owner's already-registered email to a fresh
      // anonymous test account. Sign out of that temporary identity, then
      // authenticate the existing email account without creating another user.
      if (_client.auth.currentUser != null) {
        await _client.auth.signOut();
      }
      await _client.auth.signInWithOtp(
        email: email,
        emailRedirectTo: _redirectUrl,
        shouldCreateUser: false,
      );
      if (mounted) {
        setState(() => _notice =
            'أرسلنا رابط الدخول إلى $email. افتحه من الهاتف نفسه؛ سيدخل التطبيق بالحساب الأصلي وتُحمّل صلاحياته من قاعدة البيانات.');
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _message =
            'تعذر تسجيل الدخول بالبريد الحالي: ${e.message}. تأكد أن البريد موجود في Authentication → Users وأن إعداد رابط العودة smartmind://login-callback صحيح.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'تعذر إرسال رابط الدخول. تحقق من اتصال الإنترنت وإعدادات البريد ورابط العودة في Supabase.');
      }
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

    final user = SmartMindBackend.initialized ? _client.auth.currentUser : null;
    final needsName = user != null && !_isThreePartName(_fullName.text.trim());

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
                    const Text('حساب واحد يحفظ اسمك واشتراكك ومنشوراتك حتى بعد إعادة تثبيت التطبيق.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.black87)),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _fullName,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الثلاثي الحقيقي',
                        hintText: 'الاسم الأول والثاني والثالث',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    if (needsName) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _saveFullName,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF51258A), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الاسم الثلاثي'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(),
                      const Text('بعد حفظ الاسم، اربط حسابك بإحدى وسائل الدخول التالية:', textAlign: TextAlign.center),
                    ] else if (user == null) ...[
                      const SizedBox(height: 6),
                      const Text('اختر وسيلة الدخول أو استعادة حسابك:', textAlign: TextAlign.center),
                    ] else ...[
                      const SizedBox(height: 6),
                      const Text('اربط حسابك الآن حتى لا تفقده عند حذف التطبيق:', textAlign: TextAlign.center),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _continueWithProvider(OAuthProvider.google),
                        icon: const Icon(Icons.g_mobiledata, size: 28, color: Color(0xFF4285F4)),
                        label: const Text('المتابعة باستخدام حساب Google'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _continueWithProvider(OAuthProvider.facebook),
                        icon: const Icon(Icons.facebook, size: 23, color: Color(0xFF1877F2)),
                        label: const Text('المتابعة باستخدام Facebook'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => setState(() => _showEmailField = !_showEmailField),
                        icon: const Icon(Icons.email_outlined, color: Color(0xFF51258A)),
                        label: const Text('الدخول ببريد إلكتروني آخر'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    if (_showEmailField) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'البريد الإلكتروني',
                          hintText: 'name@example.com',
                          prefixIcon: Icon(Icons.alternate_email),
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _continueWithEmail,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF51258A), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: Text(_saving ? 'جارٍ الإرسال...' : 'إرسال رابط الدخول والتحقق'),
                        ),
                      ),
                    ],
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
                    const SizedBox(height: 12),
                    const Text('الاشتراك مجاني • لا نطلب رقم هاتف أو كلمة مرور',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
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
).hasMatch(email)) {
      setState(() => _message = 'أدخل بريداً إلكترونياً صحيحاً.');
      return;
    }

    setState(() {
      _saving = true;
      _message = null;
      _notice = null;
    });
    try {
      // Do not try to attach the owner's already-registered email to a fresh
      // anonymous test account. Sign out of that temporary identity, then
      // authenticate the existing email account without creating another user.
      if (_client.auth.currentUser != null) {
        await _client.auth.signOut();
      }
      await _client.auth.signInWithOtp(
        email: email,
        emailRedirectTo: _redirectUrl,
        shouldCreateUser: false,
      );
      if (mounted) {
        setState(() => _notice =
            'أرسلنا رابط الدخول إلى $email. افتحه من الهاتف نفسه؛ سيدخل التطبيق بالحساب الأصلي وتُحمّل صلاحياته من قاعدة البيانات.');
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _message =
            'تعذر تسجيل الدخول بالبريد الحالي: ${e.message}. تأكد أن البريد موجود في Authentication → Users وأن إعداد رابط العودة smartmind://login-callback صحيح.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message =
            'تعذر إرسال رابط الدخول. تحقق من اتصال الإنترنت وإعدادات البريد ورابط العودة في Supabase.');
      }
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

    final user = SmartMindBackend.initialized ? _client.auth.currentUser : null;
    final needsName = user != null && !_isThreePartName(_fullName.text.trim());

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
                    const Text('حساب واحد يحفظ اسمك واشتراكك ومنشوراتك حتى بعد إعادة تثبيت التطبيق.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.black87)),
                    const SizedBox(height: 22),
                    TextField(
                      controller: _fullName,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'الاسم الثلاثي الحقيقي',
                        hintText: 'الاسم الأول والثاني والثالث',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    if (needsName) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _saveFullName,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF51258A), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ الاسم الثلاثي'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Divider(),
                      const Text('بعد حفظ الاسم، اربط حسابك بإحدى وسائل الدخول التالية:', textAlign: TextAlign.center),
                    ] else if (user == null) ...[
                      const SizedBox(height: 6),
                      const Text('اختر وسيلة الدخول أو استعادة حسابك:', textAlign: TextAlign.center),
                    ] else ...[
                      const SizedBox(height: 6),
                      const Text('اربط حسابك الآن حتى لا تفقده عند حذف التطبيق:', textAlign: TextAlign.center),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _continueWithProvider(OAuthProvider.google),
                        icon: const Icon(Icons.g_mobiledata, size: 28, color: Color(0xFF4285F4)),
                        label: const Text('المتابعة باستخدام حساب Google'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _continueWithProvider(OAuthProvider.facebook),
                        icon: const Icon(Icons.facebook, size: 23, color: Color(0xFF1877F2)),
                        label: const Text('المتابعة باستخدام Facebook'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 9),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => setState(() => _showEmailField = !_showEmailField),
                        icon: const Icon(Icons.email_outlined, color: Color(0xFF51258A)),
                        label: const Text('الدخول ببريد إلكتروني آخر'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), backgroundColor: Colors.white),
                      ),
                    ),
                    if (_showEmailField) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'البريد الإلكتروني',
                          hintText: 'name@example.com',
                          prefixIcon: Icon(Icons.alternate_email),
                          border: OutlineInputBorder(),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : _continueWithEmail,
                          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF51258A), padding: const EdgeInsets.symmetric(vertical: 14)),
                          child: Text(_saving ? 'جارٍ الإرسال...' : 'إرسال رابط الدخول والتحقق'),
                        ),
                      ),
                    ],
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
                    const SizedBox(height: 12),
                    const Text('الاشتراك مجاني • لا نطلب رقم هاتف أو كلمة مرور',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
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
