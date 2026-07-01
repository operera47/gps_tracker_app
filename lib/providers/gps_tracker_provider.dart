import 'dart:async';
import 'package:intl/intl.dart';
import 'package:geocoding/geocoding.dart';
import 'package:riverpod/legacy.dart';
import '../services/gps_service.dart';
import '../services/api_service.dart';

// ============ STATE ============
class GPSTrackerState {
  final String currentLocation;
  final String routeName;
  final bool isRecording;
  final bool isPaused;
  final int pointCount;
  final double distance;
  final List<ActivityType> activityTypes;
  final ActivityType? selectedActivity;
  final String? error;

  GPSTrackerState({
    this.currentLocation = "Inicializando GPS...",
    this.routeName = "",
    this.isRecording = false,
    this.isPaused = false,
    this.pointCount = 0,
    this.distance = 0.0,
    this.activityTypes = const [],
    this.selectedActivity,
    this.error,
  });

  GPSTrackerState copyWith({
    String? currentLocation,
    String? routeName,
    bool? isRecording,
    bool? isPaused,
    int? pointCount,
    double? distance,
    List<ActivityType>? activityTypes,
    ActivityType? selectedActivity,
    String? error,
  }) {
    return GPSTrackerState(
      currentLocation: currentLocation ?? this.currentLocation,
      routeName: routeName ?? this.routeName,
      isRecording: isRecording ?? this.isRecording,
      isPaused: isPaused ?? this.isPaused,
      pointCount: pointCount ?? this.pointCount,
      distance: distance ?? this.distance,
      activityTypes: activityTypes ?? this.activityTypes,
      selectedActivity: selectedActivity ?? this.selectedActivity,
      error: error,
    );
  }
}

// ============ NOTIFIER ============
class GPSTrackerNotifier extends StateNotifier<GPSTrackerState> {
  final gpsService = GPSService();
  final apiService = APIService();
  Timer? trackingTimer;

  GPSTrackerNotifier() : super(GPSTrackerState());

  // ✅ Inicializar
  Future<void> initialize() async {
    await loadActivityTypes();
    await Future.delayed(const Duration(seconds: 2));
    await getInitialLocation();
  }

  // ✅ Cargar tipos de actividad
  Future<void> loadActivityTypes() async {
    try {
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

        state = state.copyWith(
          activityTypes: data,
          selectedActivity: data.isNotEmpty ? data.first : null,
          error: null,
        );
      } else {
        state = state.copyWith(error: 'Error: ${result['error']}');
      }
    } catch (e) {
      state = state.copyWith(error: 'Excepción: $e');
    }
  }

  // ✅ Obtener ubicación inicial
  Future<void> getInitialLocation() async {
    try {
      await gpsService.capturePoint();

      if (gpsService.points.isEmpty) {
        state = state.copyWith(currentLocation: "Buscando señal GPS...");
        return;
      }

      final p = gpsService.points.last;
      final location =
          "${p.lat.toStringAsFixed(5)}, ${p.lon.toStringAsFixed(5)}";
      state = state.copyWith(currentLocation: location);

      await _resolveAddress(p.lat, p.lon);
    } catch (e) {
      state = state.copyWith(currentLocation: "Error GPS");
    }
  }

  // ✅ Resolver dirección
  Future<void> _resolveAddress(double lat, double lon) async {
    try {
      final placemarks = await placemarkFromCoordinates(lat, lon);

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        final location =
            place.locality ?? place.administrativeArea ?? state.currentLocation;
        state = state.copyWith(currentLocation: location);
      }
    } catch (e) {
      // Silencio
    }
  }

  // ✅ Iniciar ruta
  void startRoute() {
    gpsService.capturePoint();
    final routeName =
        "${state.currentLocation} - ${DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now())}";
    state = state.copyWith(routeName: routeName);
  }

  // ✅ Comenzar grabación
  void beginRecording(ActivityType activity) {
    gpsService.startRecording();
    state = state.copyWith(
      selectedActivity: activity,
      isRecording: true,
      isPaused: false,
    );
    _startTrackingLoop();
  }

  // ✅ Loop de captura GPS
  void _startTrackingLoop() {
    trackingTimer?.cancel();

    trackingTimer = Timer.periodic(const Duration(seconds: 6), (_) async {
      if (!state.isPaused && state.isRecording) {
        await gpsService.capturePoint();

        final last = gpsService.points.isNotEmpty
            ? gpsService.points.last
            : null;
        final lastPointText = last != null
            ? " | Último: ${last.lat.toStringAsFixed(5)}, ${last.lon.toStringAsFixed(5)}"
            : "";

        final distance = gpsService.calculateDistance() / 1000;
        final location =
            "Puntos: ${gpsService.pointCount} | ${distance.toStringAsFixed(2)} km$lastPointText";

        state = state.copyWith(
          currentLocation: location,
          pointCount: gpsService.pointCount,
          distance: distance,
        );
      }
    });
  }

  // ✅ Pausar/Reanudar
  void togglePause() {
    state.isPaused ? gpsService.resumeRecording() : gpsService.pauseRecording();
    state = state.copyWith(isPaused: !state.isPaused);
  }

  // ✅ Parar grabación
  Future<bool> stopRecording() async {
    trackingTimer?.cancel();
    gpsService.stopRecording();

    if (gpsService.pointCount < 2) {
      state = state.copyWith(
        error: "Necesitas al menos 2 puntos",
        isRecording: false,
      );
      gpsService.reset();
      return false;
    }

    state = state.copyWith(isRecording: false);
    return await _saveRoute();
  }

  // ✅ Guardar ruta
  Future<bool> _saveRoute() async {
    try {
      final distance = gpsService.calculateDistance();
      final geometry = gpsService.points.map((p) => p.toMap()).toList();
      final date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      final result = await apiService.saveRoute(
        name: state.routeName,
        geometry: geometry,
        distanceM: distance,
        date: date,
        activityTypeId: state.selectedActivity?.id,
      );

      if (result['success']) {
        gpsService.reset();
        await getInitialLocation();
        state = state.copyWith(
          error: null,
          routeName: "",
          pointCount: 0,
          distance: 0.0,
        );
        return true;
      } else {
        state = state.copyWith(error: "Error: ${result['error']}");
        return false;
      }
    } catch (e) {
      state = state.copyWith(error: "Excepción: $e");
      return false;
    }
  }

  // ✅ Guardar al cerrar app
  Future<void> saveOnAppClose() async {
    if (state.isRecording && gpsService.pointCount >= 2) {
      await _saveRoute();
    }
  }

  // ✅ Cambiar actividad
  void setSelectedActivity(ActivityType activity) {
    state = state.copyWith(selectedActivity: activity);
  }

  // ✅ Limpiar
  @override
  void dispose() {
    trackingTimer?.cancel();
    super.dispose();
  }
}

// ============ PROVIDER ============
final gpsTrackerProvider =
    StateNotifierProvider<GPSTrackerNotifier, GPSTrackerState>((ref) {
      return GPSTrackerNotifier();
    });

// ============ MODEL ============
class ActivityType {
  final String id;
  final String name;

  ActivityType({required this.id, required this.name});

  factory ActivityType.fromMap(Map<String, dynamic> map) {
    return ActivityType(id: map['id'], name: map['name']);
  }
}
