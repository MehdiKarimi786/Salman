import 'package:material_ui/material_ui.dart';
import '../data/persian_alphabet.dart';
import '../models/letter_guide.dart';
import '../models/persian_letter.dart';
import '../services/letter_speaker.dart';
import '../widgets/tracing_canvas.dart';
import 'about_screen.dart';

class ExerciseScreen extends StatefulWidget {
  const ExerciseScreen({super.key});

  @override
  State<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends State<ExerciseScreen> {
  final LetterSpeaker _speaker = createLetterSpeaker();
  final GuidedTracingController _guidedController = GuidedTracingController();
  int _currentIndex = 0;
  LetterPosition _selectedPosition = LetterPosition.isolated;
  final List<List<Offset>> _strokes = [];
  Color _penColor = Colors.teal.shade700;
  final double _penWidth = 14.0;
  final Set<String> _completedForms = {};
  bool _isSpeaking = false;
  bool _guidedMode = true;

  PersianLetter get _currentLetter => persianAlphabet[_currentIndex];
  String get _currentKey => '${_currentIndex}_${_selectedPosition.name}';
  bool get _hasActiveDrawing =>
      _guidedMode ? _guidedController.hasProgress : _strokes.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _initSpeaker();
    _guidedController.onCompleted = _handleGuidedCompleted;
    _guidedController.addListener(_onGuidedChanged);
  }

  void _onGuidedChanged() {
    if (mounted) setState(() {});
  }

  void _handleGuidedCompleted() {
    if (!mounted) return;
    setState(() => _completedForms.add(_currentKey));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Great job! ${_currentLetter.transliteration} (${_selectedPosition.englishLabel}) completed!',
          ),
          backgroundColor: Colors.teal.shade700,
          duration: const Duration(milliseconds: 1400),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _initSpeaker() async {
    _speaker.onStart = () {
      if (mounted) setState(() => _isSpeaking = true);
    };
    _speaker.onComplete = () {
      if (mounted) setState(() => _isSpeaking = false);
    };
    await _speaker.init();
  }

  Future<void> _speakCurrentLetter() async {
    await _speaker.speak(_currentLetter);
  }

  @override
  void dispose() {
    _guidedController.removeListener(_onGuidedChanged);
    _guidedController.dispose();
    _speaker.dispose();
    super.dispose();
  }

  void _clearCanvas() {
    setState(() {
      _strokes.clear();
      _guidedController.clear(notify: false);
    });
  }

  void _undoLastStroke() {
    if (_guidedMode) {
      _guidedController.undo();
    } else if (_strokes.isNotEmpty) {
      setState(() => _strokes.removeLast());
    }
  }

  void _markCompleted() {
    setState(() => _completedForms.add(_currentKey));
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

  List<LetterPosition> _supportedPositionsFor(PersianLetter letter) {
    return LetterPosition.values.where(letter.supportsPosition).toList();
  }

  void _selectLetter(int index, {LetterPosition? position}) {
    setState(() {
      _currentIndex = index;
      _strokes.clear();
      _guidedController.clear(notify: false);
      if (position != null && _currentLetter.supportsPosition(position)) {
        _selectedPosition = position;
      } else if (!_currentLetter.supportsPosition(_selectedPosition)) {
        _selectedPosition = LetterPosition.isolated;
      }
    });
    _speakCurrentLetter();
  }

  void _nextLetter() {
    final positions = _supportedPositionsFor(_currentLetter);
    final posIdx = positions.indexOf(_selectedPosition);
    if (posIdx != -1 && posIdx < positions.length - 1) {
      setState(() {
        _selectedPosition = positions[posIdx + 1];
        _strokes.clear();
        _guidedController.clear(notify: false);
      });
      return;
    }

    final nextIndex = (_currentIndex + 1) % persianAlphabet.length;
    final nextPositions = _supportedPositionsFor(persianAlphabet[nextIndex]);
    _selectLetter(nextIndex, position: nextPositions.first);
  }

  void _previousLetter() {
    final positions = _supportedPositionsFor(_currentLetter);
    final posIdx = positions.indexOf(_selectedPosition);
    if (posIdx > 0) {
      setState(() {
        _selectedPosition = positions[posIdx - 1];
        _strokes.clear();
        _guidedController.clear(notify: false);
      });
      return;
    }

    final prevIndex = (_currentIndex - 1 + persianAlphabet.length) % persianAlphabet.length;
    final prevPositions = _supportedPositionsFor(persianAlphabet[prevIndex]);
    _selectLetter(prevIndex, position: prevPositions.last);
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
    final svgPath = _currentLetter.getSvgAssetPath(_selectedPosition);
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
          IconButton(
            tooltip: 'About Salman',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
              );
            },
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: isWideScreen
            ? Row(
                children: [
                  SizedBox(width: 280, child: _buildSidebarList()),
                  const VerticalDivider(width: 1),
                  Expanded(child: _buildPracticeArea(activeCharacter, svgPath, isDone)),
                ],
              )
            : _buildPracticeArea(activeCharacter, svgPath, isDone),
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

  Widget _buildPracticeArea(String activeCharacter, String svgPath, bool isDone) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              Card(
                elevation: 0,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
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
                      ),
                      IconButton.filledTonal(
                        tooltip: _speaker.hasPersianVoice
                            ? 'Listen to pronunciation'
                            : 'Listen to pronunciation (phonetic voice)',
                        onPressed: _speakCurrentLetter,
                        icon: Icon(
                          _isSpeaking ? Icons.graphic_eq : Icons.volume_up_rounded,
                          color: Colors.teal,
                        ),
                      ),
                      const SizedBox(width: 8),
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
              SegmentedButton<LetterPosition>(
                segments: LetterPosition.values.map((pos) {
                  final enabled = _currentLetter.supportsPosition(pos);
                  return ButtonSegment<LetterPosition>(
                    value: pos,
                    enabled: enabled,
                    label: Text(
                      '${pos.englishLabel}${pos.persianLabel}',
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
                    _guidedController.clear(notify: false);
                  });
                },
              ),
              const SizedBox(height: 12),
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
                      FilterChip(
                        label: const Text('Guided', style: TextStyle(fontSize: 12)),
                        avatar: Icon(
                          _guidedMode ? Icons.auto_fix_high_rounded : Icons.brush_rounded,
                          size: 16,
                        ),
                        selected: _guidedMode,
                        visualDensity: VisualDensity.compact,
                        onSelected: (value) {
                          setState(() {
                            _guidedMode = value;
                            _strokes.clear();
                            _guidedController.clear(notify: false);
                          });
                        },
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Undo last stroke',
                        onPressed: _hasActiveDrawing ? _undoLastStroke : null,
                        icon: const Icon(Icons.undo),
                      ),
                      TextButton.icon(
                        onPressed: _hasActiveDrawing ? _markCompleted : null,
                        icon: const Icon(Icons.check),
                        label: const Text('Done'),
                      ),
                    ],
                  ),
                ],
              ),
              if (_guidedMode) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _guidedController.progressFraction,
                    minHeight: 5,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _guidedController.isCompleted ? Colors.green.shade600 : _penColor,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: TracingCanvas(
                  svgAssetPath: svgPath,
                  fallbackCharacter: activeCharacter,
                  strokes: _strokes,
                  strokeColor: _penColor,
                  strokeWidth: _penWidth,
                  guidedMode: _guidedMode,
                  guidedController: _guidedController,
                  onStrokeStart: (pos) => setState(() => _strokes.add([pos])),
                  onStrokeUpdate: (pos) => setState(() => _strokes.last.add(pos)),
                ),
              ),
              const SizedBox(height: 16),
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
