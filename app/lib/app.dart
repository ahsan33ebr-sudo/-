import 'package:flutter/material.dart';

import 'data/assets.dart';
import 'state/app_state.dart';
import 'strings.dart';
import 'ui/home.dart';

class MicroBlockApp extends StatelessWidget {
  const MicroBlockApp({super.key, required this.state, required this.examples});
  final AppState state;
  final List<ExampleProject> examples;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: Strings(state.isFa).call('appTitle'),
        theme: ThemeData(colorSchemeSeed: const Color(0xFF00897B), useMaterial3: true),
        darkTheme: ThemeData(
          colorSchemeSeed: const Color(0xFF00897B),
          brightness: Brightness.dark,
          useMaterial3: true,
        ),
        themeMode: state.dark ? ThemeMode.dark : ThemeMode.light,
        home: HomePage(state: state, examples: examples),
      ),
    );
  }
}
