// lib/screens/settings/help_screens.dart — NEW FILE (round 9)
//
// Two small help pages reachable from Settings:
//   * GuideScreen            - what to do, written for the signed-in role
//   * TroubleshootingScreen  - the problems this app can actually have, and the
//                              check that fixes each one.
//
// Plain text only: no images, no network, so it works offline on the highway.
import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../utils/constants.dart';
import 'settings_tab.dart';

class _Step {
  const _Step(this.index, this.title, this.body);
  final String index;
  final String title;
  final String body;
}

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key, required this.role});
  final UserRole role;

  List<_Step> get _steps => switch (role) {
        UserRole.passenger => const [
            _Step('1', 'Find your bus',
                'Dashboard lists the buses on your route with the seats still '
                    'available, the plate number and the departure time. Pull '
                    'down (or wait a few seconds) to refresh.'),
            _Step('2', 'Book your seats',
                'Tap a bus, choose your boarding and drop-off point, pick your '
                    'seats and confirm. The fare shown is an estimate based on '
                    'the distance you travel.'),
            _Step('3', 'Watch the bus come to you',
                'Live Map shows every bus that has a GPS fix. Tap your bus: the '
                    'blue card underneath shows how far it still is from YOUR '
                    'pickup point and roughly when it will get there.'),
            _Step('4', 'Tell the crew you are waiting',
                'In My Tickets, switch on "I\'m waiting for the bus" for the '
                    'booking you are waiting for. The bus personnel then see a '
                    'pink pin with your name, seat count and boarding point. '
                    'Switch it off when you board — the pin is deleted.'),
            _Step('5', 'Check your booking status',
                'My Tickets shows whether the bus personnel has accepted, and '
                    'the reference to show when boarding.'),
          ],
        UserRole.driver => const [
            _Step('1', 'Set up your bus',
                'My Bus shows the bus assigned to you. If no bus appears, ask '
                    'the administrator to assign one.'),
            _Step('2', 'Start the trip',
                'Open My Bus and press "Start Trip". The phone starts sending '
                    'the bus position every 15 seconds and passengers can see '
                    'you on the map. End the trip when you finish the route.'),
            _Step('3', 'Handle reservations',
                'Bookings lists the reservations on your bus. Accept or decline '
                    'each one; accepting confirms the passenger\'s seats.'),
            _Step('4', 'Walk-in passengers',
                'Manual lets you add walk-in passengers so the seat count stays '
                    'correct for everyone watching the app.'),
            _Step('5', 'See who is waiting',
                'Route shows your bus and a pink pin for every passenger who '
                    'switched on "I\'m waiting for the bus". Tap a pin to see '
                    'the name, seats, boarding point and how far they are from '
                    'you, then press "Picked up" once they are on board.'),
          ],
        UserRole.admin => const [
            _Step('1', 'Watch the whole fleet',
                'Overview shows today\'s numbers. Map shows every bus with a '
                    'GPS fix, and marks the ones that are moving.'),
            _Step('2', 'Manage accounts',
                'Users lists passengers, bus personnel and administrators. You '
                    'can change a role or remove an account that should no '
                    'longer have access.'),
            _Step('3', 'Manage buses',
                'Buses lets you add a bus, set its seats, assign the bus '
                    'personnel and take a bus out of service.'),
            _Step('4', 'Audit what happened',
                'Logs records trips, reservations and account changes, which is '
                    'useful when a passenger reports a problem.'),
            _Step('5', 'Keep the data clean',
                'End-of-day reset restores the seat counts. Run it only after '
                    'the last trip has finished.'),
          ],
      };

  String get _title => switch (role) {
        UserRole.passenger => 'How to use ${AppInfo.name}',
        UserRole.driver => 'Bus personnel guide',
        UserRole.admin => 'Administrator guide',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          for (final s in _steps)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.divider),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      gradient: AppGradients.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      s.index,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s.body,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ======================================================================
//  Troubleshooting
// ======================================================================
class TroubleshootingScreen extends StatelessWidget {
  const TroubleshootingScreen({super.key});

  static const List<(String, String)> _items = [
    (
      'The map is blank or white',
      'The map needs a working Google Maps API key for this app\'s signing '
          'certificate. If it is blank while the rest of the app works, that '
          'key/SHA-1 pair in the Google Cloud console is the first thing to '
          'check. Internet is still required the first time the map loads.'
    ),
    (
      'My bus is not moving on the map',
      'The bus is only drawn when it has a real GPS fix. Make sure location '
          'permission is granted and the phone\'s GPS is on, then press Start '
          'Trip in My Bus. Buses still without a fix are left off the map on '
          'purpose instead of being shown at a default position.'
    ),
    (
      'The bus shows "Signal weak" or the estimate stops changing',
      'The bus phone has stopped sending updates. The last known position is '
          'kept for a while, then the card tells you the signal is lost instead '
          'of pretending the bus is on time.'
    ),
    (
      'The passenger pin does not appear on my Route map',
      'The passenger must have switched on "I\'m waiting for the bus" for a '
          'booking on YOUR bus. Pins also expire after 6 minutes without a '
          'refresh, and the bus document must carry your account as its '
          'personnel (ask the administrator to re-assign you once).'
    ),
    (
      'My seat count looks wrong',
      'Seats are recomputed from reservations plus the walk-in entries added by '
          'the bus personnel. Ask them to check Manual, or adjust the count in '
          'My Bus.'
    ),
    (
      'I cannot sign in',
      'Check the internet connection first. If you signed in with Google, the '
          'same Google account must be used. If the password is forgotten, use '
          'Change password from Settings while still signed in, or ask the '
          'administrator to reset the account.'
    ),
    (
      'The app asks me to sign in every time',
      'Turn on "Stay signed in" in Settings. Signing out clears that '
          'preference on purpose.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Troubleshooting')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          for (final (title, body) in _items)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.help_outline,
                          size: 16, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    body,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
