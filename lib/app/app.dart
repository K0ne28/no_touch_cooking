import 'package:flutter/material.dart';

import '../features/gesture/presentation/gesture_prototype_page.dart';

class NoTouchCookingApp extends StatelessWidget {
  const NoTouchCookingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'No Touch Cooking',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.deepOrange, brightness: Brightness.dark),
      home: const GesturePrototypePage(),
    );
  }
}
