import 'package:flutter/material.dart';

/// Compact publication timestamp shared by video cards and player views.
class VideoPublishTime extends StatelessWidget {
  const VideoPublishTime({super.key, required this.publishedAt, this.color = Colors.black54, this.fontSize = 11});
  final DateTime? publishedAt;
  final Color color;
  final double fontSize;
  @override
  Widget build(BuildContext context) {
    final date = publishedAt;
    if (date == null) return const SizedBox.shrink();
    final difference = DateTime.now().difference(date);
    String relative;
    if (difference.isNegative) {
      relative = 'موعد النشر ${_dateLabel(date)}';
    } else if (difference.inSeconds < 60) {
      relative = 'منذ لحظات';
    } else if (difference.inMinutes < 60) {
      relative = 'منذ ${difference.inMinutes} دقيقة';
    } else if (difference.inHours < 24) {
      relative = 'منذ ${difference.inHours} ساعة';
    } else if (difference.inDays < 30) {
      relative = 'منذ ${difference.inDays} يوم';
    } else {
      relative = 'نُشر';
    }
    final label = '$relative • ${_dateLabel(date)}';
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.schedule_rounded, size: fontSize + 2, color: color),
      const SizedBox(width: 4),
      Text(label, style: TextStyle(fontSize: fontSize, color: color)),
    ]);
  }
  String _dateLabel(DateTime value) {
    final d = value.toLocal();
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final minute = d.minute.toString().padLeft(2, '0');
    return '${d.day}/${d.month}/${d.year} - $hour:$minute ${d.hour < 12 ? 'ص' : 'م'}';
  }
}
