import 'package:flutter/material.dart';

import 'schedule_store.dart';
import 'storage.dart';
import 'ui/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = ScheduleStore(await JsonStorage.openDefault());
  await store.load();
  runApp(LessonApp(store: store));
}

class LessonApp extends StatelessWidget {
  final ScheduleStore store;
  const LessonApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lesson Scheduler',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo), useMaterial3: true),
      home: Builder(builder: (context) {
        final warning = store.loadWarning;
        if (warning != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(warning), duration: const Duration(seconds: 10)));
            }
          });
        }
        return HomePage(store: store);
      }),
    );
  }
}
