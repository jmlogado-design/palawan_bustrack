import 'package:flutter/material.dart';

import '../utils/constants.dart';
import '../utils/palawan_routes.dart';

/// Barangay chooser, grouped by MUNICIPALITY.
///
/// ROUND-19 - requested: "on the from/to barangays make it by municipality
/// category ... group the barangay into its municipality for easy navigation".
///
/// A flat dropdown of 60+ barangays is unusable on a phone: the passenger has
/// to scroll a list that mixes Puerto Princesa with Bataraza. This picker shows
/// one heading per municipality - in the order the bus actually drives - and the
/// barangays underneath. It is a pushed page, so it cannot be flicked away
/// mid-scroll, and it has a search box for the "I know the name" case.
///
/// Nothing was added to the data: the picker lists exactly the barangays that
/// were already in [PalawanRoutes.barangaysByRoute], just grouped.
Future<String?> showBarangayPicker(
  BuildContext context, {
  required String title,
  required String direction,
  String? exclude,
}) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      fullscreenDialog: true,
      builder: (_) => _BarangayPickerPage(
        title: title,
        direction: direction,
        exclude: exclude,
      ),
    ),
  );
}

class _BarangayPickerPage extends StatefulWidget {
  const _BarangayPickerPage({
    required this.title,
    required this.direction,
    this.exclude,
  });

  final String title;
  final String direction;

  /// The other end, when picking "To". Choosing the same stop is impossible.
  final String? exclude;

  @override
  State<_BarangayPickerPage> createState() => _BarangayPickerPageState();
}

class _BarangayPickerPageState extends State<_BarangayPickerPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final grouped = PalawanRoutes.barangaysByMunicipality(widget.direction);
    final q = _query.trim().toLowerCase();

    // Filter, but keep the municipality headings.
    final filtered = <String, List<String>>{};
    grouped.forEach((municipality, stops) {
      final matches = stops.where((s) {
        if (widget.exclude != null && s == widget.exclude) return false;
        if (q.isEmpty) return true;
        return s.toLowerCase().contains(q) ||
            municipality.toLowerCase().contains(q);
      }).toList();
      if (matches.isNotEmpty) filtered[municipality] = matches;
    });

    final total = filtered.values.fold<int>(0, (a, b) => a + b.length);

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        title: Text(widget.title),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search barangay or municipality',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ),
      ),
      body: total == 0
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No barangay matches that search.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                for (final entry in filtered.entries) ...[
                  _MunicipalityHeader(
                    municipality: entry.key,
                    count: entry.value.length,
                  ),
                  for (final stop in entry.value)
                    _BarangayTile(
                      name: stop,
                      municipality: entry.key,
                      onTap: () => Navigator.of(context).pop(stop),
                    ),
                ],
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text(
                    'Stops are listed in the order this bus drives them. '
                    'The pickup point is the barangay centre on the highway.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MunicipalityHeader extends StatelessWidget {
  const _MunicipalityHeader({required this.municipality, required this.count});

  final String municipality;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.primary.withValues(alpha: 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      child: Row(
        children: [
          const Icon(Icons.location_city, size: 16, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              municipality,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: AppColors.primary,
              ),
            ),
          ),
          Text(
            '$count',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _BarangayTile extends StatelessWidget {
  const _BarangayTile({
    required this.name,
    required this.municipality,
    required this.onTap,
  });

  final String name;
  final String municipality;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceSolid,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              const Icon(Icons.place_outlined,
                  size: 18, color: AppColors.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right,
                  size: 18, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A read-only field that shows the chosen barangay plus its municipality, and
/// opens [showBarangayPicker] when tapped. Used for "From" and "To".
class BarangayField extends StatelessWidget {
  const BarangayField({
    super.key,
    required this.label,
    required this.icon,
    required this.hint,
    required this.direction,
    required this.selected,
    required this.onChanged,
    this.exclude,
  });

  final String label;
  final IconData icon;
  final String hint;
  final String direction;
  final String? selected;
  final ValueChanged<String?> onChanged;
  final String? exclude;

  @override
  Widget build(BuildContext context) {
    final hasValue = selected != null && selected!.isNotEmpty;
    final municipality =
        hasValue ? PalawanRoutes.municipalityNameOf(selected!) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            final picked = await showBarangayPicker(
              context,
              title: hasValue
                  ? 'Change $label'.toLowerCase() == 'change from'
                      ? 'Change pickup barangay'
                      : 'Change destination barangay'
                  : (label == 'From'
                      ? 'Pickup barangay'
                      : 'Destination barangay'),
              direction: direction,
              exclude: exclude,
            );
            if (picked != null) onChanged(picked);
          },
          child: InputDecorator(
            isEmpty: !hasValue,
            decoration: InputDecoration(
              prefixIcon: Icon(icon),
              suffixIcon: const Icon(Icons.keyboard_arrow_down),
              hintText: hint,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.primary),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: hasValue
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        selected!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        municipality!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}
