import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_pcm_sound/flutter_pcm_sound.dart';
import 'package:record/record.dart' hide IosAudioCategory;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../assistant/services/assistant_service.dart';
import 'voice_call_service.dart';

enum CallState { connecting, listening, thinking, speaking, ended, error }

/// Llamada de voz en tiempo real con Gemini Live API.
///
/// Flujo:
/// 1. El backend da un token temporal (modelo, voz e instrucciones fijos).
/// 2. La app abre un WebSocket directo a Google con ese token.
/// 3. El micrófono manda audio PCM de 16 kHz; Gemini responde audio PCM de
///    24 kHz que se reproduce en cuanto llega, más los subtítulos en texto.
///
/// Mientras la IA habla no se manda el micrófono: así no se escucha a sí
/// misma por la bocina (el teléfono no tiene que cancelar el eco).
class LiveCall extends ChangeNotifier {
  static const _wsUrl =
      'wss://generativelanguage.googleapis.com/ws/'
      'google.ai.generativelanguage.v1alpha.GenerativeService.'
      'BidiGenerateContentConstrained';
  static const _outRate = 24000; // audio que manda Gemini
  static const _inRate = 16000; // audio que espera Gemini

  final _recorder = AudioRecorder();
  WebSocketChannel? _ws;
  StreamSubscription? _wsSub;
  StreamSubscription<Uint8List>? _micSub;
  Timer? _clock;

  CallState state = CallState.connecting;
  String? error;
  bool muted = false;
  Duration elapsed = Duration.zero;

  /// Lo que se está diciendo en este turno (subtítulos en vivo).
  String userCaption = '';
  String modelCaption = '';

  /// Turnos terminados, para guardarlos en el historial al colgar.
  final List<ChatMessage> transcript = [];

  bool _ready = false;
  bool _turnClosed = false; // el último turno ya se guardó en transcript
  bool _ignoreAudio = false; // después de interrumpir, hasta el fin del turno
  DateTime _speakingUntil = DateTime(0); // cuándo termina de sonar la IA
  Future<void> _feedQueue = Future.value(); // reproduce en orden

  /// Con [interview] es una entrevista: la IA saluda y hace la primera pregunta.
  InterviewCall? _interview;

  Future<void> start(String voice, {InterviewCall? interview}) async {
    _interview = interview;
    try {
      final session = await VoiceCallService().startSession(
        voice,
        interview: interview,
      );
      await FlutterPcmSound.setLogLevel(LogLevel.error);
      await FlutterPcmSound.setup(
        sampleRate: _outRate,
        channelCount: 1,
        iosAudioCategory: IosAudioCategory.playAndRecord,
      );

      _ws = WebSocketChannel.connect(
        Uri.parse(
          '$_wsUrl?access_token=${Uri.encodeQueryComponent(session.token)}',
        ),
      );
      await _ws!.ready;
      _wsSub = _ws!.stream.listen(
        _onMessage,
        onError: (_) => _fail('Se perdió la conexión con la IA.'),
        onDone: () {
          if (state != CallState.ended) _fail('La IA terminó la llamada.');
        },
      );
      // Lo demás (voz, instrucciones, subtítulos) ya viene en el token
      _ws!.sink.add(
        jsonEncode({
          'setup': {'model': session.model},
        }),
      );

      if (!await _recorder.hasPermission()) {
        _fail('Activa el micrófono en Ajustes para llamar.');
        return;
      }
      final mic = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: _inRate,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
        ),
      );
      _micSub = mic.listen(_onMic);
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        elapsed += const Duration(seconds: 1);
        _syncSpeaking();
        notifyListeners();
      });
    } catch (e) {
      _fail(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Audio del micrófono -> Gemini (solo si la IA no está hablando).
  void _onMic(Uint8List chunk) {
    if (!_ready || muted || state == CallState.ended) return;
    if (DateTime.now().isBefore(
      _speakingUntil.add(const Duration(milliseconds: 400)),
    )) {
      return;
    }
    _ws?.sink.add(
      jsonEncode({
        'realtimeInput': {
          'audio': {
            'data': base64Encode(chunk),
            'mimeType': 'audio/pcm;rate=$_inRate',
          },
        },
      }),
    );
  }

  void _onMessage(dynamic raw) {
    // Google manda JSON en mensajes de texto o binarios
    final text = raw is String ? raw : utf8.decode(raw as List<int>);
    final msg = jsonDecode(text) as Map<String, dynamic>;

    if (msg.containsKey('setupComplete')) {
      _ready = true;
      state = CallState.listening;
      if (_interview != null) {
        // En la entrevista habla primero el entrevistador
        state = CallState.thinking;
        _ws?.sink.add(
          jsonEncode({
            'clientContent': {
              'turns': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': 'Hola, estoy listo para la entrevista.'},
                  ],
                },
              ],
              'turnComplete': true,
            },
          }),
        );
      }
      notifyListeners();
      return;
    }
    final content = msg['serverContent'] as Map<String, dynamic>?;
    if (content == null) return;

    if (content['interrupted'] == true) _stopPlayback();

    final heard = content['inputTranscription']?['text'] as String?;
    final said = content['outputTranscription']?['text'] as String?;
    final parts = content['modelTurn']?['parts'] as List?;
    // Si ya se cerró el turno anterior, lo nuevo empieza con subtítulos limpios
    if (_turnClosed &&
        ((heard?.isNotEmpty ?? false) ||
            (said?.isNotEmpty ?? false) ||
            parts != null)) {
      modelCaption = '';
      _turnClosed = false;
    }

    if (heard != null && heard.isNotEmpty) {
      userCaption += heard;
      if (state == CallState.listening) state = CallState.thinking;
    }

    for (final part in parts ?? const []) {
      final data = part['inlineData']?['data'] as String?;
      if (data == null || _ignoreAudio) continue;
      _play(base64Decode(data));
    }

    if (said != null && said.isNotEmpty) modelCaption += said;

    if (content['turnComplete'] == true) {
      if (userCaption.trim().isNotEmpty) {
        transcript.add(ChatMessage(role: 'user', text: userCaption.trim()));
      }
      if (modelCaption.trim().isNotEmpty) {
        transcript.add(
          ChatMessage(role: 'assistant', text: modelCaption.trim()),
        );
      }
      userCaption = '';
      _ignoreAudio = false;
      _turnClosed =
          true; // modelCaption se queda en pantalla hasta el siguiente
    }
    notifyListeners();
  }

  /// Reproduce un pedazo de audio y alarga el tiempo "hablando".
  void _play(Uint8List pcm) {
    final seconds = pcm.lengthInBytes / 2 / _outRate;
    final start = DateTime.now().isAfter(_speakingUntil)
        ? DateTime.now()
        : _speakingUntil;
    _speakingUntil = start.add(
      Duration(microseconds: (seconds * 1000000).round()),
    );
    state = CallState.speaking;
    final buffer = PcmArrayInt16(bytes: ByteData.sublistView(pcm));
    _feedQueue = _feedQueue.then((_) => FlutterPcmSound.feed(buffer));
  }

  /// Cuando termina de sonar la IA, se vuelve a escuchar.
  void _syncSpeaking() {
    if (state == CallState.speaking && DateTime.now().isAfter(_speakingUntil)) {
      state = CallState.listening;
    }
  }

  /// Calla a la IA en este momento (lo que falte del turno se ignora).
  Future<void> interrupt() async {
    if (state != CallState.speaking) return;
    _ignoreAudio = true;
    await _stopPlayback();
    state = CallState.listening;
    notifyListeners();
  }

  Future<void> _stopPlayback() async {
    _speakingUntil = DateTime.now();
    // release + setup vacía lo que estaba en cola para sonar
    await FlutterPcmSound.release();
    await FlutterPcmSound.setup(
      sampleRate: _outRate,
      channelCount: 1,
      iosAudioCategory: IosAudioCategory.playAndRecord,
    );
  }

  void toggleMute() {
    muted = !muted;
    notifyListeners();
  }

  /// Cuelga y libera micrófono, bocina y conexión.
  Future<void> hangUp() async {
    if (state == CallState.ended) return;
    state = CallState.ended;
    _clock?.cancel();
    await _micSub?.cancel();
    await _wsSub?.cancel();
    try {
      await _recorder.stop();
    } catch (_) {}
    await _ws?.sink.close();
    await FlutterPcmSound.release();
    // Lo que se estaba diciendo cuenta como turno
    if (userCaption.trim().isNotEmpty) {
      transcript.add(ChatMessage(role: 'user', text: userCaption.trim()));
    }
    notifyListeners();
  }

  void _fail(String message) {
    if (state == CallState.ended) return;
    error = message;
    state = CallState.error;
    notifyListeners();
  }

  @override
  void dispose() {
    hangUp();
    _recorder.dispose();
    super.dispose();
  }
}
