/// A station offered in the autocomplete list.
///
/// [isReachable] is false when Arriva serves no connection from the currently
/// chosen departure station to this one. Such entries are still listed — it is
/// useful to see that the stop exists and simply is not connected — but they
/// are rendered as disabled and cannot be picked.
class StationSuggestion {
  final String name;
  final bool isReachable;

  const StationSuggestion({
    required this.name,
    required this.isReachable,
  });
}

/// How a station field decides which suggestions are selectable.
enum StationFieldMode {
  /// Every station, unfiltered — the origin field.
  all,

  /// Only stations Arriva links from the station in the origin controller.
  reachableFrom,

  /// Only stations that link to *both* endpoints, i.e. plausible change points.
  transferHub,
}
