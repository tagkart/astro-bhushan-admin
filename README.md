# Astro Bhushan — Admin Flutter App

## Project structure

```
lib/
  api/           api_client.dart · auth_api.dart · chat_api.dart · calls_api.dart · settings_api.dart
  core/          app_colors.dart · app_text_styles.dart · app_theme.dart · constants.dart
                 exceptions.dart · fcm_service.dart · router.dart
  models/        admin.dart · chat.dart · message.dart · call.dart · settings.dart · call_rtc.dart
  providers/     auth_provider.dart · chat_provider.dart · message_provider.dart
                 calls_provider.dart · settings_provider.dart
  screens/       login/ · chat_list/ · chat_box/ · call_history/ · settings/ · incoming_call/
                 home_shell.dart
  widgets/       message_bubble.dart · chat_tile.dart · call_card.dart
                 online_badge.dart · incoming_call_listener.dart
  main.dart
android/
  app/build.gradle  · src/main/AndroidManifest.xml · src/main/kotlin/…/MainActivity.kt
```

---

## Setup checklist

### 1. Flutter SDK
Requires Flutter 3.19+ (Dart 3.0+). Run `flutter pub get` after cloning.

### 2. Firebase / FCM
1. Create a Firebase project at https://console.firebase.google.com
2. Add an Android app with package name `com.astrobhushan.admin`
3. Download `google-services.json` → place at `android/app/google-services.json`
4. Enable **Cloud Messaging** in Firebase console

### 3. API base URL
Edit `lib/core/constants.dart`:
```dart
// Production
static const String baseUrl = 'https://astrobhushan.com/api/admin';

// LAN testing — replace with your PC's IP
// static const String baseUrl = 'http://192.168.1.100/astrobhusan/api/admin';
```

### 4. Agora
The Agora App ID is returned dynamically from the backend (`app_id` field in
the accept-call response). No hard-coded App ID is needed in the app.

### 5. Build & run
```bash
flutter pub get
flutter run                   # debug on connected device
flutter build apk --release   # production APK
```

---

## Key behaviours

| Feature | Implementation |
|---|---|
| Auth | JWT stored in `EncryptedSharedPreferences` via `flutter_secure_storage`. Token injected by Dio interceptor into every request. 401 → clears token + redirects to Login. |
| Chat polling | `GET /chats.php` every **10 s** via `Timer.periodic` in `ChatListNotifier`. |
| Message polling | `GET /messages.php?uid=X&since=LAST_ID` every **4 s** — incremental, low data. |
| Incoming call polling | `GET /calls_rtc.php?action=incoming` every **4 s** — `IncomingCallListener` pushes ringing screen automatically. |
| FCM | `type=new_message` → silent chat refresh + local notification. `type=incoming_call` → invalidates call provider. |
| Agora | Credentials fetched from `POST /calls_rtc.php action=accept`. Engine initialised per-call, released on end. |
| File upload | `multipart/form-data` via `Dio.FormData`. Supports images (gallery/camera) and PDFs. |
| Pagination | Call history uses `page` + `limit` params, load-more on scroll. |
| Offline toggle | Optimistic UI update + API call. Rolls back on failure. |
"# astro-bhushan-admin" 
