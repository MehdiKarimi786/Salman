import 'package:flutter/material.dart';
import '../data/persian_alphabet.dart';
import '../models/persian_letter.dart';
import '../widgets/tracing_canvas.dart';

class ExerciseScreen extends StatefulWidget {
  const ExerciseScreen({super.key});

  @override
  State<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends State<ExerciseScreen> {
  int _currentIndex = 0;
  LetterPosition _selectedPosition = LetterPosition.isolated;
  final List<List<Offset>> _strokes = [];
  Color _penColor = Colors.teal.shade700;
  final double _penWidth = 14.0;
  final Set<String> _completedForms = {};

  PersianLetter get _currentLetter => persianAlphabet[_currentIndex];

  String get _currentKey => '${_currentIndex}_${_selectedPosition.name}';

  void _clearCanvas() {
    setState(() {
      _strokes.clear();
    });
  }

  void _undoLastStroke() {
    if (_strokes.isNotEmpty) {
      setState(() {
        _strokes.removeLast();
      });
    }
  }

  void _markCompleted() {
    setState(() {
      _completedForms.add(_currentKey);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Marked ${_currentLetter.transliteration} (${_selectedPosition.englishLabel}) as practiced!',
        ),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _selectLetter(int index) {
    setState(() {
      _currentIndex = index;
      _strokes.clear();
    });
  }

  void _nextLetter() {
    _selectLetter((_currentIndex + 1) % persianAlphabet.length);
  }

  void _previousLetter() {
    _selectLetter((_currentIndex - 1 + persianAlphabet.length) % persianAlphabet.length);
  }

  void _openAlphabetDrawer() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Text(
                    'All 32 Persian Letters (الفبای فارسی)',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: GridView.builder(
                      controller: scrollController,
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 100,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                      ),
                      itemCount: persianAlphabet.length,
                      itemBuilder: (context, index) {
                        final item = persianAlphabet[index];
                        final isSelected = index == _currentIndex;
                        return InkWell(
                          onTap: () {
                            _selectLetter(index);
                            Navigator.pop(context);
                          },
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? Colors.teal
                                  : Theme.of(context).colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  item.isolated,
                                  style: TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? Colors.white : null,
                                  ),
                                ),
                                Text(
                                  item.transliteration,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isSelected ? Colors.white70 : Colors.grey.shade700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width >= 840;
    final activeCharacter = _currentLetter.getForm(_selectedPosition);
    final isDone = _completedForms.contains(_currentKey);

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          children: [
            Text('Salman', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('آموزش الفبای فارسی', style: TextStyle(fontSize: 12, color: Colors.teal)),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Browse All 32 Letters',
            onPressed: _openAlphabetDrawer,
            icon: const Icon(Icons.grid_view_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: isWideScreen
            ? Row(
                children: [
                  SizedBox(
                    width: 280,
                    child: _buildSidebarList(),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: _buildPracticeArea(activeCharacter, isDone),
                  ),
                ],
              )
            : _buildPracticeArea(activeCharacter, isDone),
      ),
    );
  }

  Widget _buildSidebarList() {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: persianAlphabet.length,
      itemBuilder: (context, index) {
        final letter = persianAlphabet[index];
        final selected = index == _currentIndex;
        return ListTile(
          selected: selected,
          selectedTileColor: Colors.teal.withValues(alpha: 0.12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          leading: CircleAvatar(
            backgroundColor: selected ? Colors.teal : Colors.grey.shade200,
            foregroundColor: selected ? Colors.white : Colors.black87,
            child: Text(letter.isolated, style: const TextStyle(fontSize: 18)),
          ),
          title: Text('${letter.transliteration} (${letter.name})'),
          subtitle: Text(letter.soundHint, style: const TextStyle(fontSize: 12)),
          onTap: () => _selectLetter(index),
        );
      },
    );
  }

  Widget _buildPracticeArea(String activeCharacter, bool isDone) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              // Letter header card
              Card(
                elevation: 0,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_currentLetter.transliteration} (${_currentLetter.name})',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          Text(
                            'Sound: ${_currentLetter.soundHint}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                      Chip(
                        avatar: Icon(
                          isDone ? Icons.check_circle : Icons.edit,
                          size: 18,
                          color: isDone ? Colors.green : Colors.teal,
                        ),
                        label: Text('${_currentIndex + 1} / ${persianAlphabet.length}'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Positional Form Selector (Isolated, Initial, Medial, Final)
              SegmentedButton<LetterPosition>(
                segments: LetterPosition.values.map((pos) {
                  return ButtonSegment<LetterPosition>(
                    value: pos,
                    label: Text(
                      '${pos.englishLabel}\n${pos.persianLabel}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12),
                    ),
                  );
                }).toList(),
                selected: {_selectedPosition},
                onSelectionChanged: (newSelection) {
                  setState(() {
                    _selectedPosition = newSelection.first;
                    _strokes.clear();
                  });
                },
              ),
              const SizedBox(height: 12),

              // Pen Color & Thickness Controls
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      _colorDot(Colors.teal.shade700),
                      _colorDot(Colors.indigo.shade700),
                      _colorDot(Colors.deepOrange.shade700),
                      _colorDot(Colors.black87),
                    ],
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Undo last stroke',
                        onPressed: _strokes.isEmpty ? null : _undoLastStroke,
                        icon: const Icon(Icons.undo),
                      ),
                      TextButton.icon(
                        onPressed: _strokes.isEmpty ? null : _markCompleted,
                        icon: const Icon(Icons.check),
                        label: const Text('Done'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Tracing Board
              Expanded(
                child: TracingCanvas(
                  character: activeCharacter,
                  strokes: _strokes,
                  strokeColor: _penColor,
                  strokeWidth: _penWidth,
                  onStrokeStart: (pos) => setState(() => _strokes.add([pos])),
                  onStrokeUpdate: (pos) => setState(() => _strokes.last.add(pos)),
                ),
              ),
              const SizedBox(height: 16),

              // Navigation & Clear Controls
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  OutlinedButton.icon(
                    onPressed: _previousLetter,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Prev'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _clearCanvas,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Clear'),
                  ),
                  FilledButton.icon(
                    onPressed: _nextLetter,
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Next'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _colorDot(Color color) {
    final isSelected = _penColor == color;
    return GestureDetector(
      onTap: () => setState(() => _penColor = color),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected ? Colors.amber : Colors.transparent,
            width: 3,
          ),
        ),
      ),
    );
  }
}
