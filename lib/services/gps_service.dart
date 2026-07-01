import 'package:geolocator/geolocator.dart';

class GPSPoint {
  final double lat;
  final double lon;
  final double? altitude;
  final double? speed;
  final double? heading;
  final double? accuracy;
  final double? verticalAccuracy;
  final String timestamp;

  GPSPoint({
    required this.lat,
    required this.lon,
    this.altitude,
    this.speed,
    this.heading,
    this.accuracy,
    this.verticalAccuracy,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() {
    return {
      'lat': lat,
      'lon': lon,
      'altitude': altitude,
      'speed': speed,
      'heading': heading,
      'accuracy': accuracy,
      'vertical_accuracy': verticalAccuracy,
      'timestamp': timestamp,
    };
  }
}

class GPSService {
  static final GPSService _instance = GPSService._internal();

  factory GPSService() {
    return _instance;
  }

  GPSService._internal();

  bool _isRecording = false;
  List<GPSPoint> _points = [];

  Future<void> requestPermissions() async {
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      await Geolocator.requestPermission();
      await Geolocator.requestPermission();
    }
  }

  void startRecording() {
    _isRecording = true;
    _points = [];
  }

  void pauseRecording() {
    _isRecording = false;
  }

  void resumeRecording() {
    _isRecording = true;
  }

  Future<void> capturePoint() async {
    //if (!_isRecording) return;

    try {
      print('🔍 Intentando capturar GPS...');

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.bestForNavigation,
        timeLimit: const Duration(seconds: 30),
      );

      print('✅ GPS capturado: ${position.latitude}, ${position.longitude}');
      print('⚠️ Accuracy: ${position.accuracy}');

      final gpsPoint = GPSPoint(
        lat: position.latitude,
        lon: position.longitude,
        altitude: position.altitude,
        speed: position.speed,
        heading: position.heading,
        accuracy: position.accuracy,
        timestamp: DateTime.now().toIso8601String(),
      );

      points.add(gpsPoint);
    } catch (e) {
      print('❌ ERROR GPS: $e');
    }
  }

  void stopRecording() {
    _isRecording = false;
  }

  bool get isRecording => _isRecording;
  List<GPSPoint> get points => _points;
  int get pointCount => _points.length;

  double calculateDistance() {
    if (_points.length < 2) return 0;

    double totalDistance = 0;
    for (int i = 0; i < _points.length - 1; i++) {
      totalDistance += Geolocator.distanceBetween(
        _points[i].lat,
        _points[i].lon,
        _points[i + 1].lat,
        _points[i + 1].lon,
      );
    }
    return totalDistance;
  }

  void reset() {
    _points = [];
    _isRecording = false;
  }
}
