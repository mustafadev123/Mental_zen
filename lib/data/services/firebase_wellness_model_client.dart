import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../../domain/services/wellness/wellness_model.dart';

class FirebaseWellnessModelClient implements WellnessModelClient {
  FirebaseWellnessModelClient(this._functions);

  final FirebaseFunctions _functions;

  @override
  Future<WellnessModelReply> analyze(List<Map<String, Object?>> entries) async {
    try {
      final result = await _functions
          .httpsCallable(
            'analyzeWellnessEntries',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
          )
          .call<Map<String, Object?>>({'entries': entries});
      final data = result.data;
      return WellnessModelReply(
        crisis: data['crisis'] == true,
        cards: (data['cards'] as List<Object?>?) ?? const [],
      );
    } on FirebaseFunctionsException catch (e) {
      // Debug builds only; the code and message carry no journal text.
      if (kDebugMode) {
        debugPrint('analyzeWellnessEntries failed: ${e.code} ${e.message}');
      }
      throw WellnessModelException(switch (e.code) {
        'failed-precondition' => WellnessModelFailure.off,
        'permission-denied' => WellnessModelFailure.notAllowed,
        _ => WellnessModelFailure.unavailable,
      });
    } catch (e) {
      if (kDebugMode) {
        debugPrint('analyzeWellnessEntries failed: ${e.runtimeType} $e');
      }
      throw const WellnessModelException(WellnessModelFailure.unavailable);
    }
  }
}
