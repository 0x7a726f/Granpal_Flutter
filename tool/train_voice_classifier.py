#!/usr/bin/env python3
"""Trains GranPal's small on-device voice intent classifiers and generates
`lib/services/voice_intent_model_data.dart`.

Models trained (both L2-regularized multinomial logistic regression over
L2-normalized unigrams + bigrams with contraction expansion, lightweight
lemmatization, and negation-scope tagging):
  1. Assistant intent classifier (E3 & E2):
       sendSos | callFamily | confirmOk | unknown
  2. Medication reply classifier (E4):
       confirmTaken | snoozeLater | unknown

Pure Python standard library (no external packages required).
Run from repo root:
    python tool/train_voice_classifier.py
"""

from __future__ import annotations

import math
import pathlib
import random
import re
from collections import Counter

# ---------------------------------------------------------------------------
# Shared text preprocessing (mirrored verbatim in Dart runtime)
# ---------------------------------------------------------------------------

CONTRACTIONS: list[tuple[str, str]] = [
    ("i'm", "i am"),
    ("im", "i am"),
    ("i've", "i have"),
    ("ive", "i have"),
    ("i'll", "i will"),
    ("i'd", "i would"),
    ("you're", "you are"),
    ("we're", "we are"),
    ("they're", "they are"),
    ("it's", "it is"),
    ("that's", "that is"),
    ("what's", "what is"),
    ("where's", "where is"),
    ("who's", "who is"),
    ("there's", "there is"),
    ("here's", "here is"),
    ("let's", "let us"),
    ("don't", "do not"),
    ("dont", "do not"),
    ("doesn't", "does not"),
    ("doesnt", "does not"),
    ("didn't", "did not"),
    ("didnt", "did not"),
    ("can't", "can not"),
    ("cant", "can not"),
    ("cannot", "can not"),
    ("won't", "will not"),
    ("wont", "will not"),
    ("wouldn't", "would not"),
    ("couldn't", "could not"),
    ("shouldn't", "should not"),
    ("isn't", "is not"),
    ("isnt", "is not"),
    ("aren't", "are not"),
    ("arent", "are not"),
    ("wasn't", "was not"),
    ("weren't", "were not"),
    ("haven't", "have not"),
    ("havent", "have not"),
    ("hasn't", "has not"),
    ("hasnt", "has not"),
    ("hadn't", "had not"),
    ("ain't", "is not"),
]

# Abbreviations normalized before punctuation splitting (dots are not word chars).
ABBREVIATION_REPLACEMENTS: list[tuple[str, str]] = [
    (r"(?<![a-z0-9])s\.o\.s\.?(?![a-z0-9])", "sos"),
    (r"(?<![a-z0-9])s\s+o\s+s(?![a-z0-9])", "sos"),
    (r"(?<![a-z0-9])o\.k\.?(?![a-z0-9])", "ok"),
]

# Phrase idioms where "no" does not negate the following clause.
IDIOM_REPLACEMENTS: list[tuple[str, str]] = [
    ("no problem", "noproblem"),
    ("no worries", "noworries"),
    ("no trouble", "notrouble"),
    ("o k", "ok"),
]

LEMMAS: dict[str, str] = {
    "okay": "ok",
    "okey": "ok",
    "alright": "ok",
    "allright": "ok",
    "calling": "call",
    "called": "call",
    "calls": "call",
    "phoning": "phone",
    "phoned": "phone",
    "phones": "phone",
    "ringing": "ring",
    "rang": "ring",
    "rings": "ring",
    "dialing": "dial",
    "dialling": "dial",
    "dialed": "dial",
    "dialled": "dial",
    "sending": "send",
    "sent": "send",
    "sends": "send",
    "alerts": "alert",
    "alerting": "alert",
    "emergencies": "emergency",
    "911": "112",
    "helping": "help",
    "helped": "help",
    "helps": "help",
    "fell": "fall",
    "fallen": "fall",
    "falling": "fall",
    "falls": "fall",
    "slipped": "slip",
    "slipping": "slip",
    "tripped": "trip",
    "tripping": "trip",
    "hurts": "hurt",
    "hurting": "hurt",
    "injured": "hurt",
    "fainted": "faint",
    "fainting": "faint",
    "collapsed": "collapse",
    "collapsing": "collapse",
    "bleeding": "bleed",
    "breathing": "breathe",
    "choking": "choke",
    "suffocating": "suffocate",
    "vomiting": "vomit",
    "feeling": "feel",
    "feels": "feel",
    "felt": "feel",
    "doing": "do",
    "meds": "medication",
    "med": "medication",
    "medicine": "medication",
    "medicines": "medication",
    "medications": "medication",
    "pills": "pill",
    "tablets": "tablet",
    "capsules": "capsule",
    "doses": "dose",
    "vitamins": "vitamin",
    "took": "take",
    "taken": "take",
    "taking": "take",
    "swallowed": "swallow",
    "swallowing": "swallow",
    "finished": "finish",
    "finishing": "finish",
    "confirmed": "confirm",
    "confirming": "confirm",
    "reminding": "remind",
    "reminded": "remind",
    "snoozing": "snooze",
    "snoozed": "snooze",
    "waiting": "wait",
    "minutes": "minute",
    "mins": "minute",
    "daughters": "daughter",
    "sons": "son",
    "kids": "family",
    "children": "family",
    "relatives": "family",
}

NEGATORS: set[str] = {
    "not",
    "no",
    "never",
    "neither",
    "nor",
    "nothing",
    "none",
    "hardly",
    "barely",
    "without",
}

CLAUSE_BREAKERS: set[str] = {
    ",",
    ".",
    "!",
    "?",
    ";",
    "but",
    "however",
    "though",
    "although",
    "instead",
}

# Pure function words that must never drive a non-unknown prediction on their
# own when all content words in an utterance are out-of-vocabulary.
STOPWORDS: set[str] = {
    "i",
    "am",
    "is",
    "are",
    "was",
    "were",
    "be",
    "been",
    "being",
    "a",
    "an",
    "the",
    "my",
    "me",
    "you",
    "your",
    "we",
    "our",
    "they",
    "them",
    "it",
    "its",
    "this",
    "that",
    "these",
    "those",
    "to",
    "of",
    "in",
    "on",
    "at",
    "for",
    "with",
    "from",
    "by",
    "about",
    "as",
    "do",
    "does",
    "did",
    "have",
    "has",
    "had",
    "will",
    "would",
    "can",
    "could",
    "should",
    "may",
    "might",
    "must",
    "just",
    "very",
    "really",
    "so",
    "too",
    "please",
    "there",
    "here",
    "and",
    "or",
    "if",
    "then",
    "than",
}

TOKEN_RE = re.compile(r"[a-z0-9]+|[,.!?;]")


def is_content_feature(feature: str) -> bool:
    """Returns True if [feature] contains at least one non-stopword token."""
    parts = feature.split("_")
    for part in parts:
        if part == "not":
            continue
        if part not in STOPWORDS:
            return True
    return False


def extract_features(text: str) -> list[str]:
    """Converts raw text into negation-aware unigram + bigram features."""
    normalized = text.lower().replace("\u2019", "'").replace("\u2018", "'")
    for pattern, dst in ABBREVIATION_REPLACEMENTS:
        normalized = re.sub(pattern, dst, normalized)
    for src, dst in CONTRACTIONS:
        normalized = re.sub(rf"\b{re.escape(src)}\b", dst, normalized)
    for src, dst in IDIOM_REPLACEMENTS:
        normalized = re.sub(rf"\b{re.escape(src)}\b", dst, normalized)

    raw_tokens = TOKEN_RE.findall(normalized)
    tokens: list[str] = []
    neg_window = 0

    for tok in raw_tokens:
        if tok in CLAUSE_BREAKERS:
            neg_window = 0
            continue
        lemma = LEMMAS.get(tok, tok)
        if lemma in NEGATORS:
            tokens.append(lemma)
            neg_window = 3
            continue
        if neg_window > 0:
            tokens.append(f"not_{lemma}")
            neg_window -= 1
        else:
            tokens.append(lemma)

    features: list[str] = list(tokens)
    for i in range(len(tokens) - 1):
        features.append(f"{tokens[i]}_{tokens[i + 1]}")
    return features


# ---------------------------------------------------------------------------
# Multinomial Logistic Regression (L2-regularized, L2-normalized features)
# ---------------------------------------------------------------------------


def compute_idf(
    docs: list[list[str]],
    vocab_list: list[str],
) -> list[float]:
    n = len(docs)
    df: Counter[str] = Counter()
    for feats in docs:
        for feat in set(feats):
            df[feat] += 1
    return [math.log((1.0 + n) / (1.0 + df[feat])) + 1.0 for feat in vocab_list]


def vectorize(
    features: list[str],
    vocab: dict[str, int],
    idf: list[float],
) -> dict[int, float]:
    counts: dict[int, float] = {}
    for feat in features:
        idx = vocab.get(feat)
        if idx is not None:
            counts[idx] = counts.get(idx, 0.0) + 1.0
    if not counts:
        return counts
    for idx in counts:
        counts[idx] *= idf[idx]
    norm = math.sqrt(sum(v * v for v in counts.values()))
    if norm > 0.0:
        for idx in counts:
            counts[idx] /= norm
    return counts


def softmax(logits: list[float]) -> list[float]:
    m = max(logits)
    exps = [math.exp(z - m) for z in logits]
    s = sum(exps)
    return [e / s for e in exps]


def train_multinomial_logreg(
    samples: list[tuple[str, str]],
    classes: list[str],
    *,
    min_df: int = 1,
    l2: float = 0.0012,
    lr: float = 2.0,
    epochs: int = 600,
) -> tuple[list[str], list[float], list[list[float]], list[float]]:
    class_to_idx = {c: i for i, c in enumerate(classes)}
    extracted = [(extract_features(text), class_to_idx[label]) for text, label in samples]

    doc_freq: Counter[str] = Counter()
    for feats, _ in extracted:
        for feat in set(feats):
            doc_freq[feat] += 1

    vocab_list = sorted(f for f, df in doc_freq.items() if df >= min_df)
    vocab = {f: i for i, f in enumerate(vocab_list)}
    idf = compute_idf([feats for feats, _ in extracted], vocab_list)

    vectors = [(vectorize(feats, vocab, idf), y) for feats, y in extracted]
    num_classes = len(classes)
    num_features = len(vocab_list)
    n = len(vectors)

    weights = [[0.0] * num_features for _ in range(num_classes)]
    biases = [0.0] * num_classes

    # Balanced class weights so minority/majority classes learn equally cleanly.
    class_counts = Counter(y for _, y in vectors)
    sample_weights = [n / (num_classes * class_counts[y]) for _, y in vectors]

    for epoch in range(epochs):
        grad_w = [[0.0] * num_features for _ in range(num_classes)]
        grad_b = [0.0] * num_classes

        for (vec, y), sw in zip(vectors, sample_weights):
            logits = [biases[c] for c in range(num_classes)]
            for idx, val in vec.items():
                for c in range(num_classes):
                    logits[c] += weights[c][idx] * val
            probs = softmax(logits)
            for c in range(num_classes):
                err = (probs[c] - (1.0 if c == y else 0.0)) * sw
                grad_b[c] += err
                for idx, val in vec.items():
                    grad_w[c][idx] += err * val

        step = lr / (1.0 + 0.0015 * epoch)
        inv_n = 1.0 / n
        for c in range(num_classes):
            biases[c] -= step * grad_b[c] * inv_n
            for j in range(num_features):
                weights[c][j] -= step * (grad_w[c][j] * inv_n + l2 * weights[c][j])

    return vocab_list, idf, weights, biases


def predict_sample(
    text: str,
    classes: list[str],
    vocab: dict[str, int],
    idf: list[float],
    weights: list[list[float]],
    biases: list[float],
    unknown_class: str,
    min_confidence: float = 0.50,
    min_margin: float = 0.12,
) -> tuple[str, float, list[float]]:
    features = extract_features(text)
    vec = vectorize(features, vocab, idf)
    if not vec:
        return unknown_class, 0.0, [0.0] * len(classes)
    has_content = any(
        feat in vocab and is_content_feature(feat) for feat in features
    )
    if not has_content:
        return unknown_class, 0.0, [0.0] * len(classes)
    logits = [biases[c] for c in range(len(classes))]
    for idx, val in vec.items():
        for c in range(len(classes)):
            logits[c] += weights[c][idx] * val
    probs = softmax(logits)
    ranked = sorted(range(len(classes)), key=lambda i: probs[i], reverse=True)
    top_idx, second_idx = ranked[0], ranked[1]
    top_label = classes[top_idx]
    top_prob = probs[top_idx]
    margin = top_prob - probs[second_idx]
    if top_label != unknown_class and (top_prob < min_confidence or margin < min_margin):
        return unknown_class, top_prob, probs
    return top_label, top_prob, probs


def evaluate_cv(
    samples: list[tuple[str, str]],
    classes: list[str],
    unknown_class: str,
    folds: int = 5,
) -> float:
    rng = random.Random(42)
    by_class: dict[str, list[tuple[str, str]]] = {c: [] for c in classes}
    for s in samples:
        by_class[s[1]].append(s)
    fold_buckets: list[list[tuple[str, str]]] = [[] for _ in range(folds)]
    for c in classes:
        items = list(by_class[c])
        rng.shuffle(items)
        for i, item in enumerate(items):
            fold_buckets[i % folds].append(item)

    correct = 0
    total = 0
    for f in range(folds):
        val_set = fold_buckets[f]
        train_set = [x for i, b in enumerate(fold_buckets) if i != f for x in b]
        vocab_list, idf, weights, biases = train_multinomial_logreg(train_set, classes)
        vocab = {w: i for i, w in enumerate(vocab_list)}
        for text, expected in val_set:
            pred, _, _ = predict_sample(
                text, classes, vocab, idf, weights, biases, unknown_class
            )
            if pred == expected:
                correct += 1
            total += 1
    return correct / total


# ---------------------------------------------------------------------------
# Curated training & held-out evaluation datasets
# ---------------------------------------------------------------------------

ASSISTANT_CLASSES = ["sendSos", "callFamily", "confirmOk", "unknown"]

ASSISTANT_TRAIN: list[tuple[str, str]] = [
    # --- sendSos (direct help / SOS / emergencies / falls / negated wellness) ---
    ("Send a help alert", "sendSos"),
    ("Send SOS", "sendSos"),
    ("Send an SOS alert", "sendSos"),
    ("SOS", "sendSos"),
    ("Help", "sendSos"),
    ("Help me", "sendSos"),
    ("I need help", "sendSos"),
    ("I need help now", "sendSos"),
    ("Please help me", "sendSos"),
    ("Emergency", "sendSos"),
    ("It is an emergency", "sendSos"),
    ("There is an emergency", "sendSos"),
    ("Alert my family", "sendSos"),
    ("Alert my daughter", "sendSos"),
    ("Alert my son", "sendSos"),
    ("Alert Maria and Nikos", "sendSos"),
    ("Send an emergency alert", "sendSos"),
    ("Send help right away", "sendSos"),
    ("Trigger SOS", "sendSos"),
    ("Call for help", "sendSos"),
    ("Get help", "sendSos"),
    ("Somebody help me", "sendSos"),
    ("I fell", "sendSos"),
    ("I fell down", "sendSos"),
    ("I just fell down", "sendSos"),
    ("I fell in the kitchen", "sendSos"),
    ("I had a fall", "sendSos"),
    ("I slipped and fell", "sendSos"),
    ("I tripped on the rug", "sendSos"),
    ("I cannot get up", "sendSos"),
    ("I can't stand up", "sendSos"),
    ("I am on the floor", "sendSos"),
    ("I hurt myself", "sendSos"),
    ("I hurt my hip", "sendSos"),
    ("I am in pain", "sendSos"),
    ("My chest hurts", "sendSos"),
    ("I feel dizzy", "sendSos"),
    ("I feel faint", "sendSos"),
    ("I might faint", "sendSos"),
    ("I feel very sick", "sendSos"),
    ("I am dizzy and weak", "sendSos"),
    ("I cannot breathe well", "sendSos"),
    ("I collapsed", "sendSos"),
    ("I am bleeding", "sendSos"),
    ("Something is wrong", "sendSos"),
    ("I need urgent assistance", "sendSos"),
    ("Please alert my caregivers", "sendSos"),
    ("Notify Maria I need help", "sendSos"),
    ("I need medical help", "sendSos"),
    ("Call an ambulance", "sendSos"),
    ("Call 112", "sendSos"),
    ("Dial 112", "sendSos"),
    ("112 emergency", "sendSos"),
    ("Call 911", "sendSos"),
    ("I am choking", "sendSos"),
    ("I cannot breathe", "sendSos"),
    ("I am barely breathing", "sendSos"),
    ("I am having a heart attack", "sendSos"),
    ("I think I am having a stroke", "sendSos"),
    ("I am trapped", "sendSos"),
    ("I am stuck on the floor", "sendSos"),
    ("I cannot move", "sendSos"),
    ("I cannot walk", "sendSos"),
    ("I am suffocating", "sendSos"),
    ("I am vomiting", "sendSos"),
    ("I am lost and need help", "sendSos"),
    ("I do not feel fine", "sendSos"),
    ("Things are not fine", "sendSos"),
    ("No I am not okay", "sendSos"),
    ("I am not alright", "sendSos"),
    ("I do not feel good", "sendSos"),
    ("I am not feeling well", "sendSos"),
    ("I do not feel ok", "sendSos"),
    ("Not okay at all", "sendSos"),
    ("Not good please help", "sendSos"),
    ("I am not well today", "sendSos"),
    ("I am not doing well", "sendSos"),
    ("No I am not good", "sendSos"),
    ("I feel awful", "sendSos"),
    ("I feel terrible", "sendSos"),
    ("I feel unwell", "sendSos"),
    ("I need emergency help", "sendSos"),
    ("Please send help, I cannot get up", "sendSos"),
    ("I need help right now", "sendSos"),
    ("I am having trouble breathing", "sendSos"),
    ("I have fallen and cannot get up", "sendSos"),
    ("I fell and hurt my arm", "sendSos"),
    ("Please help me up", "sendSos"),
    ("Can you help me", "sendSos"),
    # --- callFamily (calling Maria, Nikos, daughter, son, family) ---
    ("Call my daughter", "callFamily"),
    ("Call Maria", "callFamily"),
    ("Call my family", "callFamily"),
    ("Call family", "callFamily"),
    ("Please call Maria", "callFamily"),
    ("Phone my daughter", "callFamily"),
    ("Phone Maria", "callFamily"),
    ("Phone my family", "callFamily"),
    ("Ring my daughter", "callFamily"),
    ("Ring Maria", "callFamily"),
    ("Ring my family", "callFamily"),
    ("Dial Maria", "callFamily"),
    ("Dial my daughter", "callFamily"),
    ("Dial family", "callFamily"),
    ("Call my son", "callFamily"),
    ("Call Nikos", "callFamily"),
    ("Phone my son", "callFamily"),
    ("Ring Nikos", "callFamily"),
    ("Talk to my daughter", "callFamily"),
    ("Talk to Maria", "callFamily"),
    ("I want to talk to Maria", "callFamily"),
    ("I want to speak to my daughter", "callFamily"),
    ("Speak to my family", "callFamily"),
    ("Connect me to Maria", "callFamily"),
    ("Connect me with my daughter", "callFamily"),
    ("Put Maria on the phone", "callFamily"),
    ("Get my daughter on the phone", "callFamily"),
    ("Can you call Maria", "callFamily"),
    ("Could you phone my daughter", "callFamily"),
    ("Call my caregiver", "callFamily"),
    ("Phone my caregiver", "callFamily"),
    ("Call my kids", "callFamily"),
    ("Give Maria a call", "callFamily"),
    ("Give my daughter a ring", "callFamily"),
    ("Make a phone call to Maria", "callFamily"),
    ("Place a call to family", "callFamily"),
    ("I want to call home", "callFamily"),
    ("Call my relatives", "callFamily"),
    ("Reach Maria on the phone", "callFamily"),
    ("Telephone my daughter", "callFamily"),
    ("Call my family please", "callFamily"),
    ("Ring my son please", "callFamily"),
    ("Talk to Nikos", "callFamily"),
    ("Call my granddaughter", "callFamily"),
    ("Phone my grandson", "callFamily"),
    ("Can I talk to my daughter", "callFamily"),
    ("Let me call Maria", "callFamily"),
    ("Call my daughter Maria", "callFamily"),
    ("Speak with Maria", "callFamily"),
    ("Speak with my daughter", "callFamily"),
    ("Talk with my son", "callFamily"),
    ("I would like to call Maria", "callFamily"),
    ("I would like to phone my daughter", "callFamily"),
    ("Call Nikos for me", "callFamily"),
    ("Phone Nikos please", "callFamily"),
    # --- confirmOk (I'm fine / I'm OK / false alarm / cancel alert) ---
    ("I'm fine", "confirmOk"),
    ("I am fine", "confirmOk"),
    ("I'm OK", "confirmOk"),
    ("I am okay", "confirmOk"),
    ("I'm alright", "confirmOk"),
    ("I am all right", "confirmOk"),
    ("Okay", "confirmOk"),
    ("OK", "confirmOk"),
    ("Fine", "confirmOk"),
    ("All good", "confirmOk"),
    ("Everything is fine", "confirmOk"),
    ("Everything is okay", "confirmOk"),
    ("Everything is good", "confirmOk"),
    ("I am doing fine", "confirmOk"),
    ("I am doing well", "confirmOk"),
    ("I am doing great", "confirmOk"),
    ("I feel fine", "confirmOk"),
    ("I feel good", "confirmOk"),
    ("I feel okay", "confirmOk"),
    ("Nothing is wrong", "confirmOk"),
    ("Nothing wrong here", "confirmOk"),
    ("False alarm", "confirmOk"),
    ("It was a false alarm", "confirmOk"),
    ("No problem, I am fine", "confirmOk"),
    ("No worries, I am okay", "confirmOk"),
    ("No trouble, all good", "confirmOk"),
    ("I did not fall", "confirmOk"),
    ("I didn't fall, I'm fine", "confirmOk"),
    ("I am not hurt", "confirmOk"),
    ("I did not hurt myself", "confirmOk"),
    ("I am not injured", "confirmOk"),
    ("I am not dizzy", "confirmOk"),
    ("I am safe", "confirmOk"),
    ("I am completely fine", "confirmOk"),
    ("I am perfectly okay", "confirmOk"),
    ("Yes I am fine", "confirmOk"),
    ("Yes I am okay", "confirmOk"),
    ("Don't worry I am fine", "confirmOk"),
    ("Do not worry, everything is ok", "confirmOk"),
    ("I do not need help", "confirmOk"),
    ("No help needed", "confirmOk"),
    ("Don't send SOS", "confirmOk"),
    ("Do not send an alert", "confirmOk"),
    ("Cancel the alert", "confirmOk"),
    ("Cancel, I am fine", "confirmOk"),
    ("Never mind I am okay", "confirmOk"),
    ("Just dropped the phone", "confirmOk"),
    ("I only dropped my phone", "confirmOk"),
    ("I am good thanks", "confirmOk"),
    ("All is well", "confirmOk"),
    ("Go back home, I am fine", "confirmOk"),
    ("No emergency here", "confirmOk"),
    # --- unknown (unrelated general questions / commands / chatter) ---
    ("What time is it", "unknown"),
    ("What is the weather today", "unknown"),
    ("Will it rain tomorrow", "unknown"),
    ("Play some music", "unknown"),
    ("Play Greek radio", "unknown"),
    ("Turn on the lights", "unknown"),
    ("Turn off the television", "unknown"),
    ("Set an alarm for seven", "unknown"),
    ("Set a timer for ten minutes", "unknown"),
    ("Tell me a joke", "unknown"),
    ("Read the news", "unknown"),
    ("What day is today", "unknown"),
    ("Open the calendar", "unknown"),
    ("Where are my glasses", "unknown"),
    ("Buy milk and bread", "unknown"),
    ("Add apples to my shopping list", "unknown"),
    ("What is for dinner", "unknown"),
    ("How old is the president", "unknown"),
    ("Translate this to French", "unknown"),
    ("Search the web for recipes", "unknown"),
    ("Open YouTube", "unknown"),
    ("Check my email", "unknown"),
    ("How many kilometers to Thessaloniki", "unknown"),
    ("Who won the football match", "unknown"),
    ("Turn up the volume", "unknown"),
    ("Lower the brightness", "unknown"),
    ("Take a photo", "unknown"),
    ("Open the camera", "unknown"),
    ("Book a taxi to the airport", "unknown"),
    ("Order pizza tonight", "unknown"),
    ("Good morning", "unknown"),
    ("Good afternoon", "unknown"),
    ("Good evening", "unknown"),
    ("Good night", "unknown"),
    ("Hello there", "unknown"),
    ("Hi GranPal", "unknown"),
    ("Thank you very much", "unknown"),
    ("Goodbye", "unknown"),
    ("I am hungry", "unknown"),
    ("I'm tired", "unknown"),
    ("I'm bored", "unknown"),
    ("I am watching television", "unknown"),
    ("I am reading a book", "unknown"),
    ("I am making tea", "unknown"),
    ("I'm going to sleep", "unknown"),
    ("I am sitting in the living room", "unknown"),
    ("What is two plus two", "unknown"),
    ("Remind me to water the plants", "unknown"),
    ("Do I have any messages", "unknown"),
    ("Where is the nearest bakery", "unknown"),
    ("Tell me a story", "unknown"),
    ("Close the window", "unknown"),
    ("Make coffee", "unknown"),
    ("What is the temperature outside", "unknown"),
    ("Show me pictures of cats", "unknown"),
    ("Play chess with me", "unknown"),
    ("When does the pharmacy close", "unknown"),
    ("Spell Athens", "unknown"),
    ("Sing a song", "unknown"),
    # Hard negatives: emergency vocabulary used for ordinary requests,
    # cancellation, questions, quotations, past events, or figurative speech.
    ("Stop SOS", "unknown"),
    ("Cancel SOS", "unknown"),
    ("Stop sending the emergency alert", "unknown"),
    ("Please cancel the help alert", "unknown"),
    ("I do not want to send an alert", "unknown"),
    ("I do not want to alert my family", "unknown"),
    ("I am not asking for emergency assistance", "unknown"),
    ("Help me find my glasses", "unknown"),
    ("Can you help me remember my dinner", "unknown"),
    ("Help me set an alarm", "unknown"),
    ("I need help finding my keys", "unknown"),
    ("I need help with my medication", "unknown"),
    ("I need help with the TV", "unknown"),
    ("Help I cannot find my phone", "unknown"),
    ("Please help me with my homework", "unknown"),
    ("Help me turn off the radio", "unknown"),
    ("I need help now setting my alarm", "unknown"),
    ("Can you help me cook dinner", "unknown"),
    ("Help me open this jar", "unknown"),
    ("I need help with this crossword", "unknown"),
    ("I fell asleep on the sofa", "unknown"),
    ("I fell in love", "unknown"),
    ("My phone fell on the floor", "unknown"),
    ("The book fell off the table", "unknown"),
    ("I fell asleep during the film", "unknown"),
    ("I fell yesterday and I am fine", "unknown"),
    ("How do I send SOS", "unknown"),
    ("What does SOS mean", "unknown"),
    ("The emergency alert is a test", "unknown"),
    ("Explain how to send a help alert", "unknown"),
    ("She said I need help", "unknown"),
    ("He said send SOS", "unknown"),
    ("The television said call an ambulance", "unknown"),
]

# Completely held-out unseen phrases (NEVER used during training!).
ASSISTANT_UNSEEN_TEST: list[tuple[str, str]] = [
    # Critical negation test named in todo.md L256:
    ("I'm not fine", "sendSos"),
    ("I am not fine at all", "sendSos"),
    ("I'm not okay", "sendSos"),
    ("I don't feel well", "sendSos"),
    ("I'm not alright", "sendSos"),
    # Unseen SOS / emergency phrasings:
    ("Please send an SOS right now", "sendSos"),
    ("S.O.S.", "sendSos"),
    ("I slipped in the bathroom and hurt my knee", "sendSos"),
    ("Alert my family immediately", "sendSos"),
    ("I feel really dizzy and might collapse", "sendSos"),
    ("Can someone help me I fell", "sendSos"),
    ("I'm choking please help", "sendSos"),
    ("I'm stuck and can't walk", "sendSos"),
    ("Please call 911", "sendSos"),
    # Unseen call family phrasings:
    ("Could you ring Maria for me", "callFamily"),
    ("Please dial my daughter", "callFamily"),
    ("I would like to speak with Nikos", "callFamily"),
    ("Put my son on the phone", "callFamily"),
    ("Give my family a call", "callFamily"),
    # Unseen I'm OK / cancel phrasings:
    ("All good here, no problem", "confirmOk"),
    ("o.k.", "confirmOk"),
    ("No worries, I'm totally fine", "confirmOk"),
    ("I don't need help, everything is alright", "confirmOk"),
    ("Do not send SOS, it was a false alarm", "confirmOk"),
    ("dont send sos", "confirmOk"),
    ("I'm safe and doing fine", "confirmOk"),
    ("I'm not hurt at all", "confirmOk"),
    # Unseen unrelated & OOV first-person safety checks:
    ("What's the forecast for the weekend", "unknown"),
    ("Play classical piano music", "unknown"),
    ("How many hours until sunset", "unknown"),
    ("Where did I leave my keys", "unknown"),
    ("Turn down the television volume", "unknown"),
    ("Order groceries for tomorrow", "unknown"),
    ("Tell me who won the basketball game", "unknown"),
    ("What year was Athens founded", "unknown"),
    ("I'm hallucinating", "unknown"),
    ("I", "unknown"),
    ("Good evening GranPal", "unknown"),
]

# Independent stress cases. These are kept outside the training samples.
# Report SOS precision/recall on them as well as overall accuracy so false
# emergency classifications are visible even when the predicted class differs.
ASSISTANT_SOS_STRESS_TEST: list[tuple[str, str]] = [
    ("Please stop the SOS alert", "unknown"),
    ("I do not wish to send a help alert", "unknown"),
    ("Help me find my reading glasses", "unknown"),
    ("I need help finding the remote", "unknown"),
    ("Can you help me set my kitchen timer", "unknown"),
    ("I fell asleep watching television", "unknown"),
    ("My cup fell on the kitchen floor", "unknown"),
    ("Can you explain SOS to me", "unknown"),
    ("The help alert was a test", "unknown"),
    ("He said I need help with the radio", "unknown"),
    ("Please send SOS immediately", "sendSos"),
    ("I need urgent help now", "sendSos"),
    ("I fell and cannot stand up", "sendSos"),
    ("I cannot breathe and need help", "sendSos"),
    ("Please help me, I am on the floor", "sendSos"),
]

# ---------------------------------------------------------------------------
# E4 Medication Reminder Reply Classifier
# ---------------------------------------------------------------------------

MEDICATION_CLASSES = ["confirmTaken", "snoozeLater", "unknown"]

MEDICATION_TRAIN: list[tuple[str, str]] = [
    # --- confirmTaken ---
    ("I've taken it", "confirmTaken"),
    ("I have taken it", "confirmTaken"),
    ("Taken", "confirmTaken"),
    ("I took it", "confirmTaken"),
    ("Yes I took it", "confirmTaken"),
    ("Yes I have taken it", "confirmTaken"),
    ("I took my medication", "confirmTaken"),
    ("I took my pill", "confirmTaken"),
    ("I took my tablet", "confirmTaken"),
    ("I took my vitamin", "confirmTaken"),
    ("Already taken", "confirmTaken"),
    ("Already took it", "confirmTaken"),
    ("I already took my medicine", "confirmTaken"),
    ("Done", "confirmTaken"),
    ("All done", "confirmTaken"),
    ("Finished", "confirmTaken"),
    ("I finished my pills", "confirmTaken"),
    ("Swallowed it", "confirmTaken"),
    ("I swallowed the tablet", "confirmTaken"),
    ("Yes", "confirmTaken"),
    ("Yes done", "confirmTaken"),
    ("Confirm", "confirmTaken"),
    ("Mark it taken", "confirmTaken"),
    ("Mark as taken", "confirmTaken"),
    ("Just took it", "confirmTaken"),
    ("I just took my dose", "confirmTaken"),
    ("Got it, took it", "confirmTaken"),
    ("Yep I took it", "confirmTaken"),
    ("Took my morning pill", "confirmTaken"),
    ("Took the vitamin d", "confirmTaken"),
    # --- snoozeLater ---
    ("Later", "snoozeLater"),
    ("Remind me later", "snoozeLater"),
    ("Ask me later", "snoozeLater"),
    ("Not yet", "snoozeLater"),
    ("Not now", "snoozeLater"),
    ("Snooze", "snoozeLater"),
    ("Snooze it", "snoozeLater"),
    ("In a bit", "snoozeLater"),
    ("In a few minutes", "snoozeLater"),
    ("In fifteen minutes", "snoozeLater"),
    ("Wait", "snoozeLater"),
    ("Wait a minute", "snoozeLater"),
    ("Give me a few minutes", "snoozeLater"),
    ("Tell me again later", "snoozeLater"),
    ("Remind me in a little while", "snoozeLater"),
    ("I will take it later", "snoozeLater"),
    ("I'll take it soon", "snoozeLater"),
    ("I have not taken it", "snoozeLater"),
    ("I haven't taken it yet", "snoozeLater"),
    ("I did not take it yet", "snoozeLater"),
    ("Didn't take my pill yet", "snoozeLater"),
    ("No not yet", "snoozeLater"),
    ("Not right now", "snoozeLater"),
    ("Busy right now", "snoozeLater"),
    ("After lunch", "snoozeLater"),
    ("After breakfast", "snoozeLater"),
    ("Hold on", "snoozeLater"),
    ("Postpone", "snoozeLater"),
    ("Delay the reminder", "snoozeLater"),
    ("Maybe later", "snoozeLater"),
    ("I forgot to take it", "snoozeLater"),
    ("I forgot my pill", "snoozeLater"),
    # --- unknown ---
    ("What time is it", "unknown"),
    ("What is the weather", "unknown"),
    ("Call my daughter", "unknown"),
    ("Play music", "unknown"),
    ("Turn on the radio", "unknown"),
    ("Hello", "unknown"),
    ("Where are my glasses", "unknown"),
    ("Open the calendar", "unknown"),
    ("Tell me a joke", "unknown"),
    ("What is for dinner", "unknown"),
    ("Buy milk and eggs", "unknown"),
    ("How old am I", "unknown"),
    ("Turn off the lights", "unknown"),
    ("Check my messages", "unknown"),
    ("Show me the map", "unknown"),
    ("Who is calling", "unknown"),
    ("Good morning", "unknown"),
    ("Close the door", "unknown"),
    ("Read the news", "unknown"),
    ("Book a taxi", "unknown"),
    ("I dropped it", "unknown"),
    ("I lost it", "unknown"),
    ("I spilled it", "unknown"),
    ("I threw it away", "unknown"),
    ("Skip it", "unknown"),
    ("Forget it", "unknown"),
    ("Leave it", "unknown"),
    ("I am out of pills", "unknown"),
    ("I need help", "unknown"),
    ("I fell", "unknown"),
    ("I feel dizzy", "unknown"),
    ("I feel sick", "unknown"),
    ("I am hungry", "unknown"),
    ("I left it in the kitchen", "unknown"),
]

MEDICATION_UNSEEN_TEST: list[tuple[str, str]] = [
    ("Yes I already swallowed my pill", "confirmTaken"),
    ("I just took the vitamin", "confirmTaken"),
    ("All finished with my dose", "confirmTaken"),
    ("I haven't taken my tablet yet", "snoozeLater"),
    ("Remind me again in fifteen minutes", "snoozeLater"),
    ("No I didn't take my medicine", "snoozeLater"),
    ("Wait a bit, after dinner", "snoozeLater"),
    ("I forgot to take my medicine", "snoozeLater"),
    ("What is the weather forecast", "unknown"),
    ("Play some classical music", "unknown"),
    ("Where did I put my hat", "unknown"),
    ("I misplaced it", "unknown"),
    ("I dropped my tablet on the floor", "unknown"),
    ("I feel dizzy and need help", "unknown"),
    ("it", "unknown"),
    ("I", "unknown"),
]


def format_float(v: float) -> str:
    # 4 decimal places keeps the file compact with zero accuracy loss.
    rounded = round(v, 4)
    if rounded == 0.0:
        return "0"
    return f"{rounded:.4f}".rstrip("0").rstrip(".")


def write_dart_model(
    out_path: pathlib.Path,
    assistant_vocab: list[str],
    assistant_idf: list[float],
    assistant_weights: list[list[float]],
    assistant_biases: list[float],
    med_vocab: list[str],
    med_idf: list[float],
    med_weights: list[list[float]],
    med_biases: list[float],
) -> None:
    lines: list[str] = [
        "// GENERATED BY tool/train_voice_classifier.py — DO NOT EDIT BY HAND.",
        "//",
        "// On-device TF-IDF + L2-regularized multinomial logistic regression weights",
        "// for GranPal's E3 voice assistant (and E2/E4 listening bars). Zero external",
        "// AI services and zero large language models.",
        "",
        "/// Compact linear model weights bundled with the app.",
        "class LinearIntentModelData {",
        "  const LinearIntentModelData({",
        "    required this.classes,",
        "    required this.vocabulary,",
        "    required this.idf,",
        "    required this.weights,",
        "    required this.biases,",
        "    required this.minConfidence,",
        "    required this.minMargin,",
        "  });",
        "",
        "  final List<String> classes;",
        "  final Map<String, int> vocabulary;",
        "  final List<double> idf;",
        "  final List<List<double>> weights;",
        "  final List<double> biases;",
        "  final double minConfidence;",
        "  final double minMargin;",
        "}",
        "",
    ]

    def emit_model(
        const_name: str,
        classes: list[str],
        vocab: list[str],
        idf: list[float],
        weights: list[list[float]],
        biases: list[float],
        min_conf: float,
        min_margin: float,
    ) -> None:
        lines.append(f"const LinearIntentModelData {const_name} = LinearIntentModelData(")
        cls_str = ", ".join(f"'{c}'" for c in classes)
        lines.append(f"  classes: [{cls_str}],")
        lines.append("  vocabulary: {")
        for idx, token in enumerate(vocab):
            escaped = token.replace("\\", "\\\\").replace("'", "\\'")
            lines.append(f"    '{escaped}': {idx},")
        lines.append("  },")
        idf_str = ", ".join(format_float(v) for v in idf)
        lines.append(f"  idf: [{idf_str}],")
        lines.append("  weights: [")
        for row in weights:
            row_str = ", ".join(format_float(v) for v in row)
            lines.append(f"    [{row_str}],")
        lines.append("  ],")
        bias_str = ", ".join(format_float(b) for b in biases)
        lines.append(f"  biases: [{bias_str}],")
        lines.append(f"  minConfidence: {min_conf},")
        lines.append(f"  minMargin: {min_margin},")
        lines.append(");")
        lines.append("")

    emit_model(
        "assistantIntentModelData",
        ASSISTANT_CLASSES,
        assistant_vocab,
        assistant_idf,
        assistant_weights,
        assistant_biases,
        0.50,
        0.12,
    )
    emit_model(
        "medicationIntentModelData",
        MEDICATION_CLASSES,
        med_vocab,
        med_idf,
        med_weights,
        med_biases,
        0.50,
        0.12,
    )

    out_path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    print("=== E3/E2 Assistant Intent Classifier ===")
    cv_acc = evaluate_cv(ASSISTANT_TRAIN, ASSISTANT_CLASSES, "unknown", folds=5)
    a_vocab_list, a_idf, a_weights, a_biases = train_multinomial_logreg(
        ASSISTANT_TRAIN, ASSISTANT_CLASSES
    )
    a_vocab = {w: i for i, w in enumerate(a_vocab_list)}

    train_ok = sum(
        1
        for text, label in ASSISTANT_TRAIN
        if predict_sample(
            text, ASSISTANT_CLASSES, a_vocab, a_idf, a_weights, a_biases, "unknown"
        )[0]
        == label
    )
    print(f"Vocab size: {len(a_vocab_list)} features, Training samples: {len(ASSISTANT_TRAIN)}")
    print(f"Train accuracy: {train_ok}/{len(ASSISTANT_TRAIN)} ({100.0 * train_ok / len(ASSISTANT_TRAIN):.1f}%)")
    print(f"5-fold CV accuracy: {100.0 * cv_acc:.1f}%")

    unseen_ok = 0
    for text, expected in ASSISTANT_UNSEEN_TEST:
        pred, conf, _ = predict_sample(
            text, ASSISTANT_CLASSES, a_vocab, a_idf, a_weights, a_biases, "unknown"
        )
        ok = pred == expected
        unseen_ok += int(ok)
        mark = "OK" if ok else "FAIL"
        print(f"  [{mark}] {text!r:48s} -> {pred:11s} (conf={conf:.2f}, expected={expected})")
    print(
        f"Held-out unseen accuracy: {unseen_ok}/{len(ASSISTANT_UNSEEN_TEST)} "
        f"({100.0 * unseen_ok / len(ASSISTANT_UNSEEN_TEST):.1f}%)\n"
    )

    print("=== E3 SOS stress cases (held out) ===")
    true_positives = false_positives = false_negatives = 0
    for text, expected in ASSISTANT_SOS_STRESS_TEST:
        pred, conf, _ = predict_sample(
            text, ASSISTANT_CLASSES, a_vocab, a_idf, a_weights, a_biases, "unknown"
        )
        expected_sos = expected == "sendSos"
        predicted_sos = pred == "sendSos"
        true_positives += int(expected_sos and predicted_sos)
        false_positives += int(not expected_sos and predicted_sos)
        false_negatives += int(expected_sos and not predicted_sos)
        print(f"  {text!r:48s} -> {pred:11s} (conf={conf:.2f}, expected={expected})")
    print(f"SOS precision: {true_positives / max(1, true_positives + false_positives):.1%}")
    print(f"SOS recall: {true_positives / max(1, true_positives + false_negatives):.1%}\n")

    print("=== E4 Medication Reply Classifier ===")
    med_cv = evaluate_cv(MEDICATION_TRAIN, MEDICATION_CLASSES, "unknown", folds=5)
    m_vocab_list, m_idf, m_weights, m_biases = train_multinomial_logreg(
        MEDICATION_TRAIN, MEDICATION_CLASSES
    )
    m_vocab = {w: i for i, w in enumerate(m_vocab_list)}

    m_train_ok = sum(
        1
        for text, label in MEDICATION_TRAIN
        if predict_sample(
            text, MEDICATION_CLASSES, m_vocab, m_idf, m_weights, m_biases, "unknown"
        )[0]
        == label
    )
    print(f"Vocab size: {len(m_vocab_list)} features, Training samples: {len(MEDICATION_TRAIN)}")
    print(f"Train accuracy: {m_train_ok}/{len(MEDICATION_TRAIN)} ({100.0 * m_train_ok / len(MEDICATION_TRAIN):.1f}%)")
    print(f"5-fold CV accuracy: {100.0 * med_cv:.1f}%")

    m_unseen_ok = 0
    for text, expected in MEDICATION_UNSEEN_TEST:
        pred, conf, _ = predict_sample(
            text, MEDICATION_CLASSES, m_vocab, m_idf, m_weights, m_biases, "unknown"
        )
        ok = pred == expected
        m_unseen_ok += int(ok)
        mark = "OK" if ok else "FAIL"
        print(f"  [{mark}] {text!r:48s} -> {pred:12s} (conf={conf:.2f}, expected={expected})")
    print(
        f"Held-out unseen accuracy: {m_unseen_ok}/{len(MEDICATION_UNSEEN_TEST)} "
        f"({100.0 * m_unseen_ok / len(MEDICATION_UNSEEN_TEST):.1f}%)\n"
    )

    out_path = pathlib.Path("lib/services/voice_intent_model_data.dart")
    write_dart_model(
        out_path,
        a_vocab_list,
        a_idf,
        a_weights,
        a_biases,
        m_vocab_list,
        m_idf,
        m_weights,
        m_biases,
    )
    print(f"Wrote {out_path} ({out_path.stat().st_size:,} bytes)")

    assert unseen_ok == len(ASSISTANT_UNSEEN_TEST), "Assistant unseen test failed!"
    assert m_unseen_ok == len(MEDICATION_UNSEEN_TEST), "Medication unseen test failed!"


if __name__ == "__main__":
    main()
