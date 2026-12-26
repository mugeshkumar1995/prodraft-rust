/// Curated reference stills from famous (public-domain) films, grouped by
/// shot type, used to suggest example images when attaching a reference
/// image to a shot.
///
/// All images are hosted on Wikimedia Commons. Picking one downloads it
/// into managed image storage (see [ImageStorageService.importUrl]) so it
/// keeps working offline and in PDF exports.
class ShotImageSuggestion {
  /// Film title, e.g. "Casablanca".
  final String film;

  /// Release year, e.g. 1942.
  final int year;

  /// Short note on why this still is a good example of the shot type.
  final String note;

  /// Direct Wikimedia Commons image URL (used for both the preview
  /// thumbnail and the downloaded copy).
  final String url;

  const ShotImageSuggestion({
    required this.film,
    required this.year,
    required this.note,
    required this.url,
  });

  String get label => '$film ($year)';
}

/// Suggestions keyed by the built-in [ShotType] option key stored in
/// [Shot.shotType]. User-added custom shot types have no entry and fall
/// back to the full catalog in the picker UI.
const Map<String, List<ShotImageSuggestion>> shotImageSuggestions = {
  'wideShot': [
    ShotImageSuggestion(
      film: 'Lawrence of Arabia',
      year: 1962,
      note: 'Train attack — tiny subject against a vast desert landscape',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/thumb/b/bd/Lawrence_of_Arabia_train_attack_%28from_trailer%29_1.jpg/960px-Lawrence_of_Arabia_train_attack_%28from_trailer%29_1.jpg',
    ),
    ShotImageSuggestion(
      film: 'The General',
      year: 1926,
      note: 'Keaton on the cow-catcher — full figure and machine in frame',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/thumb/f/fb/Buster_Keaton_on_the_cow-catcher_in_The_General.jpg/960px-Buster_Keaton_on_the_cow-catcher_in_The_General.jpg',
    ),
    ShotImageSuggestion(
      film: 'It Happened One Night',
      year: 1934,
      note: 'Hitchhiking scene — full bodies with the road and setting',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/2/2e/Claudette_Colbert_in_It_Happened_One_Night.jpg',
    ),
    ShotImageSuggestion(
      film: 'Battleship Potemkin',
      year: 1925,
      note: 'Odessa Steps — deep staging from foreground to distant soldiers',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/9/95/Potemkin-still3.jpg',
    ),
  ],
  'mediumShot': [
    ShotImageSuggestion(
      film: 'Vertigo',
      year: 1958,
      note: 'Stewart framed waist-up in a doorway',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/8/81/Vertigo_1958_trailer_Stewart_looking.jpg',
    ),
    ShotImageSuggestion(
      film: 'Casablanca',
      year: 1942,
      note: 'Bogart chest-up — classic medium close framing',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/6/62/Humphrey_Bogart_in_Casablanca_trailer.jpg',
    ),
    ShotImageSuggestion(
      film: 'Vertigo',
      year: 1958,
      note: 'Stewart at Fort Point — waist-up with the bay behind',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/e/e5/Vertigo_1958_trailer_Fort_Point_Stewart.jpg',
    ),
    ShotImageSuggestion(
      film: 'Vertigo',
      year: 1958,
      note: 'Novak in bed — medium framing inside the set',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/2/29/Vertigo_1958_trailer_Novak.jpg',
    ),
  ],
  'closeUp': [
    ShotImageSuggestion(
      film: 'Lawrence of Arabia',
      year: 1962,
      note: "O'Toole — face fills the frame, eyes carry the moment",
      url:
          'https://upload.wikimedia.org/wikipedia/commons/8/8a/Peter_O%27Toole_--_LOA_trailer.jpg',
    ),
    ShotImageSuggestion(
      film: 'Dr. Jekyll and Mr. Hyde',
      year: 1941,
      note: 'Bergman — soft-lit close-up on emotion',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/5/5e/Ingrid_Bergman_in_Dr._Jekyll_and_Mr._Hyde_Trailer.jpg',
    ),
    ShotImageSuggestion(
      film: 'Dr. Jekyll and Mr. Hyde',
      year: 1941,
      note: 'Tracy — head-and-shoulders portrait close-up',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/5/51/Spencer_Tracy_in_Dr._Jekyll_and_Mr._Hyde_trailer.jpg',
    ),
  ],
  'extremeCloseUp': [
    ShotImageSuggestion(
      film: 'Battleship Potemkin',
      year: 1925,
      note: 'Screaming face — features overflow the frame edges',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/a/ab/Potemkin-still1.jpg',
    ),
    ShotImageSuggestion(
      film: 'Battleship Potemkin',
      year: 1925,
      note: 'Woman with pince-nez — tight framing on shock',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/1/18/Potemkin-still4.jpg',
    ),
  ],
  'twoShot': [
    ShotImageSuggestion(
      film: 'Casablanca',
      year: 1942,
      note: 'Bogart and Bergman in profile, sharing one tight frame',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/8/87/Casablanca%2C_Trailer_Screenshot.JPG',
    ),
    ShotImageSuggestion(
      film: 'Charade',
      year: 1963,
      note: 'Grant and Hepburn side by side, both full in frame',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/thumb/3/32/Cary_Grant_and_Audrey_Hepburn_in_Charade_2.jpg/500px-Cary_Grant_and_Audrey_Hepburn_in_Charade_2.jpg',
    ),
    ShotImageSuggestion(
      film: 'Sunrise',
      year: 1927,
      note: 'Swamp embrace — two faces balanced in the composition',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/thumb/3/38/George_O%27Brien_and_Margaret_Livingston_in_Sunrise.jpeg/960px-George_O%27Brien_and_Margaret_Livingston_in_Sunrise.jpeg',
    ),
    ShotImageSuggestion(
      film: 'Vertigo',
      year: 1958,
      note: 'Embrace by the sea — two subjects against the horizon',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/b/b2/Vertigo_1958_trailer_embrace.jpg',
    ),
    ShotImageSuggestion(
      film: 'Charade',
      year: 1963,
      note: 'Grant and Hepburn — tight profile two shot',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/8/86/Cary_Grant_and_Audrey_Hepburn_in_Charade.jpg',
    ),
  ],
  'overTheShoulder': [
    ShotImageSuggestion(
      film: 'Casablanca',
      year: 1942,
      note: "Bergman seen over Bogart's shoulder",
      url:
          'https://upload.wikimedia.org/wikipedia/commons/b/b9/Ingrid_Bergman_in_Casablanca_trailer.jpg',
    ),
    ShotImageSuggestion(
      film: 'North by Northwest',
      year: 1959,
      note: 'Grant at the airport, framed past a foreground shoulder',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/thumb/1/14/North_by_Northwest_movie_trailer_screenshot_%2810%29.jpg/960px-North_by_Northwest_movie_trailer_screenshot_%2810%29.jpg',
    ),
    ShotImageSuggestion(
      film: 'Sunset Boulevard',
      year: 1950,
      note: "Norma on the couch, over Joe's shoulder",
      url:
          'https://upload.wikimedia.org/wikipedia/commons/4/47/Sunset_Boulevard_15.jpg',
    ),
    ShotImageSuggestion(
      film: 'Casablanca',
      year: 1942,
      note: "Henreid past Bogart's foreground profile",
      url:
          'https://upload.wikimedia.org/wikipedia/commons/d/da/Paul_Henreid_and_Humphrey_Bogart_in_Casablanca_trailer.jpg',
    ),
  ],
  'pov': [
    ShotImageSuggestion(
      film: 'Vertigo',
      year: 1958,
      note: 'Hanging above the city — sets up the look-down POV',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/d/db/Vertigo_1958_trailer_Stewart_hanging_on.jpg',
    ),
    ShotImageSuggestion(
      film: 'The Lodger',
      year: 1927,
      note: 'The lodger in the doorway, seen from the staircase',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/9/9d/The_Lodger_A_Story_of_the_London_Fog_Still.jpg',
    ),
  ],
  'establishing': [
    ShotImageSuggestion(
      film: 'Nosferatu',
      year: 1922,
      note: 'Rider in the town square — place and period in one frame',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/thumb/3/32/Thomas_Hutter_leaves_Wisborg_on_horseback..jpg/960px-Thomas_Hutter_leaves_Wisborg_on_horseback..jpg',
    ),
    ShotImageSuggestion(
      film: 'Safety Last!',
      year: 1923,
      note: 'Building facade high above the street — locates the action',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/5/5d/IS%26EB_building_facade_in_Safety_Last%21.jpg',
    ),
    ShotImageSuggestion(
      film: 'The Cabinet of Dr. Caligari',
      year: 1920,
      note: 'Expressionist set — mood of the world before the scene',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/thumb/6/68/Publicity_still_for_The_Cabinet_of_Dr._Caligari_%281920%29_01.jpg/960px-Publicity_still_for_The_Cabinet_of_Dr._Caligari_%281920%29_01.jpg',
    ),
  ],
  'insert': [
    ShotImageSuggestion(
      film: 'Citizen Kane',
      year: 1941,
      note: 'The radio microphone — a single object tells the story',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/thumb/f/fe/Citizen-Kane-Microphone.jpg/960px-Citizen-Kane-Microphone.jpg',
    ),
    ShotImageSuggestion(
      film: 'Sunset Boulevard',
      year: 1950,
      note: 'The street-name stencil on the curb — a detail as narration',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/2/2a/Sunset_Boulevard_1.jpg',
    ),
  ],
  'other': [
    ShotImageSuggestion(
      film: 'Nosferatu',
      year: 1922,
      note: 'Orlok in the coffin — unconventional horror framing',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/2/23/Nosferatu.jpg',
    ),
    ShotImageSuggestion(
      film: 'Charade',
      year: 1963,
      note: 'Seated and standing subjects on two levels of the frame',
      url:
          'https://upload.wikimedia.org/wikipedia/commons/7/7b/Cary_Grant_and_Audrey_Hepburn_in_Charade_3.jpg',
    ),
  ],
};

/// Suggestions for [shotTypeKey], or an empty list for unknown/custom keys.
List<ShotImageSuggestion> suggestionsForShotType(String shotTypeKey) =>
    shotImageSuggestions[shotTypeKey] ?? const [];
