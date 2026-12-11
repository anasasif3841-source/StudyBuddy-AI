# StudyBuddy AI 📚🤖

**Your Smart AI-Powered Learning Companion**

StudyBuddy AI is a Flutter-based educational application designed to make learning easier, smarter, and more interactive. It helps students understand study topics, get AI-powered explanations, and organize their learning experience in one place.

## ✨ Features

- **AI Study Assistant:** Get intelligent answers and explanations to your study questions.
- **Photo-Based Learning:** Upload study images and ask AI to explain their content.
- **Chat History:** Keep track of your learning conversations.
- **Firebase Authentication:** Secure user sign-up and login.
- **Cloud Backend:** Connect to a dedicated backend powered by Cloudflare Workers.
- **Modern UI:** Clean and user-friendly interface.
- **Light & Dark Mode:** Choose a comfortable appearance.
- **Responsive Design:** Designed for different screen sizes and devices.
- **Multilingual Learning:** Support for English and Urdu learning experiences.

## 🛠️ Technologies Used

| Technology | Purpose |
|---|---|
| Flutter | Cross-platform application development |
| Dart | Application programming language |
| Firebase Authentication | User authentication |
| Cloud Firestore | Cloud database |
| Cloudflare Workers | Backend API |
| Google Gemini AI | AI-powered responses |
| Cloudinary | Image hosting |
| SharedPreferences | Local settings storage |

## 📂 Project Structure

```text
StudyBuddyAI/
│
├── android/
├── assets/
├── lib/
│   ├── screens/
│   ├── services/
│   ├── widgets/
│   └── main.dart
│
├── web/
├── pubspec.yaml
├── pubspec.lock
├── analysis_options.yaml
├── README.md
└── .gitignore
```

*Note: The folder structure may vary depending on the current implementation.*

## 🚀 Getting Started

### Prerequisites

Install the following tools:

- Flutter SDK
- Dart SDK
- Android Studio or Visual Studio Code
- Git
- A Firebase project

### 1. Clone the Repository

```bash
git clone YOUR_GITHUB_REPOSITORY_URL
```

### 2. Open the Project

```bash
cd StudyBuddyAI
```

### 3. Install Dependencies

```bash
flutter pub get
```

### 4. Configure Firebase

Connect your own Firebase project and configure Firebase for the required platforms.

Do not upload private credentials, service-account files, or API secrets to GitHub.

### 5. Run the Application

```bash
flutter run
```

### Run with Backend Configuration

```bash
flutter run -d chrome --dart-define=STUDYBUDDY_BACKEND_URL=YOUR_BACKEND_URL
```

## 🌐 Backend

StudyBuddy AI uses a dedicated backend built with Cloudflare Workers.

The backend handles AI requests and communicates with the Google Gemini API.

Backend repository and configuration should be maintained separately from the public Flutter application repository.

## 📱 Screenshots

Application screenshots will be added here.

| Light Mode | Dark Mode |
|---|
|https://github.com/anasasif3841-source/StudyBuddy-AI/blob/main/Screenshort/light.JPG 
|
https://github.com/anasasif3841-source/StudyBuddy-AI/blob/main/Screenshort/dark.JPG|

## 📦 Download APK

The Android release APK will be available in the project's GitHub Releases section.

**Download:** https://github.com/anasasif3841-source/StudyBuddy-AI/releases.

## 🎥 Demo Video

A demonstration video showing the main application features will be added here.

**Watch Demo:**https://drive.google.com/file/d/1h4NEvMcJn1lmjT_cR74EIC9y5hf2yZpf/view?usp=sharing

## 🔐 Security & Privacy

- Never commit API keys or private credentials.
- Keep backend secrets in Cloudflare environment secrets.
- Use Firebase Security Rules to protect user data.
- Do not include private service-account credentials in the public repository.

## 🎯 Project Objective

The objective of StudyBuddy AI is to provide students with an accessible and intelligent learning assistant that combines modern mobile application development with artificial intelligence.

## 👨‍💻 Developer

**muhmmad anas**

Developed using Flutter, Dart, Firebase, Cloudflare Workers, and Google Gemini AI.


---

**StudyBuddy AI — Learn Smarter, Not Harder! 🚀**
