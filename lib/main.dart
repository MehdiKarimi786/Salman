import 'package:flutter/material.dart';
import 'screens/exercise_screen.dart';

void main() {
  runApp(const SalmanApp());
}

class SalmanApp extends StatelessWidget {
  const SalmanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Salman - Persian Alphabet Practice',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const ExerciseScreen(),
    );
  }
}
