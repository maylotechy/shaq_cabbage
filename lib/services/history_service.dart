import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/scan_history.dart';

class HistoryService {
  static const String _key = 'scan_history';

  Future<void> saveScan(ScanHistory scan) async {
    final prefs = await SharedPreferences.getInstance();
    final String? historyJson = prefs.getString(_key);
    List<dynamic> historyList = historyJson != null ? json.decode(historyJson) : [];
    
    historyList.insert(0, scan.toMap()); // Newest first
    await prefs.setString(_key, json.encode(historyList));
  }

  Future<List<ScanHistory>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final String? historyJson = prefs.getString(_key);
    if (historyJson == null) return [];

    List<dynamic> historyList = json.decode(historyJson);
    return historyList.map((item) => ScanHistory.fromMap(item)).toList();
  }

  Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
