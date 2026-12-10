import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/services/wellness/redactor.dart';

void main() {
  test('removes contact details and numbers', () {
    final r = Redactor.redact(
      'Email me at sam.lee@uni.edu or see https://example.com/x, '
      'call +1 (404) 555-0199, ping @samlee. Slept 5 hours on 12/08.',
    );
    expect(r.text, isNot(contains('@uni')));
    expect(r.text, isNot(contains('example.com')));
    expect(r.text, isNot(contains('555')));
    expect(r.text, isNot(contains('samlee')));
    expect(r.text, isNot(matches(RegExp(r'\d'))));
    expect(r.counts[PiiKind.email], 1);
    expect(r.counts[PiiKind.url], 1);
    expect(r.counts[PiiKind.phone], 1);
    expect(r.counts[PiiKind.handle], 1);
    expect(r.counts[PiiKind.number], 2);
  });

  test('removes names and places, keeps ordinary words', () {
    final r = Redactor.redact(
      'Had coffee with Sarah Lee at Starbucks in Atlanta. '
      'Mom called on Monday and I felt better. Exams were rough.',
    );
    expect(r.text, isNot(contains('Sarah')));
    expect(r.text, isNot(contains('Lee')));
    expect(r.text, isNot(contains('Starbucks')));
    expect(r.text, isNot(contains('Atlanta')));
    expect(r.text, contains('Mom called on Monday and I felt better.'));
    expect(r.text, contains('Exams were rough.'));
    expect(r.text, contains('[NAME]'));
    expect(r.text, contains('in [PLACE]'));
  });

  test('a name starting a sentence is still removed', () {
    final r = Redactor.redact('Priya came over. We talked for hours.');
    expect(r.text, '[NAME] came over. We talked for hours.');
  });

  test('text without personal details is unchanged', () {
    const text = 'Today I felt calm and slept well.';
    final r = Redactor.redact(text);
    expect(r.text, text);
    expect(r.total, 0);
  });
}
