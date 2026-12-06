#!/usr/bin/env python3
"""Builds PalawanBusTrack_Diagrams.html - all diagrams + the data dictionary.

The SVGs are inlined so the file is self-contained: it opens offline, prints to
PDF at any size, and can be pasted into Word / Google Docs as vector.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
SVG = os.path.join(HERE, 'svg')

DIAGRAMS = [
    ('01_erd.svg', '1 · Entity–Relationship Diagram',
     'The Cloud Firestore document model. Collections are the boxes, the document id is the key '
     '(Firestore has no row id), and the crow\'s foot marks the “many” side. Fields come straight from '
     '<code>lib/models/*.dart</code> — <code>BusModel.toMap()</code>, '
     '<code>ReservationModel.toMap()</code>, <code>PassengerPing.toMap()</code> and friends.'),
    ('02_dfd_level0.svg', '2 · Data Flow Diagram — Level 0 (Context)',
     'The system as one process with the three human actors (passenger, bus personnel, admin) and the '
     'three external services it talks to (Firebase Auth, Cloud Firestore, Google Maps). Notation is '
     'Gane &amp; Sarson: rounded rectangle = process, open box = data store.'),
    ('03_dfd_level1.svg', '3 · Data Flow Diagram — Level 1 (Decomposition)',
     'The level-0 process opened into the six jobs the code actually performs, each mapped to the service '
     'class that implements it: sign-in gate, position broadcast, booking + seat hold, ETA prediction, '
     'waiting pings, admin/maintenance. D1–D7 are the Firestore collections.'),
    ('04_architecture.svg', '4 · System Architecture',
     'Four layers: Flutter presentation (one shell, three portals), the plain-Dart domain services, the '
     'platform plugins from <code>pubspec.yaml</code>, and the Firebase / Google Cloud backend. No server '
     'of our own — the app talks to Firebase directly.'),
    ('05_flowchart.svg', '5 · Flowchart',
     'How the app is used, role by role: the passenger journey from launch to the arrival card (including '
     'the 30-second freeze), the crew’s live broadcast loop, and the admin’s maintenance loop.'),
]

GLOSSARY = [
    ('Passenger', 'Signs in, picks a route direction and two barangays, books seats, tracks the bus on '
                  'Live Map and watches the arrival card.'),
    ('Bus personnel (driver / conductor)', 'Runs “Go Live” on My Bus, which streams his phone’s GPS to his '
                  'bus document; he accepts bookings and sees the waiting passengers of his own bus only.'),
    ('Admin', 'Manages buses, drivers and users, resets seats, monitors every bus on the map, reads the audit log.'),
    ('Position broadcast', 'LocationService publishes a fix every 100 m of movement or every 15 s '
                           '(whichever comes first, 15 m minimum move, 25 m OS filter, 45 s heartbeat).'),
    ('ETA (arrival prediction)', 'Both positions are projected onto the real Palawan highway polyline that '
                  'ships with the app; the bus’s own speed is clamped to 12–80 km/h, 45 s is added per stop '
                  'still to come, and the bus’s direction decides whether it is still ahead.'),
    ('Freeze (round 24)', 'If no update arrives for 30 s the last ETA, speed and icon are kept and the card '
                  'reports how old the data is — it never prints “signal lost”.'),
    ('Waiting ping', 'While “I am waiting for the bus” is on, the passenger’s position is published to '
                     '<code>passenger_locations</code> so the crew of that bus can see it.'),
    ('Seat hold', 'Seats are claimed inside a Firestore transaction, so two passengers cannot buy the same seat.'),
]

DATA_DICT = [
    ('firestore: users', 'uid (docId), username, displayName, role, email, phoneNumber, strikes',
     'One document per account. <code>role</code> decides which portal the same APK opens.'),
    ('firestore: buses', 'busId (docId), plate, routeName, route, driverUid, driverUsername, lat, lon, '
     'speed, heading, capacity, available, full, tripActive, nextStop, lastUpdated, posSource, seatMap, '
     'busType, baseFare, terminalFee',
     'lat/lon are written only when the app has a real fix (<code>posSource = gps</code>); 0,0 and '
     'out-of-range values are rejected before they reach Firestore.'),
    ('firestore: reservations', 'reservationId (docId), busId, busPlate, busRoute, passengerUid, '
     'passengerName, seats, seatNumbers, fromBarangay, toBarangay, passengerType, fare, distanceKm, '
     'timestamp, cancelled, driverAccepted',
     'busPlate / busRoute are copied in so an old ticket still reads correctly after the bus is edited.'),
    ('firestore: pickups', 'docId = pk_&lt;reservationId&gt;, reservationId, busId, passengerName, seats, status, timestamp',
     'Created in the same transaction as the reservation.'),
    ('firestore: passenger_locations', 'docId = &lt;uid&gt;_&lt;busId&gt;, uid, busId, name, seats, '
     'fromBarangay, toBarangay, lat, lon, accuracy, updatedAt, status',
     'Exists only while the passenger keeps “I am waiting” on; pings older than 6 minutes are ignored.'),
    ('firestore: activity_logs', 'docId = autoId, action, timestamp',
     'Audit trail written by the services (accept, cancel, strike, driver assignment, seat reset).'),
    ('firestore: meta', 'docId = “seat_reset”, lastReset',
     'Guards the once-per-day seat reset.'),
    ('phone: SharedPreferences', 'auth.staySignedIn, auth.lastEmail, legal.terms.&lt;uid&gt;, '
     'legal.terms.&lt;uid&gt;.at, cached bus list per owner',
     'Stay-signed-in, the pre-filled email, the Terms + Privacy acceptance, and the offline bus cache.'),
]

TUNING = [
    ('Position publish', '100 m or 15 s, 15 m minimum move, 45 s heartbeat, 25 m OS distance filter',
     'LocationService'),
    ('ETA speed', 'own speed clamped 12–80 km/h, 45 km/h fallback when stopped', 'EtaTuning'),
    ('Stops ahead', '45 s added per stop still to come before the passenger', 'EtaTuning'),
    ('Freeze', '30 s without an update → keep last ETA / speed / icon', 'EtaTuning.freezeAfterSeconds'),
    ('Dead-reckon cap', 'marker may slide at most 3 km on old data', 'EtaService.estimatedPosition'),
    ('Fare', '₱2.25 per km, ₱50 terminal fee, ₱15 minimum, 1.2 winding factor', 'FareService'),
    ('Seat reset', 'once per calendar day, guarded by meta/seat_reset', 'FirestoreService'),
]

SOURCES = [
    ('lib/models/bus_model.dart', 'BusModel.toMap / fromMap — every field of the BUSES document'),
    ('lib/models/user_model.dart', 'UserRole {passenger, driver, admin} and the USERS document'),
    ('lib/models/reservation_model.dart', 'the RESERVATIONS document'),
    ('lib/models/pickup_model.dart', 'the PICKUPS document'),
    ('lib/models/passenger_ping.dart', 'PASSENGER_LOCATIONS: docId = uid_busId, 6-minute max age'),
    ('lib/services/firestore_service.dart', 'collection names, the atomic booking transaction, seat release, '
     'strikes, activity_logs writes, meta/seat_reset'),
    ('lib/services/passenger_location_service.dart', 'collection constant, startWaiting / refresh / stopWaiting / streamWaitingForBus'),
    ('lib/services/eta_service.dart', 'EtaTuning, predict(), estimatedPosition(), the freeze rule'),
    ('lib/services/location_service.dart', '100 m / 15 s publish constants, wake lock, heartbeat'),
    ('lib/services/auth_service.dart', 'stay-signed-in flags, last email, Google initialisation'),
    ('lib/screens/settings/legal_screen.dart', 'terms acceptance keys + AppInfo.termsVersion'),
    ('lib/screens/app_shell.dart', 'header / PageView / navigation ribbon, swipeAllowed (round 25)'),
    ('lib/screens/{passenger,driver,admin}/*_home.dart', 'the exact tab list of each portal'),
    ('lib/utils/palawan_routes.dart', '4 route directions, 113 barangays, bundled polylines'),
    ('lib/services/fare_service.dart', 'fare constants'),
    ('lib/config/theme.dart', 'design tokens used by the diagrams’ colours'),
]


def html_svg(name):
    with open(os.path.join(SVG, name), encoding='utf-8') as f:
        s = f.read()
    # make it scale inside the page instead of forcing its pixel width
    s = s.replace('width="', 'data-w="', 1) if False else s
    import re
    s = re.sub(r'\swidth="\d+"\s+height="\d+">', ' width="100%">', s, count=1)
    return s


def build():
    parts = ["""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Palawan BusTrack — ERD, DFD, Architecture &amp; Flowchart</title>
<style>
  :root { --ink:#10222B; --ink2:#33525D; --muted:#6B8492; --line:#D6E5EF;
          --teal:#0E7F93; --accent:#079CE8; --card:#F5FBFE; }
  * { box-sizing: border-box; }
  body { margin:0; padding:38px 30px 70px; background:#FBFDFE; color:var(--ink);
         font-family:'Segoe UI',Helvetica,Arial,sans-serif; font-size:15px; line-height:1.55; }
  .wrap { max-width:1160px; margin:0 auto; }
  h1 { font-size:28px; margin:0 0 4px; letter-spacing:-.4px; }
  h2 { font-size:19px; margin:0 0 6px; letter-spacing:-.2px; }
  h3 { font-size:14px; margin:26px 0 8px; text-transform:uppercase; letter-spacing:.8px; color:var(--teal); }
  .sub { color:var(--muted); font-size:13.5px; margin:0 0 26px; }
  .meta { border:1px solid var(--line); background:#fff; border-radius:12px; padding:16px 20px; margin:0 0 30px; }
  .meta table { width:100%; border-collapse:collapse; font-size:13.5px; }
  .meta td { padding:5px 0; vertical-align:top; }
  .meta td:first-child { width:190px; color:var(--muted); }
  section.fig { background:#fff; border:1px solid var(--line); border-radius:14px; padding:20px 22px 14px;
                margin:0 0 26px; page-break-inside:avoid; }
  section.fig .cap { color:var(--ink2); font-size:13px; margin:2px 0 14px; }
  section.fig img, section.fig svg { width:100%; height:auto; display:block; }
  code { background:#EEF6FA; padding:1px 5px; border-radius:4px; font-size:12.5px; }
  table.d { width:100%; border-collapse:collapse; font-size:13px; background:#fff; }
  table.d th { text-align:left; background:var(--card); color:var(--teal); font-size:11.5px;
               text-transform:uppercase; letter-spacing:.6px; padding:9px 10px; border-bottom:1px solid var(--line); }
  table.d td { padding:9px 10px; border-bottom:1px solid var(--line); vertical-align:top; }
  table.d td:first-child { white-space:nowrap; font-weight:600; }
  .note { border-left:3px solid var(--accent); background:#F2FAFE; padding:12px 16px; border-radius:0 8px 8px 0;
          font-size:13px; color:var(--ink2); margin:14px 0 22px; }
  ol.src { font-size:13px; color:var(--ink2); padding-left:20px; }
  ol.src li { margin-bottom:4px; }
  ol.src code { font-size:12px; }
  @media print {
    body { background:#fff; padding:0; font-size:12px; }
    section.fig { border:none; padding:0; margin-bottom:18px; }
    .meta, table.d, .note, ol.src { page-break-inside:avoid; }
    h1 { font-size:22px; }
  }
</style></head><body><div class="wrap">
<h1>Palawan BusTrack — system diagrams</h1>
<p class="sub">Entity–Relationship Diagram · Data Flow Diagrams (level 0 &amp; 1) · System Architecture · Flowchart.
Generated from the actual project source, not from a template.</p>

<div class="meta">
<table>
<tr><td>Application</td><td><b>Palawan BusTrack</b> — live bus tracking and seat booking for the Puerto Princesa – Bataraza / Rizal highway, Palawan</td></tr>
<tr><td>Platform</td><td>Flutter (Dart) Android app · Firebase (Auth + Cloud Firestore) · Google Maps Platform</td></tr>
<tr><td>Users / roles</td><td>Passenger · Bus personnel (driver/conductor) · Admin — one APK, role read from the user document</td></tr>
<tr><td>Data store</td><td>Cloud Firestore, 7 collections (see the data dictionary at the end)</td></tr>
<tr><td>Scope of this document</td><td>Data model, data movement, layering and behaviour. Every element below is traceable to a file listed in the appendix.</td></tr>
</table>
</div>

<div class="note"><b>How to use this file:</b> open it in a browser and press <b>Ctrl+P → Save as PDF</b>
(choose “Background graphics” on, margins “Default”). Each diagram is vector, so it stays sharp at any zoom.
The SVGs and PNGs beside this file are the same drawings, for pasting straight into Word or Google Docs.</div>
"""]

    for name, title, cap in DIAGRAMS:
        parts.append(f'<section class="fig"><h2>{title}</h2><p class="cap">{cap}</p>'
                     f'{html_svg(name)}</section>')

    parts.append('<h3>Data dictionary</h3><table class="d">'
                 '<tr><th>Store</th><th>Fields</th><th>Notes</th></tr>')
    for store, fields, note in DATA_DICT:
        parts.append(f'<tr><td>{store}</td><td>{fields}</td><td>{note}</td></tr>')
    parts.append('</table>')

    parts.append('<h3>Rules the diagrams encode (measured from the code)</h3><table class="d">'
                 '<tr><th>What</th><th>Value</th><th>Where</th></tr>')
    for what, value, where in TUNING:
        parts.append(f'<tr><td>{what}</td><td>{value}</td><td><code>{where}</code></td></tr>')
    parts.append('</table>')

    parts.append('<h3>Glossary</h3><table class="d"><tr><th>Term</th><th>Meaning in this system</th></tr>')
    for term, meaning in GLOSSARY:
        parts.append(f'<tr><td>{term}</td><td>{meaning}</td></tr>')
    parts.append('</table>')

    parts.append('<h3>Appendix — where each element comes from</h3><ol class="src">')
    for f, why in SOURCES:
        parts.append(f'<li><code>{f}</code> — {why}</li>')
    parts.append('</ol>')
    parts.append('<p class="sub" style="margin-top:22px">Diagram sources: <code>diagrams/build_diagrams.py</code>. '
                 'Regenerate with <code>python3 build_diagrams.py</code>, then <code>python3 build_html.py</code>.</p>')
    parts.append('</div></body></html>')

    out = os.path.join(HERE, 'PalawanBusTrack_Diagrams.html')
    with open(out, 'w', encoding='utf-8') as f:
        f.write('\n'.join(parts))
    print(out, os.path.getsize(out), 'bytes')


if __name__ == '__main__':
    build()
