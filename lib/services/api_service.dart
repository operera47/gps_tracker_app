import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/config.dart';

class APIService {
  static final APIService _instance = APIService._internal();

  factory APIService() {
    return _instance;
  }

  APIService._internal();

  final String baseUrl = Config.apiBaseUrl;
  final String apiKey = Config.apiKey;

  Future<Map<String, dynamic>> getActivityTypes() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/activity-types'),
        headers: {'x-api-key': apiKey, 'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {'success': false, 'error': 'Error: ${response.statusCode}'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Exception: $e'};
    }
  }

  Future<Map<String, dynamic>> saveRoute({
    required String name,
    required List<dynamic> geometry,
    required double distanceM,
    required String date,
    String? activityTypeId,
  }) async {
    try {
      final payload = {
        'name': name,
        'geometry': geometry,
        'distance_m': distanceM,
        'date': date,
        if (activityTypeId != null) 'activity_type_id': activityTypeId,
      };

      final response = await http.post(
        Uri.parse('$baseUrl/routes'),
        headers: {'x-api-key': apiKey, 'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {
          'success': false,
          'error': 'Error: ${response.statusCode} - ${response.body}',
        };
      }
    } catch (e) {
      return {'success': false, 'error': 'Exception: $e'};
    }
  }

  Future<Map<String, dynamic>> getRoutes() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/routes'),
        headers: {'x-api-key': apiKey, 'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {'success': false, 'error': 'Error: ${response.statusCode}'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Exception: $e'};
    }
  }

  Future<Map<String, dynamic>> getRouteById(String id) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/routes/$id'),
        headers: {'x-api-key': apiKey, 'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        return {'success': true, 'data': jsonDecode(response.body)};
      } else {
        return {'success': false, 'error': 'Error: ${response.statusCode}'};
      }
    } catch (e) {
      return {'success': false, 'error': 'Exception: $e'};
    }
  }
}
