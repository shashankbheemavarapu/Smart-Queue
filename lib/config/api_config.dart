class ApiConfig {
  // Using 127.0.0.1 since we are running a local web/desktop app
  // For Android emulator, use 'http://10.0.2.2:8000'
  // For iOS simulator, use 'http://127.0.0.1:8000'
  static const String baseUrl = 'http://127.0.0.1:8000/api';
  static const String wsBaseUrl = 'ws://127.0.0.1:8000/ws';
}

