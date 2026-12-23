import 'dart:math' as math;

import 'voice_intent_model_data.dart';

/// Intents supported by GranPal's on-device E3 voice assistant (and E2).
enum VoiceIntent { sendSos, callFamily, confirmOk, unknown }

/// Intents supported by GranPal's on-device E4 medication reminder listening bar.
enum MedicationVoiceIntent { confirmTaken, snoozeLater, unknown }

/// Classification result from [VoiceIntentClassifier.classify].
class VoiceIntentPrediction {
  const VoiceIntentPrediction({
    required this.intent,
    required this.confidence,
    required this.scores,
    required this.matchedFeatures,
  });

  final VoiceIntent intent;

  /// Softmax probability of the top-scoring class before unknown-threshold
  /// rejection, or `0.0` when no content features matched the vocabulary.
  final double confidence;

  /// Softmax probability per [VoiceIntent].
  final Map<VoiceIntent, double> scores;

  /// Number of vocabulary features from the input that matched the model.
  final int matchedFeatures;
}

/// Classification result from [VoiceIntentClassifier.classifyMedicationReply].
class MedicationVoicePrediction {
  const MedicationVoicePrediction({
    required this.intent,
    required this.confidence,
    required this.scores,
    required this.matchedFeatures,
  });

  final MedicationVoiceIntent intent;

  /// Softmax probability of the top-scoring class before unknown-threshold
  /// rejection, or `0.0` when no content features matched the vocabulary.
  final double confidence;

  final Map<MedicationVoiceIntent, double> scores;
  final int matchedFeatures;
}

/// Small bundled on-device intent classifier (Axis 1 ML feature, F3).
///
/// Runs TF-IDF + L2-regularized multinomial logistic regression over
/// negation-tagged word unigrams and bigrams. Weights are trained offline by
/// `tool/train_voice_classifier.py` and bundled in [voice_intent_model_data.dart]
/// — zero network calls, zero online AI, zero large language models.
abstract final class VoiceIntentClassifier {
  static final List<(RegExp, String)> _abbreviations = [
    (RegExp(r'(?<![a-z0-9])s\.o\.s\.?(?![a-z0-9])'), 'sos'),
    (RegExp(r'(?<![a-z0-9])s\s+o\s+s(?![a-z0-9])'), 'sos'),
    (RegExp(r'(?<![a-z0-9])o\.k\.?(?![a-z0-9])'), 'ok'),
  ];

  static final List<(RegExp, String)> _contractions = [
    for (final (src, dst) in const [
      ("i'm", 'i am'),
      ('im', 'i am'),
      ("i've", 'i have'),
      ('ive', 'i have'),
      ("i'll", 'i will'),
      ("i'd", 'i would'),
      ("you're", 'you are'),
      ("we're", 'we are'),
      ("they're", 'they are'),
      ("it's", 'it is'),
      ("that's", 'that is'),
      ("what's", 'what is'),
      ("where's", 'where is'),
      ("who's", 'who is'),
      ("there's", 'there is'),
      ("here's", 'here is'),
      ("let's", 'let us'),
      ("don't", 'do not'),
      ('dont', 'do not'),
      ("doesn't", 'does not'),
      ('doesnt', 'does not'),
      ("didn't", 'did not'),
      ('didnt', 'did not'),
      ("can't", 'can not'),
      ('cant', 'can not'),
      ('cannot', 'can not'),
      ("won't", 'will not'),
      ('wont', 'will not'),
      ("wouldn't", 'would not'),
      ("couldn't", 'could not'),
      ("shouldn't", 'should not'),
      ("isn't", 'is not'),
      ('isnt', 'is not'),
      ("aren't", 'are not'),
      ('arent', 'are not'),
      ("wasn't", 'was not'),
      ("weren't", 'were not'),
      ("haven't", 'have not'),
      ('havent', 'have not'),
      ("hasn't", 'has not'),
      ('hasnt', 'has not'),
      ("hadn't", 'had not'),
      ("ain't", 'is not'),
    ])
      (RegExp('\\b${RegExp.escape(src)}\\b'), dst),
  ];

  static final List<(RegExp, String)> _idioms = [
    for (final (src, dst) in const [
      ('no problem', 'noproblem'),
      ('no worries', 'noworries'),
      ('no trouble', 'notrouble'),
      ('o k', 'ok'),
    ])
      (RegExp('\\b${RegExp.escape(src)}\\b'), dst),
  ];

  static const Map<String, String> _lemmas = {
    'okay': 'ok',
    'okey': 'ok',
    'alright': 'ok',
    'allright': 'ok',
    'calling': 'call',
    'called': 'call',
    'calls': 'call',
    'phoning': 'phone',
    'phoned': 'phone',
    'phones': 'phone',
    'ringing': 'ring',
    'rang': 'ring',
    'rings': 'ring',
    'dialing': 'dial',
    'dialling': 'dial',
    'dialed': 'dial',
    'dialled': 'dial',
    'sending': 'send',
    'sent': 'send',
    'sends': 'send',
    'alerts': 'alert',
    'alerting': 'alert',
    'emergencies': 'emergency',
    '911': '112',
    'helping': 'help',
    'helped': 'help',
    'helps': 'help',
    'fell': 'fall',
    'fallen': 'fall',
    'falling': 'fall',
    'falls': 'fall',
    'slipped': 'slip',
    'slipping': 'slip',
    'tripped': 'trip',
    'tripping': 'trip',
    'hurts': 'hurt',
    'hurting': 'hurt',
    'injured': 'hurt',
    'fainted': 'faint',
    'fainting': 'faint',
    'collapsed': 'collapse',
    'collapsing': 'collapse',
    'bleeding': 'bleed',
    'breathing': 'breathe',
    'choking': 'choke',
    'suffocating': 'suffocate',
    'vomiting': 'vomit',
    'feeling': 'feel',
    'feels': 'feel',
    'felt': 'feel',
    'doing': 'do',
    'meds': 'medication',
    'med': 'medication',
    'medicine': 'medication',
    'medicines': 'medication',
    'medications': 'medication',
    'pills': 'pill',
    'tablets': 'tablet',
    'capsules': 'capsule',
    'doses': 'dose',
    'vitamins': 'vitamin',
    'took': 'take',
    'taken': 'take',
    'taking': 'take',
    'swallowed': 'swallow',
    'swallowing': 'swallow',
    'finished': 'finish',
    'finishing': 'finish',
    'confirmed': 'confirm',
    'confirming': 'confirm',
    'reminding': 'remind',
    'reminded': 'remind',
    'snoozing': 'snooze',
    'snoozed': 'snooze',
    'waiting': 'wait',
    'minutes': 'minute',
    'mins': 'minute',
    'daughters': 'daughter',
    'sons': 'son',
    'kids': 'family',
    'children': 'family',
    'relatives': 'family',
  };

  static const Set<String> _negators = {
    'not',
    'no',
    'never',
    'neither',
    'nor',
    'nothing',
    'none',
    'hardly',
    'barely',
    'without',
  };

  static const Set<String> _clauseBreakers = {
    ',',
    '.',
    '!',
    '?',
    ';',
    'but',
    'however',
    'though',
    'although',
    'instead',
  };

  /// Pure function words that must never drive a non-unknown prediction when
  /// every content word in an utterance is out-of-vocabulary.
  static const Set<String> _stopwords = {
    'i',
    'am',
    'is',
    'are',
    'was',
    'were',
    'be',
    'been',
    'being',
    'a',
    'an',
    'the',
    'my',
    'me',
    'you',
    'your',
    'we',
    'our',
    'they',
    'them',
    'it',
    'its',
    'this',
    'that',
    'these',
    'those',
    'to',
    'of',
    'in',
    'on',
    'at',
    'for',
    'with',
    'from',
    'by',
    'about',
    'as',
    'do',
    'does',
    'did',
    'have',
    'has',
    'had',
    'will',
    'would',
    'can',
    'could',
    'should',
    'may',
    'might',
    'must',
    'just',
    'very',
    'really',
    'so',
    'too',
    'please',
    'there',
    'here',
    'and',
    'or',
    'if',
    'then',
    'than',
  };

  static final RegExp _tokenPattern = RegExp(r'[a-z0-9]+|[,.!?;]');

  /// Returns `true` if [feature] contains at least one non-stopword token.
  static bool _isContentFeature(String feature) {
    for (final part in feature.split('_')) {
      if (part == 'not') continue;
      if (!_stopwords.contains(part)) return true;
    }
    return false;
  }

  static String _normalizeText(String text) {
    var normalized = text
        .toLowerCase()
        .replaceAll('\u2019', "'")
        .replaceAll('\u2018', "'");
    for (final (pattern, replacement) in _abbreviations) {
      normalized = normalized.replaceAll(pattern, replacement);
    }
    for (final (pattern, replacement) in _contractions) {
      normalized = normalized.replaceAll(pattern, replacement);
    }
    for (final (pattern, replacement) in _idioms) {
      normalized = normalized.replaceAll(pattern, replacement);
    }
    return normalized;
  }

  /// Extracts negation-aware word unigrams and bigrams from [text].
  static List<String> extractFeatures(String text) {
    final normalized = _normalizeText(text);
    final tokens = <String>[];
    var negWindow = 0;

    for (final match in _tokenPattern.allMatches(normalized)) {
      final raw = match.group(0)!;
      if (_clauseBreakers.contains(raw)) {
        negWindow = 0;
        continue;
      }
      final lemma = _lemmas[raw] ?? raw;
      if (_negators.contains(lemma)) {
        tokens.add(lemma);
        negWindow = 3;
        continue;
      }
      if (negWindow > 0) {
        tokens.add('not_$lemma');
        negWindow--;
      } else {
        tokens.add(lemma);
      }
    }

    final features = List<String>.of(tokens);
    for (var i = 0; i < tokens.length - 1; i++) {
      features.add('${tokens[i]}_${tokens[i + 1]}');
    }
    return features;
  }

  /// Classifies a spoken or typed phrase for E3 Voice Assistant and E2 Fall Check.
  static VoiceIntentPrediction classify(String phrase) {
    final result = _score(phrase, assistantIntentModelData, 'unknown');
    final scores = <VoiceIntent, double>{
      for (var i = 0; i < assistantIntentModelData.classes.length; i++)
        _parseVoiceIntent(assistantIntentModelData.classes[i]): result.probs[i],
    };
    return VoiceIntentPrediction(
      intent: _parseVoiceIntent(result.label),
      confidence: result.confidence,
      scores: Map.unmodifiable(scores),
      matchedFeatures: result.matchedFeatures,
    );
  }

  /// Classifies a spoken or typed reply for the E4 Medication Reminder listening bar.
  static MedicationVoicePrediction classifyMedicationReply(String phrase) {
    final result = _score(phrase, medicationIntentModelData, 'unknown');
    final scores = <MedicationVoiceIntent, double>{
      for (var i = 0; i < medicationIntentModelData.classes.length; i++)
        _parseMedicationIntent(medicationIntentModelData.classes[i]):
            result.probs[i],
    };
    return MedicationVoicePrediction(
      intent: _parseMedicationIntent(result.label),
      confidence: result.confidence,
      scores: Map.unmodifiable(scores),
      matchedFeatures: result.matchedFeatures,
    );
  }

  /// The only words a clear "I'm OK" may contain.
  static const Set<String> _okWords = {
    'i',
    'im',
    'am',
    'ok',
    'okay',
    'o',
    'k',
    'fine',
    'good',
    'great',
    'well',
    'alright',
    'right',
    'all',
    'yes',
    'yeah',
    'yep',
    'really',
    'totally',
    'perfectly',
    'absolutely',
    'completely',
    'very',
    'quite',
    'just',
    'feel',
    'feeling',
    'doing',
    'everything',
    'everythings',
    'is',
    'its',
    'it',
    'was',
    'a',
    'false',
    'alarm',
    'thanks',
    'thank',
    'you',
    'granpal',
    'now',
    'here',
  };

  static final RegExp _okQuestion = RegExp(
    r'^(am|is|was|you)\b|\b(am i|is it|was it|is everything)\b',
  );

  static final RegExp _doubtAboutTaken = RegExp(
    r"\b(not|no|never|should|can|could|did i|have i|do i|if|think|maybe|"
    r"remember|know|half|wrong|still|yet|later|maria|nikos|he|she|they|take|"
    r"taking|will|going|but|two|twice|another|different|yesterday|nobody|"
    r"someone|who|would|might|must|almost|probably|hope|guess|nothing|off)\b|"
    r"n['’]t\b|\?",
    caseSensitive: false,
  );

  /// Safety check on top of [classify]: a [VoiceIntent.confirmOk] answer is
  /// accepted only when every word is a known OK word and the phrase is not a
  /// question ("am I okay").
  ///
  /// A list of bad words would always miss some ("I'm okay I broke my hip").
  /// Asking Grandpa again is harmless; closing a real fall check is not.
  static bool isClearOk(String text) {
    // Numbers and Greek words stay in as unknown words ("okay 112").
    final words = text
        .toLowerCase()
        .replaceAll(RegExp("['’]"), '')
        .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        .where((word) => word.isNotEmpty);
    return words.isNotEmpty &&
        words.every(_okWords.contains) &&
        !_okQuestion.hasMatch(words.join(' '));
  }

  /// A similar check for [MedicationVoiceIntent.confirmTaken] on E4: questions
  /// ("did I take it"), plans ("I will take it") and half or wrong doses must
  /// not record the dose as taken.
  static bool isClearTaken(String text) => !_doubtAboutTaken.hasMatch(text);

  /// Whole-phrase authorization for hands-free SOS. The classifier still
  /// recognizes intent; only a clear emergency request can start a countdown.
  /// Additional words are significant ("help me find my glasses", for example).
  static const Set<String> _clearSosPhrases = {
    'sos',
    'send sos',
    'send an sos',
    'send an sos alert',
    'send a help alert',
    'send a sos alert',
    'send an emergency alert',
    'trigger sos',
    'activate sos',
    'can you send sos',
    'could you send sos',
    'help',
    'help me',
    'somebody help me',
    'someone help me',
    'send help',
    'get help',
    'call for help',
    'i need help',
    'i need urgent help',
    'i need emergency help',
    'i need medical help',
    'i need urgent assistance',
    'emergency',
    'it is an emergency',
    'there is an emergency',
    'alert my family',
    'alert my daughter',
    'alert my son',
    'alert my caregivers',
    'alert maria and nikos',
    'call an ambulance',
    'call 112',
    'call 911',
    'dial 112',
    'i fell',
    'i fell down',
    'i just fell',
    'i just fell down',
    'i had a fall',
    'i slipped and fell',
    'i fell and can not get up',
    'i fell and can not stand up',
    'i fell and hurt my arm',
    'i have fallen and can not get up',
    'i can not get up',
    'i can not stand up',
    'i am on the floor',
    'i am stuck on the floor',
    'i can not move',
    'i can not walk',
    'i can not breathe',
    'i can not breathe well',
    'i can not breathe and need help',
    'i am having trouble breathing',
    'i am choking',
    'i am choking please help',
    'i am bleeding',
    'i am trapped',
    'my chest hurts',
    'i am having a heart attack',
    'i am suffocating',
    'help me up',
    'help me i am on the floor',
  };

  static String _normalizedCommand(String text) => _normalizeText(text)
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim()
      .replaceFirst(RegExp(r'^(?:(?:granpal|please) )+'), '')
      .replaceFirst(RegExp(r'(?: (?:please|right now|now|immediately))+$'), '');

  static bool isClearSos(String text) =>
      _clearSosPhrases.contains(_normalizedCommand(text));

  /// Only complete, explicit cancellation commands can stop a pending SOS.
  static bool isSosCancellation(String text) => const {
    'cancel',
    'stop',
    'stop sos',
    'cancel sos',
    'cancel the sos',
    'cancel the alert',
    'do not send sos',
    'do not send the alert',
    'do not send an alert',
    'no',
    'no thank you',
    'i do not need help',
    'i am ok',
    'i am okay',
    'i am fine',
  }.contains(_normalizedCommand(text));

  /// A clear answer to the separate question "Do you need emergency help?".
  static bool confirmsSos(String text) =>
      isClearSos(text) ||
      const {
        'yes',
        'yes i need help',
        'yes send sos',
        'yes send an sos',
      }.contains(_normalizedCommand(text));

  static ({
    String label,
    double confidence,
    List<double> probs,
    int matchedFeatures,
  })
  _score(String phrase, LinearIntentModelData model, String unknownClass) {
    final numClasses = model.classes.length;
    if (numClasses == 0) {
      return (
        label: unknownClass,
        confidence: 0,
        probs: const [],
        matchedFeatures: 0,
      );
    }

    final features = extractFeatures(phrase);
    if (features.isEmpty) {
      return (
        label: unknownClass,
        confidence: 0,
        probs: List<double>.filled(numClasses, 0),
        matchedFeatures: 0,
      );
    }

    final counts = <int, double>{};
    var hasContentMatch = false;
    for (final feat in features) {
      final idx = model.vocabulary[feat];
      if (idx != null) {
        counts[idx] = (counts[idx] ?? 0) + 1;
        if (!hasContentMatch && _isContentFeature(feat)) {
          hasContentMatch = true;
        }
      }
    }
    if (counts.isEmpty || !hasContentMatch) {
      return (
        label: unknownClass,
        confidence: 0,
        probs: List<double>.filled(numClasses, 0),
        matchedFeatures: counts.length,
      );
    }

    var sqNorm = 0.0;
    counts.updateAll((idx, tf) {
      final weighted = tf * model.idf[idx];
      sqNorm += weighted * weighted;
      return weighted;
    });
    final norm = math.sqrt(sqNorm);
    if (norm > 0) {
      counts.updateAll((_, value) => value / norm);
    }

    final logits = List<double>.of(model.biases);
    counts.forEach((idx, val) {
      for (var c = 0; c < numClasses; c++) {
        logits[c] += model.weights[c][idx] * val;
      }
    });

    final probs = _softmax(logits);
    if (numClasses == 1) {
      return (
        label: model.classes[0],
        confidence: probs[0],
        probs: probs,
        matchedFeatures: counts.length,
      );
    }

    var topIdx = 0;
    var secondIdx = 1;
    if (probs[secondIdx] > probs[topIdx]) {
      topIdx = 1;
      secondIdx = 0;
    }
    for (var c = 2; c < numClasses; c++) {
      if (probs[c] > probs[topIdx]) {
        secondIdx = topIdx;
        topIdx = c;
      } else if (probs[c] > probs[secondIdx]) {
        secondIdx = c;
      }
    }

    final topLabel = model.classes[topIdx];
    final topProb = probs[topIdx];
    final margin = topProb - probs[secondIdx];
    final acceptedLabel =
        topLabel != unknownClass &&
            (topProb < model.minConfidence || margin < model.minMargin)
        ? unknownClass
        : topLabel;

    return (
      label: acceptedLabel,
      confidence: topProb,
      probs: probs,
      matchedFeatures: counts.length,
    );
  }

  static List<double> _softmax(List<double> logits) {
    final maxLogit = logits.reduce(math.max);
    final exps = [for (final z in logits) math.exp(z - maxLogit)];
    final sum = exps.reduce((a, b) => a + b);
    return [for (final e in exps) e / sum];
  }

  static VoiceIntent _parseVoiceIntent(String key) => switch (key) {
    'sendSos' => VoiceIntent.sendSos,
    'callFamily' => VoiceIntent.callFamily,
    'confirmOk' => VoiceIntent.confirmOk,
    _ => VoiceIntent.unknown,
  };

  static MedicationVoiceIntent _parseMedicationIntent(String key) =>
      switch (key) {
        'confirmTaken' => MedicationVoiceIntent.confirmTaken,
        'snoozeLater' => MedicationVoiceIntent.snoozeLater,
        _ => MedicationVoiceIntent.unknown,
      };
}
