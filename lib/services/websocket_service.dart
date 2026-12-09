import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../config/api_config.dart';

class WebSocketService {
  WebSocketChannel? _channel;
  StreamController<Map<String, dynamic>>? _controller;
  int? _currentHospitalId;

  /// Subscribe to real-time queue updates for a given hospital/service ID.
  Stream<Map<String, dynamic>> subscribeToQueue(int hospitalId) {
    if (_currentHospitalId == hospitalId && _controller != null) {
      return _controller!.stream;
    }

    _closeExisting();
    _currentHospitalId = hospitalId;
    _controller = StreamController<Map<String, dynamic>>.broadcast();

    try {
      final wsUrl = Uri.parse('${ApiConfig.wsBaseUrl}/queue/$hospitalId');
      _channel = WebSocketChannel.connect(wsUrl);

      _channel!.stream.listen(
        (data) {
          try {
            final Map<String, dynamic> jsonMap = json.decode(data.toString());
            _controller?.add(jsonMap);
          } catch (_) {}
        },
        onError: (error) {
          _controller?.addError(error);
        },
        onDone: () {
          // Connection closed
        },
      );
    } catch (e) {
      _controller?.addError(e);
    }

    return _controller!.stream;
  }

  void _closeExisting() {
    _channel?.sink.close();
    _channel = null;
    _controller?.close();
    _controller = null;
    _currentHospitalId = null;
  }

  /// Close connection and clean up resources
  void dispose() {
    _closeExisting();
  }
}
