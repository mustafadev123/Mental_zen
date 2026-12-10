import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/models/app_config.dart';
import 'package:mental_zen/domain/services/telemetry.dart';

void main() {
  test('remote values outside safe ranges fall back to the defaults', () {
    final ok = AppConfig.fromValues(
      modelEnabled: false,
      minScore: 0.5,
      minEntries: 8,
    );
    expect(ok.insightsModelEnabled, isFalse);
    expect(ok.wellnessMinScore, 0.5);
    expect(ok.wellnessMinEntries, 8);

    final bad = AppConfig.fromValues(
      modelEnabled: true,
      minScore: 0,
      minEntries: 1,
    );
    expect(bad.wellnessMinScore, AppConfig.defaults.wellnessMinScore);
    expect(bad.wellnessMinEntries, AppConfig.defaults.wellnessMinEntries);
    expect(AppConfig.defaults.toDefaults().keys, {
      'insights_model_enabled',
      'wellness_min_score',
      'wellness_min_entries',
    });
  });

  test('crash reports keep the error type, never its message', () {
    final scrubbed = ScrubbedError(
      FormatException('Bad entry: "I felt awful after the exam"'),
    );
    expect(scrubbed.type, 'FormatException');
    expect(scrubbed.toString(), isNot(contains('exam')));
  });

  test('analytics events are plain feature names', () {
    final ids = AppEvent.values.map((e) => e.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    for (final id in ids) {
      expect(id, matches(RegExp(r'^[a-z][a-z_]{2,39}$')));
    }
  });
}
