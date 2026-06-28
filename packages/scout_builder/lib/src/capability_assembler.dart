import 'manifest_model.dart';

/// Merges capabilities from Tier 1 (inferred) and Tier 2 (annotated).
///
/// Precedence: Tier 2 (annotated) always wins over Tier 1 (inferred).
/// When an annotated capability shares an ID with an inferred one, the
/// annotated version is kept and the inferred version's `routeId` is
/// back-filled if the annotation did not specify one.
class CapabilityAssembler {
  List<ManifestCapability> assemble({
    required List<ManifestCapability> inferred,
    required List<ManifestCapability> annotated,
  }) {
    // Index inferred capabilities by ID for O(1) lookup.
    final inferredById = <String, ManifestCapability>{
      for (final c in inferred) c.id: c,
    };

    final result = <String, ManifestCapability>{};

    // Tier 2 wins — add all annotated capabilities first.
    for (final cap in annotated) {
      final matchingInferred = inferredById[cap.id];
      if (matchingInferred != null && cap.routeId == null) {
        // Back-fill routeId from inferred match so the graph stays connected.
        result[cap.id] = cap.copyWith(routeId: matchingInferred.routeId);
      } else {
        result[cap.id] = cap;
      }
    }

    // Add inferred capabilities that have no annotated counterpart.
    for (final cap in inferred) {
      if (!result.containsKey(cap.id)) {
        result[cap.id] = cap;
      }
    }

    final sorted = result.values.toList()..sort((a, b) => a.id.compareTo(b.id));

    return sorted;
  }
}
