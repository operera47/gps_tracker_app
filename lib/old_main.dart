import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:geocoding/geocoding.dart';
import 'services/gps_service.dart';
import 'services/api_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GPSService().requestPermissions();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GPS Tracker',
      theme: ThemeData(useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final gpsService = GPSService();
  final apiService = APIService();

  List<ActivityType> activityTypes = [];

  String currentLocation = "Inicializando GPS...";
  String routeName = "";
  ActivityType? selectedActivity;

  bool isRecording = false;
  bool isPaused = false;

  Timer? trackingTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadActivityTypes();
      await Future.delayed(const Duration(seconds: 2));
      _getInitialLocation();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _guardarPuntosEnAPI();
    }
  }

  Future<void> _guardarPuntosEnAPI() async {
    if (isRecording && gpsService.pointCount >= 2) {
      try {
        final distance = gpsService.calculateDistance();
        final geometry = gpsService.points.map((p) => p.toMap()).toList();
        final date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

        await apiService.saveRoute(
          name: routeName,
          geometry: geometry,
          distanceM: distance,
          date: date,
          activityTypeId: selectedActivity?.id,
        );

        gpsService.reset();
        setState(() {
          isRecording = false;
          isPaused = false;
        });
      } catch (e) {
        print('Error guardando ruta al cerrar: $e');
      }
    }
  }

  Future<void> _loadActivityTypes() async {
    final result = await apiService.getActivityTypes();

    if (result['success']) {
      final data = (result['data'] as List)
          .map((e) => ActivityType.fromMap(e))
          .toList();

      data.sort((a, b) {
        if (a.name.toLowerCase() == "asfalto") return -1;
        if (b.name.toLowerCase() == "asfalto") return 1;
        return 0;
      });

      setState(() {
        activityTypes = data;
        selectedActivity = data.isNotEmpty ? data.first : null;
      });
    }
  }

  Future<void> _getInitialLocation() async {
    try {
      await gpsService.capturePoint();

      if (gpsService.points.isEmpty) {
        setState(() => currentLocation = "Buscando señal GPS...");
        return;
      }

      final p = gpsService.points.last;

      setState(() {
        currentLocation =
            "${p.lat.toStringAsFixed(5)}, ${p.lon.toStringAsFixed(5)}";
      });

      _resolveAddress(p.lat, p.lon);
    } catch (_) {
      setState(() => currentLocation = "Error GPS");
    }
  }

  Future<void> _resolveAddress(double lat, double lon) async {
    try {
      final placemarks = await placemarkFromCoordinates(lat, lon);

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;

        setState(() {
          currentLocation =
              place.locality ?? place.administrativeArea ?? currentLocation;
        });
      }
    } catch (_) {}
  }

  void _startRoute() {
    gpsService.capturePoint();

    routeName =
        "$currentLocation - ${DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now())}";

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Nueva ruta"),
        content: SizedBox(
          height: 250,
          child: Column(
            children: [
              Text(routeName),
              const SizedBox(height: 10),
              DropdownButton<ActivityType>(
                value: selectedActivity,
                isExpanded: true,
                items: activityTypes.map((e) {
                  return DropdownMenuItem(value: e, child: Text(e.name));
                }).toList(),
                onChanged: (value) {
                  setState(() => selectedActivity = value);
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancelar"),
          ),
          ElevatedButton(
            onPressed: () {
              gpsService.startRecording();

              setState(() {
                isRecording = true;
              });

              Navigator.pop(context);

              _startTrackingLoop();
            },
            child: const Text("Empezar"),
          ),
        ],
      ),
    );
  }

  void _startTrackingLoop() {
    trackingTimer?.cancel();

    trackingTimer = Timer.periodic(const Duration(seconds: 6), (_) async {
      if (!isPaused && isRecording) {
        await gpsService.capturePoint();

        if (mounted) {
          final last = gpsService.points.isNotEmpty
              ? gpsService.points.last
              : null;

          final lastPointText = last != null
              ? " | Último: ${last.lat.toStringAsFixed(5)}, ${last.lon.toStringAsFixed(5)}"
              : "";

          setState(() {
            final distance = gpsService.calculateDistance() / 1000;
            currentLocation =
                "Puntos: ${gpsService.pointCount} | ${distance.toStringAsFixed(2)} km$lastPointText";
          });
        }
      }
    });
  }

  void _pauseResumeRoute() {
    isPaused ? gpsService.resumeRecording() : gpsService.pauseRecording();
    setState(() => isPaused = !isPaused);
  }

  void _stopRoute() async {
    trackingTimer?.cancel();
    gpsService.stopRecording();

    if (gpsService.pointCount < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Necesitas al menos 2 puntos")),
      );
      setState(() => isRecording = false);
      gpsService.reset();
      return;
    }

    setState(() {
      isRecording = false;
    });

    final distance = gpsService.calculateDistance();
    final geometry = gpsService.points.map((p) => p.toMap()).toList();
    final date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

    final result = await apiService.saveRoute(
      name: routeName,
      geometry: geometry,
      distanceM: distance,
      date: date,
      activityTypeId: selectedActivity?.id,
    );

    if (result['success']) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Ruta guardada correctamente")),
      );
      gpsService.reset();
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error: ${result['error']}")));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    trackingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("GPS Tracker")),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              currentLocation,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 20),
            if (isRecording) Text("Grabando: ${selectedActivity?.name}"),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: !isRecording ? _startRoute : null,
                  child: const Text("Grabar"),
                ),
                ElevatedButton(
                  onPressed: isRecording ? _pauseResumeRoute : null,
                  child: Text(isPaused ? "Reanudar" : "Pausar"),
                ),
                ElevatedButton(
                  onPressed: isRecording ? _stopRoute : null,
                  child: const Text("Parar"),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ActivityType {
  final String id;
  final String name;

  ActivityType({required this.id, required this.name});

  factory ActivityType.fromMap(Map<String, dynamic> map) {
    return ActivityType(id: map['id'], name: map['name']);
  }
}
