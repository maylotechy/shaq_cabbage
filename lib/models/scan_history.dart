import 'dart:convert';

class ScanHistory {
  final String id;
  final String imagePath;
  final String disease;
  final double confidence;
  final String treatment;
  final DateTime date;

  ScanHistory({
    required this.id,
    required this.imagePath,
    required this.disease,
    required this.confidence,
    required this.treatment,
    required this.date,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'imagePath': imagePath,
      'disease': disease,
      'confidence': confidence,
      'treatment': treatment,
      'date': date.toIso8601String(),
    };
  }

  factory ScanHistory.fromMap(Map<String, dynamic> map) {
    return ScanHistory(
      id: map['id'],
      imagePath: map['imagePath'],
      disease: map['disease'],
      confidence: map['confidence'],
      treatment: map['treatment'],
      date: DateTime.parse(map['date']),
    );
  }

  String toJson() => json.encode(toMap());

  factory ScanHistory.fromJson(String source) => ScanHistory.fromMap(json.decode(source));
}
