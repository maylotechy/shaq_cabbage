import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

class ApiService {
  // Replace with your server's IP if testing on a physical device (e.g., 'http://192.168.1.5:5000')
  // Android emulator uses 10.0.2.2 to access localhost
  static const String baseUrl = 'http://192.168.254.118:5000';

  Future<Map<String, dynamic>> predictDisease(File imageFile) async {
    try {
      var request = http.MultipartRequest('POST', Uri.parse('$baseUrl/predict'));
      request.files.add(await http.MultipartFile.fromPath('image', imageFile.path));

      var response = await request.send().timeout(const Duration(seconds: 30));
      var responseBody = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        return json.decode(responseBody);
      } else {
        final errorData = json.decode(responseBody);
        throw Exception(errorData['error'] ?? 'Failed to analyze image');
      }
    } catch (e) {
      throw Exception('Connection Error: $e');
    }
  }

  Future<bool> checkStatus() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/status')).timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
