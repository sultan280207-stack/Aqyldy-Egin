// Практикалық сабақ 11 — Cloud Start
// Flutter қосымшасын Firebase және Cloud Firestore-ға қосу.
//
// Файл lib/firebase_options.dart командой `flutterfire configure`
// создаётся автоматически (задание 3). Без него проект не соберётся.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'farm_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FarmApp());
}

Future<void> runCloudStartLab() async {
  // Нужно вызвать до любых обращений к плагинам.
  WidgetsFlutterBinding.ensureInitialized();

  // Инициализация Firebase с конфигурацией из firebase_options.dart.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cloud Start',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.deepOrange, useMaterial3: true),
      home: const MessagesScreen(),
    );
  }
}

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  // Подключение к Cloud Firestore и коллекции messages.
  // Поток создаётся один раз, а не при каждой перерисовке экрана.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _messagesStream =
      FirebaseFirestore.instance.collection('messages').snapshots();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cloud Start — Lab 11'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _messagesStream,
        builder: (context, snapshot) {
          // 1) Ошибка (чаще всего — правила безопасности или нет интернета).
          if (snapshot.hasError) {
            return _InfoMessage(
              icon: Icons.error_outline,
              color: Colors.red,
              text: _errorText(snapshot.error),
            );
          }

          // 2) Данные ещё загружаются.
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Деректер жүктелуде...'),
                ],
              ),
            );
          }

          // 3) Коллекция пустая.
          final docs = snapshot.data?.docs ?? [];
          if (docs.isEmpty) {
            return const _InfoMessage(
              icon: Icons.inbox_outlined,
              color: Colors.grey,
              text:
                  'messages коллекциясында құжат жоқ.\n'
                  'Firebase Console ішінде title және text өрістері бар '
                  'құжат қосыңыз.',
            );
          }

          // 4) Вывод title и text каждого документа.
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final data = docs[index].data();
              final title = (data['title'] ?? '—').toString();
              final text = (data['text'] ?? '—').toString();

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.cloud_done, color: Colors.green),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              title,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(text, style: Theme.of(context).textTheme.bodyLarge),
                      const SizedBox(height: 12),
                      Text(
                        'Құжат ID: ${docs[index].id}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  // Понятный текст ошибки (требование инклюзивного раздела задания).
  String _errorText(Object? error) {
    if (error is FirebaseException) {
      switch (error.code) {
        case 'permission-denied':
          return 'Рұқсат жоқ: Firestore қауіпсіздік ережелері '
              'messages коллекциясын оқуға рұқсат бермейді.';
        case 'unavailable':
          return 'Firestore қолжетімсіз: эмулятордың интернетке '
              'қосылғанын тексеріңіз.';
        default:
          return 'Firestore қатесі (${error.code}): ${error.message}';
      }
    }
    return 'Белгісіз қате: $error';
  }
}

class _InfoMessage extends StatelessWidget {
  const _InfoMessage({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 64, color: color),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}
