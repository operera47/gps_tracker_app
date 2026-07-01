import 'dart:async';
import 'package:intl/intl.dart';
import 'package:geocoding/geocoding.dart';
import '../services/gps_service.dart';
import '../services/api_service.dart';

class GPSTrackerController {
  final gpsService = GPSService();
  final apiService = APIService();

  Timer? trackingTimer;

  // Getters
  String get currentLocation => _currentLocation;
  String get routeName => _routeName;
  bool get isRecording => _isRecording;
  bool get isPaused => _isPaused;
  int get pointCount => gpsService.pointCount;
  List<ActivityType> get activityTypes => _activityTypes;
  ActivityType? get selectedActivity => _selectedActivity;

  // Private
  String _currentLocation = "Inicializando GPS...";
  String _routeName = "";
  bool _isRecording = false;
  bool _isPaused = false;
  List<ActivityType> _activityTypes = [];
  ActivityType? _selectedActivity;

  // Callbacks
  final Function(String)? onLocationChanged;
  final Function(bool, bool)? onRecordingStateChanged;
  final Function()? onActivityTypesLoaded;
  final Function(String)? onError;

  GPSTrackerController({
    this.onLocationChanged,
    this.onRecordingStateChanged,
    this.onActivityTypesLoaded,
    this.onError,
  });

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

        _activityTypes = data;
        _selectedActivity = data.isNotEmpty ? data.first : null;
        onActivityTypesLoaded?.call();
      } else {
        onError?.call('Error cargando tipos: ${result['error']}');
      }
    } catch (e) {
      onError?.call('Excepción: $e');
    }
  }

  // ✅ Obtener ubicación inicial
  Future<void> getInitialLocation() async {
    try {
      await gpsService.capturePoint();

      if (gpsService.points.isEmpty) {
        _currentLocation = "Buscando señal GPS...";
        onLocationChanged?.call(_currentLocation);
        return;
      }

      final p = gpsService.points.last;
      _currentLocation =
          "${p.lat.toStringAsFixed(5)}, ${p.lon.toStringAsFixed(5)}";
      onLocationChanged?.call(_currentLocation);

      await _resolveAddress(p.lat, p.lon);
    } catch (e) {
      _currentLocation = "Error GPS";
      onLocationChanged?.call(_currentLocation);
    }
  }

  // ✅ Resolver dirección
  Future<void> _resolveAddress(double lat, double lon) async {
    try {
      final placemarks = await placemarkFromCoordinates(lat, lon);

      if (placemarks.isNotEmpty) {
        final place = placemarks.first;
        _currentLocation =
            place.locality ?? place.administrativeArea ?? _currentLocation;
        onLocationChanged?.call(_currentLocation);
      }
    } catch (e) {
      // Silencio, mantener coordenadas
    }
  }

  // ✅ Iniciar ruta
  void startRoute() {
    gpsService.capturePoint();
    _routeName =
        "$_currentLocation - ${DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now())}";
  }

  // ✅ Comenzar grabación
  void beginRecording(ActivityType activity) {
    gpsService.startRecording();
    _selectedActivity = activity;
    _isRecording = true;
    _isPaused = false;
    onRecordingStateChanged?.call(_isRecording, _isPaused);
    _startTrackingLoop();
  }

  // ✅ Loop de captura GPS
  void _startTrackingLoop() {
    trackingTimer?.cancel();

    trackingTimer = Timer.periodic(const Duration(seconds: 6), (_) async {
      if (!_isPaused && _isRecording) {
        await gpsService.capturePoint();

        final last = gpsService.points.isNotEmpty
            ? gpsService.points.last
            : null;
        final lastPointText = last != null
            ? " | Último: ${last.lat.toStringAsFixed(5)}, ${last.lon.toStringAsFixed(5)}"
            : "";

        final distance = gpsService.calculateDistance() / 1000;
        _currentLocation =
            "Puntos: ${gpsService.pointCount} | ${distance.toStringAsFixed(2)} km$lastPointText";
        onLocationChanged?.call(_currentLocation);
      }
    });
  }

  // ✅ Pausar/Reanudar
  void togglePause() {
    _isPaused ? gpsService.resumeRecording() : gpsService.pauseRecording();
    _isPaused = !_isPaused;
    onRecordingStateChanged?.call(_isRecording, _isPaused);
  }

  // ✅ Parar grabación
  Future<bool> stopRecording() async {
    trackingTimer?.cancel();
    gpsService.stopRecording();

    if (gpsService.pointCount < 2) {
      onError?.call("Necesitas al menos 2 puntos");
      _isRecording = false;
      gpsService.reset();
      return false;
    }

    _isRecording = false;
    onRecordingStateChanged?.call(_isRecording, _isPaused);

    return await _saveRoute();
  }

  // ✅ Guardar ruta
  Future<bool> _saveRoute() async {
    try {
      final distance = gpsService.calculateDistance();
      final geometry = gpsService.points.map((p) => p.toMap()).toList();
      final date = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

      final result = await apiService.saveRoute(
        name: _routeName,
        geometry: geometry,
        distanceM: distance,
        date: date,
        activityTypeId: _selectedActivity?.id,
      );

      if (result['success']) {
        gpsService.reset();
        await getInitialLocation();
        return true;
      } else {
        onError?.call("Error: ${result['error']}");
        return false;
      }
    } catch (e) {
      onError?.call("Excepción: $e");
      return false;
    }
  }

  // ✅ Guardar al cerrar app
  Future<void> saveOnAppClose() async {
    if (_isRecording && gpsService.pointCount >= 2) {
      await _saveRoute();
    }
  }

  // ✅ Limpiar
  void dispose() {
    trackingTimer?.cancel();
  }

  // ✅ Cambiar actividad
  void setSelectedActivity(ActivityType activity) {
    _selectedActivity = activity;
  }
}

// ✅ Model
class ActivityType {
  final String id;
  final String name;

  ActivityType({required this.id, required this.name});

  factory ActivityType.fromMap(Map<String, dynamic> map) {
    return ActivityType(id: map['id'], name: map['name']);
  }
}
