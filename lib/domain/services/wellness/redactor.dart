/// What a redaction removed.
enum PiiKind {
  email('[EMAIL]'),
  url('[URL]'),
  handle('[HANDLE]'),
  phone('[PHONE]'),
  number('[NUMBER]'),
  place('[PLACE]'),
  name('[NAME]');

  const PiiKind(this.placeholder);

  final String placeholder;
}

class Redaction {
  const Redaction(this.text, this.counts);

  final String text;
  final Map<PiiKind, int> counts;

  int get total => counts.values.fold(0, (a, b) => a + b);
}

/// Removes names, places, numbers, emails, links, handles and phone numbers
/// on the device, before any text may leave it (Analyzer B).
///
/// Names and places have no reliable on-device detector, so this errs
/// toward removing: any capitalized word that is not a common word is
/// treated as a name, and one after "in", "at", "from"... as a place. Over-
/// redaction costs some model quality; under-redaction would leak.
abstract final class Redactor {
  static final _email = RegExp(r'[\w.+-]+@[\w-]+(\.[\w-]+)+');
  static final _url = RegExp(r'(https?://|www\.)\S+', caseSensitive: false);
  static final _handle = RegExp(r'(?<![\w@])@\w{2,}');
  static final _phone = RegExp(r'\+?\d[\d\s().-]{6,}\d');
  static final _number = RegExp(r'\d+(?:[.,:/-]\d+)*(?:st|nd|rd|th)?');
  static final _placeAfter = RegExp(
    r"\b(in|at|from|to|near|visited|visiting|around|into)\s+"
    r"((?:[A-Z][\w'-]*)(?:\s+[A-Z][\w'-]*)*)",
  );
  // Not inside a placeholder such as [PLACE].
  static final _capitalized = RegExp(
    r"(?<!\[)\b[A-Z][\w'-]*(?:\s+(?!\[)[A-Z][\w'-]*)*",
  );
  static final _sentenceStart = RegExp(r'(^|[.!?\n]\s*|["“(]\s*)$');

  /// Capitalized words that are not personal: "I", days, months, family
  /// roles, and common sentence starters.
  static const Set<String> _keep = {
    'i',
    "i'm",
    "i've",
    "i'll",
    "i'd",
    'ok',
    'okay',
    'tv',
    'mom',
    'mum',
    'dad',
    'mother',
    'father',
    'grandma',
    'grandpa',
    'god',
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
    'january',
    'february',
    'march',
    'april',
    'may',
    'june',
    'july',
    'august',
    'september',
    'october',
    'november',
    'december',
    'today',
    'tonight',
    'tomorrow',
    'yesterday',
    'this',
    'that',
    'these',
    'those',
    'the',
    'a',
    'an',
    'my',
    'our',
    'we',
    'you',
    'he',
    'she',
    'they',
    'it',
    "it's",
    'its',
    'there',
    'here',
    'then',
    'now',
    'so',
    'and',
    'but',
    'or',
    'if',
    'when',
    'while',
    'after',
    'before',
    'because',
    'since',
    'although',
    'though',
    'also',
    'still',
    'just',
    'maybe',
    'sometimes',
    'every',
    'all',
    'some',
    'most',
    'no',
    'not',
    'nothing',
    'everything',
    'someone',
    'everyone',
    'what',
    'why',
    'how',
    'who',
    'where',
    'which',
    'feeling',
    'felt',
    'feel',
    'went',
    'got',
    'had',
    'have',
    'was',
    'were',
    'is',
    'am',
    'are',
    'did',
    'do',
    'does',
    "didn't",
    "don't",
    "can't",
    'could',
    'would',
    'should',
    'will',
    'woke',
    'slept',
    'spent',
    'tried',
    'need',
    'want',
    'wish',
    'hope',
    'think',
    'thought',
    'really',
    'very',
    'too',
    'again',
    'finally',
    'honestly',
    'anyway',
    'lately',
    'overall',
    'morning',
    'afternoon',
    'evening',
    'night',
    'work',
    'school',
    'class',
    'exams',
    'exam',
    'study',
    'studying',
    'sleep',
    'dinner',
    'lunch',
    'breakfast',
    'weekend',
    'week',
    'day',
    'one',
    'two',
    'first',
    'last',
    'next',
    'good',
    'bad',
    'great',
    'tired',
    'happy',
    'sad',
    'stressed',
    'anxious',
    'calm',
    'grateful',
    'thankful',
    'lol',
    'omg',
    'yes',
    'christmas',
    'thanksgiving',
    'easter',
    'english',
    'covid',
  };

  static Redaction redact(String input) {
    final counts = <PiiKind, int>{};
    var text = input;

    String replace(RegExp pattern, PiiKind kind) {
      return text.replaceAllMapped(pattern, (m) {
        counts[kind] = (counts[kind] ?? 0) + 1;
        return kind.placeholder;
      });
    }

    text = replace(_email, PiiKind.email);
    text = replace(_url, PiiKind.url);
    text = replace(_handle, PiiKind.handle);
    text = replace(_phone, PiiKind.phone);
    text = replace(_number, PiiKind.number);

    text = text.replaceAllMapped(_placeAfter, (m) {
      final words = m[2]!.split(RegExp(r'\s+'));
      if (words.every((w) => _keep.contains(w.toLowerCase()))) return m[0]!;
      counts[PiiKind.place] = (counts[PiiKind.place] ?? 0) + 1;
      return '${m[1]} ${PiiKind.place.placeholder}';
    });

    text = text.replaceAllMapped(_capitalized, (m) {
      final words = m[0]!.split(RegExp(r'\s+'));
      final atStart = _sentenceStart.hasMatch(text.substring(0, m.start));
      // Keep leading common words ("Today Sam..." keeps "Today").
      var first = 0;
      while (first < words.length &&
          _keep.contains(words[first].toLowerCase())) {
        first++;
      }
      if (first == words.length) return m[0]!;
      // A lone unknown word starting a sentence is usually not a name
      // ("Exams", "Walked"); two or more capitalized words are.
      if (atStart &&
          first == 0 &&
          words.length == 1 &&
          _looksCommon(words[0])) {
        return m[0]!;
      }
      counts[PiiKind.name] = (counts[PiiKind.name] ?? 0) + 1;
      final kept = words.take(first).join(' ');
      return kept.isEmpty
          ? PiiKind.name.placeholder
          : '$kept ${PiiKind.name.placeholder}';
    });

    return Redaction(text, counts);
  }

  /// Sentence-initial words ending like ordinary English words are kept;
  /// short or unusual capitalized words are treated as names.
  static bool _looksCommon(String word) {
    final lower = word.toLowerCase();
    return RegExp(
      r'(ing|ed|ly|ness|ment|tion|sion|ful|less|ous|ive|able|ible|al|ies|es|er|est)$',
    ).hasMatch(lower);
  }
}
