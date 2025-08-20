import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../models/voice_note.dart';

class AudioService {
  static final AudioService _instance = AudioService._internal();
  factory AudioService() => _instance;
  AudioService._internal();

  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  
  bool _isRecording = false;
  bool _isPlaying = false;
  String _currentPlayingId = '';
  DateTime? _recordingStartTime;
  
  // Getters
  bool get isRecording => _isRecording;
  bool get isPlaying => _isPlaying;
  String get currentPlayingId => _currentPlayingId;

  // Stream controllers для уведомлений
  final StreamController<bool> _recordingController = StreamController.broadcast();
  final StreamController<bool> _playingController = StreamController.broadcast();
  final StreamController<String> _playingIdController = StreamController.broadcast();

  Stream<bool> get recordingStream => _recordingController.stream;
  Stream<bool> get playingStream => _playingController.stream;
  Stream<String> get playingIdStream => _playingIdController.stream;

  Future<bool> hasPermission() async {
    if (kIsWeb) {
      // На вебе разрешения запрашиваются автоматически при первой записи
      return true;
    }
    return await _recorder.hasPermission();
  }

  Future<bool> startRecording() async {
    try {
      if (_isRecording) return false;

      final hasPermission = await this.hasPermission();
      if (!hasPermission) {
        print('Нет разрешения на использование микрофона');
        return false;
      }

      // Генерируем путь для всех платформ
      String path = 'audio_${DateTime.now().millisecondsSinceEpoch}';
      if (!kIsWeb) {
        path = '$path.m4a'; // Добавляем расширение для мобильных
      }

      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path, // Передаем path для всех платформ
      );

      _isRecording = true;
      _recordingStartTime = DateTime.now();
      _recordingController.add(true);
      
      return true;
    } catch (e) {
      print('Ошибка начала записи: $e');
      return false;
    }
  }

  Future<VoiceNote?> stopRecording() async {
    try {
      if (!_isRecording) return null;

      final path = await _recorder.stop();
      if (path == null || path.isEmpty) return null;

      final duration = _recordingStartTime != null 
          ? DateTime.now().difference(_recordingStartTime!).inMilliseconds
          : 0;

      if (duration < 1000) {
        print('Запись слишком короткая');
        return null;
      }

      _isRecording = false;
      _recordingStartTime = null;
      _recordingController.add(false);

      final voiceNote = VoiceNote(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        path: path,
        date: DateTime.now(),
        durationMs: duration,
      );

      return voiceNote;
    } catch (e) {
      print('Ошибка остановки записи: $e');
      _isRecording = false;
      _recordingController.add(false);
      return null;
    }
  }

  Future<bool> playVoiceNote(VoiceNote note) async {
    try {
      if (_isPlaying && _currentPlayingId == note.id) {
        await stopPlaying();
        return true;
      }

      if (_isPlaying) {
        await stopPlaying();
      }

      if (kIsWeb) {
        // На вебе используем DeviceFileSource для blob URLs
        await _player.play(DeviceFileSource(note.path));
      } else {
        // На мобильных платформах используем файловую систему
        await _player.play(DeviceFileSource(note.path));
      }

      _isPlaying = true;
      _currentPlayingId = note.id;
      _playingController.add(true);
      _playingIdController.add(note.id);

      // Слушаем завершение воспроизведения
      _player.onPlayerComplete.listen((_) {
        _isPlaying = false;
        _currentPlayingId = '';
        _playingController.add(false);
        _playingIdController.add('');
      });

      return true;
    } catch (e) {
      print('Ошибка воспроизведения: $e');
      return false;
    }
  }

  Future<void> stopPlaying() async {
    try {
      await _player.stop();
      _isPlaying = false;
      _currentPlayingId = '';
      _playingController.add(false);
      _playingIdController.add('');
    } catch (e) {
      print('Ошибка остановки воспроизведения: $e');
    }
  }

  // Сохранение голосовых заметок для конкретной даты
  Future<void> saveVoiceNotes(String dateKey, List<VoiceNote> notes) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final notesJson = notes.map((note) => note.toJson()).toList();
      await prefs.setString('${dateKey}_voice', jsonEncode(notesJson));
    } catch (e) {
      print('Ошибка сохранения голосовых заметок: $e');
    }
  }

  // Загрузка голосовых заметок для конкретной даты
  Future<List<VoiceNote>> loadVoiceNotes(String dateKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final notesJson = prefs.getString('${dateKey}_voice');
      if (notesJson == null) return [];

      final List<dynamic> notesList = jsonDecode(notesJson);
      return notesList.map((json) => VoiceNote.fromJson(json)).toList();
    } catch (e) {
      print('Ошибка загрузки голосовых заметок: $e');
      return [];
    }
  }

  // Удаление голосовой заметки
  Future<void> deleteVoiceNote(VoiceNote note, String dateKey) async {
    try {
      // Загружаем текущие заметки
      final notes = await loadVoiceNotes(dateKey);
      
      // Удаляем заметку из списка
      notes.removeWhere((n) => n.id == note.id);
      
      // Сохраняем обновленный список
      await saveVoiceNotes(dateKey, notes);
      
      // На вебе файлы автоматически удаляются браузером
      // На мобильных платформах можно добавить удаление файла
    } catch (e) {
      print('Ошибка удаления голосовой заметки: $e');
    }
  }

  void dispose() {
    _recordingController.close();
    _playingController.close();
    _playingIdController.close();
    _recorder.dispose();
    _player.dispose();
  }
}