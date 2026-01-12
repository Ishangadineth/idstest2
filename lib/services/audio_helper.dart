import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';

class AudioHelper {
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isRecording = false;

  bool get isRecording => _isRecording;

  Future<bool> hasPermission() async {
    return await _audioRecorder.hasPermission();
  }

  Future<void> startRecording(String path) async {
    try {
      if (await _audioRecorder.hasPermission()) {
        await _audioRecorder.start(const RecordConfig(), path: path);
        _isRecording = true;
      }
    } catch (e) {
      print("Error starting record: $e");
    }
  }

  Future<String?> stopRecording() async {
    try {
      final path = await _audioRecorder.stop();
      _isRecording = false;
      return path;
    } catch (e) {
      print("Error stopping record: $e");
      return null;
    }
  }

  Future<void> playAudio(String path) async {
    await _audioPlayer.play(DeviceFileSource(path));
  }

  Future<void> stopAudio() async {
    await _audioPlayer.stop();
  }
  
  void dispose() {
    _audioRecorder.dispose();
    _audioPlayer.dispose();
  }
}
