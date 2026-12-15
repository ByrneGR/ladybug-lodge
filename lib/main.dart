import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'intro/intro_screen.dart';
import 'save/save_store.dart';
import 'settings.dart';
import 'terrarium_screen.dart';
import 'world/garden.dart';
import 'world/nursery.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const LittleCrittersApp(),
    ),
  );
}

class LittleCrittersApp extends StatelessWidget {
  const LittleCrittersApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Little Critters',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF874123)),
    home: const AppHome(),
  );
}

/// The opening cinematic on a first launch ([IntroScreen.shouldPlay]),
/// then the jar; the jar alone for everyone else.
class AppHome extends ConsumerStatefulWidget {
  const AppHome({super.key});

  @override
  ConsumerState<AppHome> createState() => _AppHomeState();
}

class _AppHomeState extends ConsumerState<AppHome> {
  late bool _intro;

  @override
  void initState() {
    super.initState();
    final store = ref.read(saveStoreProvider);
    _intro = IntroScreen.shouldPlay(
      seen: ref.read(settingsProvider).introSeen,
      hasJar:
          store.read(Garden.section).isNotEmpty ||
          store.read(Nursery.section).isNotEmpty,
    );
  }

  void _introDone() {
    ref.read(settingsProvider.notifier).introSeen();
    setState(() => _intro = false);
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 600),
    child: _intro
        ? IntroScreen(key: const ValueKey('intro'), onDone: _introDone)
        : const TerrariumScreen(key: ValueKey('jar')),
  );
}
