import 'dart:async';
import 'dart:math';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flame/game.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'models/note_item.dart';
import 'services/database_service.dart';
import 'services/audio_helper.dart';
import 'physics/note_game.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const IDSNoteApp());
}

class IDSNoteApp extends StatelessWidget {
  const IDSNoteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'IDS Note - AntiGravity',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: Colors.black,
        colorScheme: const ColorScheme.dark(
          primary: Colors.deepPurpleAccent,
          secondary: Colors.cyanAccent,
          surface: Colors.black,
        ),
        textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme),
      ),
      home: const NoteHomeScreen(),
    );
  }
}

class NoteHomeScreen extends StatefulWidget {
  const NoteHomeScreen({super.key});

  @override
  State<NoteHomeScreen> createState() => _NoteHomeScreenState();
}

class _NoteHomeScreenState extends State<NoteHomeScreen> {
  late NoteGame _game;
  final AudioHelper _audioHelper = AudioHelper();
  final stt.SpeechToText _speech = stt.SpeechToText();
  
  bool _isListening = false;
  String _liveText = "";
  final TextEditingController _textController = TextEditingController();
  bool _showTextInput = false;

  // Shake detection
  StreamSubscription? _accelSubscription;
  static const double shakeThreshold = 15.0; // m/s^2

  @override
  void initState() {
    super.initState();
    _requestPermissions();
    _game = NoteGame(
      onNoteTap: _onNoteTap,
      onNoteDeleted: _onNoteDeleted,
    );
    _loadNotes();
    _initShakeListener();
  }

  void _initShakeListener() {
    _accelSubscription = userAccelerometerEventStream().listen((UserAccelerometerEvent event) {
      double acceleration = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);
      if (acceleration > shakeThreshold) {
        _game.arrangeNotes(); // Shake to Arrange
      }
    });
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.microphone,
      Permission.storage,
      Permission.speech,
    ].request();
  }

  Future<void> _loadNotes() async {
    final notes = await DatabaseService().getNotes();
    for (var note in notes) {
      _game.addNote(note);
    }
  }

  Future<void> _startRecording() async {
    bool available = await _speech.initialize();
    if (available) {
      setState(() => _isListening = true);
      
      // Start STT
      _speech.listen(onResult: (result) {
        setState(() => _liveText = result.recognizedWords);
      });

      // Start Audio Recording
      final dir = await getApplicationDocumentsDirectory();
      final String id = const Uuid().v4();
      final String path = '${dir.path}/note_$id.m4a';
      await _audioHelper.startRecording(path);
      
      // Track ID for saving later
      // For simplicity using a temp var not strictly safe for overlapping calls but ok here
      _currentRecordingId = id;
      _currentRecordingPath = path;
    }
  }
  
  String? _currentRecordingId;
  String? _currentRecordingPath;

  Future<void> _stopRecording() async {
    setState(() => _isListening = false);
    _speech.stop();
    await _audioHelper.stopRecording();

    if (_currentRecordingId != null && _liveText.isNotEmpty) {
      // Create Note
      final note = NoteItem(
        id: _currentRecordingId!,
        type: NoteType.audio,
        content: _liveText,
        audioPath: _currentRecordingPath,
        createdAt: DateTime.now(),
      );
      
      await DatabaseService().insertNote(note);
      _game.addNote(note);
      _liveText = "";
    }
  }

  void _addTextNote() async {
    if (_textController.text.trim().isEmpty) return;
    final note = NoteItem(
      id: const Uuid().v4(),
      type: NoteType.text,
      content: _textController.text,
      createdAt: DateTime.now(),
    );
    await DatabaseService().insertNote(note);
    _game.addNote(note);
    _textController.clear();
    setState(() => _showTextInput = false);
  }

  void _onNoteTap(NoteItem note) {
    if (note.type == NoteType.audio && note.audioPath != null) {
      _audioHelper.playAudio(note.audioPath!);
    }
    
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: "Note",
      pageBuilder: (context, _, __) {
        return Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: MediaQuery.of(context).size.width * 0.8,
              height: MediaQuery.of(context).size.height * 0.6,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.grey[900],
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.cyanAccent, width: 2),
                boxShadow: [
                   BoxShadow(color: Colors.cyanAccent.withOpacity(0.4), blurRadius: 20)
                ]
              ),
              child: Column(
                children: [
                   Row(
                     mainAxisAlignment: MainAxisAlignment.spaceBetween,
                     children: [
                       Text(note.type == NoteType.audio ? "Voice Note" : "Text Note", 
                         style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                       IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close, color: Colors.white))
                     ],
                   ),
                   const Divider(color: Colors.grey),
                   Expanded(
                     child: SingleChildScrollView(
                       child: Text(
                         note.content,
                         style: const TextStyle(color: Colors.white70, fontSize: 18),
                       ),
                     ),
                   ),
                   if (note.type == NoteType.audio)
                     Padding(
                       padding: const EdgeInsets.only(top: 20),
                       child: ElevatedButton.icon(
                         style: ElevatedButton.styleFrom(backgroundColor: Colors.cyanAccent, foregroundColor: Colors.black),
                         onPressed: () => _audioHelper.playAudio(note.audioPath!),
                         icon: const Icon(Icons.play_arrow),
                         label: const Text("Play Audio"),
                       ),
                     ),
                   const SizedBox(height: 10),
                   TextButton.icon(
                     onPressed: () {
                        _onNoteDeleted(note);
                        Navigator.pop(context);
                     },
                     icon: const Icon(Icons.delete, color: Colors.redAccent),
                     label: const Text("Delete Permanently", style: TextStyle(color: Colors.redAccent)),
                   )
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _onNoteDeleted(NoteItem note) async {
    await DatabaseService().deleteNote(note.id);
    _game.removeNote(note);
  }

  @override
  void dispose() {
    _accelSubscription?.cancel();
    _audioHelper.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // 1. Logic Physics World
          Positioned.fill(
            child: GameWidget(game: _game),
          ),
          
          // 2. Black Hole (Visual Only for now, logic needs Body contact)
          Positioned(
            bottom: -50,
            right: -50,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(color: Colors.purple.withOpacity(0.5), blurRadius: 50, spreadRadius: 10),
                ],
                color: Colors.black,
              ),
              child: const Center(child: Text("🗑️", style: TextStyle(fontSize: 30))),
            ),
          ),

          // 3. UI Controls
          SafeArea(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                       const Text("IDS Note", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                       IconButton(
                         icon: Icon(_game.isGravityOn ? Icons.public : Icons.public_off, color: Colors.cyanAccent),
                         onPressed: () {
                           setState(() {
                             _game.toggleGravity(!_game.isGravityOn);
                           });
                         },
                       )
                    ],
                  ),
                ),
                if (_isListening)
                  Container(
                    padding: const EdgeInsets.all(10),
                    color: Colors.black54,
                    child: Text("Listening: $_liveText", style: const TextStyle(color: Colors.greenAccent)),
                  ),
                const Spacer(),
                
                // Bottom Controls
                Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Text Input Toggle
                      FloatingActionButton(
                        heroTag: 'text',
                        backgroundColor: Colors.deepPurple,
                        onPressed: () {
                          setState(() => _showTextInput = !_showTextInput);
                        },
                        child: const Icon(Icons.edit),
                      ),
                      
                      // Mic Button (Long Press)
                      GestureDetector(
                        onLongPressStart: (_) => _startRecording(),
                        onLongPressEnd: (_) => _stopRecording(),
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _isListening ? Colors.redAccent : Colors.cyan,
                            boxShadow: [
                              BoxShadow(
                                color: _isListening ? Colors.red : Colors.cyanAccent,
                                blurRadius: 15,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Icon(
                            _isListening ? Icons.mic : Icons.mic_none, 
                            size: 40,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                
                // Text Input Area
                if (_showTextInput)
                  Container(
                    padding: const EdgeInsets.all(10),
                    color: Colors.black87,
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _textController,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              hintText: "Type a note...",
                              hintStyle: TextStyle(color: Colors.grey),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.send, color: Colors.cyanAccent),
                          onPressed: _addTextNote,
                        )
                      ],
                    ),
                  )
              ],
            ),
          ),
        ],
      ),
    );
  }
}
