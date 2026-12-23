import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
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
        fontFamily: GoogleFonts.vazirmatn().fontFamily,
        useMaterial3: true,
      ),
      home: const ExerciseScreen(),
    );
  }
}
