import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/services/wellness/vader.dart';

void main() {
  final vader = Vader.fromTsv(
    File('assets/nlp/vader_lexicon.tsv').readAsStringSync(),
  );

  test("loads the full lexicon", () {
    // 7520 lines; 14 tokens appear twice and, as in vaderSentiment, the
    // later value wins.
    expect(vader.size, 7506);
  });

  // Reference compound scores from the vaderSentiment README.
  const reference = {
    'VADER is smart, handsome, and funny.': 0.8316,
    'VADER is smart, handsome, and funny!': 0.8439,
    'VADER is very smart, handsome, and funny.': 0.8545,
    'VADER is VERY SMART, handsome, and FUNNY.': 0.9227,
    'VADER is VERY SMART, handsome, and FUNNY!!!': 0.9342,
    'VADER is not smart, handsome, nor funny.': -0.7424,
    'The book was good.': 0.4404,
    'At least it isn\'t a horrible book.': 0.431,
    'The book was only kind of good.': 0.3832,
    'The plot was good, but the characters are uncompelling and the dialog '
            'is not great.':
        -0.7042,
    'Today SUX!': -0.5461,
    'Today only kinda sux! But I\'ll get by, lol': 0.5249,
    'Make sure you :) or :D today!': 0.8633,
    'Not bad at all': 0.431,
  };

  for (final MapEntry(key: text, value: expected) in reference.entries) {
    test('matches the reference: $text', () {
      expect(vader.compound(text), closeTo(expected, 0.0001));
    });
  }

  test('paragraphs average their sentences', () {
    const text = 'Exams were awful. The walk afterwards was lovely.';
    expect(
      vader.paragraphCompound(text),
      closeTo(
        (vader.compound('Exams were awful.') +
                vader.compound('The walk afterwards was lovely.')) /
            2,
        1e-9,
      ),
    );
    expect(vader.paragraphCompound('   '), 0);
    expect(vader.compound(''), 0);
  });
}
