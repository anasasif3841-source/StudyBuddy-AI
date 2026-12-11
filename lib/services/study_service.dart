
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class StudyService {
  static const backendUrl = String.fromEnvironment(
    'STUDYBUDDY_BACKEND_URL',
    defaultValue: '',
  );

  static const cloudName = 'gofpnxj9';
  static const uploadPreset = 'studybuddy_uploads';

  /// Uploads an image using bytes.
  /// This works on Chrome/Web as well as Android and iOS.
  Future<String> uploadQuestionImage(XFile file) async {
    final uri = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
    );

    try {
      final bytes = await file.readAsBytes();

      if (bytes.isEmpty) {
        throw Exception('The selected image is empty.');
      }

      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = uploadPreset
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            bytes,
            filename: file.name.isNotEmpty ? file.name : 'study_image.jpg',
          ),
        );

      final streamed = await request.send().timeout(
        const Duration(seconds: 90),
      );

      final responseBody = await streamed.stream.bytesToString();

      Map<String, dynamic> data = {};

      try {
        data = jsonDecode(responseBody) as Map<String, dynamic>;
      } catch (_) {
        throw Exception('Invalid response received from image server.');
      }

      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        final message = data['error'] is Map
            ? data['error']['message']
            : data['message'];

        throw Exception(
          message?.toString() ?? 'Image upload failed (${streamed.statusCode}).',
        );
      }

      final secureUrl = data['secure_url']?.toString();

      if (secureUrl == null || !secureUrl.startsWith('https://')) {
        throw Exception('Image server did not return a valid image URL.');
      }

      return secureUrl;
    } catch (e) {
      if (e.toString().contains('Exception:')) rethrow;
      throw Exception('Image upload failed: $e');
    }
  }

  /// Sends text and optional Cloudinary image URL to the secure backend.
  Future<String> askAI(
    String question, {
    String? imageUrl,
    String language = 'English',
    String? conversationId,
  }) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Please sign in first.');
    }

    if (backendUrl.isEmpty) {
      throw Exception(
        'AI backend is not configured. Run the app with '
        '--dart-define=STUDYBUDDY_BACKEND_URL=https://YOUR-BACKEND-URL',
      );
    }

    final token = await user.getIdToken();

    final response = await http
        .post(
          Uri.parse('$backendUrl/ask'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'question': question,
            'imageUrl': imageUrl,
            'language': language,
            'conversationId': conversationId,
          }),
        )
        .timeout(const Duration(seconds: 120));

    Map<String, dynamic> data;

    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw Exception(
        'AI server returned an invalid response (${response.statusCode}).',
      );
    }

    if (response.statusCode != 200) {
      throw Exception(
        data['error']?.toString() ?? 'AI request failed.',
      );
    }

    final answer = data['answer']?.toString();

    if (answer == null || answer.trim().isEmpty) {
      throw Exception('AI returned an empty answer. Please try again.');
    }

    return answer;
  }

  CollectionReference<Map<String, dynamic>> chats(String uid) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('chats');
  }

  Future<String> createChat(String title) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Please sign in first.');
    }

    final document = await chats(user.uid).add({
      'title': title,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return document.id;
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> messages(
    String uid,
    String chatId,
  ) {
    return chats(uid)
        .doc(chatId)
        .collection('messages')
        .orderBy('createdAt')
        .snapshots();
  }

  Future<void> saveMessage(
    String chatId,
    String role,
    String text, {
    String? imageUrl,
  }) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('Please sign in first.');
    }

    final chatRef = chats(user.uid).doc(chatId);

    await chatRef.collection('messages').add({
      'role': role,
      'text': text,
      'imageUrl': imageUrl,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await chatRef.set({
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
