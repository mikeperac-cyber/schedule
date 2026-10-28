import 'package:flutter/material.dart';
import 'package:local_notifier/local_notifier.dart';

import 'reminder_service.dart';
import 'schedule_store.dart';
import 'storage.dart';
import 'ui/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var reminders = true;
  try {
    await localNotifier.setup(appName: 'Lesson Scheduler');
  } catch (e) {
    reminders = false; // Notifications are a nicety; run without them.
    debugPrint('Reminders disabled: $e');
  }
  final ScheduleStore store;
  try {
    store = ScheduleStore(await JsonStorage.openDefault());
    await store.load();
  } catch (e) {
    // Show the error instead of the normal UI so nothing can save over the data file.
    runApp(MaterialApp(home: Scaffold(body: Center(child: SelectableText('Could not open your data file:\n$e')))));
    return;
  }
  if (reminders) ReminderService(store).start();
  runApp(LessonApp(store: store));
}

class LessonApp extends StatelessWidget {
  final ScheduleStore store;
  const LessonApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lesson Scheduler',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
        // Desktop app: tighter spacing fits more of the calendar on screen.
        visualDensity: VisualDensity.compact,
      ),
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
