import 'package:flutter/material.dart';

/// Accounts and subscriptions are intentionally deferred until the final phase.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: ListView(
      padding: const EdgeInsets.all(20),
      children: const [
        SizedBox(height: 28),
        Icon(Icons.psychology_alt_rounded, size: 64, color: Color(0xFF51258A)),
        SizedBox(height: 18),
        Text(
          'حسابي',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold),
        ),
        SizedBox(height: 12),
        Text(
          'تم تأجيل تسجيل المستخدمين والاشتراكات مؤقتاً حتى اكتمال تحديثات التطبيق الأساسية. يمكنك استخدام التطبيق ومشاهدة المحتوى دون إنشاء حساب.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, height: 1.7),
        ),
      ],
    ),
  );
}
