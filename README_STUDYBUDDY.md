# StudyBuddy AI

Flutter study companion with Firebase email authentication, Firestore chat history, Cloudinary question-image upload, voice input, text-to-speech, English/Urdu UI preference, and a protected Gemini backend.

## 1. Flutter dependencies

From the project root:

```powershell
flutter pub get
```

## 2. Firebase setup

Your Android Firebase config should be at `android/app/google-services.json`. Install FlutterFire CLI and configure Android:

```powershell
dart pub global activate flutterfire_cli
flutterfire configure --project=studybuddy-ai-861ed --platforms=android
```

If the CLI asks to overwrite Android configuration, allow it. Enable **Authentication > Email/Password** and create a **Cloud Firestore** database in Firebase Console.

For Android internet and microphone permissions, add these inside `android/app/src/main/AndroidManifest.xml`, directly under the `<manifest>` tag:

```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.RECORD_AUDIO" />
```

## 3. Cloudinary

The app is configured with cloud name `gofpnxj9` and unsigned preset `studybuddy_uploads`. In Cloudinary, restrict the unsigned preset to image uploads and consider limiting file size and allowed formats. Unsigned presets are public; do not use them for sensitive/private documents.

## 4. Deploy the Gemini backend

Create a Firebase service account in Firebase Console / Google Cloud IAM and store its full JSON as an environment variable named `FIREBASE_SERVICE_ACCOUNT` on your backend host. Set `GEMINI_API_KEY` as a secret environment variable on that host. Never put either secret in Flutter code or commit them to Git.

In `backend/`:

```powershell
npm.cmd install
npm.cmd start
```

For a hosted deployment (Render, Railway, or Cloud Run), use `backend` as the root directory and `npm start` as the start command. Set environment variables:

- `GEMINI_API_KEY` = your Gemini key (secret)
- `FIREBASE_SERVICE_ACCOUNT` = service-account JSON string (secret)
- `DAILY_FREE_CREDITS` = `15` (optional)
- `GEMINI_MODEL` = `gemini-2.5-flash` (optional)

The backend verifies Firebase ID tokens and enforces the daily free credit count transactionally in Firestore. Premium entitlements are not enabled in this starter; do not advertise paid access until RevenueCat receipt verification and server-side entitlement checks are implemented.

## 5. Run the app

Replace the URL with your deployed HTTPS backend URL:

```powershell
flutter run --dart-define=STUDYBUDDY_BACKEND_URL=https://YOUR-BACKEND-URL
```

## Current scope and honest limitations

- Implemented in this starter: email sign-up/sign-in, Firestore chat persistence, Cloudinary image upload, Gemini tutor requests through a protected backend, daily free-credit enforcement, voice dictation, answer read-aloud, theme toggle, and language preference.
- Flashcards and quiz screens currently provide prompts to generate those study materials in the AI chat; persistent card decks, quiz scoring, and spaced-repetition scheduling still need implementation.
- Language preference is stored and sent to the tutor; most static UI labels are currently English.
- RevenueCat subscriptions, Firebase App Check, image compression, streaming responses, offline review, parent/teacher reports, production Firestore rules, and Play Store release hardening are not included yet.
- Test on a physical Android device. Speech recognition and TTS availability depends on Android speech services and device permissions.

## Firestore rules

Do not deploy permissive test rules. Use owner-only rules for `users/{uid}` and nested `chats` / `usage` documents, and ensure clients cannot write to `usage` (only the Admin SDK backend should). Review rules against your final schema before production.
