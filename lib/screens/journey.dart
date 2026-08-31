import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../bloc/global/global_bloc.dart';
import '../bloc/journey/journey_bloc.dart';
import '../models/journey.dart';
import '../services/backend_service.dart';
import '../util/failure.dart';
import '../util/journey_planner.dart';
import '../util/parser.dart';
import '../widgets/ap_journey_card.dart';
import '../widgets/loading_indicator.dart';

class JourneyScreenArgs {
  final Journey journey;
  final DateTime date;

  const JourneyScreenArgs({required this.journey, required this.date});
}

class JourneyScreen extends StatelessWidget {
  final JourneyScreenArgs args;
  const JourneyScreen({Key? key, required this.args}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => JourneyBloc(
        journey: args.journey,
        date: args.date,
        globalBloc: GlobalBloc.instance,
        backendService: BackendService.instance,
      ),
      child: _JourneyScreen(journey: args.journey),
    );
  }
}

class _JourneyScreen extends StatelessWidget {
  final Journey journey;
  const _JourneyScreen({Key? key, required this.journey}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<JourneyBloc, JourneyState>(
      builder: (context, state) {
        final JourneyBloc bloc = context.read<JourneyBloc>();

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${journey.from} → ${journey.destination}',
                  style: const TextStyle(fontSize: 15),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'prestop: ${journey.transfer}',
                  style: const TextStyle(fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            actions: [
              IconButton(
                // Matches the timetable screen's favourite control.
                icon: Icon(
                  state.isFavorite
                      ? CupertinoIcons.heart_solid
                      : CupertinoIcons.heart,
                  color: Colors.red,
                ),
                onPressed: bloc.favorite,
                tooltip: 'Priljubljeno',
              ),
            ],
          ),
          body: Column(
            children: [
              _DateBar(
                date: state.date,
                onChanged: bloc.changeDate,
              ),
              Expanded(child: _body(context, state)),
            ],
          ),
        );
      },
    );
  }

  Widget _body(BuildContext context, JourneyState state) {
    if (state.isLoading) {
      return const Center(
        child: LoadingIndicator(dotRadius: 4, radius: 12),
      );
    }

    if (state.failure is NoRidesFailure) {
      return _Message(
        icon: Icons.search_off,
        title: 'Ni povezav prek te postaje',
        // The reachability list over-reports, so this is an expected answer and
        // the user's next move is a different transfer stop, not a retry.
        detail:
            'Arriva na ta dan ne vozi ${journey.from} → ${journey.transfer} '
            '→ ${journey.destination} z največ '
            '${JourneyPlanner.defaultMaxWaitMinutes ~/ 60} h čakanja.\n'
            'Poskusite drug datum ali drugo prestopno postajo.',
      );
    }

    if (state.failure != null) {
      return const _Message(
        icon: Icons.cloud_off,
        title: 'Napaka pri nalaganju',
        detail: 'Preverite internetno povezavo in poskusite znova.',
      );
    }

    final List<JourneyOption> options = state.options ?? const [];
    if (options.isEmpty) {
      return const _Message(
        icon: Icons.search_off,
        title: 'Ni povezav',
        detail: 'Za ta dan ni najdenih povezav.',
      );
    }

    final int nextIndex = _nextIndex(options, state.date);

    return _JourneyList(
      journey: journey,
      options: options,
      nextIndex: nextIndex,
    );
  }

  /// First connection that has not departed yet, or -1 when browsing a day
  /// other than today.
  int _nextIndex(List<JourneyOption> options, DateTime date) {
    final DateTime now = DateTime.now();
    if (date.year != now.year ||
        date.month != now.month ||
        date.day != now.day) {
      return -1;
    }

    for (int i = 0; i < options.length; i++) {
      final String? start = options[i].leg1.startTime;
      if (start != null && APParser.isBefore(start)) return i;
    }
    return -1;
  }
}

class _DateBar extends StatelessWidget {
  final DateTime date;
  final void Function(DateTime) onChanged;

  const _DateBar({Key? key, required this.date, required this.onChanged})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => onChanged(date.subtract(const Duration(days: 1))),
          ),
          TextButton.icon(
            icon: const Icon(Icons.calendar_today, size: 16),
            label: Text(DateFormat('EEEE, d.M.yyyy', 'sl').format(date)),
            onPressed: () async {
              final DateTime? picked = await showDatePicker(
                context: context,
                initialDate: date,
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (picked != null) onChanged(picked);
            },
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => onChanged(date.add(const Duration(days: 1))),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;

  const _Message({
    Key? key,
    required this.icon,
    required this.title,
    required this.detail,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: Theme.of(context).hintColor),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              detail,
              style: TextStyle(color: Theme.of(context).hintColor),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// The connection list, scrolled to the next departure on open.
///
/// A plain Column inside a scroll view rather than ListView.builder: every card
/// is then laid out, which is what lets [Scrollable.ensureVisible] find a card
/// that starts far below the fold. The lists are short enough (tens of
/// connections) for that to be cheaper than the alternative bookkeeping.
class _JourneyList extends StatefulWidget {
  final Journey journey;
  final List<JourneyOption> options;
  final int nextIndex;

  const _JourneyList({
    Key? key,
    required this.journey,
    required this.options,
    required this.nextIndex,
  }) : super(key: key);

  @override
  State<_JourneyList> createState() => _JourneyListState();
}

class _JourneyListState extends State<_JourneyList> {
  final GlobalKey _nextKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToNext());
  }

  @override
  void didUpdateWidget(covariant _JourneyList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nextIndex != widget.nextIndex ||
        oldWidget.options != widget.options) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToNext());
    }
  }

  void _scrollToNext() {
    if (!mounted) return;
    if (widget.nextIndex < 0) return;
    if (!GlobalBloc.instance.state.automaticScroll) return;

    final BuildContext? target = _nextKey.currentContext;
    if (target == null) return;

    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeInOut,
      alignment: 0.1,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          for (int i = 0; i < widget.options.length; i++)
            APJourneyCard(
              key: i == widget.nextIndex ? _nextKey : null,
              journey: widget.journey,
              option: widget.options[i],
              isNext: i == widget.nextIndex,
            ),
        ],
      ),
    );
  }
}
