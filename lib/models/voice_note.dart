class VoiceNote {
  final String id;
  final String path;
  final DateTime date;
  final int durationMs;

  VoiceNote({
    required this.id,
    required this.path,
    required this.date,
    required this.durationMs,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'date': date.millisecondsSinceEpoch,
    'durationMs': durationMs,
  };

  factory VoiceNote.fromJson(Map<String, dynamic> json) => VoiceNote(
    id: json['id'],
    path: json['path'],
    date: DateTime.fromMillisecondsSinceEpoch(json['date']),
    durationMs: json['durationMs'],
  );

  String get formattedDuration {
    int seconds = (durationMs / 1000).round();
    int mins = seconds ~/ 60;
    int secs = seconds % 60;
    return '${mins}:${secs.toString().padLeft(2, '0')}';
  }

  String get duration => formattedDuration;
}