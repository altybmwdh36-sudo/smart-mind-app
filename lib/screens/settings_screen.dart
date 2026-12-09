import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/app_settings.dart';
import 'admin_dashboard_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<String> _loadRole() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return 'member';
    final profile = await client.from('profiles')
        .select('role').eq('id', user.id).maybeSingle();
    return (profile?['role'] ?? 'member').toString();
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
              FutureBuilder<String>(
                future: _loadRole(),
                builder: (context, snapshot) {
                  final role = snapshot.data ?? 'member';
                  final allowed = role == 'owner' || role == 'admin' || role == 'super_admin';
                  if (!allowed) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 20),
                      const Text('الإدارة', style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold,
                      )),
                      Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFF10283A),
                            child: Icon(Icons.admin_panel_settings, color: Color(0xFF65F5E8)),
                          ),
                          title: Text(role == 'owner' || role == 'super_admin'
                              ? 'لوحة تحكم المالك' : 'لوحة تحكم المدير'),
                          subtitle: const Text('إدارة المشتركين والفيديوهات وصلاحيات الإدارة'),
                          trailing: const Icon(Icons.chevron_left),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const AdminDashboardScreen(),
                          )),
                        ),
                      ),
                    ],
                  );
                },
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
