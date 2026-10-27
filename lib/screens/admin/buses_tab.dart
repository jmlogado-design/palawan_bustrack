import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../models/bus_model.dart';
import '../../models/bus_type.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../utils/palawan_routes.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/toast_helper.dart';

class BusesTab extends StatelessWidget {
  const BusesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = FirestoreService();
    return StreamBuilder<List<BusModel>>(
      stream: svc.streamBuses(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final buses = snap.data ?? [];

        if (buses.isEmpty) {
          return Scaffold(
            body: const EmptyState(
              icon: Icons.directions_bus_outlined,
              title: 'No buses yet',
              message: 'Tap the + button to add your first bus.',
            ),
            floatingActionButton: FloatingActionButton.extended(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Add Bus'),
              onPressed: () => _addBus(context, svc),
            ),
          );
        }

        return Scaffold(
          body: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: buses.length,
            itemBuilder: (_, i) {
              final b = buses[i];
              final hasDriver = b.driverUsername.trim().isNotEmpty;

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ---------- Header ----------
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                b.plate,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                b.routeName.isEmpty ? b.route : b.routeName,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.skyBlue,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Text(
                            b.busType.shortBadge,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.primaryDeep,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // ---------- Stat chips ----------
                    // Was a Row: on a 360 dp phone the departure chip pushed it
                    // 14 px past the card edge (17 px on some devices). A Wrap
                    // moves a chip to the next line instead of overflowing.
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _statChip(
                          Icons.event_seat,
                          '${b.available}/${b.capacity}',
                          AppColors.success,
                        ),
                        if (b.departureTime != null)
                          _statChip(
                            Icons.schedule,
                            b.departureLabel,
                            AppColors.primary,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // ---------- Driver row ----------
                    Row(
                      children: [
                        Icon(
                          hasDriver
                              ? Icons.person_outline
                              : Icons.person_off_outlined,
                          size: 14,
                          color:
                          hasDriver ? AppColors.success : AppColors.danger,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            hasDriver
                                ? 'Driver: ${b.driverUsername}'
                                : 'Not Assigned',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: hasDriver
                                  ? FontWeight.w600
                                  : FontWeight.w700,
                              color: hasDriver
                                  ? AppColors.textPrimary
                                  : AppColors.danger,
                            ),
                          ),
                        ),
                        if (b.tripActive)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.success,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              '● LIVE',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // ---------- Actions ----------
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _assign(context, b, svc),
                            icon: Icon(
                              hasDriver
                                  ? Icons.swap_horiz
                                  : Icons.person_add_alt,
                              size: 16,
                            ),
                            label: Text(
                              hasDriver ? 'Change Driver' : 'Assign Driver',
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(
                                  color: AppColors.primary, width: 1.4),
                              padding:
                              const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        if (hasDriver) ...[
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () => _clearDriver(context, b, svc),
                            icon: const Icon(Icons.person_remove, size: 16),
                            label: const Text('Clear'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.warning,
                              side: const BorderSide(
                                  color: AppColors.warning, width: 1.4),
                              padding: const EdgeInsets.symmetric(
                                  vertical: 12, horizontal: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: () => _confirmDelete(context, b, svc),
                          icon: const Icon(Icons.delete_outline),
                          color: AppColors.danger,
                          tooltip: 'Delete bus',
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add),
            label: const Text('Add Bus'),
            onPressed: () => _addBus(context, svc),
          ),
        );
      },
    );
  }

  Widget _statChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          // A long departure label ("Oct 27 · 11:45 PM") used to make this chip
          // wider than the card. It now ellipsizes inside the chip.
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ================================================================
  //  Assign / Change Driver (picks from real driver accounts)
  // ================================================================
  Future<void> _assign(
      BuildContext context, BusModel bus, FirestoreService svc) async {
    // 1. Load all drivers
    final drivers = await svc.getAllDrivers();

    // Guard: widget may be unmounted after await
    if (!context.mounted) return;

    if (drivers.isEmpty) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('No Drivers Yet',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: const Text(
            'Create a driver account first from the Users tab, then come back here to assign it to a bus.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    // 2. Get buses to detect double-assignment
    final allBuses = await svc.getAllBuses();

    // Guard: widget may be unmounted after await
    if (!context.mounted) return;

    final assignedMap = <String, String>{}; // username → busPlate
    for (final b in allBuses) {
      if (b.driverUsername.isNotEmpty && b.id != bus.id) {
        assignedMap[b.driverUsername] = b.plate;
      }
    }

    // 3. Show picker dialog
    String? selected =
    bus.driverUsername.isEmpty ? null : bus.driverUsername;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Assign Driver to ${bus.plate}',
              style: const TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 18)),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Choose a driver account:',
                  style:
                  TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selected,
                      hint: const Text('Select driver'),
                      isExpanded: true,
                      dropdownColor: AppColors.surface,
                      icon: const Icon(Icons.keyboard_arrow_down,
                          color: AppColors.primary),
                      items: drivers.map((d) {
                        final takenBy = assignedMap[d.username];
                        final isTaken = takenBy != null;
                        return DropdownMenuItem<String>(
                          value: d.username,
                          enabled: !isTaken,
                          child: Row(
                            children: [
                              Icon(
                                isTaken
                                    ? Icons.person_off_outlined
                                    : Icons.person_outline,
                                size: 18,
                                color: isTaken
                                    ? AppColors.danger
                                    : AppColors.success,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      d.displayName,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: isTaken
                                            ? AppColors.textMuted
                                            : AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      isTaken
                                          ? '@${d.username} · assigned to $takenBy'
                                          : '@${d.username}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isTaken
                                            ? AppColors.danger
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (v) =>
                          setDialogState(() => selected = v),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${drivers.length} driver account${drivers.length == 1 ? "" : "s"} found',
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: selected == null
                  ? null
                  : () => Navigator.pop(ctx, selected),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Assign'),
            ),
          ],
        ),
      ),
    );

    if (result != null && result.isNotEmpty) {
      final name = drivers
          .firstWhere((d) => d.username == result,
          orElse: () => drivers.first)
          .displayName;
      await svc.assignDriver(bus.id, result);
      if (context.mounted) {
        ToastHelper.show(
            context, '${bus.plate} assigned to $name (@$result)',
            type: ToastType.success);
      }
    }
  }

  // ================================================================
  //  Clear Driver (unassign)
  // ================================================================
  Future<void> _clearDriver(
      BuildContext context, BusModel bus, FirestoreService svc) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Unassign driver from ${bus.plate}?',
            style: const TextStyle(
                fontWeight: FontWeight.w800, fontSize: 18)),
        content: Text(
          'This will remove "${bus.driverUsername}" as the driver. The bus will show as "Not Assigned" to passengers until you assign a new driver.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warning,
              foregroundColor: Colors.white,
            ),
            child: const Text('Unassign'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await svc.assignDriver(bus.id, '');
      if (context.mounted) {
        ToastHelper.show(
            context, 'Driver removed from ${bus.plate} — now Not Assigned',
            type: ToastType.warning);
      }
    }
  }

  // ================================================================
  //  Delete Bus
  // ================================================================
  Future<void> _confirmDelete(
      BuildContext context, BusModel bus, FirestoreService svc) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete bus?',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          'Remove ${bus.plate} (${bus.routeName}) from the fleet? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await svc.deleteBus(bus.id);
      if (context.mounted) {
        ToastHelper.show(context, 'Bus deleted', type: ToastType.success);
      }
    }
  }

  // ================================================================
  //  Add Bus
  // ================================================================
  Future<void> _addBus(BuildContext context, FirestoreService svc) async {
    final plateCtrl = TextEditingController();
    BusType selectedType = BusType.ordinary;
    String selectedRoute = PalawanRoutes.ppcToBataraza;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Add Bus',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ---------- Plate ----------
                TextField(
                  controller: plateCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Plate Number',
                    hintText: 'PNBUS-999',
                  ),
                ),
                const SizedBox(height: 16),

                // ---------- Route ----------
                const Text(
                  'Route',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedRoute,
                      isExpanded: true,
                      dropdownColor: AppColors.surface,
                      icon: const Icon(Icons.keyboard_arrow_down,
                          color: AppColors.primary),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      items: PalawanRoutes.all
                          .map((r) => DropdownMenuItem(
                        value: r,
                        child: Text(r,
                            overflow: TextOverflow.ellipsis),
                      ))
                          .toList(),
                      onChanged: (v) => setDialogState(
                              () => selectedRoute = v ?? selectedRoute),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ---------- Bus type ----------
                const Text(
                  'Bus Type',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                ...BusType.values.map((type) {
                  final selected = selectedType == type;
                  return GestureDetector(
                    onTap: () => setDialogState(() => selectedType = type),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.skyBlue
                            : AppColors.surfaceLight,
                        border: Border.all(
                          color: selected
                              ? AppColors.primary
                              : AppColors.border,
                          width: selected ? 2 : 1,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            selected
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: selected
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  type.label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${type.layoutLabel} · ${type.totalSeats} seats',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Create Bus'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && plateCtrl.text.trim().isNotEmpty) {
      final type = selectedType;
      final bus = BusModel(
        id: const Uuid().v4(),
        plate: plateCtrl.text.trim().toUpperCase(),
        route: selectedRoute,
        routeName: selectedRoute,
        capacity: type.totalSeats,
        available: type.totalSeats,
        busType: type,
        baseFare: type.baseFare,
        terminalFee: type.terminalFee,
      );
      await svc.addBus(bus);
      if (context.mounted) {
        ToastHelper.show(context, '${bus.plate} added',
            type: ToastType.success);
      }
    } else if (ok == true) {
      if (context.mounted) {
        ToastHelper.show(
          context,
          'Please enter a plate number',
          type: ToastType.error,
        );
      }
    }
  }
}