import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/app_settings.dart';
import 'saved_videos_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmExit(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('الخروج من التطبيق'),
          content: const Text('هل تريد الخروج من التطبيق؟ لن يتم تسجيل الخروج من حسابك ولن تُحذف بياناتك.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('خروج'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: smartMindThemeMode,
      builder: (context, mode, _) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: const Text('الإعدادات')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('المظهر', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Card(
                child: SwitchListTile(
                  secondary: const Icon(Icons.dark_mode_outlined),
                  title: const Text('الوضع الداكن'),
                  subtitle: const Text('تغيير مظهر التطبيق'),
                  value: mode == ThemeMode.dark,
                  onChanged: (enabled) => smartMindThemeMode.value =
                      enabled ? ThemeMode.dark : ThemeMode.light,
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.bookmarks_outlined),
                  title: const Text('المحفوظات'),
                  subtitle: const Text('الفيديوهات التي حفظتها للعودة إليها لاحقاً.'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SavedVideosScreen()),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text('الخروج', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.exit_to_app_rounded, color: Colors.redAccent),
                  title: const Text('الخروج من التطبيق'),
                  subtitle: const Text('إغلاق التطبيق دون تسجيل الخروج من حسابك أو حذف بياناتك.'),
                  onTap: () => _confirmExit(context),
                ),
              ),
              const Text('حول التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const Card(
                child: ListTile(
                  leading: Icon(Icons.psychology_alt_rounded),
                  title: Text('الذكاء العقلي SMART MIND'),
                  subtitle: Text('شاهد، تعلّم، فكّر، وأبدع'),
                ),
              ),
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('معلومات التطبيق'),
                  subtitle: Text('منصة معرفية تعليمية للمحتوى الهادف.'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
