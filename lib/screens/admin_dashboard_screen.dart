import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});
  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}
class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  SupabaseClient get db => Supabase.instance.client;
  late Future<dynamic> summary, members, reports;
  late Future<List<Map<String,dynamic>>> videos;
  @override
  void initState() { super.initState(); reload(); db.rpc('touch_smart_mind_activity').catchError((_) {}); }
  void reload() {
    summary=db.rpc('get_smart_mind_dashboard_summary');
    members=db.rpc('get_smart_mind_dashboard_subscribers');
    reports=db.rpc('get_smart_mind_dashboard_reports');
    videos=db.from('video_submissions').select('id,title,status,created_at,video_url').order('created_at',ascending:false).limit(100);
  }
  List<Map<String,dynamic>> rows(AsyncSnapshot<dynamic> s)=>s.hasData?List<Map<String,dynamic>>.from(s.data as List):<Map<String,dynamic>>[];
  void notice(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  String date(dynamic v){final d=DateTime.tryParse((v??'').toString())?.toLocal();return d==null?'لم يسجل نشاط':d.toString().substring(0,16);}
  Future<void> subscription(String id,String status) async {try{await db.rpc('set_smart_mind_subscription_status',params:{'p_user_id':id,'p_status':status});if(mounted){setState(reload);notice('تم تحديث الاشتراك.');}}catch(e){notice('تعذر تعديل الاشتراك: '+e.toString());}}
  Future<void> report(int id,String status) async {try{await db.rpc('set_smart_mind_report_status',params:{'p_report_id':id,'p_status':status});if(mounted){setState(reload);notice('تم تحديث البلاغ.');}}catch(e){notice('تعذر تحديث البلاغ: '+e.toString());}}
  Future<void> removeVideo(int id) async {
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('تأكيد الحذف'),content:const Text('سيحذف سجل الفيديو من التطبيق ويختفي من المنشورات.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));
    if(yes!=true)return;
    try{
      final row=(await db.from('video_submissions').select('video_url').eq('id',id).maybeSingle());
      final url=(row?['video_url']??'').toString();
      const marker='/storage/v1/object/public/smart-mind-videos/';
      final at=url.indexOf(marker);
      if(at>=0){
        final objectPath=Uri.decodeComponent(url.substring(at+marker.length));
        try{await db.storage.from('smart-mind-videos').remove([objectPath]);}catch(_){}
      }
      await db.rpc('delete_smart_mind_video',params:{'p_video_id':id});
      if(mounted){setState(reload);notice('تم حذف الفيديو من قائمة التطبيق.');}
    }catch(e){notice('تعذر الحذف: '+e.toString());}
  }
  Widget section(String title,Widget child)=>Card(margin:const EdgeInsets.only(bottom:12),child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),const SizedBox(height:10),child])));
  Widget metric(String title,dynamic n)=>Container(width:145,padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:Theme.of(context).colorScheme.surfaceContainerHighest,borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text((n??0).toString(),style:const TextStyle(fontSize:24,fontWeight:FontWeight.bold)),Text(title,style:const TextStyle(fontSize:12))]));
  @override
  Widget build(BuildContext context)=>Directionality(textDirection:TextDirection.rtl,child:Scaffold(
    appBar:AppBar(title:const Text('لوحة تحكم المالك والمدير'),actions:[IconButton(onPressed:()=>setState(reload),icon:const Icon(Icons.refresh))]),
    body:RefreshIndicator(onRefresh:()async{setState(reload);await Future.wait([summary,members,reports,videos]);},child:ListView(padding:const EdgeInsets.all(14),children:[
      section('ملخص التطبيق',FutureBuilder<dynamic>(future:summary,builder:(c,s){if(s.connectionState==ConnectionState.waiting)return const LinearProgressIndicator();if(s.hasError||!s.hasData)return const Text('تعذر تحميل الإحصاءات؛ تحقق من ترحيل قاعدة البيانات.');final a=(s.data as List).isEmpty?<String,dynamic>{}:Map<String,dynamic>.from((s.data as List).first);return Wrap(spacing:8,runSpacing:8,children:[metric('المشتركون النشطون',a['active_subscribers']),metric('إجمالي المشتركين',a['total_subscribers']),metric('البلاغات المفتوحة',a['open_reports']),metric('الفيديوهات المنشورة',a['published_videos'])]);})),
      section('نشاط المشتركين وإدارة العضويات',FutureBuilder<dynamic>(future:members,builder:(c,s){if(s.connectionState==ConnectionState.waiting)return const LinearProgressIndicator();if(s.hasError)return const Text('تعذر تحميل المشتركين.');final a=rows(s);if(a.isEmpty)return const Text('لا يوجد مشتركون.');return Column(children:a.map((r){final active=r['subscription_status']=='active';return ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.account_circle,color:active?Colors.teal:Colors.grey,size:30),title:Text((r['username']??'مشترك').toString()),subtitle:Text('آخر نشاط: '+date(r['last_seen_at'])+'\nمرات فتح التطبيق: '+(r['app_open_count']??0).toString()),isThreeLine:true,trailing:TextButton(onPressed:()=>subscription(r['user_id'].toString(),active?'cancelled':'active'),child:Text(active?'إيقاف':'تفعيل')));}).toList());})),
      section('البلاغات الواردة',FutureBuilder<dynamic>(future:reports,builder:(c,s){if(s.connectionState==ConnectionState.waiting)return const LinearProgressIndicator();if(s.hasError)return const Text('تعذر تحميل البلاغات.');final a=rows(s);if(a.isEmpty)return const Text('لا توجد بلاغات حالياً.');return Column(children:a.map((r){final open=r['report_status']=='open';return ListTile(contentPadding:EdgeInsets.zero,title:Text((r['video_title']??'فيديو غير متاح').toString()),subtitle:Text('المبلّغ: '+(r['reporter_username']??'عضو').toString()+'\nالسبب: '+r['reason'].toString()+'\nالحالة: '+r['report_status'].toString()),isThreeLine:true,trailing:open?PopupMenuButton<String>(onSelected:(v)=>report((r['report_id'] as num).toInt(),v),itemBuilder:(c)=>const [PopupMenuItem(value:'reviewed',child:Text('تمت المراجعة')),PopupMenuItem(value:'dismissed',child:Text('إغلاق البلاغ'))]):const Icon(Icons.check_circle_outline));}).toList());})),
      section('إدارة الفيديوهات وحذف غير المناسب',FutureBuilder<List<Map<String,dynamic>>>(future:videos,builder:(c,s){if(s.connectionState==ConnectionState.waiting)return const LinearProgressIndicator();if(s.hasError)return const Text('تعذر تحميل الفيديوهات.');final a=s.data??[];if(a.isEmpty)return const Text('لا توجد فيديوهات.');return Column(children:a.map((r)=>ListTile(contentPadding:EdgeInsets.zero,title:Text((r['title']??'فيديو').toString()),subtitle:Text('الحالة: '+r['status'].toString()),trailing:IconButton(onPressed:()=>removeVideo((r['id'] as num).toInt()),icon:const Icon(Icons.delete_outline,color:Colors.red)))).toList());})),
      const Text('النشاط المعروض هو مرات فتح التطبيق وآخر اتصال مسجل، وليس مدة المشاهدة.',style:TextStyle(fontSize:12,color:Colors.grey))
    ])))
  ));
}
