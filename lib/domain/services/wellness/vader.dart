import 'dart:math' as math;

/// VADER sentiment (Hutto & Gilbert, 2014), ported from vaderSentiment 3.3
/// (MIT). Pure Dart so it runs on the device and in evaluation tools.
///
/// Rules kept: lexicon valence, booster/dampener words, ALL-CAPS emphasis,
/// negation within three words ("never so", "without doubt"), "least",
/// "but" re-weighting, special idioms and multi-word dampeners ("kind of"),
/// and ! / ? emphasis. Not ported: emoji-to-text descriptions.
class Vader {
  Vader(this._lexicon);

  /// Parses vader_lexicon.tsv (token TAB mean valence per line).
  factory Vader.fromTsv(String tsv) {
    final lexicon = <String, double>{};
    for (final line in tsv.split('\n')) {
      final tab = line.indexOf('\t');
      if (tab <= 0) continue;
      final value = double.tryParse(line.substring(tab + 1).trim());
      if (value != null) lexicon[line.substring(0, tab)] = value;
    }
    return Vader(lexicon);
  }

  final Map<String, double> _lexicon;

  int get size => _lexicon.length;

  static const double _bIncr = 0.293;
  static const double _bDecr = -0.293;
  static const double _cIncr = 0.733;
  static const double _nScalar = -0.74;

  static const Set<String> _negate = {
    'aint', 'arent', 'cannot', 'cant', 'couldnt', 'darent', 'didnt', //
    'doesnt', "ain't", "aren't", "can't", "couldn't", "daren't", "didn't",
    "doesn't", 'dont', 'hadnt', 'hasnt', 'havent', 'isnt', 'mightnt',
    'mustnt', 'neither', "don't", "hadn't", "hasn't", "haven't", "isn't",
    "mightn't", "mustn't", 'neednt', "needn't", 'never', 'none', 'nope',
    'nor', 'not', 'nothing', 'nowhere', 'oughtnt', 'shant', 'shouldnt',
    'uhuh', 'wasnt', 'werent', "oughtn't", "shan't", "shouldn't", 'uh-uh',
    "wasn't", "weren't", 'without', 'wont', 'wouldnt', "won't", "wouldn't",
    'rarely', 'seldom', 'despite',
  };

  static const Map<String, double> _boosters = {
    'absolutely': _bIncr, 'amazingly': _bIncr, 'awfully': _bIncr, //
    'completely': _bIncr, 'considerable': _bIncr, 'considerably': _bIncr,
    'decidedly': _bIncr, 'deeply': _bIncr, 'effing': _bIncr,
    'enormous': _bIncr, 'enormously': _bIncr, 'entirely': _bIncr,
    'especially': _bIncr, 'exceptional': _bIncr, 'exceptionally': _bIncr,
    'extreme': _bIncr, 'extremely': _bIncr, 'fabulously': _bIncr,
    'flipping': _bIncr, 'flippin': _bIncr, 'frackin': _bIncr,
    'fracking': _bIncr, 'fricking': _bIncr, 'frickin': _bIncr,
    'frigging': _bIncr, 'friggin': _bIncr, 'fully': _bIncr,
    'fuckin': _bIncr, 'fucking': _bIncr, 'fuggin': _bIncr,
    'fugging': _bIncr, 'greatly': _bIncr, 'hella': _bIncr,
    'highly': _bIncr, 'hugely': _bIncr, 'incredible': _bIncr,
    'incredibly': _bIncr, 'intensely': _bIncr, 'major': _bIncr,
    'majorly': _bIncr, 'more': _bIncr, 'most': _bIncr,
    'particularly': _bIncr, 'purely': _bIncr, 'quite': _bIncr,
    'really': _bIncr, 'remarkably': _bIncr, 'so': _bIncr,
    'substantially': _bIncr, 'thoroughly': _bIncr, 'total': _bIncr,
    'totally': _bIncr, 'tremendous': _bIncr, 'tremendously': _bIncr,
    'uber': _bIncr, 'unbelievably': _bIncr, 'unusually': _bIncr,
    'utter': _bIncr, 'utterly': _bIncr, 'very': _bIncr,
    'almost': _bDecr, 'barely': _bDecr, 'hardly': _bDecr,
    'just enough': _bDecr, 'kind of': _bDecr, 'kinda': _bDecr,
    'kindof': _bDecr, 'kind-of': _bDecr, 'less': _bDecr, 'little': _bDecr,
    'marginal': _bDecr, 'marginally': _bDecr, 'occasional': _bDecr,
    'occasionally': _bDecr, 'partly': _bDecr, 'scarce': _bDecr,
    'scarcely': _bDecr, 'slight': _bDecr, 'slightly': _bDecr,
    'somewhat': _bDecr, 'sort of': _bDecr, 'sorta': _bDecr,
    'sortof': _bDecr, 'sort-of': _bDecr,
  };

  static const String _punctuation = '!"#\$%&\'()*+,-./:;<=>?@[\\]^_`{|}~';

  static String _stripPunctuation(String token) {
    var start = 0;
    var end = token.length;
    while (start < end && _punctuation.contains(token[start])) {
      start++;
    }
    while (end > start && _punctuation.contains(token[end - 1])) {
      end--;
    }
    final stripped = token.substring(start, end);
    // Short tokens (emoticons like ":)") are kept as they are.
    return stripped.length <= 2 ? token : stripped;
  }

  static bool _isUpper(String word) =>
      word.toUpperCase() == word && word.toLowerCase() != word;

  static bool _negated(String word) {
    final lower = word.toLowerCase();
    return _negate.contains(lower) || lower.contains("n't");
  }

  /// Compound score in [-1, 1] for one sentence or short text.
  double compound(String text) => scores(text).compound;

  /// Mean compound over sentences, for paragraphs (as the VADER authors
  /// recommend for longer text). 0 when there is no text.
  double paragraphCompound(String text) {
    final sentences = text
        .split(RegExp(r'(?<=[.!?])\s+|\n+'))
        .where((s) => s.trim().isNotEmpty)
        .toList();
    if (sentences.isEmpty) return 0;
    var total = 0.0;
    for (final sentence in sentences) {
      total += compound(sentence);
    }
    return total / sentences.length;
  }

  VaderScores scores(String text) {
    final words = [
      for (final token in text.split(RegExp(r'\s+')))
        if (token.isNotEmpty) _stripPunctuation(token),
    ];
    final upper = words.where(_isUpper).length;
    final capDiff = upper > 0 && upper < words.length;

    final sentiments = <double>[];
    for (var i = 0; i < words.length; i++) {
      final lower = words[i].toLowerCase();
      if (_boosters.containsKey(lower)) {
        sentiments.add(0);
        continue;
      }
      if (i < words.length - 1 &&
          lower == 'kind' &&
          words[i + 1].toLowerCase() == 'of') {
        sentiments.add(0);
        continue;
      }
      sentiments.add(_valence(words, i, capDiff));
    }
    _butCheck(words, sentiments);
    return _score(sentiments, text);
  }

  double _valence(List<String> words, int i, bool capDiff) {
    final item = words[i];
    final lower = item.toLowerCase();
    final base = _lexicon[lower];
    if (base == null) return 0;
    var valence = base;
    if (lower == 'no' &&
        i != words.length - 1 &&
        _lexicon.containsKey(words[i + 1].toLowerCase())) {
      valence = 0;
    }
    String at(int j) => words[j].toLowerCase();
    if ((i > 0 && at(i - 1) == 'no') ||
        (i > 1 && at(i - 2) == 'no') ||
        (i > 2 &&
            at(i - 3) == 'no' &&
            (at(i - 1) == 'or' || at(i - 1) == 'nor'))) {
      valence = base * _nScalar;
    }
    if (_isUpper(item) && capDiff) {
      valence += valence > 0 ? _cIncr : -_cIncr;
    }
    for (var start = 0; start < 3; start++) {
      if (i > start && !_lexicon.containsKey(at(i - (start + 1)))) {
        var s = _scalar(words[i - (start + 1)], valence, capDiff);
        if (start == 1 && s != 0) s *= 0.95;
        if (start == 2 && s != 0) s *= 0.9;
        valence += s;
        valence = _negationCheck(valence, words, start, i);
        if (start == 2) valence = _idiomsCheck(valence, words, i);
      }
    }
    return _leastCheck(valence, words, i);
  }

  static const Map<String, double> _specialCases = {
    'the shit': 3,
    'the bomb': 3,
    'bad ass': 1.5,
    'badass': 1.5,
    'bus stop': 0,
    'yeah right': -2,
    'kiss of death': -1.5,
    'to die for': 3,
    'beating heart': 3.1,
    'broken heart': -2.9,
  };

  /// Idioms override the word's valence; multi-word boosters before it
  /// ("kind of good") adjust it. Only reached when i >= 3.
  static double _idiomsCheck(double valence, List<String> words, int i) {
    String at(int j) => words[j].toLowerCase();
    final oneZero = '${at(i - 1)} ${at(i)}';
    final twoOneZero = '${at(i - 2)} ${at(i - 1)} ${at(i)}';
    final twoOne = '${at(i - 2)} ${at(i - 1)}';
    final threeTwoOne = '${at(i - 3)} ${at(i - 2)} ${at(i - 1)}';
    final threeTwo = '${at(i - 3)} ${at(i - 2)}';
    for (final sequence in [
      oneZero,
      twoOneZero,
      twoOne,
      threeTwoOne,
      threeTwo,
    ]) {
      final special = _specialCases[sequence];
      if (special != null) {
        valence = special;
        break;
      }
    }
    if (words.length - 1 > i) {
      valence = _specialCases['${at(i)} ${at(i + 1)}'] ?? valence;
    }
    if (words.length - 1 > i + 1) {
      valence = _specialCases['${at(i)} ${at(i + 1)} ${at(i + 2)}'] ?? valence;
    }
    for (final nGram in [threeTwoOne, threeTwo, twoOne]) {
      valence += _boosters[nGram] ?? 0;
    }
    return valence;
  }

  static double _scalar(String word, double valence, bool capDiff) {
    var scalar = _boosters[word.toLowerCase()] ?? 0;
    if (scalar != 0 && valence < 0) scalar *= -1;
    if (scalar != 0 && _isUpper(word) && capDiff) {
      scalar += valence > 0 ? _cIncr : -_cIncr;
    }
    return scalar;
  }

  static double _negationCheck(
    double valence,
    List<String> words,
    int start,
    int i,
  ) {
    String at(int j) => words[j].toLowerCase();
    bool soOrThis(String w) => w == 'so' || w == 'this';
    switch (start) {
      case 0:
        if (_negated(at(i - 1))) return valence * _nScalar;
      case 1:
        if (at(i - 2) == 'never' && soOrThis(at(i - 1))) return valence * 1.25;
        if (at(i - 2) == 'without' && at(i - 1) == 'doubt') return valence;
        if (_negated(at(i - 2))) return valence * _nScalar;
      case 2:
        if (at(i - 3) == 'never' &&
            (soOrThis(at(i - 2)) || soOrThis(at(i - 1)))) {
          return valence * 1.25;
        }
        if (at(i - 3) == 'without' &&
            (at(i - 2) == 'doubt' || at(i - 1) == 'doubt')) {
          return valence;
        }
        if (_negated(at(i - 3))) return valence * _nScalar;
    }
    return valence;
  }

  double _leastCheck(double valence, List<String> words, int i) {
    String at(int j) => words[j].toLowerCase();
    if (i > 1 && !_lexicon.containsKey(at(i - 1)) && at(i - 1) == 'least') {
      if (at(i - 2) != 'at' && at(i - 2) != 'very') return valence * _nScalar;
    } else if (i > 0 &&
        !_lexicon.containsKey(at(i - 1)) &&
        at(i - 1) == 'least') {
      return valence * _nScalar;
    }
    return valence;
  }

  static void _butCheck(List<String> words, List<double> sentiments) {
    final index = words.indexWhere((w) => w.toLowerCase() == 'but');
    if (index < 0) return;
    for (var j = 0; j < sentiments.length; j++) {
      if (j < index) sentiments[j] *= 0.5;
      if (j > index) sentiments[j] *= 1.5;
    }
  }

  static double _punctuationEmphasis(String text) {
    final exclamations = math.min('!'.allMatches(text).length, 4);
    final questions = '?'.allMatches(text).length;
    final q = questions > 1 ? (questions <= 3 ? questions * 0.18 : 0.96) : 0;
    return exclamations * 0.292 + q;
  }

  static VaderScores _score(List<double> sentiments, String text) {
    if (sentiments.isEmpty) return const VaderScores(0, 0, 0, 0);
    var sum = sentiments.fold<double>(0, (a, b) => a + b);
    final emphasis = _punctuationEmphasis(text);
    if (sum > 0) sum += emphasis;
    if (sum < 0) sum -= emphasis;
    final compound = (sum / math.sqrt(sum * sum + 15)).clamp(-1.0, 1.0);

    var pos = 0.0;
    var neg = 0.0;
    var neu = 0;
    for (final s in sentiments) {
      if (s > 0) pos += s + 1;
      if (s < 0) neg += s - 1;
      if (s == 0) neu++;
    }
    if (pos > neg.abs()) {
      pos += emphasis;
    } else if (pos < neg.abs()) {
      neg -= emphasis;
    }
    final total = pos + neg.abs() + neu;
    if (total == 0) return VaderScores(compound, 0, 0, 0);
    return VaderScores(
      compound,
      (pos / total).abs(),
      (neg / total).abs(),
      (neu / total).abs(),
    );
  }
}

class VaderScores {
  const VaderScores(this.compound, this.positive, this.negative, this.neutral);

  final double compound;
  final double positive;
  final double negative;
  final double neutral;
}
