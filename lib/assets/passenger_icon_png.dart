// lib/assets/passenger_icon_png.dart — NEW FILE (round 14)
//
// The passenger marker picture, embedded exactly like the bus picture in
// lib/assets/bus_icon_png.dart.
//
// WHY EMBEDDED AND NOT ONLY assets/images/user_icon.png:
//   Loading an asset that is not declared in pubspec.yaml fails at runtime, and
//   the passenger marker would silently disappear from the crew map. These bytes
//   need no pubspec entry, no file copy, and cannot be "not found".
//   lib/widgets/map_markers.dart still PREFERS assets/images/user_icon.png when
//   you declare it - these bytes are the always-there fallback.
import 'dart:convert';
import 'dart:typed_data';

const String _kPassengerIconPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD70lEQVR42u2dS5LbMAxEBZQXuUEOmHPlgLlBdspqUlMuf2j+BKAf'
    '9vaQ6IcGqJHk4yAIQjes+gbP8zyHEmRmACAitiIUhuDaQBiia8NgiK4NgyG8NgimIPqP33+6Pvf318/yMFgl8XuF3g1GJAgsu/C7'
    'RF8BQwQQLKPwV4s+G4YrQbAs4kcVfRYMV0FgCK8NgkUVP7vwIyDshMCiiV9N+F4QdkFgCK8NgiP+NdG659VXQx3xtSGwq8RXFr63'
    'JaxoB474edxghRM44mtD4IivDYEjvjYEjvjaEHiEjRDX5c5XVj/ir4dg1AUc8bUhcMTXhsBmA5BB/FdX3aKv/9Xae64Umor4Pbdr'
    'Zbz17FMIbrOPfBWEv/9sppZ2nuf5CQTTjoERkzTrvv4VzwdEybXPqP7K4meE4BOndipf2wl8tPpVxI8KwahmPvJF0ap/lziRIBht'
    'BX4Q0uEryKtc/dlcYAiAKs/nK8c7Db1C9RP9mjiTv/aJwKl+bRfgFMApgOFPeRj8yAGw/3ptgBZAC8D+ldtAswNEtv+r1hY1J5+s'
    'ixZACyAA4E3/zzD9715j9Jw8W9+9xjgADqB7Bq5a/dIzwGpxql0MK9kCVolU8UqovxsAgaCe+N+19sobn7X2rDloWfftKB5fSaj0'
    'bODMKA/AIzEzPx0MAPRzTgEEABAAQAAAAQAEABAcAx/HzCd3qh4dbwje991VgLgh/NjfzA7CDeG1QfAMSc6wroh5alnTfwcwM8tw'
    'T0DkR7KzuMH3F0mmOgZmeR4/yzpTAZApqZnW6yRTe91OErXX78+Gg0oiKMYzze41dqpHex9O0rT346qCKNp/EwArfqFavfqj7OuR'
    'ttwPIB4ejeDqrSba7xl4q1UQueOZprQAWgAWrdxe/FPLoP/n2+crLR2htKHyXnKI3MPf8BCIC9RoKZwCOAX0WwguELv6W1p4kwMw'
    'C9Tr/dNaAC6Q+zjpM4gCgnzWP30IBIJcld8FALNAnd7f7QC0ghrWv+w6ABDksP4hAN6RBgT7xe9tz90OAAT5xR9uAUCQW/wlMwAQ'
    '5MrdMAAtBALBGvFnHMunOMAsCFRe4vxun7vEn9oCcIJclb9kBgCCXOIvGQKBII/4x3Ecy67tt75w6lE/rAzI/X5b97rq/zDLjoGt'
    'C1Z2g6vFX34doBeCqqeB1t8t2iX+cWx4U+jXBt61hCqvXs1Q9VtmgJG54AsE1faw876L7Td4VPuF0sziXwIAIMQQfssQGHHDiB/E'
    'AXCDGEUQqgpVQIjkfk5itPcYOuFVHCEy2CkqLisIGRwtneVGhyFbG0vdc6PAkHl2KTV07QKi0rBafuoehYILVgRB1I1/JTRTZ3Xt'
    '2bMAAAAASUVORK5CYII=';

/// Decoded PNG bytes of the passenger marker (128 x 128, transparent corners).
final Uint8List kPassengerIconBytes = base64Decode(_kPassengerIconPngBase64);
