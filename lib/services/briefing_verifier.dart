import '../models/source_fact.dart';

/// One sentence (or section header) of a briefing after the grounding check.
class VerifiedSentence {
  /// Display text with citation tags removed.
  final String text;

  /// Fact tags cited (or inferred) for this sentence, e.g. `[Q1, A1]`.
  final List<String> factIds;

  /// Source labels to show next to the sentence, e.g. `{USGS}`.
  final Set<String> sources;
  final bool isHeader;

  const VerifiedSentence({
    required this.text,
    this.factIds = const [],
    this.sources = const {},
    this.isHeader = false,
  });
}

/// A problem the check found in one sentence.
class GroundingIssue {
  final String sentence;
  final String reason;

  /// Fatal issues (wrong number, unknown citation) fail the whole briefing.
  /// Non-fatal issues (unknown place, event or news story) remove the sentence.
  final bool fatal;

  const GroundingIssue({
    required this.sentence,
    required this.reason,
    required this.fatal,
  });

  @override
  String toString() => '${fatal ? 'FAIL' : 'REMOVED'}: $reason — "$sentence"';
}

class VerificationResult {
  final bool passed;
  final List<VerifiedSentence> sentences;
  final List<GroundingIssue> issues;

  const VerificationResult({
    required this.passed,
    required this.sentences,
    required this.issues,
  });

  List<GroundingIssue> get fatalIssues => issues.where((i) => i.fatal).toList();
  List<GroundingIssue> get removed => issues.where((i) => !i.fatal).toList();

  /// Plain text of the cleaned briefing.
  String get text => sentences.map((s) => s.text).join(' ');
}

/// Checks AI briefing text against the verified [SourceFactSet], on device.
///
/// - Every magnitude, distance, temperature, percentage, wind speed and clock
///   time must match the source data at the precision written ("5 km" matches
///   5.2 km). A mismatch fails the briefing so it can be regenerated.
/// - Every cited tag must exist in the data.
/// - A sentence naming a place, alert or event that is not in the data
///   (including news stories) is removed.
/// - The briefing passes when there are no fatal issues and at least one
///   non-header sentence is left.
class BriefingVerifier {
  static final _tagGroup = RegExp(r'\[\s*([A-Z]\d+(?:\s*,\s*[A-Z]\d+)*)\s*\]');
  static final _leadingTags = RegExp(r'^(\s*\[\s*[A-Z]\d+(?:\s*,\s*[A-Z]\d+)*\s*\])+');

  static final _magnitude = [
    RegExp(r'\b(?:magnitude|mag\.?)\s*-?\s*(\d+(?:\.\d+)?)', caseSensitive: false),
    RegExp(r'\bM\s?(\d+(?:\.\d+)?)\b'),
    RegExp(r'\b(\d+(?:\.\d+)?)[\s-]*magnitude', caseSensitive: false),
  ];
  static final _distance = RegExp(
      r'\b(\d+(?:\.\d+)?)\s*(?:km|kilomet(?:er|re)s?|mi|miles?)\b',
      caseSensitive: false);
  static final _temperature =
      RegExp(r'(-?\d+(?:\.\d+)?)\s*(?:°|degrees?\b)', caseSensitive: false);
  static final _percent =
      RegExp(r'\b(\d+(?:\.\d+)?)\s*(?:%|percent\b)', caseSensitive: false);
  static final _wind = RegExp(r'\b(\d+(?:\.\d+)?)\s*mph\b', caseSensitive: false);
  static final _time = RegExp(
      r'\b(\d{1,2})(?::(\d{2}))?\s*([AaPp])\.?\s?[Mm]\b\.?');
  static final _alertName = RegExp(
      r'\b([A-Za-z]+)\s+(warning|watch|advisory|statement)s?\b',
      caseSensitive: false);
  static final _capitalWord = RegExp(r"\b(?:[A-Z][a-z][A-Za-z'’-]*|[A-Z]{2,})\b");
  /// Sentence break: end punctuation + space, but not after "L.A.", "St." etc.
  static final _sentenceBreak = RegExp(r'(?<=[.!?])(?<!\b[A-Z]\.)(?<!\b(?:St|Mt|Dr|Ave|Blvd|Jr|Sr|Mr|Mrs|Ms|No)\.)\s+');
  static final _inlineHeader = RegExp(
      r'^(.*?(?:At Your Location|In Your Nearby Area|Across Your City(?: \(for your information\))?))\s*[:\-–—]\s*(.+)$');
  static final _placeAfterWord = RegExp(
      r'^(?:,\s*[A-Z]{2}\b|\s+(?:felt|experienced|saw|shook|residents|area|county|neighborhood)\b)');
  static final _count = RegExp(
      r'\b(no|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)\s+'
      r'(?:[a-z-]+\s+){0,2}?(earthquakes?|quakes?|tremors?|alerts?|warnings?|advisories|advisory|watch(?:es)?)\b',
      caseSensitive: false);
  static const Map<String, int> _countWords = {
    'no': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6,
    'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12,
  };
  static final _newsWords = RegExp(
      r'\b(news|according to|headlines?|journalists?|reporters?|media reports?|press release|reported by|outlets? reported)\b',
      caseSensitive: false);

  /// Words that may always appear capitalized: headers, greetings, sources,
  /// calendar words, units and common sentence words.
  static const Set<String> _alwaysAllowed = {
    // Section headers.
    'at', 'your', 'location', 'in', 'nearby', 'area', 'across', 'city', 'for',
    'information',
    // Greetings and common sentence words.
    'good', 'morning', 'afternoon', 'evening', 'hello', 'hi', 'there', 'today',
    'tonight', 'right', 'now', 'the', 'a', 'an', 'it', 'its', "it's", 'this',
    'that', 'no', 'not', 'nothing', 'all', 'and', 'but', 'so', 'stay', 'safe',
    'please', 'enjoy', 'have', 'you', 'we', 'i', 'be', 'keep', 'also',
    'however', 'meanwhile', 'overall', 'currently', 'here', 'quiet', 'calm',
    'magnitude', 'earthquake', 'weather', 'skies', 'winds', 'wind',
    'temperature', 'temperatures', 'humidity', 'expect', 'conditions',
    'rest', 'easy', 'great', 'day', 'everything', 'hazards', 'hazard', 'alert',
    'alerts', 'warning', 'warnings', 'severity', 'with', 'while', 'if', 'as',
    // Sources.
    'usgs', 'nws', 'national', 'service', 'geological', 'survey',
    // Units and time.
    'am', 'pm', 'km', 'mph', 'f', 'c', 'fahrenheit', 'celsius',
    'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday',
    // Compass words.
    'north', 'south', 'east', 'west', 'northeast', 'northwest', 'southeast',
    'southwest', 'n', 's', 'e', 'w', 'ne', 'nw', 'se', 'sw', 'nne', 'nnw',
    'ene', 'ese', 'sse', 'ssw', 'wsw', 'wnw',
  };

  /// Generic words that may precede "warning"/"watch" without naming an alert.
  static const Set<String> _genericAlertPrefix = {
    'a', 'an', 'the', 'no', 'any', 'active', 'weather', 'this', 'that', 'these',
    'those', 'current', 'its', 'one', 'each', 'every', 'other', 'official',
    'severe', 'such',
  };

  VerificationResult verify(String aiText, SourceFactSet facts) {
    final sentences = <VerifiedSentence>[];
    final issues = <GroundingIssue>[];
    final names = {...facts.allNames, ..._alwaysAllowed};

    for (final raw in _split(aiText)) {
      final header = _asHeader(raw);
      if (header != null) {
        sentences.add(VerifiedSentence(text: header, isHeader: true));
        continue;
      }

      final display = _stripTags(raw);
      if (display.isEmpty) continue;

      // 1. Citations must exist.
      final ids = _tagGroup
          .allMatches(raw)
          .expand((m) => m.group(1)!.split(','))
          .map((s) => s.trim())
          .toList();
      final unknown = ids.where((id) => facts.byId(id) == null).toList();
      if (unknown.isNotEmpty) {
        issues.add(GroundingIssue(
          sentence: display,
          reason: 'cites ${unknown.map((u) => '[$u]').join(', ')}, which is not in the data',
          fatal: true,
        ));
        continue;
      }

      // 2. Numbers and times must match the source data.
      final numberProblem = _checkNumbers(display, facts);
      if (numberProblem != null) {
        issues.add(GroundingIssue(sentence: display, reason: numberProblem, fatal: true));
        continue;
      }

      // 2b. Counts written as words ("two earthquakes") must match the data.
      final countProblem = _checkCounts(display, facts);
      if (countProblem != null) {
        issues.add(GroundingIssue(sentence: display, reason: countProblem, fatal: true));
        continue;
      }

      // 3. Alert names must be real NWS alerts.
      final alertProblem = _checkAlertNames(display, facts);
      if (alertProblem != null) {
        issues.add(GroundingIssue(sentence: display, reason: alertProblem, fatal: false));
        continue;
      }

      // 4. News stories are only allowed when a news fact is cited.
      final citesNews = ids.any((id) => facts.byId(id)!.kind == FactKind.news);
      final newsMatch = _newsWords.firstMatch(display);
      if (newsMatch != null && !citesNews) {
        issues.add(GroundingIssue(
          sentence: display,
          reason: 'mentions a news story ("${newsMatch.group(0)}") that is not in the data',
          fatal: false,
        ));
        continue;
      }

      // 5. Places and other proper names must be in the data.
      final unknownName = _findUnknownName(display, names);
      if (unknownName != null) {
        issues.add(GroundingIssue(
          sentence: display,
          reason: 'names "$unknownName", which is not in the data',
          fatal: false,
        ));
        continue;
      }

      final factIds = ids.isNotEmpty ? ids : _inferFactIds(display, facts);
      sentences.add(VerifiedSentence(
        text: display,
        factIds: factIds,
        sources: _sourcesFor(display, factIds, facts),
      ));
    }

    final hasContent = sentences.any((s) => !s.isHeader);
    final passed = issues.every((i) => !i.fatal) && hasContent;
    return VerificationResult(passed: passed, sentences: sentences, issues: issues);
  }

  // ---------------------------------------------------------------------------

  /// Splits text into lines, then sentences. Tags written after the full stop
  /// (e.g. `... away. [Q1]`) are moved back onto the sentence they belong to.
  List<String> _split(String text) {
    final out = <String>[];
    for (final line in text.split(RegExp(r'\r?\n'))) {
      var l = line.trim().replaceAll('**', '').replaceAll(RegExp(r'^[#>*\-•\s]+'), '');
      if (l.isEmpty) continue;
      if (_asHeader(l) != null) {
        out.add(l);
        continue;
      }
      // "📍 At Your Location: No hazards here." -> header + sentence.
      final inline = _inlineHeader.firstMatch(l);
      if (inline != null) {
        out.add(inline.group(1)!);
        l = inline.group(2)!.trim();
      }
      for (var part in l.split(_sentenceBreak)) {
        final lead = _leadingTags.firstMatch(part);
        if (lead != null && out.isNotEmpty && _asHeader(out.last) == null) {
          out[out.length - 1] = '${out.last} ${lead.group(0)!.trim()}';
          part = part.substring(lead.end).trim();
        }
        if (part.isNotEmpty) out.add(part);
      }
    }
    return out;
  }

  String? _asHeader(String line) {
    final plain = line.replaceAll(RegExp(r'[^A-Za-z() ]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    const headers = {
      'At Your Location': BriefingHeaders.here,
      'In Your Nearby Area': BriefingHeaders.nearby,
      'Across Your City': BriefingHeaders.city,
    };
    for (final entry in headers.entries) {
      if (plain == entry.key ||
          plain == '${entry.key} (for your information)' ||
          plain == '${entry.key} for your information') {
        return entry.value;
      }
    }
    return null;
  }

  String _stripTags(String s) => s
      .replaceAll(_tagGroup, '')
      // replaceAllMapped: Dart's replaceAll does not expand "\$1".
      .replaceAllMapped(RegExp(r'\s+([.,!?;:])'), (m) => m.group(1)!)
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();

  String? _checkNumbers(String s, SourceFactSet facts) {
    String? check(Iterable<RegExpMatch> matches, NumberKind kind, String label) {
      final allowed = facts.numbersOf(kind);
      for (final m in matches) {
        final written = m.group(1)!;
        if (!_matchesAny(written, allowed)) {
          return 'states $label $written, which does not match the data';
        }
      }
      return null;
    }

    final magMatches = _magnitude.expand((r) => r.allMatches(s));
    return check(magMatches, NumberKind.magnitude, 'magnitude') ??
        check(_distance.allMatches(s), NumberKind.distance, 'distance') ??
        check(_temperature.allMatches(s), NumberKind.temperature, 'temperature') ??
        check(_percent.allMatches(s), NumberKind.percent, 'percentage') ??
        check(_wind.allMatches(s), NumberKind.wind, 'wind speed') ??
        _checkTimes(s, facts);
  }

  String? _checkTimes(String s, SourceFactSet facts) {
    final allowed = facts.allTimes;
    for (final m in _time.allMatches(s)) {
      final hour = int.parse(m.group(1)!);
      final minute = m.group(2) ?? '00';
      final period = m.group(3)!.toUpperCase() == 'A' ? 'AM' : 'PM';
      final normalized = '$hour:$minute $period';
      if (!allowed.contains(normalized)) {
        return 'states time $normalized, which does not match the data';
      }
    }
    return null;
  }

  /// Earthquake counts must equal the total or one ring's count (e.g. "two
  /// earthquakes nearby"). Alert counts must equal the number of alerts; zero
  /// is always allowed for alerts because they never fall in the Here or
  /// Nearby rings.
  String? _checkCounts(String s, SourceFactSet facts) {
    final quakes = facts.facts.where((f) => f.kind == FactKind.earthquake).toList();
    final quakeCounts = {
      quakes.length,
      for (final ring in const ['Here', 'Nearby', 'City-wide'])
        quakes.where((q) => q.ringTag == ring).length,
    };
    final alertCount = facts.facts.where((f) => f.kind == FactKind.alert).length;
    for (final m in _count.allMatches(s)) {
      final n = _countWords[m.group(1)!.toLowerCase()]!;
      final noun = m.group(2)!.toLowerCase();
      final isQuake = RegExp(r'quake|tremor').hasMatch(noun);
      final inNews = facts.facts.any((f) =>
          f.kind == FactKind.news && f.sourceText.contains(m.group(0)!.toLowerCase()));
      final ok = inNews || (isQuake ? quakeCounts.contains(n) : (n == 0 || n == alertCount));
      if (!ok) {
        return 'says "${m.group(0)}", but the data has '
            '${isQuake ? '${quakes.length} earthquake(s)' : '$alertCount alert(s)'}';
      }
    }
    return null;
  }

  /// True when [written] equals some allowed value rounded to the precision written.
  bool _matchesAny(String written, Set<double> allowed) {
    final value = double.parse(written);
    final decimals = written.contains('.') ? written.split('.')[1].length : 0;
    return allowed.any((a) => double.parse(a.toStringAsFixed(decimals)) == value);
  }

  String? _checkAlertNames(String s, SourceFactSet facts) {
    // NWS alert names, plus phrases a news story itself uses
    // (e.g. "evacuation warnings" in a news report).
    final events = [
      for (final f in facts.facts)
        if (f.kind == FactKind.alert) f.displayText.toLowerCase(),
      for (final f in facts.facts)
        if (f.kind == FactKind.news) f.sourceText,
    ];
    for (final m in _alertName.allMatches(s)) {
      final prefix = m.group(1)!.toLowerCase();
      if (_genericAlertPrefix.contains(prefix)) continue;
      final phrase = '$prefix ${m.group(2)!.toLowerCase()}';
      if (!events.any((e) => e.contains(phrase))) {
        return 'names the alert "${m.group(0)}", which is not in the NWS data';
      }
    }
    return null;
  }

  /// Returns the first capitalized word that is not in the data. The first
  /// word of a sentence (or after a colon) is only checked when it starts a
  /// multi-word name ("Santa Monica") or is followed by place wording
  /// ("Malibu, CA", "Malibu felt ..."), since ordinary sentences start with a capital.
  String? _findUnknownName(String s, Set<String> names) {
    final matches = _capitalWord.allMatches(s).toList();
    // Positions where a capital letter is normal: the first word, and the
    // first word after a colon.
    final starts = <int>{
      RegExp(r'[A-Za-z]').firstMatch(s)?.start ?? 0,
      for (final c in RegExp(r':\s*([A-Za-z])').allMatches(s)) c.start + c.group(0)!.length - 1,
    };
    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      final word = m.group(0)!.toLowerCase().replaceAll('’', "'");
      if (names.contains(word)) continue;
      if (word.endsWith("'s") && names.contains(word.substring(0, word.length - 2))) {
        continue;
      }
      if (starts.contains(m.start)) {
        final next = i + 1 < matches.length ? matches[i + 1] : null;
        final startsName = next != null && s.substring(m.end, next.start).trim().isEmpty;
        // A single word at the start is a place when what follows says so:
        // "Malibu, CA ...", "Malibu felt shaking", "Malibu residents ...".
        final placeContext = _placeAfterWord.hasMatch(s.substring(m.end));
        if (!startsName && !placeContext) continue;
      }
      return m.group(0);
    }
    return null;
  }

  /// When the model forgot to cite, link the sentence to facts it clearly uses.
  List<String> _inferFactIds(String s, SourceFactSet facts) {
    final lower = s.toLowerCase();
    final ids = <String>[];
    for (final f in facts.facts) {
      final hit = switch (f.kind) {
        FactKind.earthquake => f.numbers[NumberKind.magnitude]!
            .any((m) => lower.contains(m.toStringAsFixed(1))),
        FactKind.alert => lower.contains(f.displayText.split(' (').first.toLowerCase()),
        FactKind.weather => f.numbers[NumberKind.temperature]!
            .any((t) => RegExp('${t.toInt()}\\s*(°|degrees)').hasMatch(lower)),
        FactKind.news => false,
      };
      if (hit) ids.add(f.id);
    }
    return ids;
  }

  /// Source labels for a sentence: from its facts, or from what it talks about
  /// (e.g. "no earthquakes nearby" is a USGS statement even without a fact).
  Set<String> _sourcesFor(String s, List<String> ids, SourceFactSet facts) {
    final sources = {for (final id in ids) facts.byId(id)!.sourceLabel};
    if (sources.isNotEmpty) return sources;
    final lower = s.toLowerCase();
    if (RegExp(r'earthquake|quake|seismic|tremor').hasMatch(lower)) sources.add('USGS');
    if (RegExp(r'weather|temperature|°|degrees|wind|humid|rain|sun|cloud|forecast|alert|warning|advisory|watch')
        .hasMatch(lower)) {
      sources.add('NWS');
    }
    return sources;
  }
}

/// Canonical section headers shown in the briefing.
class BriefingHeaders {
  static const String here = '📍 At Your Location';
  static const String nearby = '🏘️ In Your Nearby Area';
  static const String city = '🌆 Across Your City (for your information)';
}
