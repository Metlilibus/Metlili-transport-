import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

// ================== MODELS ==================
class BusStop {
  final String name;
  final LatLng pos;
  const BusStop(this.name, this.pos);
}

enum BusStatus { working, onTrip, broken, vacation, stopped }

extension BusStatusX on BusStatus {
  String get label {
    switch (this) {
      case BusStatus.working: return 'شغّالة';
      case BusStatus.onTrip: return 'في رحلة';
      case BusStatus.broken: return 'عطب';
      case BusStatus.vacation: return 'في عطلة';
      case BusStatus.stopped: return 'متوقفة';
    }
  }

  int get colorValue {
    switch (this) {
      case BusStatus.working: return 0xFF2E7D32;
      case BusStatus.onTrip: return 0xFF1976D2;
      case BusStatus.broken: return 0xFFC62828;
      case BusStatus.vacation: return 0xFFF9A825;
      case BusStatus.stopped: return 0xFF757575;
    }
  }

  bool get isActive =>
      this == BusStatus.working || this == BusStatus.onTrip;
}

class Bus {
  final int id;
  final int routeId;
  final String routeNumber;
  final String plate;
  final String license;
  final String driver;
  final String owner;
  final String ownerPhone;
  final String busPhone;
  final BusStatus initialStatus;

  const Bus({
    required this.id,
    required this.routeId,
    required this.routeNumber,
    required this.plate,
    required this.license,
    required this.driver,
    required this.owner,
    this.ownerPhone = '',
    this.busPhone = '',
    this.initialStatus = BusStatus.working,
  });

  Bus copyWith({
    String? routeNumber,
    String? plate,
    String? license,
    String? driver,
    String? owner,
    String? ownerPhone,
    String? busPhone,
  }) =>
      Bus(
        id: id,
        routeId: routeId,
        routeNumber: routeNumber ?? this.routeNumber,
        plate: plate ?? this.plate,
        license: license ?? this.license,
        driver: driver ?? this.driver,
        owner: owner ?? this.owner,
        ownerPhone: ownerPhone ?? this.ownerPhone,
        busPhone: busPhone ?? this.busPhone,
        initialStatus: initialStatus,
      );
}

class BusRoute {
  final int id;
  final String number;
  final String name;
  final int colorValue;
  final String colorHex;
  final List<BusStop> stops;
  const BusRoute({
    required this.id,
    required this.number,
    required this.name,
    required this.colorValue,
    required this.colorHex,
    required this.stops,
  });
}

class BusLive {
  final int busId;
  final LatLng pos;
  final DateTime updatedAt;
  final bool isDemo;
  const BusLive({
    required this.busId,
    required this.pos,
    required this.updatedAt,
    this.isDemo = false,
  });
}

// ================== LOCAL DATA ==================
const metliliCenter = LatLng(32.2730, 3.6280);
const metliliLat = 32.2730;
const metliliLng = 3.6280;

const _blue = 0xFF1976D2;
const _red = 0xFFD32F2F;
const _green = 0xFF388E3C;
const _orange = 0xFFF57C00;

final localRoutes = <BusRoute>[
  BusRoute(
    id: 1, number: '01', name: 'خط 1: شمال–جنوب (RN107)',
    colorValue: _blue, colorHex: '#1976D2',
    stops: const [
      BusStop('السواحج', LatLng(32.2790, 3.6250)),
      BusStop('البطحة (القصر العتيق)', LatLng(32.2760, 3.6280)),
      BusStop('المركز (RN107×RW106)', LatLng(32.2730, 3.6280)),
      BusStop('تيمكرت (20 نوفمبر)', LatLng(32.2690, 3.6270)),
      BusStop('أولاد العيد', LatLng(32.2650, 3.6270)),
    ],
  ),
  BusRoute(
    id: 2, number: '02', name: 'خط 2: شرق–غرب (RW106)',
    colorValue: _red, colorHex: '#D32F2F',
    stops: const [
      BusStop('القدس', LatLng(32.2710, 3.6220)),
      BusStop('المركز', LatLng(32.2730, 3.6280)),
      BusStop('الدخلة', LatLng(32.2710, 3.6330)),
    ],
  ),
  BusRoute(
    id: 3, number: '03', name: 'خط 3: نحو غرداية',
    colorValue: _green, colorHex: '#388E3C',
    stops: const [
      BusStop('المركز', LatLng(32.2730, 3.6280)),
      BusStop('مخرج RN107 شمال', LatLng(32.2850, 3.6300)),
    ],
  ),
  BusRoute(
    id: 4, number: '04', name: 'خط 4: نحو بريزينة',
    colorValue: _orange, colorHex: '#F57C00',
    stops: const [
      BusStop('المركز', LatLng(32.2730, 3.6280)),
      BusStop('مخرج RW106 غرب', LatLng(32.2740, 3.6150)),
    ],
  ),
];

final localBuses = <Bus>[
  const Bus(
    id: 1, routeId: 1, routeNumber: '01',
    plate: '001-ج-32', license: 'LIC-32-0001',
    driver: 'محمد بن عمر', owner: 'الحاج أحمد بوزيان',
    ownerPhone: '0660 00 00 01', busPhone: '029 00 00 01',
    initialStatus: BusStatus.working,
  ),
  const Bus(
    id: 2, routeId: 1, routeNumber: '01',
    plate: '002-ج-32', license: 'LIC-32-0002',
    driver: 'عبد القادر سليماني', owner: 'ورثة المرحوم سليماني',
    ownerPhone: '0660 00 00 02', busPhone: '029 00 00 02',
    initialStatus: BusStatus.onTrip,
  ),
  const Bus(
    id: 3, routeId: 2, routeNumber: '02',
    plate: '003-ج-32', license: 'LIC-32-0003',
    driver: 'يوسف قويدري', owner: 'علي قويدري',
    ownerPhone: '0660 00 00 03', busPhone: '029 00 00 03',
    initialStatus: BusStatus.working,
  ),
  const Bus(
    id: 4, routeId: 3, routeNumber: '03',
    plate: '004-ج-32', license: 'LIC-32-0004',
    driver: 'رشيد بلمهدي', owner: 'شركة نقل الجنوب',
    ownerPhone: '0660 00 00 04', busPhone: '029 00 00 04',
    initialStatus: BusStatus.broken,
  ),
  const Bus(
    id: 5, routeId: 4, routeNumber: '04',
    plate: '005-ج-32', license: 'LIC-32-0005',
    driver: 'إبراهيم زروقي', owner: 'إبراهيم زروقي',
    ownerPhone: '0660 00 00 05', busPhone: '029 00 00 05',
    initialStatus: BusStatus.vacation,
  ),
];

List<Bus> busesForRoute(int routeId) =>
    localBuses.where((b) => b.routeId == routeId).toList();

Bus? busById(int id) {
  for (final b in localBuses) {
    if (b.id == id) return b;
  }
  return null;
}

BusRoute? routeById(int id) {
  for (final r in localRoutes) {
    if (r.id == id) return r;
  }
  return null;
}

// ================== SERVICES ==================
class TrackingService {
  static const supabaseUrl = 'https://XXXX.supabase.co';
  static const supabaseAnonKey = 'YOUR_ANON_KEY';

  static bool get supabaseEnabled =>
      !supabaseUrl.contains('XXXX') && supabaseAnonKey != 'YOUR_ANON_KEY';

  static SupabaseClient? get _client =>
      supabaseEnabled ? Supabase.instance.client : null;

  static Stream<BusLive> watchBus(BusRoute route) {
    if (!supabaseEnabled) return _simulateBus(route);

    final supabase = _client!;
    return supabase
        .from('bus_locations')
        .stream(primaryKey: ['bus_id'])
        .eq('bus_id', route.id)
        .map((rows) {
      if (rows.isEmpty) {
        return BusLive(
            busId: route.id,
            pos: route.stops.first.pos,
            updatedAt: DateTime.now(),
            isDemo: true);
      }
      final r = rows.first;
      return BusLive(
        busId: route.id,
        pos: LatLng((r['lat'] as num).toDouble(),
            (r['lng'] as num).toDouble()),
        updatedAt: DateTime.tryParse(r['updated_at'] ?? '') ?? DateTime.now(),
      );
    });
  }

  static Stream<BusLive> _simulateBus(BusRoute route) {
    final stops = route.stops;
    if (stops.length < 2) {
      return Stream.value(BusLive(
          busId: route.id,
          pos: stops.first.pos,
          updatedAt: DateTime.now(),
          isDemo: true));
    }
    final controller = StreamController<BusLive>();
    int seg = 0;
    double progress = 0;

    final timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final a = stops[seg].pos;
      final b = stops[(seg + 1) % stops.length].pos;
      progress += 0.02;
      if (progress >= 1) {
        progress = 0;
        seg = (seg + 1) % stops.length;
      }
      final lat = a.latitude + (b.latitude - a.latitude) * progress;
      final lng = a.longitude + (b.longitude - a.longitude) * progress;
      controller.add(BusLive(
        busId: route.id,
        pos: LatLng(lat, lng),
        updatedAt: DateTime.now(),
        isDemo: true,
      ));
    });
    controller.onCancel = () => timer.cancel();
    return controller.stream;
  }

  static Stream<Position>? startSending(int busId) {
    if (!supabaseEnabled) return null;
    final supabase = _client!;
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
      ),
    ).map((pos) {
      supabase.from('bus_locations').upsert({
        'bus_id': busId,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'speed': pos.speed,
        'heading': pos.heading,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      return pos;
    });
  }

  static Future<bool> ensurePermission() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    return perm == LocationPermission.whileInUse ||
        perm == LocationPermission.always;
  }
}

class StatusService {
  static const _key = 'bus_statuses_v1';
  static final Map<int, BusStatus> _cache = {};

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      map.forEach((k, v) {
        final id = int.tryParse(k);
        final idx = v as int;
        if (id != null && idx >= 0 && idx < BusStatus.values.length) {
          _cache[id] = BusStatus.values[idx];
        }
      });
    }
  }

  static Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final map = _cache.map((k, v) => MapEntry(k.toString(), v.index));
    await prefs.setString(_key, jsonEncode(map));
  }

  static BusStatus statusOf(int busId) {
    if (_cache.containsKey(busId)) return _cache[busId]!;
    return busById(busId)?.initialStatus ?? BusStatus.working;
  }

  static Future<void> setStatus(int busId, BusStatus status) async {
    _cache[busId] = status;
    await _save();
  }
}

class BusEditService {
  static const _key = 'bus_edits_v1';
  static final Map<int, Bus> _overrides = {};

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      map.forEach((k, v) {
        final id = int.tryParse(k);
        if (id == null) return;
        final base = busById(id);
        if (base == null) return;
        final m = v as Map<String, dynamic>;
        _overrides[id] = base.copyWith(
          routeNumber: m['routeNumber'],
          plate: m['plate'],
          license: m['license'],
          driver: m['driver'],
          owner: m['owner'],
          ownerPhone: m['ownerPhone'],
          busPhone: m['busPhone'],
        );
      });
    }
  }

  static Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final map = _overrides.map((id, b) => MapEntry(id.toString(), {
      'routeNumber': b.routeNumber,
      'plate': b.plate,
      'license': b.license,
      'driver': b.driver,
      'owner': b.owner,
      'ownerPhone': b.ownerPhone,
      'busPhone': b.busPhone,
    }));
    await prefs.setString(_key, jsonEncode(map));
  }

  static Bus effective(Bus original) => _overrides[original.id] ?? original;

  static Future<void> save(Bus updated) async {
    final base = busById(updated.id);
    if (base == null) return;
    _overrides[updated.id] = base.copyWith(
      routeNumber: updated.routeNumber,
      plate: updated.plate,
      license: updated.license,
      driver: updated.driver,
      owner: updated.owner,
      ownerPhone: updated.ownerPhone,
      busPhone: updated.busPhone,
    );
    await _save();
  }

  static Future<void> reset(int busId) async {
    _overrides.remove(busId);
    await _save();
  }

  static bool hasEdit(int busId) => _overrides.containsKey(busId);
}

// ================== MAIN APP ==================
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await BusEditService.load();
  await StatusService.load();

  if (TrackingService.supabaseEnabled) {
    await Supabase.initialize(
      url: TrackingService.supabaseUrl,
      anonKey: TrackingService.supabaseAnonKey,
    );
  }
  runApp(const MetliliApp());
}

class MetliliApp extends StatelessWidget {
  const MetliliApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نقل متليلي الشعانبة',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1976D2)),
        useMaterial3: true,
        fontFamily: 'Tahoma',
      ),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('fr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (ctx, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const HomeScreen(),
    );
  }
}

// ================== SCREENS ==================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _idx = 0;

  @override
  Widget build(BuildContext context) {
    final pages = const [
      RoutesListScreen(),
      DriverScreen(),
      AboutScreen(),
    ];
    return Scaffold(
      body: pages[_idx],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _idx,
        onDestinationSelected: (i) => setState(() => _idx = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              label: 'الخطوط'),
          NavigationDestination(
              icon: Icon(Icons.drive_eta_outlined),
              selectedIcon: Icon(Icons.drive_eta),
              label: 'السائق'),
          NavigationDestination(
              icon: Icon(Icons.info_outline),
              selectedIcon: Icon(Icons.info),
              label: 'عن البلدية'),
        ],
      ),
    );
  }
}

class RoutesListScreen extends StatefulWidget {
  const RoutesListScreen({super.key});
  @override
  State<RoutesListScreen> createState() => _RoutesListScreenState();
}

class _RoutesListScreenState extends State<RoutesListScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('خطوط النقل — متليلي الشعانبة'),
        centerTitle: true,
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: localRoutes.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final r = localRoutes[i];
          final buses = busesForRoute(r.id)
              .map(BusEditService.effective)
              .toList();
          final active = buses
              .where((b) => StatusService.statusOf(b.id).isActive)
              .length;
          final color = Color(r.colorValue);
          return Card(
            elevation: 2,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => RouteMapScreen(route: r)),
                );
                setState(() {});
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: Text(r.number,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(r.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: active > 0
                                ? Colors.green.shade50
                                : Colors.red.shade50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            active > 0 ? '$active نشيطة' : 'لا نشيطة',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: active > 0
                                  ? Colors.green.shade800
                                  : Colors.red.shade800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('${r.stops.length} مواقف • ${buses.length} حافلة',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54)),
                    const SizedBox(height: 8),
                    ...buses.map(_busRow),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _busRow(Bus b) {
    final st = StatusService.statusOf(b.id);
    final stColor = Color(st.colorValue);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 8, height: 8,
            decoration:
                BoxDecoration(color: stColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text('${b.driver} • ${b.plate}',
                style: const TextStyle(fontSize: 13),
                overflow: TextOverflow.ellipsis),
          ),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: stColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(st.label,
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: stColor)),
          ),
        ],
      ),
    );
  }
}

class RouteMapScreen extends StatefulWidget {
  final BusRoute route;
  const RouteMapScreen({super.key, required this.route});

  @override
  State<RouteMapScreen> createState() => _RouteMapScreenState();
}

class _RouteMapScreenState extends State<RouteMapScreen> {
  StreamSubscription<BusLive>? _sub;
  BusLive? _live;

  @override
  void initState() {
    super.initState();
    _sub = TrackingService.watchBus(widget.route).listen((live) {
      if (mounted) setState(() => _live = live);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Bus? get _activeBus {
    final buses = busesForRoute(widget.route.id)
        .map(BusEditService.effective)
        .where((b) => StatusService.statusOf(b.id).isActive)
        .toList();
    if (buses.isEmpty) return null;
    if (_live == null) return buses.first;
    return buses.firstWhere(
        (b) => b.id == _live!.busId,
        orElse: () => buses.first);
  }

  @override
  Widget build(BuildContext context) {
    final route = widget.route;
    final color = Color(route.colorValue);
    final buses =
        busesForRoute(route.id).map(BusEditService.effective).toList();
    final activeBus = _activeBus;
    final activeStatus = activeBus != null
        ? StatusService.statusOf(activeBus.id)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(route.number,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14)),
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(route.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          FlutterMap(
            options: MapOptions(
              initialCenter: route.stops.first.pos,
              initialZoom: 14.5,
              minZoom: 10,
              maxZoom: 18,
            ),
            children: [
              TileLayer(
                urlTemplate:
                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'dz.metlili.transport',
              ),
              PolylineLayer(polylines: [
                Polyline(
                  points: route.stops.map((s) => s.pos).toList(),
                  color: color,
                  strokeWidth: 4,
                ),
              ]),
              MarkerLayer(markers: [
                ...route.stops.map((s) => Marker(
                      point: s.pos,
                      width: 80,
                      height: 60,
                      alignment: Alignment.topCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, color: color, size: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(s.name,
                                style: const TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    )),
                if (_live != null && activeBus != null)
                  Marker(
                    point: _live!.pos,
                    width: 48,
                    height: 48,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Color(activeStatus!.colorValue),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: const [
                          BoxShadow(blurRadius: 6, color: Colors.black38)
                        ],
                      ),
                      child: const Icon(Icons.directions_bus,
                          color: Colors.white, size: 28),
                    ),
                  ),
              ]),
            ],
          ),
          Positioned(
            top: 12, left: 12, right: 12,
            child: _DriverCard(
                bus: activeBus, live: _live, status: activeStatus),
          ),
          Positioned(
            bottom: 12, left: 12, right: 12,
            child: _BusListSheet(route: route, buses: buses, color: color),
          ),
        ],
      ),
    );
  }
}

class _DriverCard extends StatelessWidget {
  final Bus? bus;
  final BusLive? live;
  final BusStatus? status;
  const _DriverCard({this.bus, this.live, this.status});

  Future<void> _call(BuildContext context, String number) async {
    final cleaned = number.replaceAll(RegExp(r'\s+'), '');
    final uri = Uri(scheme: 'tel', path: cleaned);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر الاتصال بـ $number')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (bus == null) {
      return Card(
        elevation: 4,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.block, color: Colors.red.shade400),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('لا توجد حافلة نشيطة على هذا الخط حاليًا',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      );
    }
    final st = status!;
    final stColor = Color(st.colorValue);
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: stColor.withOpacity(0.15),
                  child: Icon(Icons.person, color: stColor),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('السائق: ${bus!.driver}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 2),
                      Text('المالك: ${bus!.owner}',
                          style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: stColor.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(st.label,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: stColor)),
                ),
              ],
            ),
            const Divider(height: 16),
            _infoRow('رقم الخط', bus!.routeNumber),
            _infoRow('اللوحة', bus!.plate),
            _infoRow('الترخيص', bus!.license),
            if (bus!.busPhone.isNotEmpty)
              _phoneRow(context, 'هاتف الحافلة', bus!.busPhone),
            if (bus!.ownerPhone.isNotEmpty)
              _phoneRow(context, 'هاتف المالك', bus!.ownerPhone),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 70,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 11,
                      color: Colors.black54,
                      fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );

  Widget _phoneRow(BuildContext context, String label, String number) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 70,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 11,
                      color: Colors.black54,
                      fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: Text(number,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1976D2))),
            ),
            InkWell(
              onTap: () => _call(context, number),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.phone,
                        size: 14, color: Colors.green.shade700),
                    const SizedBox(width: 4),
                    Text('اتصال',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade700)),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
}

class _BusListSheet extends StatelessWidget {
  final BusRoute route;
  final List<Bus> buses;
  final Color color;
  const _BusListSheet(
      {required this.route, required this.buses, required this.color});

  @override
  Widget build(BuildContext context) {
    if (buses.isEmpty) return const SizedBox.shrink();
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.directions_bus, color: color, size: 20),
                const SizedBox(width: 8),
                Text('${buses.length} حافلة — خط ${route.number}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            const Divider(),
            ...buses.map((b) {
              final st = StatusService.statusOf(b.id);
              final stColor = Color(st.colorValue);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Container(
                      width: 8, height: 8,
                      decoration: BoxDecoration(
                          color: stColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${b.driver} — ${b.plate}',
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis),
                          Text(
                            'ترخيص: ${b.license}'
                            '${b.busPhone.isNotEmpty ? " • ☎ ${b.busPhone}" : ""}',
                            style: const TextStyle(
                                fontSize: 10, color: Colors.black54),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: stColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(st.label,
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: stColor)),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

class DriverScreen extends StatefulWidget {
  const DriverScreen({super.key});
  @override
  State<DriverScreen> createState() => _DriverScreenState();
}

class _DriverScreenState extends State<DriverScreen> {
  int _busId = 1;
  bool _sending = false;
  StreamSubscription<Position>? _sub;
  String _status = 'متوقف';
  LatLng? _lastPos;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Bus? get _selectedBus {
    final b = busById(_busId);
    return b == null ? null : BusEditService.effective(b);
  }

  Future<void> _start() async {
    if (!TrackingService.supabaseEnabled) {
      setState(() => _status = 'Supabase غير مفعّل');
      return;
    }
    final ok = await TrackingService.ensurePermission();
    if (!ok) {
      setState(() => _status = 'المطلوب إذن الموقع');
      return;
    }
    final stream = TrackingService.startSending(_busId);
    if (stream == null) return;
    _sub = stream.listen((pos) {
      if (!mounted) return;
      setState(() {
        _sending = true;
        _status = 'يرسل الموقع...';
        _lastPos = LatLng(pos.latitude, pos.longitude);
      });
    });
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
    setState(() {
      _sending = false;
      _status = 'متوقف';
    });
  }

  Future<void> _changeStatus(BusStatus st) async {
    await StatusService.setStatus(_busId, st);
    setState(() {});
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('تم تحديث الحالة: ${st.label}'),
            duration: const Duration(seconds: 2)),
      );
    }
  }

  Future<void> _editBus() async {
    final bus = _selectedBus;
    if (bus == null) return;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => BusEditScreen(bus: bus)),
    );
    if (changed == true) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final supabaseOn = TrackingService.supabaseEnabled;
    final bus = _selectedBus;
    final currentStatus = StatusService.statusOf(_busId);
    final route = bus != null ? routeById(bus.routeId) : null;

    return Scaffold(
      appBar: AppBar(title: const Text('وضع السائق'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: supabaseOn ? Colors.green.shade50 : Colors.orange.shade50,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    supabaseOn ? Icons.cloud_done : Icons.cloud_off,
                    color: supabaseOn ? Colors.green : Colors.orange,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      supabaseOn
                          ? 'Supabase مفعّل — التتبع الحقيقي جاهز'
                          : 'وضع تجريبي — بدّل URL و AnonKey لتفعيل التتبع',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text('اختر الحافلة',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            value: _busId,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.directions_bus),
            ),
            items: localBuses.map((raw) {
              final b = BusEditService.effective(raw);
              return DropdownMenuItem(
                value: b.id,
                child: Text(
                  'خط ${b.routeNumber} — ${b.driver} — ${b.plate}',
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: _sending ? null : (v) => setState(() => _busId = v!),
          ),
          if (bus != null) ...[
            const SizedBox(height: 16),
            Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('معلومات الحافلة',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1976D2))),
                        ),
                        TextButton.icon(
                          onPressed: _editBus,
                          icon: const Icon(Icons.edit, size: 18),
                          label: const Text('تحرير'),
                        ),
                      ],
                    ),
                    const Divider(),
                    _row('رقم الخط', bus.routeNumber),
                    _row('السائق', bus.driver),
                    _row('المالك', bus.owner),
                    _row('اللوحة', bus.plate),
                    _row('الترخيص', bus.license),
                    if (bus.ownerPhone.isNotEmpty)
                      _row('هاتف المالك', bus.ownerPhone),
                    if (bus.busPhone.isNotEmpty)
                      _row('هاتف الحافلة', bus.busPhone),
                    if (route != null) _row('اسم الخط', route.name),
                    _row('الحالة', currentStatus.label),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('تغيير حالة الحافلة',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1976D2))),
                    const Divider(),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: BusStatus.values.map((st) {
                        final selected = st == currentStatus;
                        final c = Color(st.colorValue);
                        return ChoiceChip(
                          label: Text(st.label),
                          selected: selected,
                          selectedColor: c.withOpacity(0.25),
                          avatar: Icon(Icons.circle, size: 12, color: c),
                          onSelected: (_) => _changeStatus(st),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: Column(
              children: [
                Icon(_sending ? Icons.gps_fixed : Icons.gps_not_fixed,
                    size: 64,
                    color: _sending ? Colors.green : Colors.grey),
                const SizedBox(height: 12),
                Text(_status,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                if (_lastPos != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${_lastPos!.latitude.toStringAsFixed(5)}, '
                      '${_lastPos!.longitude.toStringAsFixed(5)}',
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: (_sending || !currentStatus.isActive) ? null : _start,
            icon: const Icon(Icons.play_arrow),
            label: Text(currentStatus.isActive
                ? 'بدء مشاركة الموقع'
                : 'الحالة لا تسمح بالمشاركة'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.all(16),
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _sending ? _stop : null,
            icon: const Icon(Icons.stop),
            label: const Text('إيقاف'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.all(16),
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 110,
              child: Text(label,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black54,
                      fontSize: 13)),
            ),
            Expanded(
                child: Text(value,
                    style: const TextStyle(fontSize: 13))),
          ],
        ),
      );
}

class BusEditScreen extends StatefulWidget {
  final Bus bus;
  const BusEditScreen({super.key, required this.bus});

  @override
  State<BusEditScreen> createState() => _BusEditScreenState();
}

class _BusEditScreenState extends State<BusEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _routeNumber;
  late TextEditingController _plate;
  late TextEditingController _license;
  late TextEditingController _driver;
  late TextEditingController _owner;
  late TextEditingController _ownerPhone;
  late TextEditingController _busPhone;

  @override
  void initState() {
    super.initState();
    final b = BusEditService.effective(widget.bus);
    _routeNumber = TextEditingController(text: b.routeNumber);
    _plate = TextEditingController(text: b.plate);
    _license = TextEditingController(text: b.license);
    _driver = TextEditingController(text: b.driver);
    _owner = TextEditingController(text: b.owner);
    _ownerPhone = TextEditingController(text: b.ownerPhone);
    _busPhone = TextEditingController(text: b.busPhone);
  }

  @override
  void dispose() {
    _routeNumber.dispose();
    _plate.dispose();
    _license.dispose();
    _driver.dispose();
    _owner.dispose();
    _ownerPhone.dispose();
    _busPhone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final updated = widget.bus.copyWith(
      routeNumber: _routeNumber.text.trim(),
      plate: _plate.text.trim(),
      license: _license.text.trim(),
      driver: _driver.text.trim(),
      owner: _owner.text.trim(),
      ownerPhone: _ownerPhone.text.trim(),
      busPhone: _busPhone.text.trim(),
    );
    await BusEditService.save(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ التعديلات ✅')),
    );
    Navigator.pop(context, true);
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استرجاع البيانات الأصلية؟'),
        content: const Text(
            'سيتم حذف كل التعديلات المحفوظة لهذه الحافلة.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('استرجاع')),
        ],
      ),
    );
    if (ok != true) return;
    await BusEditService.reset(widget.bus.id);
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final hasEdit = BusEditService.hasEdit(widget.bus.id);
    return Scaffold(
      appBar: AppBar(
        title: const Text('تحرير معلومات الحافلة'),
        centerTitle: true,
        actions: [
          if (hasEdit)
            IconButton(
              tooltip: 'استرجاع الأصلي',
              icon: const Icon(Icons.restore),
              onPressed: _reset,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _header('معلومات الخط'),
            _field(_routeNumber, 'رقم الخط', '01', Icons.tag, true),
            const SizedBox(height: 16),
            _header('التعريف القانوني'),
            _field(_plate, 'رقم اللوحة', '001-ج-32',
                Icons.confirmation_number_outlined, true),
            const SizedBox(height: 12),
            _field(_license, 'رقم الترخيص', 'LIC-32-0001',
                Icons.verified_outlined, true),
            const SizedBox(height: 16),
            _header('الأشخاص'),
            _field(_driver, 'اسم السائق', 'محمد بن عمر',
                Icons.person_outline, true),
            const SizedBox(height: 12),
            _field(_owner, 'اسم المالك', 'الحاج أحمد بوزيان',
                Icons.person, true),
            const SizedBox(height: 16),
            _header('أرقام الهاتف'),
            _field(_ownerPhone, 'هاتف المالك', '0660 00 00 01',
                Icons.phone_android, false,
                keyboard: TextInputType.phone),
            const SizedBox(height: 12),
            _field(_busPhone, 'هاتف الحافلة (خط ساخن)', '029 00 00 01',
                Icons.phone_in_talk_outlined, false,
                keyboard: TextInputType.phone,
                helper: 'رقم يتصل به المستخدمون للاستفسار'),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('حفظ التعديلات'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.all(16),
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(text,
            style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Color(0xFF1976D2),
                fontSize: 14)),
      );

  Widget _field(
    TextEditingController c,
    String label,
    String hint,
    IconData icon,
    bool required, {
    String? helper,
    TextInputType? keyboard,
  }) =>
      TextFormField(
        controller: c,
        keyboardType: keyboard,
        validator: required
            ? (v) => (v == null || v.trim().isEmpty) ? 'مطلوب' : null
            : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          helperText: helper,
          prefixIcon: Icon(icon),
          border: const OutlineInputBorder(),
        ),
      );
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('عن البلدية'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _InfoCard(
            title: 'بلدية متليلي الشعانبة',
            rows: [
              ('الولاية', 'غرداية'),
              ('الموقع', 'غرب الولاية، 45 كلم جنوب غرداية'),
              ('المساحة', '7300 كلم²'),
              ('الإحداثيات', '32.2730° N, 3.6280° E'),
              ('الارتفاع', '500 م عن سطح البحر'),
              ('المناخ', 'صحراوي جاف'),
            ],
          ),
          const SizedBox(height: 12),
          const _InfoCard(
            title: 'الطرق الرئيسية',
            rows: [
              ('RN107', 'المحور الرئيسي شمال–جنوب'),
              ('RW106', 'يربط نحو بريزينة'),
              ('RN1', 'يربط الولاية بالعاصمة'),
            ],
          ),
          const SizedBox(height: 12),
          const _InfoCard(
            title: 'الأحياء الكبرى',
            rows: [
              ('تيمكرت (20 نوفمبر)', 'أكبر حي، جنوب المركز'),
              ('البطحة', 'قصر متليلي العتيق'),
              ('السواحج', 'شمال التجمع'),
              ('القدس', 'غرب تيمكرت'),
              ('الدخلة', 'شرق تيمكرت'),
              ('أولاد العيد', 'جنوب تيمكرت'),
            ],
          ),
          const SizedBox(height: 12),
          _InfoCard(
            title: 'الحافلات والسائقون',
            rows: localBuses.map((raw) {
              final b = BusEditService.effective(raw);
              final st = StatusService.statusOf(b.id).label;
              return (
                'خط ${b.routeNumber} — ${b.driver}',
                'لوحة: ${b.plate}\n'
                    'ترخيص: ${b.license}\n'
                    'المالك: ${b.owner}'
                    '${b.busPhone.isNotEmpty ? "\n☎ ${b.busPhone}" : ""}'
                    ' — $st'
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          const _InfoCard(
            title: 'عن التطبيق',
            rows: [
              ('الإصدار', '1.0.0'),
              ('الميزات', 'خطوط + تتبع + حالات + تحرير'),
              ('الخرائط', 'OpenStreetMap (مجاني)'),
              ('الباكند', 'Supabase (اختياري)'),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final List<(String, String)> rows;
  const _InfoCard({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1976D2))),
            const Divider(),
            ...rows.map((r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(r.$1,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.black54,
                                fontSize: 12)),
                      ),
                      Expanded(
                          child: Text(r.$2,
                              style: const TextStyle(fontSize: 12))),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }
}
