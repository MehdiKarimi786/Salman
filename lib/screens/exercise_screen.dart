import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../data/persian_alphabet.dart';
import '../data/persian_words.dart';
import '../models/letter_guide.dart';
import '../models/persian_letter.dart';
import '../models/persian_word.dart';
import '../services/letter_speaker.dart';
import '../services/persian_shaper.dart';
import '../services/word_guide_composer.dart';
import '../widgets/highlighted_persian_text.dart';
import '../widgets/tracing_canvas.dart';
import 'about_screen.dart';

enum PracticeMode {
  letters('Letters', 'حروف'),
  words('Words', 'کلمات');

  final String englishLabel;
  final String persianLabel;
  const PracticeMode(this.englishLabel, this.persianLabel);
}

class ExerciseScreen extends StatefulWidget {
  final WordGuideComposer? wordComposer;

  const ExerciseScreen({super.key, this.wordComposer});

  @override
  State<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends State<ExerciseScreen> {
  final LetterSpeaker _speaker = createLetterSpeaker();
  final GuidedTracingController _guidedController = GuidedTracingController();
  late final WordGuideComposer _wordComposer;

  PracticeMode _mode = PracticeMode.letters;
  int _currentIndex = 0;
  LetterPosition _selectedPosition = LetterPosition.isolated;
  int _currentWordIndex = 0;
  LetterGuide? _composedWordGuide;
  List<ShapedSegment> _currentWordSegments = const [];
  int _wordLoadGeneration = 0;

  final List<List<Offset>> _strokes = [];
  Color _penColor = Colors.teal.shade700;
  final double _penWidth = 14.0;
  final Set<String> _completedForms = {};
  final Set<String> _completedWords = {};
  bool _isSpeaking = false;

  PersianLetter get _currentLetter => persianAlphabet[_currentIndex];
  String get _currentKey => '${_currentIndex}_${_selectedPosition.name}';
  PersianWord get _currentWord => persianWords[_currentWordIndex];

  @override
  void initState() {
    super.initState();
    _wordComposer = widget.wordComposer ?? WordGuideComposer();
    _initSpeaker();
    _guidedController.onCompleted = _handleGuidedCompleted;
    _guidedController.addListener(_onGuidedChanged);
  }

  void _onGuidedChanged() {
    if (mounted) setState(() {});
  }

  void _handleGuidedCompleted() {
    if (!mounted) return;
    setState(() {
      if (_mode == PracticeMode.letters) {
        _completedForms.add(_currentKey);
      } else {
        _completedWords.add(_currentWord.id);
      }
    });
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

  Future<void> _speakCurrentWord() async {
    await _speaker.speakWord(_currentWord);
  }

  Future<void> _loadCurrentWordGuide() async {
    final int gen = ++_wordLoadGeneration;
    final word = _currentWord;
    final segments = PersianShaper.shape(word.persian);
    if (mounted) {
      setState(() {
        _currentWordSegments = segments;
        _composedWordGuide = null;
        _strokes.clear();
        _guidedController.clear(notify: false);
      });
    }
    try {
      final guide = await _wordComposer.composeSegments(segments);
      if (!mounted || gen != _wordLoadGeneration) return;
      final LetterGuide? resolved = guide.isEmpty ? null : guide;
      setState(() {
        _composedWordGuide = resolved;
        _guidedController.setGuide(resolved, notify: false);
      });
    } catch (_) {
      if (!mounted || gen != _wordLoadGeneration) return;
      setState(() {
        _composedWordGuide = null;
        _guidedController.setGuide(null, notify: false);
      });
    }
  }

  @override
  void dispose() {
    _guidedController.removeListener(_onGuidedChanged);
    _guidedController.dispose();
    _speaker.dispose();
    super.dispose();
  }

  void _setMode(PracticeMode newMode) {
    if (_mode == newMode) return;
    setState(() {
      _mode = newMode;
      _strokes.clear();
      _guidedController.clear(notify: false);
    });
    if (newMode == PracticeMode.words) {
      _loadCurrentWordGuide();
    }
  }

  void _clearCanvas() {
    setState(() {
      _strokes.clear();
      _guidedController.clear(notify: false);
    });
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

  void _selectWord(int index, {bool speak = true}) {
    setState(() {
      _currentWordIndex = index;
      _strokes.clear();
      _guidedController.clear(notify: false);
    });
    _loadCurrentWordGuide();
    if (speak) {
      _speakCurrentWord();
    }
  }

  void _nextItem() {
    if (_mode == PracticeMode.words) {
      _selectWord((_currentWordIndex + 1) % persianWords.length);
      return;
    }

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

  void _previousItem() {
    if (_mode == PracticeMode.words) {
      _selectWord((_currentWordIndex - 1 + persianWords.length) % persianWords.length);
      return;
    }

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

  void _openBrowseDrawer() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (context, scrollController) {
            if (_mode == PracticeMode.words) {
              return _buildWordGridSheet(context, scrollController);
            }
            return _buildLetterGridSheet(context, scrollController);
          },
        );
      },
    );
  }

  Widget _buildLetterGridSheet(BuildContext context, ScrollController scrollController) {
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
  }

  Widget _buildWordGridSheet(BuildContext context, ScrollController scrollController) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          Text(
            'All ${persianWords.length} Persian Words (کلمات فارسی)',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Expanded(
            child: GridView.builder(
              controller: scrollController,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 148,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.92,
              ),
              itemCount: persianWords.length,
              itemBuilder: (context, index) {
                final word = persianWords[index];
                final isSelected = index == _currentWordIndex;
                final isDone = _completedWords.contains(word.id);
                return InkWell(
                  onTap: () {
                    _selectWord(index);
                    Navigator.pop(context);
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.teal
                          : Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Stack(
                      children: [
                        if (isDone)
                          Positioned(
                            top: 0,
                            right: 0,
                            child: Icon(
                              Icons.check_circle,
                              size: 16,
                              color: isSelected ? Colors.teal.shade100 : Colors.green.shade600,
                            ),
                          ),
                        Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _wordIllustration(word, size: 46),
                              const SizedBox(height: 6),
                              Text(
                                word.vocalized,
                                textDirection: TextDirection.rtl,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected ? Colors.white : null,
                                ),
                              ),
                              Text(
                                '${word.transliteration} · ${word.meaning}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isSelected ? Colors.white70 : Colors.grey.shade700,
                                ),
                              ),
                            ],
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
  }

  Widget _wordIllustration(PersianWord word, {double size = 48}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.teal.withValues(alpha: 0.2)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SvgPicture.asset(
        word.imageAssetPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWideScreen = MediaQuery.of(context).size.width >= 840;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          children: [
            Text('Salman', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('آموزش الفبا و کلمات فارسی', style: TextStyle(fontSize: 12, color: Colors.teal)),
          ],
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: _mode == PracticeMode.letters
                ? 'Browse All 32 Letters'
                : 'Browse All ${persianWords.length} Words',
            onPressed: _openBrowseDrawer,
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
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: _buildModeSwitcher(),
          ),
        ),
      ),
      body: SafeArea(
        child: isWideScreen
            ? Row(
                children: [
                  SizedBox(width: 280, child: _buildSidebarList()),
                  const VerticalDivider(width: 1),
                  Expanded(child: _buildPracticeArea()),
                ],
              )
            : _buildPracticeArea(),
      ),
    );
  }

  Widget _buildModeSwitcher() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: PracticeMode.values.map((m) {
          final bool selected = _mode == m;
          return Material(
            color: selected ? Colors.teal.shade700 : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            child: InkWell(
              onTap: () => _setMode(m),
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                child: Text(
                  '${m.englishLabel} ${m.persianLabel}',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: selected ? Colors.white : Colors.grey.shade800,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSidebarList() {
    if (_mode == PracticeMode.words) {
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: persianWords.length,
        itemBuilder: (context, index) {
          final word = persianWords[index];
          final selected = index == _currentWordIndex;
          final isDone = _completedWords.contains(word.id);
          return ListTile(
            selected: selected,
            selectedTileColor: Colors.teal.withValues(alpha: 0.12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            leading: _wordIllustration(word, size: 42),
            title: Row(
              children: [
                Text(
                  word.vocalized,
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    word.transliteration,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.teal.shade800,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Text(word.meaning, style: const TextStyle(fontSize: 12)),
            trailing: isDone
                ? Icon(Icons.check_circle, size: 18, color: Colors.green.shade600)
                : null,
            onTap: () => _selectWord(index),
          );
        },
      );
    }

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

  Widget _buildPracticeArea() {
    final bool isWords = _mode == PracticeMode.words;
    final bool isDone = isWords
        ? _completedWords.contains(_currentWord.id)
        : _completedForms.contains(_currentKey);

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: isWords ? 820 : 640),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            children: [
              isWords ? _buildWordHeaderCard(isDone) : _buildLetterHeaderCard(isDone),
              const SizedBox(height: 10),
              if (!isWords) ...[
                _buildLetterExamplesCard(),
                const SizedBox(height: 10),
              ],
              if (isWords) _buildWordBreakdownStrip() else _buildPositionSelector(),
              const SizedBox(height: 10),
              Row(
                children: [
                  _colorDot(Colors.teal.shade700),
                  _colorDot(Colors.indigo.shade700),
                  _colorDot(Colors.deepOrange.shade700),
                  _colorDot(Colors.black87),
                  const Spacer(),
                  if (isWords) _buildStepHintBadge(),
                ],
              ),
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
              const SizedBox(height: 8),
              Expanded(
                child: TracingCanvas(
                  svgAssetPath:
                      isWords ? null : _currentLetter.getSvgAssetPath(_selectedPosition),
                  composedGuide: isWords ? _composedWordGuide : null,
                  fallbackCharacter: isWords
                      ? _currentWord.persian
                      : _currentLetter.getForm(_selectedPosition),
                  strokes: _strokes,
                  strokeColor: _penColor,
                  strokeWidth: _penWidth,
                  guidedMode: true,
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
                    onPressed: _previousItem,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Prev'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _clearCanvas,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Clear'),
                  ),
                  FilledButton.icon(
                    onPressed: _nextItem,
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

  Widget _buildLetterHeaderCard(bool isDone) {
    return Card(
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
    );
  }

  Widget _buildLetterExamplesCard() {
    final letter = _currentLetter;
    if (letter.exampleWords.isEmpty && letter.exampleSentence.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final highlightColor = Colors.deepOrange.shade700;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.teal.withValues(alpha: 0.22)),
      ),
      color: Colors.teal.withValues(alpha: 0.04),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (letter.exampleWords.isNotEmpty)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: letter.exampleWords.map((word) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.teal.withValues(alpha: 0.25)),
                      ),
                      child: HighlightedPersianText(
                        text: word,
                        targetLetter: letter,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                        highlightStyle: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: highlightColor,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              if (letter.exampleWords.isNotEmpty && letter.exampleSentence.isNotEmpty)
                const SizedBox(height: 6),
              if (letter.exampleSentence.isNotEmpty)
                HighlightedPersianText(
                  text: letter.exampleSentence,
                  targetLetter: letter,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Colors.black87,
                    height: 1.5,
                  ),
                  highlightStyle: theme.textTheme.bodyLarge?.copyWith(
                    color: highlightColor,
                    fontWeight: FontWeight.w800,
                    height: 1.5,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWordHeaderCard(bool isDone) {
    final word = _currentWord;
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
        child: Row(
          children: [
            _wordIllustration(word, size: 54),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        word.vocalized,
                        textDirection: TextDirection.rtl,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      Text(
                        word.transliteration,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Colors.teal.shade800,
                            ),
                      ),
                    ],
                  ),
                  Text(
                    word.meaning,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              tooltip: _speaker.hasPersianVoice
                  ? 'Listen to pronunciation'
                  : 'Listen to pronunciation (phonetic voice)',
              onPressed: _speakCurrentWord,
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
              label: Text('${_currentWordIndex + 1} / ${persianWords.length}'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPositionSelector() {
    return SegmentedButton<LetterPosition>(
      segments: LetterPosition.values.map((pos) {
        final enabled = _currentLetter.supportsPosition(pos);
        return ButtonSegment<LetterPosition>(
          value: pos,
          enabled: enabled,
          label: Text(
            '${pos.englishLabel} ${pos.persianLabel}',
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
    );
  }

  Widget _buildWordBreakdownStrip() {
    if (_currentWordSegments.isEmpty) return const SizedBox.shrink();

    final int activeSeg = _guidedController.activeSegmentIndex;
    final bool done = _guidedController.isCompleted;

    final List<Widget> segmentWidgets = [];
    for (int si = 0; si < _currentWordSegments.length; si++) {
      final seg = _currentWordSegments[si];
      final bool isActiveSeg = !done && si == activeSeg;

      final List<Widget> letterChips = [];
      for (int li = 0; li < seg.letters.length; li++) {
        final shaped = seg.letters[li];
        letterChips.add(
          InkWell(
            onTap: () => _speaker.speak(shaped.letter),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isActiveSeg ? Colors.teal.withValues(alpha: 0.08) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isActiveSeg ? Colors.teal.shade300 : Colors.grey.shade300,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    shaped.displayGlyph,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    shaped.position.englishLabel,
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade700),
                  ),
                ],
              ),
            ),
          ),
        );
        if (li < seg.letters.length - 1) {
          letterChips.add(
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                '+',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.teal.shade600,
                ),
              ),
            ),
          );
        }
      }

      segmentWidgets.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: isActiveSeg
                ? Border.all(color: Colors.teal.withValues(alpha: 0.45), width: 1.5)
                : null,
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: letterChips),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: segmentWidgets,
      ),
    );
  }

  Widget _buildStepHintBadge() {
    final guide = _guidedController.guide;
    if (guide == null || guide.isEmpty) return const SizedBox.shrink();

    final String label;
    final Color bgColor;
    final Color fgColor;

    if (_guidedController.isCompleted) {
      label = 'Completed!';
      bgColor = Colors.green.shade50;
      fgColor = Colors.green.shade800;
    } else {
      final int totalSegs = guide.segments.length;
      final String segPrefix =
          totalSegs > 1 ? 'Part ${_guidedController.activeSegmentIndex + 1}/$totalSegs · ' : '';
      final step = _guidedController.activeStep;
      if (step is GuideDotsStep) {
        final int left = step.dots.length - _guidedController.activeStepFilledDotIndices.length;
        label = '${segPrefix}Tap $left dot${left == 1 ? '' : 's'}';
        bgColor = Colors.deepOrange.shade50;
        fgColor = Colors.deepOrange.shade800;
      } else if (step is GuideStrokeStep) {
        switch (step.stroke.kind) {
          case GuideStrokeKind.body:
            label = '${segPrefix}Trace body';
            break;
          case GuideStrokeKind.sarkesh:
            label = '${segPrefix}Draw sarkesh';
            break;
          case GuideStrokeKind.mark:
            label = '${segPrefix}Draw mark';
            break;
        }
        bgColor = Colors.teal.shade50;
        fgColor = Colors.teal.shade800;
      } else {
        return const SizedBox.shrink();
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fgColor),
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
