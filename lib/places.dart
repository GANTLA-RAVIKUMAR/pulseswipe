// Indian states and cities: finds the reader's place from coordinates (on the
// device, nothing is sent anywhere), the language of a state, and which
// stories are from the reader's area.

import 'dart:math' as math;

import 'models.dart';

const String allIndia = 'All India';

const Map<String, ({String language, Map<String, (double, double)> cities})>
_states = {
  'Andhra Pradesh': (
    language: 'తెలుగు',
    cities: {
      'Vijayawada': (16.51, 80.65),
      'Visakhapatnam': (17.69, 83.22),
      'Guntur': (16.31, 80.44),
      'Tirupati': (13.63, 79.42),
      'Nellore': (14.44, 79.99),
      'Kurnool': (15.83, 78.04),
      'Rajahmundry': (17.00, 81.80),
      'Kakinada': (16.99, 82.25),
      'Kadapa': (14.47, 78.82),
      'Anantapur': (14.68, 77.60),
      'Ongole': (15.51, 80.05),
      'Srikakulam': (18.30, 83.90),
      'Eluru': (16.71, 81.10),
      'Chittoor': (13.22, 79.10),
      'Nandyal': (15.48, 78.48),
      'Vizianagaram': (18.11, 83.40),
    },
  ),
  'Arunachal Pradesh': (
    language: 'English',
    cities: {'Itanagar': (27.08, 93.61)},
  ),
  'Assam': (
    language: 'English',
    cities: {
      'Guwahati': (26.14, 91.74),
      'Silchar': (24.83, 92.78),
      'Dibrugarh': (27.47, 94.91),
      'Tezpur': (26.63, 92.80),
    },
  ),
  'Bihar': (
    language: 'हिन्दी',
    cities: {
      'Patna': (25.59, 85.14),
      'Gaya': (24.80, 85.00),
      'Bhagalpur': (25.24, 86.98),
      'Muzaffarpur': (26.12, 85.39),
      'Purnia': (25.78, 87.47),
      'Darbhanga': (26.15, 85.90),
    },
  ),
  'Chandigarh': (language: 'हिन्दी', cities: {'Chandigarh': (30.73, 76.78)}),
  'Chhattisgarh': (
    language: 'हिन्दी',
    cities: {
      'Raipur': (21.25, 81.63),
      'Bilaspur': (22.08, 82.14),
      'Jagdalpur': (19.08, 82.02),
      'Ambikapur': (23.12, 83.20),
    },
  ),
  'Delhi': (language: 'हिन्दी', cities: {'Delhi': (28.61, 77.21)}),
  'Goa': (
    language: 'English',
    cities: {'Panaji': (15.49, 73.83), 'Margao': (15.27, 73.96)},
  ),
  'Gujarat': (
    language: 'English',
    cities: {
      'Ahmedabad': (23.02, 72.57),
      'Surat': (21.17, 72.83),
      'Vadodara': (22.31, 73.18),
      'Rajkot': (22.30, 70.80),
      'Bhavnagar': (21.76, 72.15),
      'Jamnagar': (22.47, 70.06),
      'Bhuj': (23.24, 69.67),
    },
  ),
  'Haryana': (
    language: 'हिन्दी',
    cities: {
      'Gurugram': (28.46, 77.03),
      'Faridabad': (28.41, 77.31),
      'Hisar': (29.15, 75.72),
      'Karnal': (29.69, 76.99),
      'Rohtak': (28.90, 76.61),
      'Ambala': (30.38, 76.78),
    },
  ),
  'Himachal Pradesh': (
    language: 'हिन्दी',
    cities: {'Shimla': (31.10, 77.17), 'Dharamshala': (32.22, 76.32)},
  ),
  'Jammu and Kashmir': (
    language: 'English',
    cities: {'Srinagar': (34.08, 74.80), 'Jammu': (32.73, 74.86)},
  ),
  'Jharkhand': (
    language: 'हिन्दी',
    cities: {
      'Ranchi': (23.34, 85.31),
      'Jamshedpur': (22.80, 86.20),
      'Dhanbad': (23.80, 86.43),
      'Deoghar': (24.49, 86.70),
    },
  ),
  'Karnataka': (
    language: 'ಕನ್ನಡ',
    cities: {
      'Bengaluru': (12.97, 77.59),
      'Mysuru': (12.30, 76.64),
      'Mangaluru': (12.91, 74.86),
      'Hubballi': (15.36, 75.12),
      'Belagavi': (15.85, 74.50),
      'Kalaburagi': (17.33, 76.83),
      'Ballari': (15.14, 76.92),
      'Davanagere': (14.46, 75.92),
      'Shivamogga': (13.93, 75.57),
      'Vijayapura': (16.83, 75.71),
      'Raichur': (16.21, 77.35),
      'Bidar': (17.91, 77.52),
    },
  ),
  'Kerala': (
    language: 'മലയാളം',
    cities: {
      'Thiruvananthapuram': (8.52, 76.94),
      'Kochi': (9.93, 76.27),
      'Kozhikode': (11.26, 75.78),
      'Thrissur': (10.53, 76.21),
      'Kannur': (11.87, 75.37),
      'Kollam': (8.89, 76.61),
      'Palakkad': (10.79, 76.65),
      'Alappuzha': (9.50, 76.34),
      'Kottayam': (9.59, 76.52),
      'Kasaragod': (12.50, 74.99),
      'Malappuram': (11.07, 76.07),
      'Wayanad': (11.61, 76.08),
    },
  ),
  'Ladakh': (language: 'English', cities: {'Leh': (34.15, 77.58)}),
  'Madhya Pradesh': (
    language: 'हिन्दी',
    cities: {
      'Bhopal': (23.26, 77.41),
      'Indore': (22.72, 75.86),
      'Jabalpur': (23.18, 79.99),
      'Gwalior': (26.22, 78.18),
      'Ujjain': (23.18, 75.78),
      'Rewa': (24.53, 81.30),
      'Sagar': (23.84, 78.74),
      'Khargone': (21.82, 75.61),
    },
  ),
  'Maharashtra': (
    language: 'मराठी',
    cities: {
      'Mumbai': (19.08, 72.88),
      'Pune': (18.52, 73.86),
      'Nagpur': (21.15, 79.09),
      'Nashik': (20.00, 73.79),
      'Chhatrapati Sambhajinagar': (19.88, 75.34),
      'Solapur': (17.66, 75.91),
      'Kolhapur': (16.70, 74.24),
      'Amravati': (20.93, 77.75),
      'Nanded': (19.15, 77.31),
      'Ratnagiri': (16.99, 73.31),
      'Jalgaon': (21.01, 75.56),
      'Latur': (18.41, 76.56),
      'Chandrapur': (19.96, 79.30),
    },
  ),
  'Manipur': (language: 'English', cities: {'Imphal': (24.82, 93.94)}),
  'Meghalaya': (language: 'English', cities: {'Shillong': (25.58, 91.89)}),
  'Mizoram': (language: 'English', cities: {'Aizawl': (23.73, 92.72)}),
  'Nagaland': (
    language: 'English',
    cities: {'Kohima': (25.67, 94.11), 'Dimapur': (25.91, 93.73)},
  ),
  'Odisha': (
    language: 'English',
    cities: {
      'Bhubaneswar': (20.30, 85.82),
      'Cuttack': (20.46, 85.88),
      'Rourkela': (22.26, 84.85),
      'Sambalpur': (21.47, 83.97),
      'Berhampur': (19.31, 84.79),
      'Koraput': (18.81, 82.71),
    },
  ),
  'Puducherry': (language: 'தமிழ்', cities: {'Puducherry': (11.94, 79.81)}),
  'Punjab': (
    language: 'English',
    cities: {
      'Ludhiana': (30.90, 75.86),
      'Amritsar': (31.63, 74.87),
      'Jalandhar': (31.33, 75.58),
      'Patiala': (30.34, 76.39),
      'Bathinda': (30.21, 74.95),
    },
  ),
  'Rajasthan': (
    language: 'हिन्दी',
    cities: {
      'Jaipur': (26.91, 75.79),
      'Jodhpur': (26.24, 73.02),
      'Udaipur': (24.59, 73.71),
      'Kota': (25.21, 75.86),
      'Bikaner': (28.02, 73.31),
      'Ajmer': (26.45, 74.64),
      'Jaisalmer': (26.92, 70.91),
      'Alwar': (27.55, 76.63),
    },
  ),
  'Sikkim': (language: 'English', cities: {'Gangtok': (27.33, 88.61)}),
  'Tamil Nadu': (
    language: 'தமிழ்',
    cities: {
      'Chennai': (13.08, 80.27),
      'Coimbatore': (11.02, 76.96),
      'Madurai': (9.93, 78.12),
      'Tiruchirappalli': (10.79, 78.70),
      'Salem': (11.66, 78.15),
      'Tirunelveli': (8.71, 77.76),
      'Vellore': (12.92, 79.13),
      'Thoothukudi': (8.76, 78.13),
      'Erode': (11.34, 77.72),
      'Thanjavur': (10.79, 79.14),
      'Nagercoil': (8.18, 77.43),
      'Hosur': (12.74, 77.83),
    },
  ),
  'Telangana': (
    language: 'తెలుగు',
    cities: {
      'Hyderabad': (17.39, 78.49),
      'Warangal': (17.97, 79.59),
      'Nizamabad': (18.67, 78.09),
      'Karimnagar': (18.44, 79.13),
      'Khammam': (17.25, 80.15),
      'Mahabubnagar': (16.75, 77.99),
      'Nalgonda': (17.05, 79.27),
      'Adilabad': (19.67, 78.53),
      'Siddipet': (18.10, 78.85),
      'Suryapet': (17.14, 79.62),
      'Mancherial': (18.87, 79.46),
      'Kothagudem': (17.55, 80.62),
    },
  ),
  'Tripura': (language: 'বাংলা', cities: {'Agartala': (23.83, 91.28)}),
  'Uttar Pradesh': (
    language: 'हिन्दी',
    cities: {
      'Lucknow': (26.85, 80.95),
      'Kanpur': (26.45, 80.33),
      'Varanasi': (25.32, 82.97),
      'Prayagraj': (25.44, 81.85),
      'Agra': (27.18, 78.01),
      'Noida': (28.54, 77.39),
      'Ghaziabad': (28.67, 77.45),
      'Meerut': (28.98, 77.71),
      'Gorakhpur': (26.76, 83.37),
      'Bareilly': (28.37, 79.43),
      'Aligarh': (27.90, 78.08),
      'Jhansi': (25.45, 78.57),
      'Ayodhya': (26.80, 82.20),
      'Moradabad': (28.84, 78.77),
      'Gonda': (27.13, 81.96),
    },
  ),
  'Uttarakhand': (
    language: 'हिन्दी',
    cities: {'Dehradun': (30.32, 78.03), 'Haldwani': (29.22, 79.51)},
  ),
  'West Bengal': (
    language: 'বাংলা',
    cities: {
      'Kolkata': (22.57, 88.36),
      'Siliguri': (26.73, 88.40),
      'Asansol': (23.68, 86.97),
      'Durgapur': (23.52, 87.31),
      'Kharagpur': (22.35, 87.23),
      'Malda': (25.01, 88.14),
      'Berhampore': (24.10, 88.25),
    },
  ),
};

/// Other spellings used in news text.
const Map<String, String> _aliases = {
  'bangalore': 'Bengaluru',
  'mysore': 'Mysuru',
  'mangalore': 'Mangaluru',
  'hubli': 'Hubballi',
  'belgaum': 'Belagavi',
  'gulbarga': 'Kalaburagi',
  'bellary': 'Ballari',
  'shimoga': 'Shivamogga',
  'vizag': 'Visakhapatnam',
  'trivandrum': 'Thiruvananthapuram',
  'cochin': 'Kochi',
  'calicut': 'Kozhikode',
  'keralam': 'Kerala',
  'trichy': 'Tiruchirappalli',
  'tuticorin': 'Thoothukudi',
  'pondicherry': 'Puducherry',
  'bombay': 'Mumbai',
  'calcutta': 'Kolkata',
  'gurgaon': 'Gurugram',
  'allahabad': 'Prayagraj',
  'new delhi': 'Delhi',
  'kashmir': 'Jammu and Kashmir',
};

/// Every known name, lower case, with the state it belongs to.
final Map<String, String> _stateByName = () {
  final names = <String, String>{};
  for (final MapEntry(key: state, value: info) in _states.entries) {
    names[state.toLowerCase()] = state;
    for (final city in info.cities.keys) {
      names[city.toLowerCase()] = state;
    }
  }
  _aliases.forEach((alias, name) => names[alias] = names[name.toLowerCase()]!);
  return names;
}();

List<String> get stateNames => _states.keys.toList();

/// State of a city or state name, or null for [allIndia] and unknown places.
String? stateOf(String place) => _stateByName[place.trim().toLowerCase()];

/// App language of a place; English where the app lacks the local one.
String languageForPlace(String place) =>
    _states[stateOf(place)]?.language ?? 'English';

/// Places whose name starts with [query], cities with their state.
List<({String name, String? state})> searchPlaces(String query) {
  final q = query.trim().toLowerCase();
  return [
    if (allIndia.toLowerCase().startsWith(q)) (name: allIndia, state: null),
    for (final state in _states.keys)
      if (state.toLowerCase().startsWith(q)) (name: state, state: null),
    if (q.isNotEmpty)
      for (final MapEntry(key: state, value: info) in _states.entries)
        for (final city in info.cities.keys)
          if (city != state &&
              (city.toLowerCase().startsWith(q) ||
                  _aliases.entries.any(
                    (a) => a.value == city && a.key.startsWith(q),
                  )))
            (name: city, state: state),
  ];
}

/// The nearest city within 300 km, or null (outside India).
String? nearestCity(double latitude, double longitude) {
  String? nearest;
  var best = 300.0;
  for (final info in _states.values) {
    for (final MapEntry(key: city, value: (lat, lon)) in info.cities.entries) {
      final north = (lat - latitude) * 111.2;
      final east =
          (lon - longitude) * 111.2 * math.cos(latitude * math.pi / 180);
      final distance = math.sqrt(north * north + east * east);
      if (distance < best) {
        best = distance;
        nearest = city;
      }
    }
  }
  return nearest;
}

/// How a story relates to the reader's place.
enum HomeMatch { city, state, elsewhere, none }

final Map<String, RegExp> _mentions = {};

RegExp _mentionOf(
  String key,
  bool Function(String name, String state) test,
) => _mentions[key] ??= RegExp(
  '\\b(?:${[for (final MapEntry(key: name, value: state) in _stateByName.entries)
    if (test(name, state)) RegExp.escape(name)].join('|')})\\b',
);

HomeMatch matchHome(NewsCard card, String home) {
  final state = stateOf(home);
  if (state == null) return HomeMatch.none;
  final text = '${card.headline} ${card.tags.join(' ')} ${card.location ?? ''}'
      .toLowerCase();
  final homeName = home.toLowerCase();
  if (homeName != state.toLowerCase() &&
      _mentionOf(
        'city $homeName',
        (name, _) =>
            name == homeName || _aliases[name]?.toLowerCase() == homeName,
      ).hasMatch(text)) {
    return HomeMatch.city;
  }
  if (_mentionOf('state $state', (_, s) => s == state).hasMatch(text)) {
    return HomeMatch.state;
  }
  if (card.category == NewsCategory.local) {
    // National news is reported from Delhi, so Delhi is never "elsewhere".
    for (final name in [card.location ?? '', ...card.tags]) {
      final other = stateOf(name);
      if (other != null && other != 'Delhi') return HomeMatch.elsewhere;
    }
  }
  return HomeMatch.none;
}
