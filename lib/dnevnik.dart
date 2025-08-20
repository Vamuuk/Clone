import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'models/voice_note.dart';
import 'services/audio_service.dart';

class TodayScreen extends StatefulWidget {
  @override
  _TodayScreenState createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> with TickerProviderStateMixin {
  TextEditingController _controller = TextEditingController();
  String _todayKey = '';
  String _mood = '😊';
  List<String> _tags = [];
  int _wordCount = 0;
  bool _isEditing = false;
  
  // Голосовые заметки
  List<VoiceNote> _voiceNotes = [];
  final AudioService _audioService = AudioService();
  
  // Анимация
  late AnimationController _pulseController;
  
  // Подписки на стримы
  StreamSubscription? _recordingSubscription;
  StreamSubscription? _playingSubscription;
  StreamSubscription? _playingIdSubscription;

  final List<String> _moodsList = ['😊', '😢', '😴', '🤔', '😡', '🥳', '😰', '😌', '🥰', '😎'];
  final List<String> _availableTags = [
    'работа', 'семья', 'здоровье', 'спорт', 'хобби', 'путешествие', 
    'друзья', 'книги', 'фильмы', 'планы', 'достижения', 'благодарность',
    'учеба', 'покупки', 'готовка', 'природа', 'музыка', 'творчество'
  ];

  @override
  void initState() {
    super.initState();
    _todayKey = DateTime.now().toString().split(' ')[0];
    _loadNote();
    _controller.addListener(_updateWordCount);
    
    _pulseController = AnimationController(
      duration: Duration(milliseconds: 1000),
      vsync: this,
    );
    
    // Подписываемся на изменения состояния аудио
    _recordingSubscription = _audioService.recordingStream.listen((isRecording) {
      if (mounted) {
        setState(() {});
        if (isRecording) {
          _pulseController.repeat();
        } else {
          _pulseController.stop();
        }
      }
    });
    
    _playingSubscription = _audioService.playingStream.listen((isPlaying) {
      if (mounted) setState(() {});
    });
    
    _playingIdSubscription = _audioService.playingIdStream.listen((playingId) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _controller.dispose();
    _recordingSubscription?.cancel();
    _playingSubscription?.cancel();
    _playingIdSubscription?.cancel();
    super.dispose();
  }

  void _updateWordCount() {
    setState(() {
      _wordCount = _controller.text.split(' ').where((word) => word.isNotEmpty).length;
    });
  }

  _loadNote() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    setState(() {
      _controller.text = prefs.getString(_todayKey) ?? '';
      _mood = prefs.getString('${_todayKey}_mood') ?? '😊';
      _tags = prefs.getStringList('${_todayKey}_tags') ?? [];
      _updateWordCount();
      _isEditing = false;
    });
    
    // Загрузка голосовых заметок
    _voiceNotes = await _audioService.loadVoiceNotes(_todayKey);
    setState(() {});
  }

  _saveNote() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_todayKey, _controller.text);
    await prefs.setString('${_todayKey}_mood', _mood);
    await prefs.setStringList('${_todayKey}_tags', _tags);
    
    // Сохранение голосовых заметок
    await _audioService.saveVoiceNotes(_todayKey, _voiceNotes);
    
    setState(() => _isEditing = false);
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.white),
            SizedBox(width: 10),
            Text('Запись сохранена!'),
          ],
        ),
        backgroundColor: Color(0xFF4CAF50),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 1),
      ),
    );
  }

  Future<void> _startRecording() async {
    final success = await _audioService.startRecording();
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(kIsWeb 
              ? 'Разрешите доступ к микрофону в браузере'
              : 'Нужно разрешение на микрофон'),
        ),
      );
    }
  }

  Future<void> _stopRecording() async {
    final voiceNote = await _audioService.stopRecording();
    if (voiceNote != null) {
      setState(() {
        _voiceNotes.add(voiceNote);
        _isEditing = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Голосовая заметка записана (${voiceNote.formattedDuration})'),
          backgroundColor: Color(0xFF4CAF50),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка записи или запись слишком короткая')),
      );
    }
  }

  Future<void> _playVoiceNote(VoiceNote note) async {
    final success = await _audioService.playVoiceNote(note);
    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ошибка воспроизведения')),
      );
    }
  }

  void _deleteVoiceNote(VoiceNote note) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF424242),
        title: Text('Удалить запись?', style: TextStyle(color: Colors.white)),
        content: Text(
          'Голосовая заметка будет удалена навсегда',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Отмена', style: TextStyle(color: Colors.grey[400])),
          ),
          ElevatedButton(
            onPressed: () async {
              await _audioService.deleteVoiceNote(note, _todayKey);
              setState(() {
                _voiceNotes.removeWhere((n) => n.id == note.id);
                _isEditing = true;
              });
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text('Удалить'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(),
              SizedBox(height: 16),
              _buildMoodTagsRow(),
              SizedBox(height: 16),
              _buildVoiceSection(),
              SizedBox(height: 16),
              _buildTagsSection(),
              SizedBox(height: 16),
              _buildNoteField(),
              SizedBox(height: 16),
              _buildBottomSection(),
              SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    DateTime now = DateTime.now();
    String dayName = _getDayName(now.weekday);
    
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF6A1B9A), Color(0xFF4A148C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Color(0xFF6A1B9A).withOpacity(0.3),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Сегодня',
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white70,
                  ),
                ),
                Text(
                  '$dayName, ${now.day}.${now.month}.${now.year}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          Text(_mood, style: TextStyle(fontSize: 32)),
        ],
      ),
    );
  }

  Widget _buildMoodTagsRow() {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: () => _showMoodDialog(),
            child: Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Color(0xFF525252),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Color(0xFF6A1B9A)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_mood, style: TextStyle(fontSize: 20)),
                  SizedBox(width: 8),
                  Text('Настроение', style: TextStyle(color: Colors.white, fontSize: 11)),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            onTap: _showTagDialog,
            child: Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Color(0xFF525252),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Color(0xFF6A1B9A)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add, color: Color(0xFF4CAF50), size: 18),
                  SizedBox(width: 8),
                  Text('Теги', style: TextStyle(color: Colors.white, fontSize: 11)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildVoiceSection() {
    return Container(
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color(0xFF424242),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Color(0xFF4CAF50), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.mic, color: Color(0xFF4CAF50), size: 18),
              SizedBox(width: 8),
              Text(
                'Голосовые заметки',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  fontSize: 14,
                ),
              ),
              Spacer(),
              Text(
                '${_voiceNotes.length}',
                style: TextStyle(color: Color(0xFF4CAF50), fontSize: 12),
              ),
            ],
          ),
          SizedBox(height: 12),
          
          // Список голосовых заметок
          if (_voiceNotes.isNotEmpty) ...[
            Container(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _voiceNotes.length,
                itemBuilder: (context, index) {
                  final note = _voiceNotes[index];
                  final isPlaying = _audioService.currentPlayingId == note.id && _audioService.isPlaying;
                  
                  return Container(
                    width: 160,
                    margin: EdgeInsets.only(right: 8),
                    padding: EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Color(0xFF525252),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isPlaying ? Color(0xFF4CAF50) : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            GestureDetector(
                              onTap: () => _playVoiceNote(note),
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: Color(0xFF4CAF50),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isPlaying ? Icons.pause : Icons.play_arrow,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),
                            Spacer(),
                            GestureDetector(
                              onTap: () => _deleteVoiceNote(note),
                              child: Icon(Icons.delete_outline, 
                                   color: Colors.red[400], size: 16),
                            ),
                          ],
                        ),
                        SizedBox(height: 8),
                        Text(
                          note.formattedDuration,
                          style: TextStyle(
                            color: Color(0xFF4CAF50),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          '${note.date.hour.toString().padLeft(2, '0')}:${note.date.minute.toString().padLeft(2, '0')}',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            SizedBox(height: 8),
          ],
          
          // Кнопка записи
          GestureDetector(
            onTap: _audioService.isRecording ? _stopRecording : _startRecording,
            child: Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _audioService.isRecording 
                    ? Colors.red.withOpacity(0.2)
                    : Color(0xFF4CAF50).withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _audioService.isRecording ? Colors.red : Color(0xFF4CAF50), 
                  width: 2,
                ),
              ),
              child: Row(
                children: [
                  if (_audioService.isRecording) ...[
                    AnimatedBuilder(
                      animation: _pulseController,
                      builder: (context, child) {
                        return Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: Colors.red.withOpacity(_pulseController.value),
                            shape: BoxShape.circle,
                          ),
                        );
                      },
                    ),
                  ] else ...[
                    Icon(Icons.mic, color: Color(0xFF4CAF50), size: 18),
                  ],
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _audioService.isRecording 
                          ? 'Запись... Нажмите для остановки'
                          : kIsWeb 
                              ? 'Нажмите для записи (разрешите микрофон)'
                              : 'Нажмите для записи',
                      style: TextStyle(
                        color: _audioService.isRecording ? Colors.red : Color(0xFF4CAF50),
                        fontWeight: FontWeight.w500,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagsSection() {
    if (_tags.isEmpty) return SizedBox();
    
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Color(0xFF525252),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Color(0xFF6A1B9A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Активности дня', style: TextStyle(fontSize: 12, color: Colors.grey[300])),
          SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: _tags.map((tag) {
              return Chip(
                label: Text(tag, style: TextStyle(color: Colors.white, fontSize: 10)),
                deleteIcon: Icon(Icons.close, size: 14, color: Colors.white70),
                onDeleted: () => setState(() => _tags.remove(tag)),
                backgroundColor: Color(0xFF4CAF50),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildNoteField() {
    return Container(
      height: 200,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _isEditing ? Color(0xFF4CAF50) : Color(0xFF6A1B9A)),
      ),
      child: TextField(
        controller: _controller,
        maxLines: null,
        expands: true,
        onChanged: (_) => setState(() => _isEditing = true),
        style: TextStyle(
          color: Colors.black,
          fontSize: 14, 
          height: 1.5,
        ),
        decoration: InputDecoration(
          hintText: 'Дополните текстом или оставьте только голосовые заметки...\n\n• Что интересного произошло?\n• Планы на завтра?',
          hintStyle: TextStyle(color: Colors.grey[600], fontSize: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: EdgeInsets.all(12),
        ),
      ),
    );
  }

  Widget _buildBottomSection() {
    return Column(
      children: [
        Row(
          children: [
            Icon(Icons.text_fields, size: 14, color: Colors.grey[400]),
            SizedBox(width: 4),
            Text('$_wordCount слов', style: TextStyle(color: Colors.grey[400], fontSize: 11)),
            SizedBox(width: 12),
            Icon(Icons.mic, size: 14, color: Colors.grey[400]),
            SizedBox(width: 4),
            Text('${_voiceNotes.length} голос.', style: TextStyle(color: Colors.grey[400], fontSize: 11)),
            Spacer(),
            if (_isEditing)
              Text('Изменения', 
                   style: TextStyle(color: Colors.orange, fontSize: 10)),
          ],
        ),
        SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _saveNote,
            icon: Icon(Icons.save, size: 18),
            label: Text('Сохранить'),
            style: ElevatedButton.styleFrom(
              padding: EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showMoodDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Color(0xFF424242),
        title: Text('Выберите настроение', style: TextStyle(color: Colors.white)),
        content: Wrap(
          children: _moodsList.map((mood) {
            return GestureDetector(
              onTap: () {
                setState(() => _mood = mood);
                Navigator.pop(context);
              },
              child: Container(
                margin: EdgeInsets.all(4),
                padding: EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _mood == mood ? Color(0xFF4CAF50).withOpacity(0.3) : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(mood, style: TextStyle(fontSize: 32)),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showTagDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Color(0xFF424242),
          title: Text('Добавить теги', style: TextStyle(color: Colors.white)),
          content: Container(
            width: double.maxFinite,
            child: Wrap(
              spacing: 8,
              children: _availableTags.where((tag) => !_tags.contains(tag)).map((tag) {
                return ActionChip(
                  label: Text(tag, style: TextStyle(color: Colors.white)),
                  backgroundColor: Color(0xFF4CAF50),
                  onPressed: () {
                    setState(() => _tags.add(tag));
                    Navigator.pop(context);
                  },
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Закрыть', style: TextStyle(color: Color(0xFF4CAF50))),
            ),
          ],
        );
      },
    );
  }

  String _getDayName(int weekday) {
    const days = ['Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье'];
    return days[weekday - 1];
  }
}