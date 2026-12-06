#!/usr/bin/env python3
"""
Draws the Palawan BusTrack diagrams from the real source in
/home/user/rebuild/lib  (cross-checked against /home/user/flutter_harness/lib).

Collection names, field names, service classes, timings and screen names all
come from that code — see APPENDIX in PalawanBusTrack_Diagrams.html.

Outputs: diagrams/svg/*.svg
"""
import math
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'svg')
os.makedirs(OUT, exist_ok=True)

INK, INK2, MUTED = '#10222B', '#33525D', '#6B8492'
LINE = '#5B7B88'
ACCENT, TEAL = '#079CE8', '#2FBCC8'
TEAL_DARK, ENTITY_HEAD = '#0E7F93', '#0E7F93'
CARD, PROC_FILL, DEC_FILL = '#F2FAFD', '#E4F2FB', '#FFF6E5'
DEC_LINE, START, END, STORE_FILL = '#C97C0A', '#0E9F6E', '#334155', '#F7FCFE'


def esc(s):
    return s.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')


class SVG:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.p = []

    # ---------------------------------------------------------------- infra
    def _defs(self):
        cols = {'ink': LINE, 'blue': ACCENT, 'teal': TEAL_DARK, 'amber': DEC_LINE,
                'green': START, 'muted': MUTED}
        d = ['<defs>']
        for n, c in cols.items():
            d.append(f'<marker id="a-{n}" viewBox="0 0 10 10" refX="9.5" refY="5" '
                     f'markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
                     f'<path d="M 0 0 L 10 5 L 0 10 z" fill="{c}"/></marker>')
        d.append('</defs>')
        return ''.join(d)

    def text(self, x, y, s, size=12, fill=INK, anchor='middle', weight='400',
             italic=False, spacing=None, family='Segoe UI, Helvetica, Arial, sans-serif'):
        st = f'font-family:{family};font-size:{size}px;font-weight:{weight};fill:{fill}'
        if italic:
            st += ';font-style:italic'
        if spacing:
            st += f';letter-spacing:{spacing}px'
        self.p.append(f'<text x="{x}" y="{y}" text-anchor="{anchor}" style="{st}">{esc(str(s))}</text>')

    def rect(self, x, y, w, h, fill, stroke, rx=10, sw=1.4, dash=None):
        dd = f' stroke-dasharray="{dash}"' if dash else ''
        self.p.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" '
                      f'fill="{fill}" stroke="{stroke}" stroke-width="{sw}"{dd}/>')

    def line(self, x1, y1, x2, y2, color=LINE, sw=1.4, dash=None, arrow=False,
             marker='ink', arrow_start=False):
        dd = f' stroke-dasharray="{dash}"' if dash else ''
        a = f' marker-end="url(#a-{marker})"' if arrow else ''
        b = f' marker-start="url(#a-{marker})"' if arrow_start else ''
        self.p.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" '
                      f'stroke-width="{sw}"{dd}{a}{b}/>')

    def path(self, d, color=LINE, sw=1.4, dash=None, arrow=True, marker='ink', fill='none'):
        dd = f' stroke-dasharray="{dash}"' if dash else ''
        a = f' marker-end="url(#a-{marker})"' if arrow else ''
        self.p.append(f'<path d="{d}" fill="{fill}" stroke="{color}" stroke-width="{sw}"{dd}{a}/>')

    def poly(self, pts, **kw):
        d = f'M {pts[0][0]} {pts[0][1]} ' + ' '.join(f'L {x} {y}' for x, y in pts[1:])
        self.path(d, **kw)

    # ------------------------------------------------------------ composites
    def title_block(self, title, subtitle):
        self.text(26, 32, title, 18, INK, anchor='start', weight='800')
        self.text(26, 52, subtitle, 10.5, MUTED, anchor='start')

    def entity(self, x, y, w, rows, title, note='', row_h=17, head_h=28):
        h = head_h + 12 + len(rows) * row_h + 18
        self.rect(x, y, w, h, CARD, ENTITY_HEAD, rx=10, sw=1.6)
        self.p.append(f'<path d="M {x} {y + 10} a 10 10 0 0 1 10 -10 h {w - 20} '
                      f'a 10 10 0 0 1 10 10 v {head_h - 10} h {-w} z" fill="{ENTITY_HEAD}"/>')
        self.text(x + w / 2, y + 19, title, 12, '#FFFFFF', weight='700', spacing=0.5)
        yy = y + head_h + 15
        for key, name, typ in rows:
            if key:
                self.text(x + 9, yy, key, 8.5, ACCENT if key == 'PK' else TEAL_DARK,
                          anchor='start', weight='700')
            self.text(x + 34, yy, name, 10.5, INK, anchor='start',
                      weight='600' if key == 'PK' else '400')
            if typ:
                self.text(x + w - 9, yy, typ, 9, MUTED, anchor='end')
            yy += row_h
        if note:
            self.line(x + 8, y + h - 17, x + w - 8, y + h - 17, '#CBE2EC', 1)
            self.text(x + 9, y + h - 6, note, 8.2, MUTED, anchor='start', italic=True)
        return h

    def process(self, cx, cy, num, lines, r=50):
        self.p.append(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{PROC_FILL}" '
                      f'stroke="{ACCENT}" stroke-width="1.7"/>')
        self.text(cx, cy - r + 15, num, 10, ACCENT, weight='700')
        yy = cy - 8 if len(lines) > 1 else cy + 4
        for ln in lines:
            self.text(cx, yy, ln, 10, INK, weight='600')
            yy += 12.5

    def gprocess(self, x, y, w, h, num, lines):
        """Gane & Sarson process: rounded rectangle, id in the top strip."""
        self.rect(x, y, w, h, PROC_FILL, ACCENT, rx=14, sw=1.7)
        self.line(x + 8, y + 20, x + w - 8, y + 20, ACCENT, 0.9)
        self.text(x + 12, y + 14, num, 9.5, ACCENT, anchor='start', weight='700')
        yy = y + h / 2 - (len(lines) - 1) * 7 + 5
        for ln in lines:
            self.text(x + w / 2, yy, ln, 10.5, INK, weight='600')
            yy += 14

    def external(self, x, y, w, h, lines, fill='#FFFFFF'):
        self.rect(x, y, w, h, fill, INK, rx=3, sw=1.8)
        yy = y + h / 2 - (len(lines) - 1) * 7 + 4
        for ln in lines:
            self.text(x + w / 2, yy, ln, 10.5, INK, weight='600')
            yy += 14

    def store(self, x, y, w, h, rid, name, note=''):
        self.p.append(f'<path d="M {x} {y} h {w} v {h} h {-w}" fill="{STORE_FILL}" '
                      f'stroke="{TEAL_DARK}" stroke-width="1.6"/>')
        self.line(x, y, x, y + h, TEAL_DARK, 1.6)
        self.line(x, y + 19, x + w, y + 19, TEAL_DARK, 1.0)
        self.text(x + 7, y + 13.5, rid, 9, TEAL_DARK, anchor='start', weight='700')
        self.text(x + w / 2 + 6, y + 34, name, 10, INK, weight='600')
        if note:
            self.text(x + w / 2 + 6, y + 47, note, 8.2, MUTED, italic=True)

    def decision(self, cx, cy, w, h, lines, size=10):
        self.p.append(f'<path d="M {cx} {cy - h / 2} L {cx + w / 2} {cy} L {cx} {cy + h / 2} '
                      f'L {cx - w / 2} {cy} z" fill="{DEC_FILL}" stroke="{DEC_LINE}" stroke-width="1.6"/>')
        yy = cy - (len(lines) - 1) * 6 + 3.5
        for ln in lines:
            self.text(cx, yy, ln, size, '#6B4A0B', weight='600')
            yy += 12

    def term(self, cx, cy, w, h, label, fill):
        self.p.append(f'<rect x="{cx - w / 2}" y="{cy - h / 2}" width="{w}" height="{h}" rx="{h / 2}" '
                      f'fill="{fill}" stroke="{fill}" stroke-width="1.4"/>')
        self.text(cx, cy + 4, label, 10.5, '#FFFFFF', weight='700')

    def io(self, cx, cy, w, h, lines, k=12):
        self.p.append(f'<path d="M {cx - w / 2 + k} {cy - h / 2} L {cx + w / 2} {cy - h / 2} '
                      f'L {cx + w / 2 - k} {cy + h / 2} L {cx - w / 2} {cy + h / 2} z" '
                      f'fill="#FFFFFF" stroke="{INK2}" stroke-width="1.4"/>')
        yy = cy - (len(lines) - 1) * 6.5 + 4
        for ln in lines:
            self.text(cx, yy, ln, 10, INK)
            yy += 13

    def box(self, cx, cy, w, h, lines, fill=CARD, stroke=TEAL_DARK, sw=1.4, size=10.5, weight='400'):
        self.rect(cx - w / 2, cy - h / 2, w, h, fill, stroke, rx=8, sw=sw)
        yy = cy - (len(lines) - 1) * 6.5 + 4
        for ln in lines:
            self.text(cx, yy, ln, size, INK, weight=weight)
            yy += 13

    # ------------------------------------------------------- cardinality ends
    def crow(self, x, y, direction, size=8.5, color=LINE):
        px, py = {'right': (1, 0), 'left': (-1, 0), 'up': (0, -1), 'down': (0, 1)}[direction]
        for ang in (-28, 0, 28):
            a = math.radians(ang)
            dx, dy = px * math.cos(a) - py * math.sin(a), px * math.sin(a) + py * math.cos(a)
            self.line(x, y, x + dx * size * 1.6, y + dy * size * 1.6, color, 1.3)

    def tick(self, x, y, direction, size=6, color=LINE):
        if direction in ('left', 'right'):
            self.line(x, y - size, x, y + size, color, 1.7)
        else:
            self.line(x - size, y, x + size, y, color, 1.7)

    def render(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {self.w} {self.h}" '
                f'width="{self.w}" height="{self.h}">' + self._defs() +
                f'<rect width="{self.w}" height="{self.h}" fill="#FFFFFF"/>' +
                ''.join(self.p) + '</svg>')

    def write(self, name):
        path = os.path.join(OUT, name)
        with open(path, 'w', encoding='utf-8') as f:
            f.write(self.render())
        return path


# =====================================================================
# 1 — ERD
# =====================================================================
def erd():
    s = SVG(1300, 1010)
    s.title_block('ENTITY–RELATIONSHIP DIAGRAM (Firestore document model) — Palawan BusTrack',
                  'Seven collections. Every attribute is a real field in lib/models/*.dart '
                  '(toMap / fromMap); the document id is the key, because Firestore has no row id.')

    users = [('PK', 'docId = uid', 'string'),
             ('', 'username', 'string'),
             ('', 'displayName', 'string'),
             ('', 'role', 'passenger | driver | admin'),
             ('', 'email', 'string?'),
             ('', 'phoneNumber', 'string?'),
             ('', 'strikes', 'int = 0')]
    uh = s.entity(50, 96, 330, users, 'USERS', note='1 document per Firebase account')

    buses = [('PK', 'docId = busId', 'string'),
             ('', 'plate', 'string'),
             ('', 'routeName / route', 'string'),
             ('FK', 'driverUid', 'string → USERS.uid'),
             ('', 'driverUsername', 'string (label only)'),
             ('', 'lat, lon', 'double? absent = no fix'),
             ('', 'speed, heading', 'km/h, degrees'),
             ('', 'capacity, available', 'int'),
             ('', 'full, tripActive', 'bool'),
             ('', 'nextStop', 'string'),
             ('', 'lastUpdated', 'ISO-8601 string'),
             ('', 'posSource', '"gps" when real'),
             ('FK', 'seatMap', 'map<seatNo, uid|null>'),
             ('', 'busType, baseFare,', 'enum, double'),
             ('', '   terminalFee', 'double')]
    bh = s.entity(500, 96, 370, buses, 'BUSES', note='1 document per vehicle')

    res = [('PK', 'docId = reservationId', 'string'),
           ('FK', 'busId', 'string → BUSES'),
           ('', 'busPlate, busRoute', 'string, copied'),
           ('FK', 'passengerUid', 'string → USERS.uid'),
           ('', 'passengerName', 'string'),
           ('', 'seats', 'int'),
           ('', 'seatNumbers', 'array<string>'),
           ('', 'fromBarangay, toBarangay', 'string'),
           ('', 'passengerType', 'regular|student|senior|pwd'),
           ('', 'fare, distanceKm', 'double'),
           ('', 'timestamp', 'ISO-8601 string'),
           ('', 'cancelled, driverAccepted', 'bool')]
    rh = s.entity(990, 96, 270, res, 'RESERVATIONS', note='1 document per booking')

    pick = [('PK', 'docId = pk_<reservationId>', 'string'),
            ('FK', 'reservationId', 'string → RESERVATIONS'),
            ('FK', 'busId', 'string → BUSES'),
            ('', 'passengerName, seats', 'string, int'),
            ('', 'status', '"pending"'),
            ('', 'timestamp', 'ISO-8601 string')]
    s.entity(990, 460, 270, pick, 'PICKUPS', note='one per booking, 1 : 1')

    pings = [('PK', 'docId = <uid>_<busId>', 'string'),
             ('FK', 'uid', 'string → USERS.uid'),
             ('FK', 'busId', 'string → BUSES'),
             ('', 'name, seats', 'string, int'),
             ('', 'fromBarangay, toBarangay', 'string'),
             ('', 'lat, lon, accuracy', 'double'),
             ('', 'updatedAt', 'ISO-8601 string'),
             ('', 'status', 'waiting | pickedUp')]
    s.entity(990, 690, 270, pings, 'PASSENGER_LOCATIONS',
             note='only while "I am waiting" is ON')

    logs = [('PK', 'docId = autoId', 'string'),
            ('', 'action', 'string'),
            ('', 'timestamp', 'ISO-8601 string')]
    s.entity(50, 460, 330, logs, 'ACTIVITY_LOGS', note='audit trail, last 100 read')

    meta = [('PK', 'docId = "seat_reset"', 'string'),
            ('', 'lastReset', 'daily seat reset guard')]
    s.entity(50, 690, 330, meta, 'META', note='single system document')

    # --- embedded seatMap note ---
    s.rect(500, 470, 370, 108, '#FFFFFF', TEAL_DARK, rx=8, sw=1.1, dash='5 4')
    s.text(514, 492, 'EMBEDDED MAP, NOT A COLLECTION', 9, TEAL_DARK, anchor='start', weight='700')
    s.text(514, 510, 'seatMap: { "1": "<passengerUid>", "7": "", … }', 9.6, INK, anchor='start')
    s.text(514, 528, 'seat number → occupant uid, "" = free seat', 9.2, MUTED, anchor='start', italic=True)
    s.text(514, 546, 'available = capacity − occupied seats', 9.2, MUTED, anchor='start', italic=True)
    s.text(514, 564, 'written inside a transaction (no double booking)', 9.2, MUTED, anchor='start', italic=True)

    # --- relationships ---
    # USERS 1 : N BUSES (driverUid)
    y = 260
    s.line(380, y, 500, y, arrow=True)
    s.tick(394, y, 'right')
    s.crow(500, y, 'right')
    s.text(440, y - 9, 'drives', 9.5, INK2)
    s.text(440, y + 17, '1 : N', 9, MUTED, italic=True)

    # BUSES 1 : N RESERVATIONS
    y = 200
    s.line(870, y, 990, y, arrow=True)
    s.tick(884, y, 'right')
    s.crow(990, y, 'right')
    s.text(930, y - 9, 'booked on', 9.5, INK2)
    s.text(930, y + 17, '1 : N', 9, MUTED, italic=True)

    # USERS 1 : N RESERVATIONS (passengerUid) — over the top
    s.poly([(380, 130), (640, 130), (640, 74), (1125, 74), (1125, 86)], arrow=True)
    s.tick(394, 130, 'right')
    s.crow(1125, 96, 'down')
    s.text(880, 64, 'books (passengerUid)   1 : N', 9.5, INK2)

    # BUSES 1 : N PASSENGER_LOCATIONS
    s.poly([(870, 300), (930, 300), (930, 700), (990, 700)], arrow=True)
    s.tick(884, 300, 'right')
    s.crow(990, 700, 'right')
    s.text(938, 520, '1 : N', 9, MUTED, anchor='start', italic=True)

    # RESERVATIONS 1 : 1 PICKUPS
    s.line(1125, 404, 1125, 460, arrow=True)
    s.tick(1125, 418, 'down')
    s.tick(1125, 446, 'down')
    s.text(1140, 436, '1 : 1', 9, MUTED, anchor='start', italic=True)

    # legend
    s.rect(500, 610, 370, 250, '#FFFFFF', '#CBE2EC', rx=8, sw=1.2)
    s.text(516, 632, 'HOW TO READ', 9.5, TEAL_DARK, anchor='start', weight='700')
    lines = [
        'PK — document id. Firestore generates it: uid for users,',
        '        busId for buses, uuid for reservations, "pk_"+id for',
        '        pickups, "<uid>_<busId>" for waiting pings.',
        'FK — a field that holds another document id.',
        '       — crow\'s foot = many, single bar = one.',
        'Activity log + meta carry no references: they are written by',
        'the services (audit trail, daily reset guard).',
        'busPlate / busRoute are copied into each booking on purpose,',
        'so an old ticket still reads correctly after the bus is edited.',
        'Terms + Privacy acceptance is NOT here — it lives on the phone',
        'in SharedPreferences, keyed "legal.terms.<uid>".',
    ]
    yy = 652
    for ln in lines:
        s.text(516, yy, ln, 9.2, INK if not ln.startswith('       ') else MUTED, anchor='start')
        yy += 17
    return s.write('01_erd.svg')


# =====================================================================
# 2 — DFD level 0 (context)
# =====================================================================
def dfd0():
    s = SVG(1360, 700)
    s.title_block('DATA FLOW DIAGRAM — LEVEL 0 (CONTEXT)',
                  'Palawan BusTrack and its environment: three human actors, three external services, one system process. '
                  'Notation: Gane & Sarson (rounded rectangle = process, open box = data store).')

    PX, PY, PW, PH = 460, 150, 440, 380
    s.gprocess(PX, PY, PW, PH, '0', ['Palawan BusTrack', 'System'])

    left = [(190, 210, ['PASSENGER', '(mobile app)']),
            (190, 340, ['BUS PERSONNEL', '(driver / conductor)']),
            (190, 470, ['ADMIN', '(control panel)'])]
    for cx, cy, lines in left:
        s.external(cx - 100, cy - 31, 200, 62, lines)

    right = [(1160, 210, ['FIREBASE AUTH', '+ GOOGLE SIGN-IN']),
             (1160, 340, ['CLOUD FIRESTORE', '(real-time store)']),
             (1160, 470, ['GOOGLE MAPS', 'SDK + bundled polylines'])]
    for cx, cy, lines in right:
        s.external(cx - 100, cy - 31, 200, 62, lines)

    # each actor: one data flow IN (top line) and one OUT (bottom line)
    def pair_left(y, label_in, sub_in, label_out, sub_out=None, color=ACCENT):
        y_in, y_out = y - 16, y + 16
        s.line(290, y_in, PX, y_in, color, 1.5, arrow=True, marker='blue')
        s.text(300, y_in - 6, label_in, 9.2, INK2, anchor='start')
        if sub_in:
            s.text(300, y_in + 12, sub_in, 8.2, MUTED, anchor='start', italic=True)
        s.line(PX, y_out, 290, y_out, color, 1.5, arrow=True, marker='blue')
        s.text(300, y_out - 6, label_out, 9.2, INK2, anchor='start')
        if sub_out:
            s.text(300, y_out + 12, sub_out, 8.2, MUTED, anchor='start', italic=True)

    def pair_right(y, label_in, sub_in, label_out, sub_out=None, color=TEAL_DARK):
        """label_in = data coming FROM the service INTO the system."""
        y_in, y_out = y - 16, y + 16
        s.line(1060, y_in, PX + PW, y_in, color, 1.5, arrow=True, marker='teal')
        s.text(1050, y_in - 6, label_in, 9.2, INK2, anchor='end')
        if sub_in:
            s.text(1050, y_in + 12, sub_in, 8.2, MUTED, anchor='end', italic=True)
        s.line(PX + PW, y_out, 1060, y_out, color, 1.5, arrow=True, marker='teal')
        s.text(1050, y_out - 6, label_out, 9.2, INK2, anchor='end')
        if sub_out:
            s.text(1050, y_out + 12, sub_out, 8.2, MUTED, anchor='end', italic=True)

    # passenger: y 210
    pair_left(210, 'route direction, From / To barangay,',
              'seat numbers, "I am waiting", GPS fix',
              'live buses, seat map, fare, ETA, ticket',
              'frozen last ETA / speed when a side is offline')

    # bus personnel: y 340
    pair_left(340, 'Go Live / Offline, next stop, accept booking,',
              'GPS published every 100 m or 15 s',
              'bookings on HIS bus, waiting passengers,',
              'trip status, last published speed')

    # admin: y 470
    pair_left(470, 'add / edit buses, assign driver, reset seats,',
              'manage users, read logs',
              'fleet statistics, live map, availability, audit trail')

    # firebase auth: y 210
    pair_right(210, 'verified uid, email, provider',
               'Firebase verifies the credential',
               'email / Google credential, id token')

    # firestore: y 340
    pair_right(340, 'real-time snapshot updates',
               'listeners for buses / reservations / pings',
               'documents, transactions, seat-map writes')

    # google maps: y 470
    pair_right(470, 'road distance, stop dwell, bus position on the road',
               'bundled Palawan polylines, markers',
               'map camera, markers, waiting pins')

    s.rect(460, 556, 440, 92, '#FFFFFF', '#CBE2EC', rx=8, sw=1.1)
    s.text(474, 576, 'WHY BOTH SIDES MATTER', 9.2, TEAL_DARK, anchor='start', weight='700')
    s.text(474, 596, 'The live numbers only move while the crew app and the passenger app are both online.',
           9, INK, anchor='start')
    s.text(474, 614, 'When updates stop, the last ETA, speed and icon are frozen for 30 s+ and the card says',
           9, INK, anchor='start')
    s.text(474, 632, '"updated 4m ago" - it never falls back to a "signal lost" message.',
           9, INK, anchor='start')
    return s.write('02_dfd_level0.svg')


# =====================================================================
# 3 — DFD level 1 (decomposition)
# =====================================================================
def dfd1():
    W, H = 1600, 1160
    s = SVG(W, H)
    s.title_block('DATA FLOW DIAGRAM — LEVEL 1 (DECOMPOSITION)',
                  'The level-0 process opened into the six jobs the code performs. D1–D7 are Firestore collections; '
                  'a dashed store is the same collection drawn twice so every arrow stays short.')

    PX = 420          # process centre x
    R = 52
    EX = 660          # store column x
    SW, SH = 250, 58  # store size

    rows = {1: 120, 2: 270, 3: 420, 4: 580, 5: 740, 6: 890}
    procs = {
        1: ('1.0', ['Sign in &', 'role gate']),
        2: ('2.0', ['Go live:', 'position broadcast']),
        3: ('3.0', ['Booking &', 'seat hold']),
        4: ('4.0', ['ETA &', 'arrival prediction']),
        5: ('5.0', ['Waiting ping &', 'pick-up']),
        6: ('6.0', ['Admin, seat reset', '& audit']),
    }
    for n, (num, lines) in procs.items():
        s.process(PX, rows[n], num, lines, r=R)

    # entities
    ents = {1: ['PASSENGER', '(mobile app)'], 2: ['BUS PERSONNEL'],
            3: ['PASSENGER'], 4: ['PASSENGER'], 5: ['PASSENGER'], 6: ['ADMIN']}
    for n, lines in ents.items():
        s.external(30, rows[n] - 31, 190, 62, lines)

    # stores
    def store(x, y, rid, name, note, dashed=False):
        if dashed:
            s.rect(x - 4, y - 4, SW + 8, SH + 8, '#FFFFFF', TEAL_DARK, rx=6, sw=1.0, dash='4 4')
        s.store(x, y, SW, SH, rid, name, note)

    store(EX, rows[1] - 34, 'D1', 'USERS', 'role, strikes')
    store(EX, rows[2] - 34, 'D2', 'BUSES', 'position, state')
    store(EX, rows[3] - 34, 'D3', 'RESERVATIONS', 'bookings')
    store(EX, rows[3] + 34, 'D4', 'PICKUPS', 'pickup requests')
    store(EX, rows[4] - 34, 'D2', 'BUSES', 'read for the ETA', dashed=True)
    store(EX, rows[5] - 34, 'D5', 'PASSENGER_LOCATIONS', 'waiting pings')
    store(EX, rows[6] - 74, 'D1', 'USERS', 'strikes, accounts', dashed=True)
    store(EX, rows[6] - 4, 'D2', 'BUSES', 'buses, availability', dashed=True)
    store(EX, rows[6] + 66, 'D6', 'ACTIVITY_LOGS', 'audit trail')
    s.store(EX, rows[6] + 136, SW, SH, 'D7', 'META', 'seat_reset guard')

    # external services (right corridor, orthogonal routing so no crossing)
    s.external(1330, rows[1] - 12, 200, 62, ['FIREBASE AUTH', 'id token check'])
    s.external(1330, rows[4] - 12, 200, 62, ['GOOGLE MAPS', 'bundled road polylines'])

    def arrow(pts, color=LINE, dash=None):
        s.poly(pts, color=color, dash=dash)

    def lab(x, y, t, sub=None, anchor='start', size=8.8):
        s.text(x, y, t, size, INK2, anchor=anchor)
        if sub:
            s.text(x, y + 12, sub, 8.2, MUTED, anchor=anchor, italic=True)

    # ---- 1.0 sign in ----
    arrow([(220, rows[1] - 12), (PX - R - 4, rows[1] - 12)], color=ACCENT)
    lab(228, rows[1] - 20, 'email / Google, "stay signed in"')
    arrow([(PX - R - 4, rows[1] + 16), (220, rows[1] + 16)], color=ACCENT)
    lab(228, rows[1] + 34, 'signed-in role (passenger / driver / admin)')
    arrow([(PX + R + 4, rows[1] - 12), (EX, rows[1] - 12)])
    lab(PX + R + 10, rows[1] - 20, 'read profile, role, strikes')
    arrow([(EX, rows[1] + 14), (PX + R + 4, rows[1] + 14)])
    lab(PX + R + 10, rows[1] + 32, 'profile → portal')
    # to Firebase Auth: up and over the store column
    arrow([(PX, rows[1] - R - 4), (PX, 74), (1430, 74), (1430, rows[1] - 12)], color=TEAL_DARK)
    lab(900, 66, 'verify id token / credential', anchor='start')
    arrow([(1430, rows[1] + 50), (1430, 90), (PX, 90)], color=TEAL_DARK)
    lab(900, 106, 'verified uid + email', anchor='start')

    # ---- 2.0 go live ----
    arrow([(220, rows[2] - 12), (PX - R - 4, rows[2] - 12)], color=ACCENT)
    lab(228, rows[2] - 20, 'Go Live / Offline, next stop')
    arrow([(PX - R - 4, rows[2] + 16), (220, rows[2] + 16)], color=ACCENT)
    lab(228, rows[2] + 34, 'updates sent, GPS age')
    arrow([(PX + R + 4, rows[2] - 12), (EX, rows[2] - 12)])
    lab(PX + R + 10, rows[2] - 20, 'lat, lon, speed, heading, lastUpdated')
    lab(PX + R + 10, rows[2] + 6, 'only when the fix is real (posSource = gps)', size=8.2)

    # ---- 3.0 booking ----
    arrow([(220, rows[3] - 14), (PX - R - 4, rows[3] - 14)], color=ACCENT)
    lab(228, rows[3] - 26, 'bus, seats, from/to, passenger type')
    arrow([(PX - R - 4, rows[3] + 16), (220, rows[3] + 16)], color=ACCENT)
    lab(228, rows[3] + 34, 'ticket + fare (or "seat taken")')
    arrow([(PX + R + 4, rows[3] - 30), (EX, rows[3] - 30)])
    lab(PX + R + 10, rows[3] - 38, 'hold seats in a transaction')
    arrow([(PX + R + 4, rows[3] + 4), (EX, rows[3] + 4)])
    lab(PX + R + 10, rows[3] + 22, 'new reservation')
    arrow([(PX + R + 4, rows[3] + 36), (600, rows[3] + 36), (600, rows[3] + 63), (EX, rows[3] + 63)])
    lab(PX + R + 10, rows[3] + 52, 'pickup request')

    # ---- 4.0 ETA ----
    arrow([(220, rows[4] - 12), (PX - R - 4, rows[4] - 12)], color=ACCENT)
    lab(228, rows[4] - 20, 'passenger GPS fix')
    arrow([(PX - R - 4, rows[4] + 16), (220, rows[4] + 16)], color=ACCENT)
    lab(228, rows[4] + 34, 'ETA, km along road, arrival clock')
    lab(228, rows[4] + 46, 'last known speed + "updated 4m ago"', size=8.2)
    arrow([(EX, rows[4] - 12), (PX + R + 4, rows[4] - 12)])
    lab(PX + R + 10, rows[4] - 20, 'position, speed, lastUpdated')
    arrow([(PX + R + 4, rows[4] + 16), (1330, rows[4] + 16)], color=TEAL_DARK)
    lab(PX + R + 10, rows[4] + 34, 'project bus + passenger onto the road')
    arrow([(1330, rows[4] + 50), (PX + R + 4, rows[4] + 50)], color=TEAL_DARK)
    lab(PX + R + 10, rows[4] + 68, 'road distance, stop dwell')

    # ---- 5.0 waiting ping ----
    arrow([(220, rows[5] - 12), (PX - R - 4, rows[5] - 12)], color=ACCENT)
    lab(228, rows[5] - 20, '"I am waiting" + GPS fix')
    arrow([(PX - R - 4, rows[5] + 16), (220, rows[5] + 16)], color=ACCENT)
    lab(228, rows[5] + 34, 'driver sees me (his bus only)')
    arrow([(PX + R + 4, rows[5] - 12), (EX, rows[5] - 12)])
    lab(PX + R + 10, rows[5] - 20, 'ping  docId = uid_busId')
    arrow([(PX + R + 4, rows[5] + 16), (600, rows[5] + 16), (600, rows[3] + 70), (EX, rows[3] + 70)])
    lab(PX + R + 10, rows[5] + 34, 'accept / pick up → status')

    # ---- 6.0 admin ----
    arrow([(220, rows[6] - 14), (PX - R - 4, rows[6] - 14)], color=ACCENT)
    lab(228, rows[6] - 26, 'buses, drivers, users, reset seats')
    arrow([(PX - R - 4, rows[6] + 16), (220, rows[6] + 16)], color=ACCENT)
    lab(228, rows[6] + 34, 'stats, map, audit log')
    arrow([(PX + R + 4, rows[6] - 46), (EX, rows[6] - 46)])
    lab(PX + R + 10, rows[6] - 54, 'strikes, accounts')
    arrow([(PX + R + 4, rows[6] - 4), (EX, rows[6] - 4)])
    lab(PX + R + 10, rows[6] + 14, 'buses, availability, seats')
    arrow([(PX + R + 4, rows[6] + 38), (600, rows[6] + 38), (600, rows[6] + 66), (EX, rows[6] + 66)])
    lab(PX + R + 10, rows[6] + 54, 'every write is logged')
    arrow([(PX + R + 4, rows[6] + 74), (600, rows[6] + 74), (600, rows[6] + 136), (EX, rows[6] + 136)])
    lab(PX + R + 10, rows[6] + 92, 'daily reset guard')

    # legend
    s.rect(1330, rows[2] - 90, 200, 132, '#FFFFFF', '#CBE2EC', rx=8, sw=1.1)
    s.text(1344, rows[2] - 70, 'LEGEND', 9.2, TEAL_DARK, anchor='start', weight='700')
    for i, t in enumerate(['circle — process',
                           'square — external actor',
                           'open box — data store',
                           'dashed box — same store again',
                           'blue — human ↔ system',
                           'teal — system ↔ service']):
        s.text(1344, rows[2] - 52 + i * 15, t, 8.6, INK if i < 4 else MUTED, anchor='start')

    s.text(800, 1140, 'Every Firestore listener is memoised in FirestoreService, so one snapshot stream fans out to '
                      'every screen; each portal builds only its visible tab.', 9.2, MUTED, italic=True)
    return s.write('03_dfd_level1.svg')


# =====================================================================
# 4 — Architecture
# =====================================================================
def arch():
    s = SVG(1400, 1010)
    s.title_block('SYSTEM ARCHITECTURE — Palawan BusTrack',
                  'Flutter (Dart) client, Firebase backend, Google Maps platform. Three role portals over one shell.')

    def layer(y, h, label, color='#EFF8FC'):
        s.rect(96, y, 1264, h, color, '#CBE2EC', rx=12, sw=1.2)
        cy_ = y + h / 2
        s.p.append(f'<g transform="rotate(-90 46 {cy_})">'
                   f'<text x="46" y="{cy_}" text-anchor="middle" style="font-family:Segoe UI,Helvetica,Arial,sans-serif;'
                   f'font-size:10px;font-weight:700;fill:{TEAL_DARK};letter-spacing:1.2px">{esc(label)}</text></g>')

    # ---------- presentation ----------
    layer(86, 216, 'PRESENTATION', '#F5FBFE')
    s.text(118, 108, '1 · PRESENTATION — Flutter widgets (lib/screens, lib/widgets)', 10.5, TEAL_DARK,
           anchor='start', weight='700')
    s.box(196, 168, 250, 70, ['LoginScreen', 'email / Google · stay signed in'], CARD, TEAL_DARK)
    s.box(196, 252, 250, 56, ['TermsGateScreen', 'one acceptance per account'], CARD, TEAL_DARK)
    s.box(520, 168, 300, 70, ['AppShell  (shared frame)', 'header · PageView · nav ribbon'], '#E8F5FD', ACCENT, 1.6)
    s.box(520, 252, 300, 56, ['AppHeader + ProfileAvatar', 'portal title · account photo'], CARD, TEAL_DARK)
    s.box(884, 112, 420, 44, ['PASSENGER PORTAL — Dashboard · Live Map · Seats · My Tickets · Settings'], CARD, TEAL_DARK)
    s.box(884, 162, 420, 44, ['BUS PERSONNEL PORTAL — My Bus · Bookings · Manual · Route · Settings'], CARD, TEAL_DARK)
    s.box(884, 212, 420, 44, ['ADMIN PORTAL — Overview · Users · Buses · Map · Logs'], CARD, TEAL_DARK)
    s.text(1094, 284, 'Live Map / Route / Map tabs: swipe off, map keeps the gestures', 8.4, MUTED, italic=True)

    # ---------- domain / services ----------
    layer(320, 196, 'SERVICES', '#F5FBFE')
    s.text(118, 342, '2 · DOMAIN SERVICES — no widget code, unit-tested (lib/services, lib/utils)', 10.5, TEAL_DARK,
           anchor='start', weight='700')
    svc = [('AuthService', 'sign-in, Google, stay signed in', 128),
           ('FirestoreService', 'memoised snapshot hubs, transactions', 322),
           ('LocationService', '100 m / 15 s publish, wake lock', 516),
           ('TripBroadcast', 'keeps the bus live across tabs', 710),
           ('PassengerLocationService', 'waiting pings per bus', 904),
           ('EtaService', 'project on polyline, freeze after 30 s', 1098)]
    for name, sub, x in svc:
        s.box(x + 85, 400, 176, 64, [name, sub], CARD, TEAL_DARK, size=9.6)
    svc2 = [('FareService', '₱2.25/km · ₱50 terminal · ₱15 min', 128),
            ('PalawanRoutes', '113 barangays, 4 routes, polylines', 322),
            ('OfflineCache', 'last buses, owner-scoped', 516),
            ('theme.dart', 'tokens: gradients, radius, ink', 710)]
    for name, sub, x in svc2:
        s.box(x + 85, 478, 176, 52, [name, sub], '#FFFFFF', '#9CC8D8', size=9.4)
    s.text(1094, 478, 'Provider: none — plain Dart classes,', 9, MUTED, anchor='middle', italic=True)
    s.text(1094, 492, 'ValueNotifier / Stream for state', 9, MUTED, anchor='middle', italic=True)

    # ---------- plugins ----------
    layer(536, 118, 'PLUGINS', '#F5FBFE')
    s.text(118, 558, '3 · PLATFORM PLUGINS — pubspec.yaml', 10.5, TEAL_DARK, anchor='start', weight='700')
    plugins = ['firebase_auth', 'cloud_firestore', 'google_sign_in', 'geolocator',
               'permission_handler', 'google_maps_flutter', 'shared_preferences', 'intl', 'uuid']
    x = 96
    for p in plugins:
        w = max(96, len(p) * 6.6 + 22)
        s.box(x + w / 2, 606, w, 32, [p], '#FFFFFF', '#9CC8D8', size=9.2)
        x += w + 14

    # ---------- backend ----------
    layer(674, 200, 'BACKEND', '#F5FBFE')
    s.text(118, 696, '4 · FIREBASE (Spark / free tier) + GOOGLE CLOUD', 10.5, TEAL_DARK, anchor='start', weight='700')
    s.box(230, 762, 300, 78, ['Firebase Authentication', 'email + password · Google Sign-In'], '#FFF7E6', '#C97C0A')
    s.box(566, 762, 300, 78, ['Cloud Firestore', '7 collections · real-time listeners'], '#FFF7E6', '#C97C0A')
    s.box(902, 762, 300, 78, ['Google Maps Platform', 'Maps SDK for Android (key restricted)'], '#FFF7E6', '#C97C0A')
    s.box(1212, 762, 168, 78, ['Google OAuth 2.0', 'client id + consent', 'screen'], '#FFF7E6', '#C97C0A')
    s.text(700, 858, 'Offline: Firestore keeps a local cache; the app additionally caches the last bus list '
                     'in SharedPreferences, so a passenger with no data still sees the last known positions.',
           9, MUTED, italic=True)

    # ---------- arrows between layers ----------
    for x in (520, 700, 1094):
        s.line(x, 302, x, 320, LINE, 1.4, arrow=True)
        s.line(x, 516, x, 536, LINE, 1.4, arrow=True)
        s.line(x, 654, x, 674, LINE, 1.4, arrow=True)

    # ---------- notes ----------
    s.rect(96, 886, 1264, 100, '#FFFFFF', '#CBE2EC', rx=10, sw=1.2)
    s.text(114, 908, 'DEPLOYMENT SHAPE', 9.5, TEAL_DARK, anchor='start', weight='700')
    s.text(114, 928, 'One Flutter codebase → one APK (release 57.5 MB, debug 93 MB). '
                    'Role is read from the users document, so the same APK opens the passenger, bus personnel '
                    'or admin portal.', 9.2, INK, anchor='start')
    s.text(114, 946, 'No server of our own: Firestore rules + the two role-specific queries enforce privacy '
                    '(a driver only ever streams reservations and pings for his own bus).', 9.2, INK, anchor='start')
    s.text(114, 964, 'Package com.palawan.bus_track · Firebase project palawan-bustrack · minSdk as configured in '
                    'android/app/build.gradle.kts.', 9.2, MUTED, anchor='start', italic=True)
    return s.write('04_architecture.svg')


# =====================================================================
# 5 — Flowchart (passenger journey + the two other roles)
# =====================================================================
def flowchart():
    s = SVG(1460, 1560)
    s.title_block('FLOWCHART — how the app is actually used',
                  'Left: the passenger journey (booking → live ETA). Right: what the crew and the admin do in parallel. '
                  'Decision wording matches the code (30 s freeze, transaction on seats, 100 m / 15 s publish).')

    # ---------------- shared start ----------------
    s.term(430, 96, 190, 40, 'START — open app', START)
    s.decision(430, 190, 300, 84, ['Saved session &', '"Stay signed in" on?'])
    s.box(430, 286, 300, 46, ['Load form: email or Google,', 'last email pre-filled'], '#FFFFFF', INK2)
    s.io(430, 288, 300, 46, [])
    s.box(430, 372, 300, 46, ['Firebase verifies credential', '→ AppUser (role)'])
    s.decision(430, 462, 300, 84, ['Terms + Privacy', 'accepted on this phone?'])
    s.box(430, 556, 300, 46, ['TermsGateScreen', 'agree → saved in SharedPreferences'])
    s.decision(430, 664, 300, 92, ['Which role?'])

    # arrows
    s.line(430, 116, 430, 148, arrow=True)
    s.line(430, 232, 430, 263, arrow=True)
    s.text(444, 254, 'No', 9, MUTED, anchor='start')
    s.line(590, 190, 700, 190, arrow=True)
    s.text(612, 182, 'Yes', 9, MUTED, anchor='start')
    s.poly([(700, 190), (700, 372), (582, 372)], arrow=True)
    s.line(430, 310, 430, 349, arrow=True)
    s.line(430, 395, 430, 420, arrow=True)
    s.line(430, 504, 430, 533, arrow=True)
    s.text(444, 524, 'No', 9, MUTED, anchor='start')
    s.line(590, 462, 700, 462, arrow=True)
    s.text(612, 454, 'Yes', 9, MUTED, anchor='start')
    s.poly([(700, 462), (700, 664), (582, 664)], arrow=True, dash='5 4')
    s.line(430, 600, 430, 618, arrow=True)

    # ---------------- passenger branch ----------------
    s.text(300, 736, 'PASSENGER', 10.5, ACCENT, weight='700')
    s.box(300, 772, 300, 44, ['Dashboard: pick route direction,', 'From / To barangay (grouped by town)'])
    s.box(300, 848, 300, 44, ['Bus list for that route', '(live buses, seats free, fare)'])
    s.box(300, 924, 300, 44, ['Seat selection screen', '(seat map of that bus type)'])
    s.decision(300, 1010, 300, 92, ['Seats still free', '(Firestore transaction)?'])
    s.io(300, 1112, 300, 46, ['Ticket + fare written,', 'pickup request created'])
    s.box(300, 1186, 300, 44, ['Live Map → tap the bus icon', '→ arrival card'])
    s.decision(300, 1272, 310, 96, ['New position within', '30 s?'])
    s.io(300, 1372, 300, 46, ['ETA, km along road, speed', 'and arrival time update'])
    s.io(640, 1372, 240, 46, ['Freeze: last ETA,', 'last speed, icon stays'])

    s.poly([(430, 710), (430, 772), (450, 772)], arrow=True)
    s.line(300, 794, 300, 826, arrow=True)
    s.line(300, 870, 300, 902, arrow=True)
    s.line(300, 946, 300, 964, arrow=True)
    s.line(300, 1056, 300, 1089, arrow=True)
    s.text(314, 1080, 'Yes', 9, MUTED, anchor='start')
    s.poly([(150, 1010), (110, 1010), (110, 924), (150, 924)], arrow=True, dash='5 4')
    s.text(96, 968, 'No —', 8.6, MUTED, anchor='end')
    s.text(96, 982, 'pick again', 8.6, MUTED, anchor='end')
    s.line(300, 1158, 300, 1164, arrow=True)
    s.line(300, 1208, 300, 1224, arrow=True)
    s.poly([(300, 1320), (300, 1372), (330, 1372)], arrow=True)
    s.text(312, 1348, 'Yes', 9, MUTED, anchor='start')
    s.poly([(455, 1272), (640, 1272), (640, 1349)], arrow=True, dash='5 4')
    s.text(560, 1262, 'No — crew or passenger offline', 8.6, MUTED)
    s.text(300, 1424, 'numbers move again on the next update', 8.4, MUTED, italic=True)
    s.text(300, 1438, '(both sides online)', 8.4, MUTED, italic=True)
    s.text(640, 1424, '"updated 4m ago", never', 8.4, MUTED, italic=True)
    s.text(640, 1438, '"signal lost"', 8.4, MUTED, italic=True)

    # ---------------- crew branch ----------------
    s.text(880, 736, 'BUS PERSONNEL', 10.5, TEAL_DARK, weight='700')
    s.box(880, 772, 300, 44, ['My Bus → Go Live', '(bus assigned by admin)'])
    s.box(880, 848, 300, 44, ['GPS stream: publish every', '100 m or 15 s (15 m min move)'])
    s.box(880, 924, 300, 44, ['Write lat, lon, speed, heading,', 'lastUpdated to his bus document'])
    s.box(880, 1000, 300, 44, ['Bookings tab: accept, decline,', 'mark full, reset seats'])
    s.box(880, 1076, 300, 44, ['Route map: waiting passengers', 'for HIS bus only (privacy)'])
    s.decision(880, 1168, 300, 92, ['Uplink quiet', '> 30 s?'])
    s.io(880, 1272, 300, 46, ['Chip: "Trip active · 48 km/h"'])
    s.io(880, 1348, 300, 46, ['Chip: "Last update 42s ago · 48 km/h"'])

    s.poly([(538, 664), (880, 664), (880, 750)], arrow=True)
    s.line(880, 794, 880, 826, arrow=True)
    s.line(880, 870, 880, 902, arrow=True)
    s.line(880, 946, 880, 978, arrow=True)
    s.line(880, 1022, 880, 1054, arrow=True)
    s.line(880, 1098, 880, 1122, arrow=True)
    s.poly([(880, 1214), (880, 1249)], arrow=True)
    s.text(892, 1236, 'No', 9, MUTED, anchor='start')
    s.poly([(1030, 1168), (1120, 1168), (1120, 1348), (1030, 1348)], arrow=True, dash='5 4')
    s.text(1132, 1258, 'Yes', 9, MUTED, anchor='start')

    # ---------------- admin branch ----------------
    s.text(1240, 736, 'ADMIN', 10.5, '#8A5A00', weight='700')
    s.box(1240, 772, 260, 44, ['Overview / Users / Buses', 'add · assign driver · strikes'])
    s.box(1240, 848, 260, 44, ['Reset seats, force full/available', 'daily reset guard in meta'])
    s.box(1240, 924, 260, 44, ['Map monitor: all buses', 'tap a bus to inspect'])
    s.box(1240, 1000, 260, 44, ['Logs: last 100 audit entries'])
    s.io(1240, 1090, 260, 46, ['Every write is logged to', 'activity_logs'])

    s.line(1240, 618, 1240, 750, arrow=False)
    s.text(1252, 690, 'taps Admin tab', 8.6, MUTED, anchor='start', italic=True)
    s.line(1240, 794, 1240, 826, arrow=True)
    s.line(1240, 870, 1240, 902, arrow=True)
    s.line(1240, 946, 1240, 978, arrow=True)
    s.line(1240, 1022, 1240, 1067, arrow=True)

    # ---------------- end ----------------
    s.term(300, 1496, 150, 38, 'END / repeat', END)
    s.term(880, 1496, 150, 38, 'END / repeat', END)
    s.term(1240, 1180, 150, 38, 'END / repeat', END)
    return s.write('05_flowchart.svg')


def main():
    for fn in (erd, dfd0, dfd1, arch, flowchart):
        print(fn())


if __name__ == '__main__':
    main()
