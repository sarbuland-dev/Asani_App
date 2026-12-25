import 'dart:async';

import 'package:asani_core/asani_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:asani_ui/asani_ui.dart';
import '../../data/providers.dart';
import '../clinic/clinic_card.dart';
import '../home/city_sheet.dart' show kLiveCity;
import '../../core/widgets/error_state.dart';
import 'line_search_field.dart';
import '../../core/widgets/bottom_clearance.dart';
import '../../core/router/line_page.dart';
import '../../data/keep_data.dart';

/// S-06 search: clinic name or area, filters as you type (250 ms debounce).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery = '', this.embedded = false});
  final String initialQuery;

  /// Inside the Clinics | Doctors tabs (D-31): the tab screen has the back button.
  final bool embedded;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  late String _query = widget.initialQuery;
  Timer? _debounce;

  /// From the first letter until the answer: the line under the text waves and the old cards are dimmed.
  bool _busy = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      setState(() {
        _query = v;
        _busy = false;
      });
    });
    setState(() => _busy = true);
  }

  void _setQuery(String q) {
    _debounce?.cancel();
    _controller.value = TextEditingValue(text: q, selection: TextSelection.collapsed(offset: q.length));
    setState(() {
      _query = q;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final city = ref.watch(selectedCityProvider);
    final clinicsAsync = ref.watch(clinicsProvider(city));
    final all = clinicsAsync.value ?? const <Clinic>[];
    final areas = (all.map((c) => c.area).toSet().toList()..sort());
    // D-50 "Recent": clinics this account booked before, latest first.
    final recent = (ref.watch(recentClinicsProvider).value ?? const <Clinic>[]).take(3).toList();
    final q = _query.trim();
    final results = all.where((c) => c.matches(_query)).toList();
    final status = _busy
        ? 'Searching…'
        : q.isEmpty || !clinicsAsync.hasValue
            ? 'Clinics in $city'
            : "${results.length} ${results.length == 1 ? 'clinic matches' : 'clinics match'} '$q'";

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kStatusBarLight,
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Board P2 S-06 (D-109): back button, then the text on its line, straight on the green.
            Container(
              decoration: AppColors.headerBox(Radii.header),
              child: SafeArea(
                bottom: false,
                child: Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.screen, Gap.md),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const HeaderBackButton(),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: LineEnd(shape: LineShape.under, way: const [195, 240, 379], child: LineSearchField(
                    controller: _controller,
                    hint: 'Clinic name or area',
                    busy: _busy,
                    autofocus: widget.initialQuery.isEmpty,
                    onChanged: _onChanged,
                    onClear: () => _setQuery(''),
                  )),
                ),
              ]),
              const SizedBox(height: Gap.sm),
              Padding(
                padding: const EdgeInsets.only(left: 56 + 31),
                child: Text(status,
                    style: AppText.labelSmall.copyWith(color: AppColors.onPrimaryMuted, fontSize: 13)),
              ),
              ]),
                ),
              ),
            ),
            if (recent.isNotEmpty)
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: Gap.screen, vertical: 2), // chips keep 48 dp
                  children: [
                    Center(child: Text('Recent', style: AppText.labelMedium.copyWith(color: AppColors.textSecondary))),
                    const SizedBox(width: Gap.sm),
                    for (final c in recent)
                      Padding(
                        padding: const EdgeInsets.only(right: Gap.sm),
                        child: ActionChip(
                          label: Text(c.name),
                          backgroundColor: AppColors.raised,
                          side: BorderSide(color: AppColors.raised),
                          shape: const StadiumBorder(),
                          onPressed: () => _setQuery(c.name),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: clinicsAsync.show(
                loading: () => LoadingArea(onRetry: () => ref.invalidate(clinicsProvider(city))),
                error: (e) => ErrorState(error: e, onRetry: () => ref.invalidate(clinicsProvider(city))),
                data: (_) => results.isEmpty
                    ? SingleChildScrollView(
                        padding: EdgeInsets.only(bottom: bottomClearance(context)),
                        child: Column(children: [
                          EmptyState(
                            icon: Icons.search_off_rounded,
                            title: _query.trim().isEmpty ? 'No clinics match' : "No clinic found for '${_query.trim()}'",
                            message: 'Check the spelling, or search by area name.',
                          ),
                          // Nothing in this city: offer cities where the search does match.
                          _OtherCities(query: _query, city: city),
                          Wrap(
                            spacing: Gap.sm,
                            runSpacing: Gap.sm,
                            alignment: WrapAlignment.center,
                            children: [
                              for (final a in areas)
                                ActionChip(
                                  label: Text(a),
                                  onPressed: () => _setQuery(a),
                                ),
                            ],
                          ),
                        ]),
                      )
                    : ListView(
                        padding: EdgeInsets.fromLTRB(Gap.screen, Gap.sm, Gap.screen, bottomClearance(context)),
                        children: [
                          for (final (i, c) in results.indexed)
                            SearchResultIn(
                                key: ValueKey(c.id), index: i, run: _query, dim: _busy, child: ClinicCard(clinic: c, highlight: _query, position: i)),
                        ],
                      ),
              ),
            ),
          ],
        ),
    ));
  }
}

/// Empty search: other cities with matching clinics; tapping one switches the city.
class _OtherCities extends ConsumerWidget {
  const _OtherCities({required this.query, required this.city});
  final String query;
  final String city;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (query.trim().isEmpty) return const SizedBox.shrink();
    // D-64: only the live city is offered.
    final cities = (ref.watch(citiesProvider).value ?? const <String>[]).where((c) => c != city && c == kLiveCity);
    final hits = <(String, int)>[];
    for (final c in cities) {
      final n = (ref.watch(clinicsProvider(c)).value ?? const <Clinic>[]).where((x) => x.matches(query)).length;
      if (n > 0) hits.add((c, n));
    }
    if (hits.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(Gap.md),
      child: Column(children: [
        const Text('Found in other cities:'),
        Wrap(spacing: Gap.sm, children: [
          for (final (c, n) in hits)
            ActionChip(
              label: Text('$c ($n)'),
              onPressed: () => ref.read(authRepositoryProvider).setCity(c),
            ),
        ]),
      ]),
    );
  }
}
