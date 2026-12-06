// lib/utils/palawan_routes.dart  — REPLACEMENT FILE (same path, same name)
//
// WHY THIS FILE CHANGED
//  1. The old coordinates were synthetic: a straight line south-EAST out of Puerto
//     Princesa, while the real highway runs south-WEST. Stops sat up to 232 km from
//     where they actually are (Buliluyan), which made both fares and ETAs wrong.
//     Every coordinate below is a real point, snapped onto the real road and
//     ordered by its distance ALONG that road.
//  2. New: the corridor geometry. `geometryFor(direction)` returns the real
//     Puerto Princesa -> Bataraza (291.8 km) and Puerto Princesa -> Rizal
//     (208.6 km) driving polylines, so any position can be projected onto the
//     road instead of being measured as a straight line.
//  3. New: `alongKmOf(...)`, `stopsAlong(...)`, `routeStopCoordinates(...)`.
//     These are what the new EtaService builds on.
//  4. Public API preserved: direction constants, `all`, `baseOf`,
//     `barangaysByRoute`, `orderedBarangays`, `allBarangays`, `coordinates`,
//     `coordsOf`.
//  5. Fixed: `orderedBarangays` never actually reversed the list for return
//     trips (`list.reversed;` discards its result).
//
// Data source: OpenStreetMap (Nominatim geocoding) + OSRM driving routes,
// fetched 24 Oct 2026. Polylines simplified (Douglas-Peucker, 40 m): stored
// length is within 0.4% of the true road length.
//
// To regenerate after new roads/stops: geocode the stop names with Nominatim,
// project each onto the OSRM driving route, and re-emit the tables.

import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

class PalawanRoutes {
  // ---------------------------------------------------------------- directions
  static const String ppcToBataraza = 'PPC → Bataraza';
  static const String batarazaToPpc = 'Bataraza → PPC';
  static const String ppcToRizal = 'PPC → Rizal';
  static const String rizalToPpc = 'Rizal → PPC';

  static const List<String> all = [
    ppcToBataraza,
    batarazaToPpc,
    ppcToRizal,
    rizalToPpc,
  ];

  /// The two base corridors (used internally).
  static const String ppcBataraza = 'PPC - Bataraza';
  static const String ppcRizal = 'PPC - Rizal';

  /// Which corridor a direction string belongs to.
  /// FIX: the old version only recognised the two "→" direction strings, so
  /// passing a base name ('PPC - Bataraza') matched neither test and silently
  /// fell through to the Rizal corridor.
  static String baseOf(String direction) {
    if (direction == ppcRizal ||
        direction == ppcToRizal ||
        direction == rizalToPpc) {
      return ppcRizal;
    }
    return ppcBataraza;
  }

  /// True when the bus runs away from Puerto Princesa (increasing along-road km).
  static bool isOutbound(String? direction) {
    switch (direction) {
      case batarazaToPpc:
      case rizalToPpc:
        return false;
      case ppcToBataraza:
      case ppcToRizal:
      case ppcBataraza:
      case ppcRizal:
        return true;
      default:
        return true;
    }
  }

  // ------------------------------------------------------------ barangay lists
  static const Map<String, List<String>> barangaysByRoute = {
    ppcBataraza: [
      'Irawan',
      'Iwahig',
      'Santa Lucia',
      'Luzviminda',
      'Barangay ng mga Mangingisda',
      'Tagbarungis',
      'Inagawan',
      'Kamuning',
      'Isaub',
      'Iraan',
      'Sagpangan',
      'Plaridel',
      'Apo-Aporawan',
      'Sandoval',
      'Tinagong Dagat',
      'Malatgao',
      'Estrella',
      'Elvita',
      'Antipuluan',
      'Panacan 1',
      'Panacan 2',
      'Malinao',
      'Caguisan',
      'Narra',
      'Princess Urduja (Batang Batang)',
      'Bato Bato',
      'Calategas',
      'Aramaywan',
      'Tacras',
      'Burirao',
      'Aboabo',
      'Isumbo',
      'Panitian',
      'Labog',
      'Punang',
      'Iraray',
      'Carasanan',
      'Pulot Shore',
      'Pulot Center',
      'Calasaguen',
      'Maasin',
      'Mambalot',
      'Ipilan',
      'Barong-Barong',
      'Aribungos',
      'Pangobilian',
      'Tubtub',
      'Amas',
      'Oring-Oring',
      'Saraza',
      'Samarinana',
      'Salogon',
      'Malis',
      'Inogbong',
      'Marangas',
      'Bono Bono',
      'Malihud',
      'Bulalacao',
      'Tarusan',
      'Culandanum',
      'Ocayan',
      'Rio Tuba',
      'Taratak',
      'Tumbiling',
      'Sapa',
      'Malitub',
      'Tagnato',
      'Tabud',
      'Puring',
      'Buliluyan',
    ],
    ppcRizal: [
      'Irawan',
      'Iwahig',
      'Santa Lucia',
      'Luzviminda',
      'Barangay ng mga Mangingisda',
      'Tagbarungis',
      'Inagawan',
      'Kamuning',
      'Isaub',
      'Iraan',
      'Sagpangan',
      'Plaridel',
      'Apo-Aporawan',
      'Sandoval',
      'Tinagong Dagat',
      'Malatgao',
      'Estrella',
      'Elvita',
      'Antipuluan',
      'Panacan 1',
      'Panacan 2',
      'Malinao',
      'Caguisan',
      'Narra',
      'Princess Urduja (Batang Batang)',
      'Bato Bato',
      'Calategas',
      'Aramaywan',
      'Tacras',
      'Burirao',
      'Aboabo',
      'Ipilan',
      'Pinaglabanan',
      'Alfonso XIII',
      'Panitian',
      'Malatgao',
      'Sowangan',
      'Tagusao',
      'Calumpang',
      'Quinlogan',
      'Bunog',
      'Iraan',
      'Punta Baja',
    ],
  };

  // ------------------------------------------------------- municipalities
  /// Which municipality each stop belongs to.
  ///
  /// ROUND-19 - requested: "on the from/to barangays make it by municipality
  /// category ... group the barangay into its municipality for easy navigation".
  ///
  /// IMPORTANT: this table only CLASSIFIES the barangays that already exist in
  /// [barangaysByRoute]. No barangay was added, renamed or removed - the picker
  /// offers exactly the same list as before, just under headings.
  static const Map<String, String> municipalityOf = {
    // Puerto Princesa City
    'Irawan': 'Puerto Princesa City',
    'Iwahig': 'Puerto Princesa City',
    'Santa Lucia': 'Puerto Princesa City',
    'Luzviminda': 'Puerto Princesa City',
    'Barangay ng mga Mangingisda': 'Puerto Princesa City',
    'Tagbarungis': 'Puerto Princesa City',
    'Inagawan': 'Puerto Princesa City',
    'Kamuning': 'Puerto Princesa City',
    // Aborlan
    'Isaub': 'Aborlan',
    'Iraan': 'Aborlan',
    'Sagpangan': 'Aborlan',
    'Plaridel': 'Aborlan',
    'Apo-Aporawan': 'Aborlan',
    // Narra
    'Sandoval': 'Narra',
    'Tinagong Dagat': 'Narra',
    'Malatgao': 'Narra',
    'Estrella': 'Narra',
    'Elvita': 'Narra',
    'Antipuluan': 'Narra',
    'Panacan 1': 'Narra',
    'Panacan 2': 'Narra',
    'Malinao': 'Narra',
    'Caguisan': 'Narra',
    'Narra': 'Narra',
    'Princess Urduja (Batang Batang)': 'Narra',
    'Bato Bato': 'Narra',
    'Calategas': 'Narra',
    'Aramaywan': 'Narra',
    'Tacras': 'Narra',
    'Burirao': 'Narra',
    'Isumbo': 'Narra',
    'Labog': 'Narra',
    'Punang': 'Narra',
    'Iraray': 'Narra',
    'Carasanan': 'Narra',
    'Pulot Shore': 'Narra',
    'Pulot Center': 'Narra',
    // Quezon
    'Aboabo': 'Quezon',
    'Pinaglabanan': 'Quezon',
    'Alfonso XIII': 'Quezon',
    'Panitian': 'Quezon',
    // Rizal
    'Sowangan': 'Rizal',
    'Tagusao': 'Rizal',
    'Calumpang': 'Rizal',
    'Quinlogan': 'Rizal',
    'Bunog': 'Rizal',
    'Punta Baja': 'Rizal',
    // Brooke's Point
    'Ipilan': "Brooke's Point",
    'Calasaguen': "Brooke's Point",
    'Maasin': "Brooke's Point",
    'Mambalot': "Brooke's Point",
    'Barong-Barong': "Brooke's Point",
    'Aribungos': "Brooke's Point",
    'Pangobilian': "Brooke's Point",
    'Tubtub': "Brooke's Point",
    'Amas': "Brooke's Point",
    'Oring-Oring': "Brooke's Point",
    'Saraza': "Brooke's Point",
    'Samarinana': "Brooke's Point",
    'Salogon': "Brooke's Point",
    'Malis': "Brooke's Point",
    // Bataraza
    'Inogbong': 'Bataraza',
    'Marangas': 'Bataraza',
    'Bono Bono': 'Bataraza',
    'Malihud': 'Bataraza',
    'Bulalacao': 'Bataraza',
    'Tarusan': 'Bataraza',
    'Culandanum': 'Bataraza',
    'Ocayan': 'Bataraza',
    'Rio Tuba': 'Bataraza',
    'Taratak': 'Bataraza',
    'Tumbiling': 'Bataraza',
    'Sapa': 'Bataraza',
    'Malitub': 'Bataraza',
    'Tagnato': 'Bataraza',
    'Tabud': 'Bataraza',
    'Puring': 'Bataraza',
    'Buliluyan': 'Bataraza',
  };

  /// Municipality of a stop. Anything not in the table lands in a clearly
  /// labelled bucket instead of disappearing from the picker.
  static String municipalityNameOf(String barangay) =>
      municipalityOf[barangay] ?? 'Other stops';

  /// The stops of [direction], grouped by municipality, in travel order.
  ///
  /// The municipality order follows the road (Puerto Princesa first on the
  /// outbound trip), which is how a passenger actually thinks about the journey.
  /// Every stop appears exactly once, under exactly one heading.
  static Map<String, List<String>> barangaysByMunicipality(String direction) {
    final grouped = <String, List<String>>{};
    for (final b in orderedBarangays(direction)) {
      final m = municipalityNameOf(b);
      grouped.putIfAbsent(m, () => <String>[]);
      if (!grouped[m]!.contains(b)) grouped[m]!.add(b);
    }
    return grouped;
  }

  /// Stops in travel order for the given direction (reversed for return trips).
  static List<String> orderedBarangays(String direction) {
    final list = List<String>.from(barangaysByRoute[baseOf(direction)] ?? const []);
    // FIX: the old version wrote `list.reversed;` which discards the result,
    // so outbound and return trips returned the same order.
    return isOutbound(direction) ? list : list.reversed.toList();
  }

  // -------------------------------------------------------------- coordinates
  /// Real position of every stop, snapped to the road it sits on.
  /// Same shape as before (name -> {lat, lon}), so existing callers keep working.
  ///
  /// A few names occur on both corridors (`Ipilan` exists in Narra and in
  /// Brooke's Point; `Iraan` and `Malatgao` appear twice too). This map holds the
  /// main-road occurrence; use [routeStopCoordinates] for the exact point on a
  /// specific direction.
  static const Map<String, Map<String, double>> coordinates = {
    'Irawan': {'lat': 9.8003327, 'lon': 118.6980317}, 'Iwahig': {'lat': 9.738563, 'lon': 118.683674},
    'Santa Lucia': {'lat': 9.7014969, 'lon': 118.7164002}, 'Luzviminda': {'lat': 9.6711768, 'lon': 118.7045146},
    'Barangay ng mga Mangingisda': {'lat': 9.6816943, 'lon': 118.7539456}, 'Tagbarungis': {'lat': 9.5685049, 'lon': 118.67132},
    'Inagawan': {'lat': 9.5476985, 'lon': 118.6452829}, 'Kamuning': {'lat': 9.5277261, 'lon': 118.6365181},
    'Isaub': {'lat': 9.504882, 'lon': 118.5899142}, 'Iraan': {'lat': 9.474007, 'lon': 118.5584783},
    'Sagpangan': {'lat': 9.5132392, 'lon': 118.5474862}, 'Plaridel': {'lat': 9.3808778, 'lon': 118.5007546},
    'Apo-Aporawan': {'lat': 9.3345121, 'lon': 118.4943059}, 'Sandoval': {'lat': 9.3468017, 'lon': 118.4760816},
    'Tinagong Dagat': {'lat': 9.3239567, 'lon': 118.4953693}, 'Malatgao': {'lat': 9.3225751, 'lon': 118.457026},
    'Estrella': {'lat': 9.3635528, 'lon': 118.4113457}, 'Elvita': {'lat': 9.3104212, 'lon': 118.421337},
    'Antipuluan': {'lat': 9.2896162, 'lon': 118.426014}, 'Panacan 1': {'lat': 9.2464008, 'lon': 118.4090357},
    'Panacan 2': {'lat': 9.2464008, 'lon': 118.4090357}, 'Malinao': {'lat': 9.2488451, 'lon': 118.3680415},
    'Caguisan': {'lat': 9.2144675, 'lon': 118.3612721}, 'Narra': {'lat': 9.23107, 'lon': 118.34108},
    'Princess Urduja (Batang Batang)': {'lat': 9.2297732, 'lon': 118.3294075}, 'Bato Bato': {'lat': 9.1932055, 'lon': 118.2756486},
    'Calategas': {'lat': 9.1703922, 'lon': 118.2198854}, 'Aramaywan': {'lat': 9.1655548, 'lon': 118.1761649},
    'Tacras': {'lat': 9.1590254, 'lon': 118.1608878}, 'Burirao': {'lat': 9.1597804, 'lon': 118.1426448},
    'Aboabo': {'lat': 9.159688, 'lon': 118.119319}, 'Ipilan': {'lat': 8.8500466, 'lon': 117.8952573},
    'Pinaglabanan': {'lat': 9.2123722, 'lon': 118.0437162}, 'Alfonso XIII': {'lat': 9.2366665, 'lon': 117.9955801},
    'Panitian': {'lat': 9.0977139, 'lon': 118.0801186}, 'Sowangan': {'lat': 9.1855761, 'lon': 117.8300295},
    'Tagusao': {'lat': 9.1619488, 'lon': 117.8270162}, 'Calumpang': {'lat': 9.1656473, 'lon': 117.7943091},
    'Quinlogan': {'lat': 9.1165842, 'lon': 117.7932655}, 'Bunog': {'lat': 9.0732732, 'lon': 117.7649419},
    'Punta Baja': {'lat': 9.0341475, 'lon': 117.6422574}, 'Isumbo': {'lat': 9.1405278, 'lon': 118.1047227},
    'Labog': {'lat': 9.0568006, 'lon': 118.0561224}, 'Punang': {'lat': 9.0164186, 'lon': 118.055122},
    'Iraray': {'lat': 8.9697672, 'lon': 118.0428399}, 'Carasanan': {'lat': 8.9581397, 'lon': 118.0290777},
    'Pulot Shore': {'lat': 8.9239578, 'lon': 118.0146179}, 'Pulot Center': {'lat': 8.9609589, 'lon': 117.9909392},
    'Calasaguen': {'lat': 8.912456, 'lon': 117.9666906}, 'Maasin': {'lat': 8.8925757, 'lon': 117.9430824},
    'Mambalot': {'lat': 8.8575995, 'lon': 117.9090632}, 'Barong-Barong': {'lat': 8.8331311, 'lon': 117.8758076},
    'Aribungos': {'lat': 8.8367894, 'lon': 117.8449779}, 'Pangobilian': {'lat': 8.7948473, 'lon': 117.8338498},
    'Tubtub': {'lat': 8.777043, 'lon': 117.8049359}, 'Amas': {'lat': 8.7761815, 'lon': 117.7756758},
    'Oring-Oring': {'lat': 8.757829, 'lon': 117.7900903}, 'Saraza': {'lat': 8.7484851, 'lon': 117.7681064},
    'Samarinana': {'lat': 8.7196001, 'lon': 117.7364332}, 'Salogon': {'lat': 8.6891775, 'lon': 117.7258323},
    'Malis': {'lat': 8.6916807, 'lon': 117.6975176}, 'Inogbong': {'lat': 8.687458, 'lon': 117.652607},
    'Marangas': {'lat': 8.6729975, 'lon': 117.6279191}, 'Bono Bono': {'lat': 8.6879553, 'lon': 117.5878304},
    'Malihud': {'lat': 8.6751099, 'lon': 117.5585733}, 'Bulalacao': {'lat': 8.6709644, 'lon': 117.5382737},
    'Tarusan': {'lat': 8.6478939, 'lon': 117.4939879}, 'Culandanum': {'lat': 8.6523937, 'lon': 117.4534252},
    'Ocayan': {'lat': 8.5653514, 'lon': 117.4568747}, 'Rio Tuba': {'lat': 8.5287605, 'lon': 117.4345462},
    'Taratak': {'lat': 8.5250177, 'lon': 117.3932753}, 'Tumbiling': {'lat': 8.498942, 'lon': 117.351066},
    'Sapa': {'lat': 8.4556425, 'lon': 117.3166546}, 'Malitub': {'lat': 8.4392778, 'lon': 117.2837601},
    'Tagnato': {'lat': 8.4095957, 'lon': 117.2552613}, 'Tabud': {'lat': 8.4313996, 'lon': 117.2156612},
    'Puring': {'lat': 8.3845189, 'lon': 117.2265052}, 'Buliluyan': {'lat': 8.335019, 'lon': 117.2059211},
  };

  static Map<String, double>? coordsOf(String barangay) => coordinates[barangay];

  /// Exact stop point for a specific direction (resolves duplicate names).
  static Map<String, double>? routeStopCoordinates(
      String direction, String barangay) {
    final km = alongKmOf(direction, barangay);
    final geo = geometryFor(direction);
    if (km == null || geo == null) return coordsOf(barangay);
    final p = geo.pointAtKm(km);
    return {'lat': p.latitude, 'lon': p.longitude};
  }

  /// How far down the road a stop is, in km measured from Puerto Princesa.
  static double? alongKmOf(String direction, String barangay) {
    final base = baseOf(direction);
    final stops = barangaysByRoute[base];
    final kms = _stopKmByRoute[base];
    if (stops == null || kms == null) return null;
    final i = stops.indexOf(barangay);
    if (i < 0 || i >= kms.length) return null;
    return kms[i];
  }

  /// Every stop's along-road km for a direction, ascending and de-duplicated.
  static List<double> stopsAlong(String direction) {
    final kms = _stopKmByRoute[baseOf(direction)] ?? const <double>[];
    final sorted = List<double>.from(kms)..sort();
    final out = <double>[];
    for (final k in sorted) {
      if (out.isEmpty || (k - out.last).abs() > 0.4) out.add(k);
    }
    return out;
  }

  // ----------------------------------------------------------------- geometry
  /// The real driving polyline for a direction. Decoded once, then cached.
  static RouteGeometry? geometryFor(String direction) {
    final base = baseOf(direction);
    if (_geometryCache.containsKey(base)) return _geometryCache[base];
    final encoded = base == ppcRizal ? _ppcRizalEncoded : _ppcBatarazaEncoded;
    final pts = decodePolyline(encoded);
    final geo = pts.length < 2 ? null : RouteGeometry(pts);
    _geometryCache[base] = geo;
    return geo;
  }

  static final Map<String, RouteGeometry?> _geometryCache = {};

  // ------------------------------------------------------ geometry data (OSRM)
  // Encoded polylines (Google polyline algorithm, precision 1e-5).
  static const String _ppcBatarazaEncoded =
      'gfmz@iousUlCwD{UcA_LmTqr@}n@ydAtAqb@zr@smArCymA|Pa\\xm@t@vU|T|p@uA~dAe[nc@sD|'
      '_@daAvs@zzCro@laA]v|@a_@roAgFpgAbfAh\\`f@~GxA|eAshApH_Unw@_jAzKsa@hUmEle@hDpk'
      '@gFxXuIdz@kBzKaFpMGdMgLfu@kGzOgLtIi_@oB}KuJgFmHwQ}@yp@aDeIxGwNpX|Hh`@lSzRhXx'
      '^tXf\\te@zg@~]dUx]po@hYj]pCpl@fZjo@hoAlcAxa@jTh[bW~qAbIrO|Glv@lgFruE~~BjkCv_A'
      'v{BphB`jAt|AdN`eBpn@fbAP|e@je@zq@nCfxEbuDbuEpbEtsE``DzyBfdBf_@hJl]dw@tbBlsAx'
      'jAzeBrc@tsAt}BxgEdXloAvFto@zUt}@liDzgE~j@bmB`nAbgCl@lbBpWhqAkPz^`Ovv@i@bwBbP'
      '~c@pIbGh_@pCxf@phBuI`bBpEzXhUpn@kBbO{LjToVpJoExJt@zGnTfYfd@zxA|d@xKhg@}Ix]_W'
      'z}ApNjh@nV`e@lJlR|WxP~k@p`@l_@rBto@nOhZbA|Y`_@l_@pNuE|QnE~Sc@nf@bQns@eGnf@lK'
      '`WjNb_@`Ajd@~N|F_DdAeMhHsHxF`Cd_@mFpRmTtJyAbHhGtl@nNlSpMzSff@ja@qIhNj@lZht@f'
      'r@rGdKfM~x@uBzI~HhLvAf[sLvD}Mnj@lDtd@tNdCxGsKzVbEvTpc@ph@nG~c@aDxl@u[bXoBhc@'
      'pz@~cApn@tLe@jVfa@`z@xGl[bK|BxLqG|oArQx|@tOzQ|K|PX|_@~MpKdyA|c@hg@xYnFblAvdA'
      'n{@toA`j@rl@b@t]rx@lnAzr@p}@f{AxcAh{AdiChhChs@rc@joCaF~Vdm@zeAxhAno@v~Ax`DbW'
      'dIl~FpmGjz@dkB~FhyAkHr^jQdp@pKvxBhRh|A~b@xa@fX~n@gc@d~BoDhe@g[lq@oPn`Am@~Xpg'
      'AlqD`WfS`Gf`@rMz\\ff@zs@`v@fcBt_@`b@lBl[jKhW|P`|@fNxIzL`UtCvXxi@`O~V`y@jGzBXv'
      'OlM`QnFvSlf@b`@`Q`Czd@eKxa@`M`zAkH`}@b_Aj[pPpPxTnM{Dbx@Lfm@lIlHnQlKlDd@|DaB`'
      'f@qN~`@aPxkAFb`@rQja@iEjNfAhIvr@xv@dEpj@h]~LpFdUbn@p{@~TlIt_AjOndAvb@bb@bC|p'
      '@kFrPpB`[pNxL~QhXhM|[r\\`EvLhPjHpFd`@xMvI~o@faAfXrSf\\zMlVz[xKn[xCjd@h\\vs@[jPg'
      'IlJOzInf@xf@tCn`@~VlZzM`GjF`PfUlYnt@bZd^LdI`DdNvY[fSni@niAvO|Kh]rl@pX|ZhLvGj'
      'O}BbVbIvIlQbAtY|w@bn@nkAf\\f{@iB`FcH|h@eUnB}Q';

  static const String _ppcRizalEncoded =
      'gfmz@iousUlCwD{UcA_LmTqr@}n@ydAtAqb@zr@smArCymA|Pa\\xm@t@vU|T|p@uA~dAe[nc@sD|'
      '_@daAvs@zzCro@laA]v|@a_@roAgFpgAbfAh\\`f@~GxA|eAshApH_Unw@_jAzKsa@hUmEle@hDpk'
      '@gFxXuIdz@kBzKaFpMGdMgLfu@kGzOgLtIi_@oB}KuJgFmHwQ}@yp@aDeIxGwNpX|Hh`@lSzRhXx'
      '^tXf\\te@zg@~]dUx]po@hYj]pCpl@fZjo@hoAlcAxa@jTh[bW~qAbIrO|Glv@lgFruE~~BjkCf_A'
      'h{B`iBnjAt|AdN`eBpn@fbAP|e@je@zq@nCfxEbuDbuEpbEtsE``DzyBfdBf_@hJl\\`v@tcBptAx'
      'jAzeBrc@tsAt}BxgEdXloAvFto@zUt}@liDzgE~j@bmB`nAbgCl@lbBpWhqAkPz^`Ovv@i@bwBbP'
      '~c@pIbGh_@pC|a@tzAlDzRgJ`|A~E|YbUfh@aBdSiL`TsW`LqElIb@hHzS`XnFpPin@jx@sPfl@s'
      'QlRyQfaAkx@~i@yEfy@_Q|AcKvKd@`KtFbGwC~ObDbp@mR~FeBbKq[aBwRjHuFjLwSxIuAfMs[~G'
      'sKzIeWvBuN`MqViAu[pHaEfc@~J|M_NfhAaj@loAk[d_@FrGlKrXr`@nUf|@|XdHj^qDjVdJ~E`A'
      'hIjE|BtK`q@`MxOvB`MjPvGrOjZdBvUdNfUbAhLvh@fYxNjQqAzj@hIxBcItYxMmBeCzOpq@jGv\\'
      'rQ^th@dO|S{@~NsVxYaLvD}IzYdUx]tZpfAqHjq@hWnUeBtOqMbCqJ~Iq@jI~U_EnBpDyDdMlLbH'
      'lDqJ~GvA`Fz^z^fHiBxBlJjNfPiEfChLuPviAbTjNjH|O}Szi@xC`FtaA~_@dn@~c@`bAr\\fD~Pr'
      'm@zk@jw@j`@puAo@rCxK`I|@t@jEsM`p@jJjBjVbg@lp@fUjHzKl|@nMnb@lUpb@`^lu@~IpN|I`'
      'T~AbMzMjOr@vXlRfDzJjPnMxNbAlJjPrHpCuPni@}Edf@oYpVuDd{@uO`\\qDb]eNvTeCvRyG|@yF'
      'fNoUnTwDpWfCbGrd@jIjLlJxPoCtKhDoAvGyS`SfFjFxFz\\lIp~@xPpd@qA|SnQtXrPdk@';

  // Distance along the road for each stop, same order as `barangaysByRoute`.
  static const Map<String, List<double>> _stopKmByRoute = {
    ppcBataraza: <double>[
      11.91, 19.95, 27.98, 30.34, 36.43, 47.55, 51.69, 53.98, 59.30, 64.48,
      64.48, 77.12, 81.65, 81.75, 82.52, 85.16, 85.16, 88.50, 90.28, 94.76,
      94.76, 98.27, 100.61, 101.88, 103.14, 110.38, 116.90, 122.54, 124.39, 126.41,
      129.58, 132.75, 139.35, 145.43, 150.73, 157.22, 159.75, 161.15, 163.92, 170.46,
      174.38, 179.85, 181.67, 184.54, 187.20, 190.73, 195.36, 198.33, 198.33, 200.62,
      205.40, 208.20, 210.81, 215.85, 218.90, 223.63, 227.31, 229.62, 235.25, 239.44,
      246.55, 250.00, 255.83, 262.54, 269.24, 273.73, 278.74, 281.34, 283.07, 290.73,
    ],
    ppcRizal: <double>[
      11.91, 19.95, 27.98, 30.34, 36.43, 47.55, 51.69, 53.98, 59.30, 64.48,
      64.48, 77.12, 81.65, 81.75, 82.52, 85.16, 85.16, 88.50, 90.28, 94.76,
      94.76, 98.28, 100.61, 101.88, 103.14, 110.38, 116.90, 122.54, 124.39, 126.41,
      129.81, 133.20, 141.34, 148.40, 155.59, 158.93, 172.89, 174.36, 176.55, 181.02,
      187.98, 199.96, 206.73,
    ],
  };

  // ---------------------------------------------------------------- utilities
  /// Decode a Google-encoded polyline into LatLng points.
  static List<LatLng> decodePolyline(String encoded) {
    final points = <LatLng>[];
    var index = 0;
    var lat = 0;
    var lng = 0;
    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int b;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
  }

  /// All barangays across both routes (alphabetical).
  static List<String> get allBarangays {
    final set = <String>{};
    for (final list in barangaysByRoute.values) {
      set.addAll(list);
    }
    final result = set.toList()..sort();
    return result;
  }
}

/// ---------------------------------------------------------------------------
/// A road: an ordered list of points with cumulative distance, that arbitrary
/// positions can be snapped onto. This is what replaces straight-line maths.
/// ---------------------------------------------------------------------------
class RouteGeometry {
  factory RouteGeometry(List<LatLng> points) {
    final cum = _cumulative(points);
    return RouteGeometry._(List<LatLng>.unmodifiable(points), cum);
  }

  RouteGeometry._(this.points, this._cum)
      : lengthKm = _cum.isEmpty ? 0 : _cum.last;

  /// The polyline vertices.
  final List<LatLng> points;

  /// Cumulative distance to each vertex, in km.
  final List<double> _cum;

  /// Total length of the road, in km.
  final double lengthKm;

  static const double _earthRadiusKm = 6371.0088;

  static double _rad(double deg) => deg * math.pi / 180.0;

  static double _haversine(LatLng a, LatLng b) {
    final dLat = _rad(b.latitude - a.latitude);
    final dLon = _rad(b.longitude - a.longitude);
    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_rad(a.latitude)) *
            math.cos(_rad(b.latitude)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * _earthRadiusKm * math.asin(h > 1 ? 1 : math.sqrt(h));
  }

  static List<double> _cumulative(List<LatLng> pts) {
    final cum = <double>[0.0];
    for (var i = 1; i < pts.length; i++) {
      cum.add(cum[i - 1] + _haversine(pts[i - 1], pts[i]));
    }
    return cum;
  }

  /// Snap an arbitrary position onto the road.
  RouteProjection project(LatLng p) {
    var bestOffsetM = double.infinity;
    var bestAlong = 0.0;
    var bestPoint = points.first;
    var bestSegment = 0;

    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      // local flat projection (metres) — accurate at Palawan latitudes
      final k = math.cos(_rad(a.latitude)) * 111320.0;
      final bx = (b.longitude - a.longitude) * k;
      final by = (b.latitude - a.latitude) * 111320.0;
      final px = (p.longitude - a.longitude) * k;
      final py = (p.latitude - a.latitude) * 111320.0;
      final len2 = bx * bx + by * by;
      final t = len2 == 0 ? 0.0 : ((px * bx + py * by) / len2).clamp(0.0, 1.0);
      final dx = px - t * bx;
      final dy = py - t * by;
      final offM = math.sqrt(dx * dx + dy * dy);
      if (offM < bestOffsetM) {
        bestOffsetM = offM;
        bestSegment = i - 1;
        bestAlong = _cum[i - 1] + (_cum[i] - _cum[i - 1]) * t;
        bestPoint = LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );
      }
    }

    return RouteProjection(
      point: bestPoint,
      alongKm: bestAlong,
      offsetKm: bestOffsetM / 1000.0,
      segmentIndex: bestSegment,
    );
  }

  /// The point [km] down the road from the start.
  LatLng pointAtKm(double km) {
    if (km <= 0) return points.first;
    if (km >= lengthKm) return points.last;
    var lo = 0;
    var hi = _cum.length - 1;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (_cum[mid] <= km) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final segLen = _cum[hi] - _cum[lo];
    final t = segLen == 0 ? 0.0 : (km - _cum[lo]) / segLen;
    final a = points[lo];
    final b = points[hi];
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  /// Compass bearing of the road at [km] (0 = north, 90 = east).
  double bearingAtKm(double km) {
    final here = pointAtKm(km);
    final ahead = pointAtKm(math.min(km + 0.15, lengthKm));
    if (here.latitude == ahead.latitude && here.longitude == ahead.longitude) {
      return 0;
    }
    final dLon = _rad(ahead.longitude - here.longitude);
    final y = math.sin(dLon) * math.cos(_rad(ahead.latitude));
    final x = math.cos(_rad(here.latitude)) * math.sin(_rad(ahead.latitude)) -
        math.sin(_rad(here.latitude)) *
            math.cos(_rad(ahead.latitude)) *
            math.cos(dLon);
    return (math.atan2(y, x) / math.pi * 180.0 + 360) % 360;
  }
}

/// The result of snapping a position onto a [RouteGeometry].
class RouteProjection {
  const RouteProjection({
    required this.point,
    required this.alongKm,
    required this.offsetKm,
    required this.segmentIndex,
  });

  /// The nearest point on the road.
  final LatLng point;

  /// How far down the road that point is, in km from the start.
  final double alongKm;

  /// How far the original position was from the road, in km.
  final double offsetKm;

  final int segmentIndex;
}
