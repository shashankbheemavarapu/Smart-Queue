# SmartQueue

A Flutter multi-platform smart queue management application powered by **Firebase** (Auth, Cloud Firestore, Messaging, Storage) and OpenStreetMap (`flutter_map`).

## Project Structure

```text
smart_queue/
├── android/                # Android platform configuration
├── ios/                    # iOS platform configuration
├── web/                    # Web platform configuration
├── windows/                # Windows desktop configuration
├── macos/                  # macOS desktop configuration
├── linux/                  # Linux desktop configuration
├── assets/
│   └── images/             # App image assets (e.g., tirumala.png)
├── lib/
│   ├── main.dart           # App entry point & ThemeProvider setup
│   ├── config/             # App/API configuration (pending full Firebase migration)
│   ├── firebase/           # Firebase initialization & FlutterFire options
│   ├── models/             # Data models (appointments, hospitals, temples, queues, places)
│   ├── repositories/       # Cloud Firestore data repositories
│   ├── screens/
│   │   ├── auth/           # Splash, Onboarding, Login
│   │   ├── dashboard/      # Home, Dashboard view, Analytics, Profile
│   │   ├── search/         # Global search results
│   │   ├── services/       # Hospitals, Temples, Dining, Nearby services & booking
│   │   ├── status/         # Queue confirmation
│   │   └── tracking/       # Live queue tracking & AI crowd predictor
│   ├── services/           # Business/API services (Firebase & transition HTTP services)
│   ├── theme/              # App colors, themes, and ThemeProvider
│   └── widgets/            # Reusable UI components & QueueBot assistant
├── test/                   # Widget and unit tests
└── pubspec.yaml            # Flutter & Firebase dependencies
```

## Getting Started

1. Configure Firebase using FlutterFire (`flutterfire configure`) to replace the placeholder values in `lib/firebase/firebase_options.dart`.
2. Install dependencies:
   ```sh
   flutter pub get
   ```
3. Run the app:
   ```sh
   flutter run
   ```
