/// A named place near the resident, with coordinates used to place news
/// stories into closeness rings.
class NearbyPlace {
  final String name;

  /// Other spellings that refer to the same place (matched case-sensitively).
  final List<String> aliases;
  final double latitude;
  final double longitude;

  /// True for "Los Angeles" as a whole: only used when a story names no more
  /// specific place.
  final bool isGeneric;

  const NearbyPlace(this.name, this.latitude, this.longitude,
      {this.aliases = const [], this.isGeneric = false});

  List<String> get allNames => [name, ...aliases];
}

/// Fixed list of Los Angeles–area places used to match local news stories.
///
/// Coordinates are approximate neighborhood/city centers. Names that are also
/// common surnames or places elsewhere (e.g. Carson, Hawthorne, Fairfax,
/// Downey, Watts, Bell, Vernon, Hyde Park) are left out on purpose, so that a
/// story about a person or another state isn't matched by mistake. Team and
/// school names (e.g. UCLA) are not used as aliases, so sports stories don't match.
const List<NearbyPlace> laPlaces = [
  // Los Angeles as a whole maps to Downtown.
  NearbyPlace('Los Angeles', 34.0537, -118.2428,
      aliases: ['L.A.', 'LA County', 'L.A. County'], isGeneric: true),
  NearbyPlace('Downtown Los Angeles', 34.0407, -118.2468, aliases: ['downtown L.A.', 'Downtown L.A.', 'DTLA']),
  // Westside & coast.
  NearbyPlace('Westchester', 33.9597, -118.4180),
  NearbyPlace('Playa del Rey', 33.9567, -118.4420),
  NearbyPlace('Playa Vista', 33.9716, -118.4229),
  NearbyPlace('Marina del Rey', 33.9803, -118.4517),
  NearbyPlace('LAX', 33.9416, -118.4085, aliases: ['Los Angeles International Airport']),
  NearbyPlace('Venice', 33.9850, -118.4695),
  NearbyPlace('Mar Vista', 34.0028, -118.4304),
  NearbyPlace('Culver City', 34.0211, -118.3965),
  NearbyPlace('Santa Monica', 34.0195, -118.4912),
  NearbyPlace('Sawtelle', 34.0331, -118.4459),
  NearbyPlace('Century City', 34.0577, -118.4167),
  NearbyPlace('Cheviot Hills', 34.0420, -118.4040),
  NearbyPlace('Westwood', 34.0635, -118.4455),
  NearbyPlace('Brentwood', 34.0522, -118.4737),
  NearbyPlace('Bel Air', 34.1002, -118.4595, aliases: ['Bel-Air']),
  NearbyPlace('Pacific Palisades', 34.0481, -118.5265, aliases: ['the Palisades']),
  NearbyPlace('Topanga', 34.0934, -118.6015),
  NearbyPlace('Malibu', 34.0259, -118.7798),
  NearbyPlace('Beverly Hills', 34.0736, -118.4004),
  NearbyPlace('Ladera Heights', 33.9944, -118.3756),
  NearbyPlace('Baldwin Hills', 34.0090, -118.3620),
  NearbyPlace('View Park', 33.9940, -118.3480),
  // South Bay.
  NearbyPlace('Inglewood', 33.9617, -118.3531),
  NearbyPlace('Lennox', 33.9381, -118.3526),
  NearbyPlace('El Segundo', 33.9192, -118.4165),
  NearbyPlace('Manhattan Beach', 33.8847, -118.4109),
  NearbyPlace('Hermosa Beach', 33.8622, -118.3995),
  NearbyPlace('Redondo Beach', 33.8492, -118.3884),
  NearbyPlace('Torrance', 33.8358, -118.3406),
  NearbyPlace('Gardena', 33.8883, -118.3090),
  NearbyPlace('Rancho Palos Verdes', 33.7445, -118.3870, aliases: ['Palos Verdes']),
  NearbyPlace('San Pedro', 33.7361, -118.2923),
  NearbyPlace('Long Beach', 33.7701, -118.1937),
  NearbyPlace('Compton', 33.8958, -118.2201),
  NearbyPlace('Lynwood', 33.9303, -118.2115),
  NearbyPlace('South Gate', 33.9547, -118.2120),
  NearbyPlace('Huntington Park', 33.9817, -118.2251),
  // Central & South LA.
  NearbyPlace('South Los Angeles', 33.9897, -118.2913, aliases: ['South L.A.']),
  NearbyPlace('Crenshaw', 34.0050, -118.3350),
  NearbyPlace('Leimert Park', 34.0050, -118.3310),
  NearbyPlace('Mid-City', 34.0400, -118.3540),
  NearbyPlace('Miracle Mile', 34.0629, -118.3519),
  NearbyPlace('Koreatown', 34.0577, -118.3009),
  NearbyPlace('Westlake', 34.0560, -118.2750),
  NearbyPlace('MacArthur Park', 34.0596, -118.2781),
  NearbyPlace('Echo Park', 34.0782, -118.2606),
  NearbyPlace('Silver Lake', 34.0869, -118.2702),
  NearbyPlace('Los Feliz', 34.1063, -118.2848),
  NearbyPlace('Hollywood', 34.0928, -118.3287),
  NearbyPlace('West Hollywood', 34.0900, -118.3617, aliases: ['WeHo']),
  NearbyPlace('Hollywood Hills', 34.1250, -118.3400),
  NearbyPlace('Chinatown', 34.0623, -118.2383),
  NearbyPlace('Arts District', 34.0400, -118.2330),
  NearbyPlace('Boyle Heights', 34.0339, -118.2054),
  NearbyPlace('East Los Angeles', 34.0239, -118.1720, aliases: ['East L.A.']),
  // Northeast LA & San Gabriel Valley.
  NearbyPlace('Highland Park', 34.1150, -118.1920),
  NearbyPlace('Eagle Rock', 34.1394, -118.2131),
  NearbyPlace('Glendale', 34.1425, -118.2551),
  NearbyPlace('Pasadena', 34.1478, -118.1445),
  NearbyPlace('South Pasadena', 34.1161, -118.1503),
  NearbyPlace('Altadena', 34.1897, -118.1312),
  NearbyPlace('La Cañada Flintridge', 34.1992, -118.1879, aliases: ['La Canada Flintridge']),
  NearbyPlace('Alhambra', 34.0953, -118.1270),
  NearbyPlace('Monterey Park', 34.0625, -118.1228),
  NearbyPlace('Whittier', 33.9792, -118.0328),
  NearbyPlace('Norwalk', 33.9022, -118.0817),
  // San Fernando Valley & north.
  NearbyPlace('Burbank', 34.1808, -118.3090),
  NearbyPlace('Studio City', 34.1396, -118.3870),
  NearbyPlace('Sherman Oaks', 34.1508, -118.4490),
  NearbyPlace('Encino', 34.1592, -118.5012),
  NearbyPlace('Van Nuys', 34.1867, -118.4490),
  NearbyPlace('North Hollywood', 34.1870, -118.3813, aliases: ['NoHo']),
  NearbyPlace('Sun Valley', 34.2175, -118.3703),
  NearbyPlace('Reseda', 34.2011, -118.5361),
  NearbyPlace('Northridge', 34.2283, -118.5368),
  NearbyPlace('Woodland Hills', 34.1684, -118.6059),
  NearbyPlace('Calabasas', 34.1367, -118.6615),
  NearbyPlace('Tujunga', 34.2522, -118.2884),
  NearbyPlace('Sylmar', 34.3078, -118.4492),
  NearbyPlace('San Fernando', 34.2819, -118.4390),
  NearbyPlace('Santa Clarita', 34.3917, -118.5426),
];
