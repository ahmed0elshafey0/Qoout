import 'qoout_prefs.dart';
import 'package:flutter/material.dart' hide Text;
import 'qoout_numerals.dart';
import 'package:flutter/services.dart';
import 'adhan_voice_catalog.dart';
import 'adhan_audio_service.dart';
import 'notification_service.dart';
import 'app_palette.dart';

class CustomAdhanPage extends StatefulWidget {
  const CustomAdhanPage({super.key});
  static const channel = MethodChannel('com.qoout/background');
  static Future<void> refreshCatalog() async {
    final rows = await channel.invokeListMethod<dynamic>('listCustomAdhan') ?? [];
    AdhanVoiceCatalog.custom = rows.map((raw) {
      final row = Map<String,dynamic>.from(raw as Map);
      return AdhanVoiceOption(key:row['key'] as String,ar:row['name'] as String,en:row['name'] as String);
    }).toList();
  }
  @override
  State<CustomAdhanPage> createState() => _CustomAdhanState();
}
class _CustomAdhanState extends State<CustomAdhanPage> {
  bool busy = false;
  String? error;
  @override
  void initState() { super.initState(); run(() async {}); }
  Future<void> run(Future<void> Function() task) async {
    setState(() { busy = true; error = null; });
    try { await task(); await CustomAdhanPage.refreshCatalog(); }
    catch (_) { if (mounted) setState(() => error = 'تعذر إكمال العملية. اختر ملف صوت صالح لا يتجاوز 40 ميجابايت وأعد المحاولة.'); }
    finally { if (mounted) setState(() => busy = false); }
  }
  Future<void> remove(AdhanVoiceOption voice) async {
    final yes = await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('حذف صوت الأذان؟'),content:Text('سيتم حذف ${voice.ar} وإعادة الصلوات التي تستخدمه للصوت الافتراضي.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),TextButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حذف'))]));
    if (yes != true || !mounted) return;
    await run(() async {
      await CustomAdhanPage.channel.invokeMethod<void>('deleteCustomAdhan',{'key':voice.key});
      await (await QoootPrefs.instance()).reload();
      await CustomAdhanPage.refreshCatalog();
      await DhikrNotifications.instance.rescheduleSavedSettings();
    });
  }
  @override
  void dispose() { AdhanAudioService.stopPreview(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(title:const Text('أصوات الأذان المضافة')),
    body:ListView(padding:const EdgeInsets.all(16),children:[
      FilledButton.icon(onPressed:busy ? null : ()=>run(() async {
        await CustomAdhanPage.channel.invokeMethod<dynamic>('importCustomAdhan');
      }),icon:const Icon(Icons.add),label:const Text('إضافة أذان من الجهاز')),
      if (busy) const LinearProgressIndicator(),
      if (error != null) Padding(padding:const EdgeInsets.all(12),child:Text(error!)),
      if (!busy && AdhanVoiceCatalog.custom.isEmpty) const Padding(padding:EdgeInsets.all(24),child:Text('لم تُضف أصوات أذان بعد')),
      for (final voice in AdhanVoiceCatalog.custom) Card(child:ListTile(
        title:Text(voice.ar),leading:IconButton(icon:Icon(Icons.play_circle_outline,color:appPalette.icon),onPressed:busy ? null : ()=>run(() => AdhanAudioService.preview(voice:voice.key,prayerAr:'معاينة'))),
        trailing:IconButton(icon:Icon(Icons.delete_outline,color:appPalette.icon),onPressed:busy ? null : ()=>remove(voice)),
      )),
    ]),
  );
}
