part of 'journey_bloc.dart';

@immutable
class JourneyState {
  final bool isLoading;
  final bool initialized;
  final DateTime date;
  final List<JourneyOption>? options;
  final bool isFavorite;
  final Failure? failure;

  const JourneyState({
    required this.isLoading,
    required this.initialized,
    required this.date,
    required this.isFavorite,
    this.options,
    this.failure,
  });

  const JourneyState.initial({required this.date})
      : isLoading = true,
        initialized = false,
        isFavorite = false,
        options = null,
        failure = null;

  /// [failure] is cleared unless explicitly provided, so a stale error cannot
  /// survive into the next successful load.
  JourneyState copyWith({
    bool? isLoading,
    bool? initialized,
    DateTime? date,
    List<JourneyOption>? options,
    bool? isFavorite,
    Failure? failure,
  }) {
    return JourneyState(
      isLoading: isLoading ?? this.isLoading,
      initialized: initialized ?? this.initialized,
      date: date ?? this.date,
      options: options ?? this.options,
      isFavorite: isFavorite ?? this.isFavorite,
      failure: failure,
    );
  }
}
