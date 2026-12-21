import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class Stop { final String n; final LatLng p; const Stop(this.n,this.p); }
class Rt { final int id; String num,name; final List<Stop> stops; Rt(this.id,this.num,this.name,this.stops); }
class Bus {
  int id,rid; String rnum,plate,lic,drv,dph,own,oph,bph;
  Bus(this.id,this.rid,this.rnum,this.plate,this.lic,this.drv,this.dph,this.own,this.oph,this.bph);
  Map toJ()=>{'id':id,'rid':rid,'rnum':rnum,'plate':plate,'lic':lic,'drv':drv,'dph':dph,'own':own,'oph':oph,'bph':bph};
  factory Bus.f(Map m)=>Bus(m['id']??0,m['rid']??1,m['rnum']??'01',m['plate']??'',m['lic']??'',m['drv']??'',m['dph']??'',m['own']??'',m['oph']??'',m['bph']??'');
}
class Tx {
  int id; String drv,ph,typ,num;
  Tx(this.id,this.drv,this.ph,this.typ,this.num);
  Map toJ()=>{'id':id,'drv':drv,'ph':ph,'typ':typ,'num':num};
  factory Tx.f(Map m)=>Tx(m['id']??0,m['drv']??'',m['ph']??'',m['typ']??'',m['num']??'');
}
class Lv {
  final bool taxi; final int id,rid; final LatLng pos;
  final String drv,ph,typ,num,plate,lic; final DateTime t;
  Lv(this.taxi,this.id,this.rid,this.pos,this.drv,this.ph,this.typ,this.num,this.plate,this.lic,this.t);
}

const center=LatLng(32.2730,3.6280);

final defR=<Rt>[
  Rt(1,'01','خط 1: شمال–جنوب (RN107)',[const Stop('السواحج',LatLng(32.279,3.625)),const Stop('البطحة',LatLng(32.276,3.628)),const Stop('المركز',LatLng(32.273,3.628)),const Stop('تيمكرت',LatLng(32.269,3.627)),const Stop('أولاد العيد',LatLng(32.265,3.627))]),
  Rt(2,'02','خط 2: شرق–غرب (RW106)',[const Stop('القدس',LatLng(32.271,3.622)),const Stop('المركز',LatLng(32.273,3.628)),const Stop('الدخلة',LatLng(32.271,3.633))]),
  Rt(3,'03','خط 3: نحو غرداية',[const Stop('المركز',LatLng(32.273,3.628)),const Stop('مخرج شمال',LatLng(32.285,3.63))]),
  Rt(4,'04','خط 4: نحو بريزينة',[const Stop('المركز',LatLng(32.273,3.628)),const Stop('مخرج غرب',LatLng(32.274,3.615))]),
];

class DB {
  static List<Rt> routes=List<Rt>.from(defR);
  static List<Bus> buses=[];
  static List<Tx> taxis=[];
  static final ver=ValueNotifier(0);
  static void hit()=>ver.value++;
  static Future<void> load() async {
    final p=await SharedPreferences.getInstance(); final s=p.getString('db');
    if(s!=null){
      try{
        final m=jsonDecode(s);
        buses=(m['buses'] as List? ?? []).map((e)=>Bus.f(e)).toList();
        taxis=(m['taxis'] as List? ?? []).map((e)=>Tx.f(e)).toList();
        final rm=m['routes'] as Map?;
        if(rm!=null){ for(final r in routes){ if(rm['${r.id}']!=null) r.name=rm['${r.id}']; } }
      }catch(_){}
    }
    hit();
  }
  static Future<void> save() async {
    final p=await SharedPreferences.getInstance();
    final rm={for(final r in routes) '${r.id}': r.name};
    await p.setString('db', jsonEncode({'routes':rm,'buses':buses.map((e)=>e.toJ()).toList(),'taxis':taxis.map((e)=>e.toJ()).toList()}));
    hit();
  }
}

class Sync {
  static const tp='metlili_samir_v7';
  static Future<void> post(Map m) async {
    try{
      final c=HttpClient()..connectionTimeout=const Duration(seconds:5);
      final r=await c.postUrl(Uri.parse('https://ntfy.sh/$tp'));
      r.headers.set('Content-Type','text/plain; charset=utf-8');
      r.add(utf8.encode(jsonEncode({...m,'ts':DateTime.now().millisecondsSinceEpoch})));
      final res=await r.close(); await res.drain<void>(); c.close();
    }catch(_){}
  }
  static Future<List<Lv>> fetch() async {
    final out=<Lv>[]; final seen=<String>{};
    try{
      final c=HttpClient()..connectionTimeout=const Duration(seconds:5);
      final r=await c.getUrl(Uri.parse('https://ntfy.sh/$tp/json?poll=1&since=15m'));
      final res=await r.close(); if(res.statusCode!=200){c.close();return out;}
      final txt=await res.transform(utf8.decoder).join(); c.close();
      for(final ln in txt.split('\n').where((e)=>e.trim().isNotEmpty).toList().reversed){
        try{
          final env=jsonDecode(ln); final msg=env['message']; if(msg is! String) continue;
          final d=jsonDecode(msg); final ts=(d['ts'] as num?)?.toInt()??0; final dt=DateTime.fromMillisecondsSinceEpoch(ts);
          if(DateTime.now().difference(dt).inMinutes>10) continue;
          final key='${d['t']}_${d['id'] ?? d['num']}'; if(!seen.add(key)) continue;
          final pos=LatLng((d['lat'] as num).toDouble(),(d['lng'] as num).toDouble());
          if(d['t']=='bus') out.add(Lv(false,d['id']??0,d['rid']??0,pos,d['drv']??'',d['ph']??'','','',d['plate']??'',d['lic']??'',dt));
          else if(d['t']=='taxi') out.add(Lv(true,d['id']??0,0,pos,d['drv']??'',d['ph']??'',d['typ']??'',d['num']??'','','',dt));
        }catch(_){}
      }
    }catch(_){}
    return out;
  }
}

Future<void> call(String n) async {
  final c=n.replaceAll(RegExp(r'\s+'),''); if(c.isEmpty) return;
  final u=Uri(scheme:'tel',path:c);
  if(await canLaunchUrl(u)) await launchUrl(u);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DB.load();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override Widget build(BuildContext context)=>MaterialApp(
    title:'نقل متليلي — سمير بن مسعود', debugShowCheckedModeBanner:false,
    theme:ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF1976D2)),useMaterial3:true,fontFamily:'Tahoma'),
    locale:const Locale('ar'), supportedLocales:const [Locale('ar'),Locale('fr'),Locale('en')],
    localizationsDelegates:const [GlobalMaterialLocalizations.delegate,GlobalWidgetsLocalizations.delegate,GlobalCupertinoLocalizations.delegate],
    builder:(ctx,ch)=>Directionality(textDirection:TextDirection.rtl,child:ch!),
    home:const Home(),
  );
}

class Home extends StatefulWidget { const Home({super.key}); @override State<Home> createState()=>_HomeState(); }
class _HomeState extends State<Home> {
  int i=0;
  @override Widget build(BuildContext context)=>Scaffold(
    body:IndexedStack(index:i,children:const [RoutesPage(),TaxisPage(),DriverPage(),AdminPage()]),
    bottomNavigationBar:NavigationBar(
      selectedIndex:i, onDestinationSelected:(v)=>setState(()=>i=v),
      destinations:const [
        NavigationDestination(icon:Icon(Icons.directions_bus_outlined),selectedIcon:Icon(Icons.directions_bus),label:'حافلات'),
        NavigationDestination(icon:Icon(Icons.local_taxi_outlined),selectedIcon:Icon(Icons.local_taxi),label:'طاكسي'),
        NavigationDestination(icon:Icon(Icons.gps_fixed_outlined),selectedIcon:Icon(Icons.gps_fixed),label:'السائق'),
        NavigationDestination(icon:Icon(Icons.admin_panel_settings_outlined),selectedIcon:Icon(Icons.admin_panel_settings),label:'الإدارة'),
      ],
    ),
  );
}

class RoutesPage extends StatelessWidget {
  const RoutesPage({super.key});
  @override Widget build(BuildContext context)=>ValueListenableBuilder<int>(
    valueListenable:DB.ver, builder:(ctx,_,__)=>Scaffold(
      appBar:AppBar(title:const Text('حافلات متليلي — سمير بن مسعود'),centerTitle:true),
      body:ListView.separated(
        padding:const EdgeInsets.all(12), itemCount:DB.routes.length, separatorBuilder:(_,__)=>const SizedBox(height:8),
        itemBuilder:(_,i){
          final r=DB.routes[i]; final bs=DB.buses.where((b)=>b.rid==r.id).toList();
          return Card(child:ListTile(
            leading:CircleAvatar(backgroundColor:const Color(0xFF1976D2),child:Text(r.num,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold))),
            title:Text(r.name,style:const TextStyle(fontWeight:FontWeight.bold)),
            subtitle:Text('${r.stops.length} مواقف • ${bs.length} حافلة'),
            trailing:const Icon(Icons.chevron_left),
            onTap:()=>Navigator.push(ctx,MaterialPageRoute(builder:(_)=>MapPage(r))),
          ));
        },
      ),
    ),
  );
}

class MapPage extends StatefulWidget {
  final Rt r; const MapPage(this.r,{super.key});
  @override State<MapPage> createState()=>_MapPageState();
}
class _MapPageState extends State<MapPage> {
  Timer? tm; Lv? live;
  @override void initState(){ super.initState(); _go(); tm=Timer.periodic(const Duration(seconds:4),(_)=>_go()); }
  @override void dispose(){ tm?.cancel(); super.dispose(); }
  Future<void> _go() async {
    final all=await Sync.fetch(); if(!mounted) return;
    Lv? f;
    for(final l in all){
      if(!l.taxi && (l.rid==widget.r.id || DB.buses.any((b)=>b.id==l.id && b.rid==widget.r.id))){ f=l; break; }
    }
    setState(()=>live=f);
  }
  @override Widget build(BuildContext context){
    final r=widget.r; final wait=live==null;
    return Scaffold(
      appBar:AppBar(title:Text(r.name)),
      body:Stack(children:[
        FlutterMap(
          options:MapOptions(initialCenter:r.stops.first.p, initialZoom:14.5),
          children:[
            TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName:'dz.metlili.transport'),
            PolylineLayer(polylines:[Polyline(points:r.stops.map((s)=>s.p).toList(),color:const Color(0xFF1976D2),strokeWidth:4)]),
            MarkerLayer(markers:[
              ...r.stops.map((s)=>Marker(point:s.p,width:80,height:40,child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.circle,size:14,color:Color(0xFF1976D2)),Text(s.n,style:const TextStyle(fontSize:9,backgroundColor:Colors.white))]))),
              if(live!=null) Marker(point:live!.pos,width:48,height:48,child:const Icon(Icons.directions_bus,color:Colors.blue,size:40)),
            ]),
          ],
        ),
        Positioned(
          top:12,left:12,right:12,
          child:Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(wait?'بانتظار تشغيل GPS من السائق':'السائق: ${live!.drv}',style:const TextStyle(fontWeight:FontWeight.bold)),
            if(live!=null && live!.ph.isNotEmpty) Row(children:[
              Expanded(child:Text('هاتف السائق: ${live!.ph}')),
              ElevatedButton.icon(onPressed:()=>call(live!.ph),icon:const Icon(Icons.phone,size:16),label:const Text('اتصال'),style:ElevatedButton.styleFrom(backgroundColor:Colors.green,foregroundColor:Colors.white)),
            ]),
          ]))),
        ),
      ]),
    );
  }
}

class TaxisPage extends StatefulWidget { const TaxisPage({super.key}); @override State<TaxisPage> createState()=>_TaxisPageState(); }
class _TaxisPageState extends State<TaxisPage> {
  Timer? tm; List<Lv> live=[];
  @override void initState(){ super.initState(); _go(); tm=Timer.periodic(const Duration(seconds:4),(_)=>_go()); }
  @override void dispose(){ tm?.cancel(); super.dispose(); }
  Future<void> _go() async { final all=await Sync.fetch(); if(mounted) setState(()=>live=all.where((l)=>l.taxi).toList()); }
  @override Widget build(BuildContext context)=>ValueListenableBuilder<int>(
    valueListenable:DB.ver, builder:(ctx,_,__)=>Scaffold(
      appBar:AppBar(title:Text('سيارات الأجرة — ${live.length} متصل'),centerTitle:true),
      body:Column(children:[
        Expanded(child:FlutterMap(
          options:MapOptions(initialCenter:center, initialZoom:14),
          children:[
            TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName:'dz.metlili.transport'),
            MarkerLayer(markers:live.map((t)=>Marker(point:t.pos,width:44,height:44,child:const Icon(Icons.local_taxi,color:Colors.orange,size:36))).toList()),
          ],
        )),
        Expanded(child:ListView(padding:const EdgeInsets.all(8),children:[
          ...live.map((t)=>Card(child:ListTile(title:Text('${t.drv} — ${t.typ}'),subtitle:Text('رقم: ${t.num} • هاتف: ${t.ph}'),trailing:IconButton(icon:const Icon(Icons.call,color:Colors.green),onPressed:()=>call(t.ph))))),
          if(DB.taxis.isEmpty && live.isEmpty) const Padding(padding:EdgeInsets.all(16),child:Text('لا توجد طاكسي — أضفها من الإدارة',textAlign:TextAlign.center)),
          ...DB.taxis.map((t)=>Card(child:ListTile(leading:const Icon(Icons.local_taxi),title:Text('${t.drv} — ${t.typ}'),subtitle:Text('رقم: ${t.num} • هاتف: ${t.ph}'),trailing:IconButton(icon:const Icon(Icons.call,color:Colors.green),onPressed:()=>call(t.ph))))),
        ])),
      ]),
    ),
  );
}

class DriverPage extends StatefulWidget { const DriverPage({super.key}); @override State<DriverPage> createState()=>_DriverPageState(); }
class _DriverPageState extends State<DriverPage> {
  bool taxi=false; int? bid,tid; bool send=false; StreamSubscription<Position>? sub; String st='متوقف';
  @override void dispose(){ sub?.cancel(); super.dispose(); }
  Future<void> _start() async {
    if(!await Geolocator.isLocationServiceEnabled()){ setState(()=>st='شغّل GPS'); return; }
    var p=await Geolocator.checkPermission();
    if(p==LocationPermission.denied) p=await Geolocator.requestPermission();
    if(p!=LocationPermission.whileInUse && p!=LocationPermission.always){ setState(()=>st='اسمح بالموقع'); return; }
    setState((){send=true; st='جاري التشغيل...';});
    try{
      final pos=await Geolocator.getCurrentPosition(desiredAccuracy:LocationAccuracy.high);
      _send(pos);
    }catch(_){}
    sub?.cancel();
    sub=Geolocator.getPositionStream(
    sub = Geolocator.getPositionStream(
  locationSettings: const LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: 5,
  ),
).listen(_send, onError: (_) {});
  }
  void _send(Position p){
    if(!taxi){
      Bus? b; for(final x in DB.buses) if(x.id==bid) b=x;
      if(b!=null) Sync.post({'t':'bus','id':b.id,'rid':b.rid,'drv':b.drv,'ph':b.dph,'plate':b.plate,'lic':b.lic,'lat':p.latitude,'lng':p.longitude});
    }else{
      Tx? t; for(final x in DB.taxis) if(x.id==tid) t=x;
      if(t!=null) Sync.post({'t':'taxi','id':t.id,'drv':t.drv,'ph':t.ph,'typ':t.typ,'num':t.num,'lat':p.latitude,'lng':p.longitude});
    }
    if(mounted) setState(()=>st='يرسل الموقع (${p.latitude.toStringAsFixed(4)}, ${p.longitude.toStringAsFixed(4)})');
  }
  Future<void> _stop() async { sub?.cancel(); sub=null; if(mounted) setState((){send=false; st='تم الإيقاف';}); }
  @override Widget build(BuildContext context)=>ValueListenableBuilder<int>(
    valueListenable:DB.ver, builder:(ctx,_,__){
      final list=taxi?DB.taxis:DB.buses;
      int? cb=(bid!=null && DB.buses.any((b)=>b.id==bid))?bid:(DB.buses.isNotEmpty?DB.buses.first.id:null);
      int? ct=(tid!=null && DB.taxis.any((t)=>t.id==tid))?tid:(DB.taxis.isNotEmpty?DB.taxis.first.id:null);
      return Scaffold(
        appBar:AppBar(title:const Text('وضع السائق')),
        body:ListView(padding:const EdgeInsets.all(16),children:[
          SegmentedButton<bool>(
            segments:const [ButtonSegment(value:false,label:Text('حافلة')),ButtonSegment(value:true,label:Text('طاكسي'))],
            selected:{taxi},
            onSelectionChanged:send?null:(s)=>setState(()=>taxi=s.first),
          ),
          const SizedBox(height:16),
          if(list.isEmpty) const Text('أضف من تبويب الإدارة أولاً',style:TextStyle(color:Colors.orange))
          else DropdownButtonFormField<int>(
            value: taxi?ct:cb,
            items: taxi ? DB.taxis.map((t)=>DropdownMenuItem(value:t.id,child:Text('${t.drv} — ${t.num}'))).toList() : DB.buses.map((b)=>DropdownMenuItem(value:b.id,child:Text('${b.drv} — ${b.plate}'))).toList(),
            onChanged: send?null:(v)=>setState((){ if(taxi) tid=v; else bid=v; }),
          ),
          const SizedBox(height:20),
          Center(child:Text(st,style:const TextStyle(fontWeight:FontWeight.bold))),
          const SizedBox(height:20),
          ElevatedButton.icon(onPressed:send?null:_start,icon:const Icon(Icons.play_arrow),label:const Text('تشغيل مشاركة الموقع (GPS)'),style:ElevatedButton.styleFrom(backgroundColor:Colors.green,foregroundColor:Colors.white,padding:const EdgeInsets.all(14))),
          const SizedBox(height:8),
          ElevatedButton.icon(onPressed:send?_stop:null,icon:const Icon(Icons.stop),label:const Text('إيقاف'),style:ElevatedButton.styleFrom(backgroundColor:Colors.red,foregroundColor:Colors.white,padding:const EdgeInsets.all(14))),
        ]),
      );
    },
  );
}

Future<List<String>?> form(BuildContext ctx,String title,List<String> labels,List<String> vals) async {
  final c=List.generate(labels.length,(i)=>TextEditingController(text:vals[i]));
  return showDialog<List<String>>(context:ctx,builder:(d)=>AlertDialog(
    title:Text(title),
    content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      for(int i=0;i<labels.length;i++)
        Padding(padding:const EdgeInsets.only(bottom:8),child:TextField(controller:c[i],decoration:InputDecoration(labelText:labels[i],border:const OutlineInputBorder()))),
    ])),
    actions:[
      TextButton(onPressed:()=>Navigator.pop(d),child:const Text('إلغاء')),
      ElevatedButton(onPressed:()=>Navigator.pop(d,c.map((e)=>e.text.trim()).toList()),child:const Text('حفظ')),
    ],
  ));
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key});
  @override Widget build(BuildContext context)=>ValueListenableBuilder<int>(
    valueListenable:DB.ver, builder:(ctx,_,__)=>Scaffold(
      appBar:AppBar(title:const Text('الإدارة — سمير بن مسعود'),centerTitle:true),
      body:ListView(padding:const EdgeInsets.all(12),children:[
        const Card(color:Color(0xFFE3F2FD),child:Padding(padding:EdgeInsets.all(12),child:Text('أضف وعدّل الخطوط، الحافلات، السائقين، والطاكسي.',style:TextStyle(fontSize:12,fontWeight:FontWeight.bold)))),
        Card(child:ExpansionTile(initiallyExpanded:true,leading:const Icon(Icons.route),title:Text('الخطوط (${DB.routes.length})'),children:[
          ...DB.routes.map((r)=>ListTile(
            leading:CircleAvatar(child:Text(r.num)),
            title:Text(r.name),
            trailing:IconButton(icon:const Icon(Icons.edit,color:Colors.blue),onPressed:() async {
              final v=await form(ctx,'تعديل خط',['رقم الخط','اسم الخط'],[r.num,r.name]);
              if(v!=null){ r.num=v[0]; r.name=v[1]; await DB.save(); }
            }),
          )),
        ])),
        Card(child:ExpansionTile(initiallyExpanded:true,leading:const Icon(Icons.directions_bus),title:Text('الحافلات (${DB.buses.length})'),children:[
          ...DB.buses.map((b)=>ListTile(
            leading:const Icon(Icons.directions_bus,color:Colors.green),
            title:Text('${b.drv} — ${b.plate}'),
            subtitle:Text('هاتف: ${b.dph}'),
            trailing:Row(mainAxisSize:MainAxisSize.min,children:[
              IconButton(icon:const Icon(Icons.edit,color:Colors.blue),onPressed:() async {
                final v=await form(ctx,'تعديل حافلة',['رقم الخط','اللوحة','الترخيص','اسم السائق','هاتف السائق','اسم المالك','هاتف المالك','هاتف الحافلة'],[b.rnum,b.plate,b.lic,b.drv,b.dph,b.own,b.oph,b.bph]);
                if(v!=null){ b..rnum=v[0]..plate=v[1]..lic=v[2]..drv=v[3]..dph=v[4]..own=v[5]..oph=v[6]..bph=v[7]; await DB.save(); }
              }),
              IconButton(icon:const Icon(Icons.delete,color:Colors.red),onPressed:() async { DB.buses.remove(b); await DB.save(); }),
            ]),
          )),
          TextButton.icon(onPressed:() async {
            final v=await form(ctx,'إضافة حافلة',['رقم الخط','اللوحة','الترخيص','اسم السائق','هاتف السائق','اسم المالك','هاتف المالك','هاتف الحافلة'],['01','','','','','','','']);
            if(v!=null){
              final rid=DB.routes.firstWhere((r)=>r.num==v[0],orElse:()=>DB.routes.first).id;
              DB.buses.add(Bus(DateTime.now().millisecondsSinceEpoch,rid,v[0],v[1],v[2],v[3],v[4],v[5],v[6],v[7]));
              await DB.save();
            }
          },icon:const Icon(Icons.add),label:const Text('إضافة حافلة وسائق')),
        ])),
        Card(child:ExpansionTile(initiallyExpanded:true,leading:const Icon(Icons.local_taxi,color:Colors.orange),title:Text('الطاكسي (${DB.taxis.length})'),children:[
          ...DB.taxis.map((t)=>ListTile(
            leading:const Icon(Icons.local_taxi,color:Colors.orange),
            title:Text('${t.drv} — ${t.typ}'),
            subtitle:Text('رقم: ${t.num} • هاتف: ${t.ph}'),
            trailing:Row(mainAxisSize:MainAxisSize.min,children:[
              IconButton(icon:const Icon(Icons.edit,color:Colors.blue),onPressed:() async {
                final v=await form(ctx,'تعديل طاكسي',['اسم السائق','الهاتف','نوع السيارة','رقم السيارة'],[t.drv,t.ph,t.typ,t.num]);
                if(v!=null){ t..drv=v[0]..ph=v[1]..typ=v[2]..num=v[3]; await DB.save(); }
              }),
              IconButton(icon:const Icon(Icons.delete,color:Colors.red),onPressed:() async { DB.taxis.remove(t); await DB.save(); }),
            ]),
          )),
          TextButton.icon(onPressed:() async {
            final v=await form(ctx,'إضافة طاكسي',['اسم السائق','الهاتف','نوع السيارة','رقم السيارة'],['','','','']);
            if(v!=null){ DB.taxis.add(Tx(DateTime.now().millisecondsSinceEpoch,v[0],v[1],v[2],v[3])); await DB.save(); }
          },icon:const Icon(Icons.add),label:const Text('إضافة طاكسي وسائق')),
        ])),
      ]),
    ),
  );
}
