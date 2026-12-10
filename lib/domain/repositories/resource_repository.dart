import '../models/wellness_resource.dart';
import 'save_outcome.dart';

abstract interface class ResourceRepository {
  /// All resources, crisis support first. Emits the copy bundled with the
  /// app at once (so it works offline and on first launch), then any
  /// updates from the resources collection.
  Stream<List<WellnessResource>> watchResources();

  /// Ids of the resources the user saved.
  Stream<Set<String>> watchSaved();

  Future<SaveOutcome> save(String resourceId);

  Future<SaveOutcome> unsave(String resourceId);

  /// Removes every saved resource (after the user confirms).
  Future<SaveOutcome> clearSaved();
}
