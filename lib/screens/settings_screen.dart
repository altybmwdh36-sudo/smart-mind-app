import 'package:flutter/material.dart';

import '../services/app_settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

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
              const SizedBox(height: 18),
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
