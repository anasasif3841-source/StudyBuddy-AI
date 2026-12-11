import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';

import '../services/study_service.dart';

class HomeScreen extends StatefulWidget {
  final bool dark;
  final String language;
  final ValueChanged<bool> onDarkChanged;
  final ValueChanged<String> onLanguageChanged;

  const HomeScreen({
    super.key,
    required this.dark,
    required this.language,
    required this.onDarkChanged,
    required this.onLanguageChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final service = StudyService();
  final question = TextEditingController();
  final picker = ImagePicker();
  final speech = stt.SpeechToText();
  final tts = FlutterTts();

  String? chatId;
  String? imageUrl;
  String? chatError;

  bool busy = false;
  bool listening = false;
  bool chatLoading = false;

  int tab = 0;

  // Flashcards
  final flashTopic = TextEditingController();
  int flashCount = 10;
  List<Map<String, dynamic>> flashcards = [];
  int flashIndex = 0;
  bool flashRevealed = false;
  bool flashLoading = false;
  final Map<int, String> flashRatings = {};
  final Map<int, DateTime> flashDueDates = {};

  // Quick Quiz
  final quizTopic = TextEditingController();
  int quizCount = 5;
  List<Map<String, dynamic>> quizQuestions = [];
  int quizIndex = 0;
  int quizScore = 0;
  int? selectedOption;
  bool quizSubmitted = false;
  bool quizLoading = false;
  bool quizFinished = false;

  bool get isUrdu =>
      widget.language.toLowerCase().contains('urdu') ||
      widget.language.contains('Ø');

  @override
  void initState() {
    super.initState();
    _newChat();
  }

  @override
  void dispose() {
    question.dispose();
    flashTopic.dispose();
    quizTopic.dispose();
    speech.stop();
    tts.stop();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _error(Object error) {
    _showMessage(error.toString());
  }

  Future<void> _newChat() async {
    if (chatLoading) return;

    setState(() {
      chatLoading = true;
      chatError = null;
    });

    try {
      final newId = await service
          .createChat('Study session')
          .timeout(const Duration(seconds: 20));

      if (!mounted) return;

      setState(() {
        chatId = newId;
        chatLoading = false;
        chatError = null;
        imageUrl = null;
        question.clear();
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        chatLoading = false;
        chatError = e.toString();
      });

      _error('Unable to create chat: $e');
    }
  }

  Future<void> _pickImage() async {
    try {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 75,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (file == null || !mounted) return;

      setState(() => busy = true);

      final uploadedImage = await service.uploadQuestionImage(file);

      if (!mounted) return;

      setState(() {
        imageUrl = uploadedImage;
        busy = false;
      });

      _showMessage('Image uploaded successfully. Now ask your question.');
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      _error(e);
    }
  }

  Future<void> _listen() async {
    try {
      final available = await speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => listening = false);
          }
        },
        onError: (error) {
          if (!mounted) return;
          setState(() => listening = false);
          _error(error.errorMsg);
        },
      );

      if (!mounted) return;

      if (!available) {
        _error('Speech recognition is not available on this device.');
        return;
      }

      setState(() => listening = true);

      await speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: isUrdu ? 'ur-PK' : 'en_US',
        ),
        onResult: (result) {
          if (!mounted) return;
          setState(() {
            question.text = result.recognizedWords;
            question.selection = TextSelection.fromPosition(
              TextPosition(offset: question.text.length),
            );
          });
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => listening = false);
      _error(e);
    }
  }

  Future<void> _stopListening() async {
    await speech.stop();
    if (mounted) {
      setState(() => listening = false);
    }
  }

  Future<void> _send() async {
    final text = question.text.trim();

    if ((text.isEmpty && imageUrl == null) || busy) return;

    final id = chatId;
    if (id == null) {
      _error('Please create a chat first.');
      return;
    }

    final attachedImage = imageUrl;
    final prompt = text.isEmpty ? 'Please explain this image in detail.' : text;

    setState(() {
      busy = true;
      imageUrl = null;
    });

    try {
      await service.saveMessage(
        id,
        'user',
        prompt,
        imageUrl: attachedImage,
      );

      question.clear();

      final answer = await service.askAI(
        prompt,
        imageUrl: attachedImage,
        language: widget.language,
        conversationId: id,
      );

      await service.saveMessage(id, 'assistant', answer);
    } catch (e) {
      if (mounted && attachedImage != null) {
        setState(() => imageUrl = attachedImage);
      }
      _error(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _extractJson(String text) {
    var value = text.trim();

    value = value.replaceFirst(
      RegExp(r'^```(?:json)?\s*', caseSensitive: false),
      '',
    );
    value = value.replaceFirst(RegExp(r'\s*```$'), '');

    final start = value.indexOf('{');
    final end = value.lastIndexOf('}');

    if (start < 0 || end <= start) {
      throw Exception('AI did not return valid JSON. Please generate again.');
    }

    return value.substring(start, end + 1);
  }

  Future<List<Map<String, dynamic>>> _generateItems({
    required String topic,
    required int count,
    required bool isQuiz,
  }) async {
    final cleanTopic = topic.trim();

    if (cleanTopic.isEmpty) {
      throw Exception('Please enter a topic first.');
    }

    if (chatId == null) {
      throw Exception('Please wait for your study session to load.');
    }

    final language = isUrdu ? 'Urdu' : 'English';

    final prompt = isQuiz
        ? '''
Create exactly $count multiple-choice questions about "$cleanTopic".

Language: $language

Return ONLY valid JSON, without Markdown or extra text.

Format:
{
  "questions": [
    {
      "question": "Question text",
      "options": ["Option A", "Option B", "Option C", "Option D"],
      "answer": 0,
      "explanation": "Explanation"
    }
  ]
}

Rules:
- Exactly $count questions.
- Exactly four options per question.
- answer is a zero-based integer from 0 to 3.
- Only one correct answer per question.
- Make questions educational and factually correct.
- Explanations must be clear.
'''
        : '''
Create exactly $count educational flashcards about "$cleanTopic".

Language: $language

Return ONLY valid JSON, without Markdown or extra text.

Format:
{
  "cards": [
    {
      "front": "Question or key term",
      "back": "Clear answer"
    }
  ]
}

Rules:
- Exactly $count cards.
- Keep the front concise.
- Give a useful and accurate answer on the back.
''';

    final answer = await service.askAI(
      prompt,
      language: widget.language,
      conversationId: chatId,
    );

    final decoded = jsonDecode(_extractJson(answer)) as Map<String, dynamic>;

    final rawItems = decoded[isQuiz ? 'questions' : 'cards'];

    if (rawItems is! List || rawItems.isEmpty) {
      throw Exception('No study content was generated. Please try again.');
    }

    final items = rawItems.map((item) {
      if (item is! Map) {
        throw Exception('Invalid study item received.');
      }
      return Map<String, dynamic>.from(item);
    }).toList();

    if (isQuiz) {
      for (final item in items) {
        if (item['question'] == null ||
            item['options'] is! List ||
            (item['options'] as List).length != 4 ||
            item['answer'] is! num ||
            (item['answer'] as num) < 0 ||
            (item['answer'] as num) > 3) {
          throw Exception(
            'AI returned an incomplete quiz. Please generate it again.',
          );
        }
      }
    } else {
      for (final item in items) {
        if (item['front'] == null || item['back'] == null) {
          throw Exception(
            'AI returned an incomplete flashcard. Please generate again.',
          );
        }
      }
    }

    await service.saveMessage(
      chatId!,
      'user',
      isQuiz
          ? 'Generate $count quiz questions about $cleanTopic'
          : 'Generate $count flashcards about $cleanTopic',
    );

    await service.saveMessage(chatId!, 'assistant', answer);

    return items;
  }

  Future<void> _createFlashcards() async {
    if (flashLoading || busy) return;

    setState(() {
      flashLoading = true;
      flashcards = [];
      flashIndex = 0;
      flashRevealed = false;
      flashRatings.clear();
      flashDueDates.clear();
    });

    try {
      final result = await _generateItems(
        topic: flashTopic.text,
        count: flashCount,
        isQuiz: false,
      );

      if (!mounted) return;

      setState(() {
        flashcards = result;
        flashLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => flashLoading = false);
      _error(e);
    }
  }

  Future<void> _rateFlashcard(String rating) async {
    final index = flashIndex;

    final days = switch (rating) {
      'Again' => 0,
      'Hard' => 1,
      'Good' => 3,
      'Easy' => 7,
      _ => 1,
    };

    final due = DateTime.now().add(Duration(days: days));

    setState(() {
      flashRatings[index] = rating;
      flashDueDates[index] = due;
    });

    final dueText =
        days == 0 ? 'Review again today' : 'Next review in $days day(s)';

    _showMessage('$rating saved. $dueText');

    if (chatId != null) {
      try {
        await service.saveMessage(
          chatId!,
          'assistant',
          'Flashcard review: ${flashcards[index]['front']} — $rating. $dueText.',
        );
      } catch (_) {
        // The review remains available in the current session.
      }
    }
  }

  Future<void> _createQuiz() async {
    if (quizLoading || busy) return;

    setState(() {
      quizLoading = true;
      quizQuestions = [];
      quizIndex = 0;
      quizScore = 0;
      selectedOption = null;
      quizSubmitted = false;
      quizFinished = false;
    });

    try {
      final result = await _generateItems(
        topic: quizTopic.text,
        count: quizCount,
        isQuiz: true,
      );

      if (!mounted) return;

      setState(() {
        quizQuestions = result;
        quizLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => quizLoading = false);
      _error(e);
    }
  }

  void _submitQuizAnswer() {
    if (selectedOption == null || quizSubmitted) return;

    final correct = (quizQuestions[quizIndex]['answer'] as num).toInt();

    setState(() {
      quizSubmitted = true;
      if (selectedOption == correct) quizScore++;
    });
  }

  void _nextQuizQuestion() {
    if (quizIndex + 1 >= quizQuestions.length) {
      setState(() => quizFinished = true);
      return;
    }

    setState(() {
      quizIndex++;
      selectedOption = null;
      quizSubmitted = false;
    });
  }

  Future<void> _speak(String text) async {
    try {
      await tts.setLanguage(isUrdu ? 'ur-PK' : 'en-US');
      await tts.speak(text);
    } catch (e) {
      _error('Text-to-speech error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (uid == null) {
      return const Scaffold(
        body: Center(child: Text('Please sign in again.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('StudyBuddy AI'),
        actions: [
          if (tab == 0)
            IconButton(
              tooltip: 'New Chat',
              onPressed: chatLoading || busy ? null : _newChat,
              icon: const Icon(Icons.add),
            ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'logout') {
                FirebaseAuth.instance.signOut();
              } else if (value == 'dark') {
                widget.onDarkChanged(!widget.dark);
              } else if (value == 'en') {
                widget.onLanguageChanged('English');
              } else if (value == 'ur') {
                widget.onLanguageChanged('Ø§Ø±Ø¯Ùˆ');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'dark',
                child: Text('Toggle dark mode'),
              ),
              PopupMenuItem(value: 'en', child: Text('English')),
              PopupMenuItem(value: 'ur', child: Text('اردو')),
              PopupMenuItem(value: 'logout', child: Text('Sign out')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('AI Tutor'),
                  selected: tab == 0,
                  onSelected: (_) => setState(() => tab = 0),
                ),
                ChoiceChip(
                  label: const Text('Flashcards'),
                  selected: tab == 1,
                  onSelected: (_) => setState(() => tab = 1),
                ),
                ChoiceChip(
                  label: const Text('Quick Quiz'),
                  selected: tab == 2,
                  onSelected: (_) => setState(() => tab = 2),
                ),
              ],
            ),
          ),
          Expanded(
            child: tab == 0
                ? _chat(uid)
                : tab == 1
                    ? _flashcards()
                    : _quiz(),
          ),
          if (tab == 0) _composer(),
        ],
      ),
    );
  }

  Widget _chat(String uid) {
    final id = chatId;

    if (id == null && chatLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Creating your study session...'),
          ],
        ),
      );
    }

    if (id == null && chatError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 55, color: Colors.red),
              const SizedBox(height: 12),
              const Text('Unable to start your chat'),
              const SizedBox(height: 8),
              SelectableText(chatError!, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: chatLoading ? null : _newChat,
                icon: const Icon(Icons.refresh),
                label: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    }

    if (id == null) {
      return Center(
        child: FilledButton(
          onPressed: _newChat,
          child: const Text('Start New Chat'),
        ),
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: service.messages(uid, id),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SelectableText(
                'Unable to load chat messages:\n${snapshot.error}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data?.docs ?? [];

        if (docs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Ask anything you are studying. Add a photo, use your voice, or type a question.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final message = docs[index].data();
            final isUser = message['role'] == 'user';
            final text = message['text'] as String? ?? '';
            final image = message['imageUrl'] as String?;

            return Align(
              alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Card(
                  color: isUser
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (image != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              image,
                              height: 190,
                              width: 280,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const Text('Image unavailable'),
                            ),
                          ),
                        if (text.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          if (isUser)
                            SelectableText(text)
                          else
                            MarkdownBody(data: text, selectable: true),
                        ],
                        if (!isUser)
                          Align(
                            alignment: Alignment.centerRight,
                            child: IconButton(
                              tooltip: 'Read answer aloud',
                              onPressed: () => _speak(text),
                              icon: const Icon(Icons.volume_up),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _composer() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (imageUrl != null)
              Row(
                children: [
                  const Icon(Icons.image),
                  const SizedBox(width: 8),
                  const Expanded(child: Text('Image attached')),
                  IconButton(
                    onPressed:
                        busy ? null : () => setState(() => imageUrl = null),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Attach image',
                  onPressed: busy ? null : _pickImage,
                  icon: const Icon(Icons.image),
                ),
                IconButton(
                  tooltip: listening ? 'Stop recording' : 'Voice input',
                  onPressed: busy
                      ? null
                      : listening
                          ? _stopListening
                          : _listen,
                  icon: Icon(
                    listening ? Icons.mic : Icons.mic_none,
                    color: listening ? Colors.red : null,
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: question,
                    minLines: 1,
                    maxLines: 4,
                    enabled: !busy,
                    decoration: const InputDecoration(
                      hintText: 'Ask your study question...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: 'Send question',
                  onPressed: busy || chatLoading ? null : _send,
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _flashcards() {
    final hasCards = flashcards.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.style, size: 48),
              const SizedBox(height: 10),
              Text(
                'Flashcards',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 18),
              TextField(
                controller: flashTopic,
                decoration: const InputDecoration(
                  labelText: 'Enter study topic',
                  hintText: 'e.g. Object Oriented Programming',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.topic),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Number of flashcards'),
              Wrap(
                spacing: 8,
                children: [5, 10, 15, 20].map((itemCount) {
                  return ChoiceChip(
                    label: Text('$itemCount'),
                    selected: flashCount == itemCount,
                    onSelected: (_) => setState(() => flashCount = itemCount),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: flashLoading || busy ? null : _createFlashcards,
                icon: flashLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  flashLoading ? 'Generating...' : 'Generate Flashcards',
                ),
              ),
              if (hasCards) ...[
                const SizedBox(height: 24),
                Text(
                  'Card ${flashIndex + 1} of ${flashcards.length}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (flashIndex + 1) / flashcards.length,
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () => setState(() => flashRevealed = !flashRevealed),
                  child: Card(
                    elevation: 4,
                    child: Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(minHeight: 230),
                      padding: const EdgeInsets.all(24),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            flashRevealed
                                ? Icons.lightbulb
                                : Icons.help_outline,
                            size: 36,
                          ),
                          const SizedBox(height: 18),
                          Text(
                            flashRevealed ? 'ANSWER' : 'QUESTION',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '${flashcards[flashIndex][flashRevealed ? 'back' : 'front']}',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          const Text('Tap card to flip'),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (flashRevealed) ...[
                  const Text(
                    'How well did you remember?',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 6,
                    children: ['Again', 'Hard', 'Good', 'Easy'].map((rating) {
                      return OutlinedButton(
                        onPressed: () => _rateFlashcard(rating),
                        child: Text(rating),
                      );
                    }).toList(),
                  ),
                  if (flashRatings.containsKey(flashIndex))
                    Text(
                      'Your rating: ${flashRatings[flashIndex]}',
                      textAlign: TextAlign.center,
                    ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: flashIndex > 0
                            ? () {
                                setState(() {
                                  flashIndex--;
                                  flashRevealed = false;
                                });
                              }
                            : null,
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Previous'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: flashIndex < flashcards.length - 1
                            ? () {
                                setState(() {
                                  flashIndex++;
                                  flashRevealed = false;
                                });
                              }
                            : null,
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Next'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      flashIndex = 0;
                      flashRevealed = false;
                    });
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Review Again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _quiz() {
    final hasQuiz = quizQuestions.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.quiz, size: 48),
              const SizedBox(height: 10),
              Text(
                'Quick Quiz',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 18),
              TextField(
                controller: quizTopic,
                decoration: const InputDecoration(
                  labelText: 'Enter quiz topic',
                  hintText: 'e.g. Computer Networks',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.topic),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Number of questions'),
              Wrap(
                spacing: 8,
                children: [5, 10, 15, 20].map((itemCount) {
                  return ChoiceChip(
                    label: Text('$itemCount'),
                    selected: quizCount == itemCount,
                    onSelected: (_) => setState(() => quizCount = itemCount),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: quizLoading || busy ? null : _createQuiz,
                icon: quizLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome),
                label: Text(
                  quizLoading ? 'Generating...' : 'Generate Quiz',
                ),
              ),
              if (hasQuiz) ...[
                const SizedBox(height: 24),
                if (quizFinished)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          const Icon(Icons.emoji_events, size: 55),
                          const SizedBox(height: 12),
                          Text(
                            'Quiz Completed!',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Score: $quizScore / ${quizQuestions.length}',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            'Percentage: ${(quizScore * 100 / quizQuestions.length).round()}%',
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _createQuiz,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Generate New Quiz'),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  Text(
                    'Question ${quizIndex + 1} of ${quizQuestions.length}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: (quizIndex + 1) / quizQuestions.length,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    '${quizQuestions[quizIndex]['question']}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),

                  // Updated Flutter RadioGroup API.
                  RadioGroup<int>(
                    groupValue: selectedOption,
                    onChanged: (value) {
                      if (quizSubmitted) return;

                      setState(() {
                        selectedOption = value;
                      });
                    },
                    child: Column(
                      children: List.generate(4, (index) {
                        final options =
                            quizQuestions[quizIndex]['options'] as List;
                        final isSelected = selectedOption == index;
                        final correct =
                            (quizQuestions[quizIndex]['answer'] as num)
                                    .toInt() ==
                                index;

                        Color? tileColor;

                        if (quizSubmitted && correct) {
                          tileColor = Colors.green.withValues(alpha: 0.15);
                        } else if (quizSubmitted && isSelected && !correct) {
                          tileColor = Colors.red.withValues(alpha: 0.15);
                        }

                        return Card(
                          color: tileColor,
                          child: RadioListTile<int>(
                            value: index,
                            title: Text('${options[index]}'),
                          ),
                        );
                      }),
                    ),
                  ),

                  const SizedBox(height: 12),
                  if (!quizSubmitted)
                    FilledButton(
                      onPressed:
                          selectedOption == null ? null : _submitQuizAnswer,
                      child: const Text('Submit Answer'),
                    ),
                  if (quizSubmitted) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              selectedOption ==
                                      (quizQuestions[quizIndex]['answer']
                                              as num)
                                          .toInt()
                                  ? 'Correct Answer!'
                                  : 'Incorrect Answer',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${quizQuestions[quizIndex]['explanation'] ?? 'No explanation provided.'}',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _nextQuizQuestion,
                      child: Text(
                        quizIndex + 1 == quizQuestions.length
                            ? 'Finish Quiz'
                            : 'Next Question',
                      ),
                    ),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
