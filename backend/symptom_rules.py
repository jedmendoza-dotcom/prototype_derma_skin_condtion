"""Draft symptom rules: turn the form answers into a score per condition.

!! DRAFT FOR DOCTOR REVIEW !!  The weights below are general starting points written
by the developer. They must be checked and corrected by the doctor before real use.
No packages needed: this file is plain Python so it can be tested anywhere.
"""
CODES = [
    "acne",
    "eczema",
    "folliculitis",
    "impetigo",
    "melasma",
    "psoriasis",
    "scabies",
    "tinea",
    "urticaria",
]

LONG = {"3_4w", "1_3m", "gt_3m"}
MID = {"1_2w", "3_4w", "1_3m", "gt_3m"}

# Keywords in English, Filipino, and Cebuano (starting list; doctors/native speakers can extend).
KEYWORDS = {
    "acne":         ["pimple", "acne", "blackhead", "whitehead", "oily", "tigyawat", "taghiyawat", "face", "chest"],
    "eczema":       ["dry", "flaky", "eczema", "tuyo", "uga", "namumula", "bend", "elbow", "fold"],
    "folliculitis": ["follicle", "shav", "hair", "bump", "razor", "armpit", "groin", "thigh", "pus-tipped", "buhok"],
    "impetigo":     ["crust", "honey", "pus", "nana", "blister", "paltos", "sore", "sugat", "samad", "oozing"],
    "melasma":      ["brown", "dark", "patches", "kayumanggi", "itom", "sun", "araw", "pregnan", "buntis", "cheek"],
    "psoriasis":    ["silver", "thick", "plaque", "scale", "scalp", "knee", "elbow", "makapal", "kaliskis"],
    "scabies":      ["night", "gabi", "gabii", "between finger", "galis", "family", "kuti", "iti", "burrow"],
    "tinea":        ["ring", "round", "circle", "scaly", "buni", "bilog", "lingin", "hanap", "alipunga"],
    "urticaria":    ["hive", "welt", "wheal", "allergy", "pantol", "tagulabay", "sudden", "hours", "move"],
}


def raw_scores(age_group: str, duration: str, itch: int, swelling: bool,
               allergy: bool, description: str) -> dict:
    d = (description or "").lower()
    s = {c: 1.0 for c in CODES}

    # acne
    if age_group in ("13-17", "18-30"):
        s["acne"] += 1.5
    elif age_group in ("31-45",):
        s["acne"] += 0.5
    if itch <= 3:
        s["acne"] += 0.7
    if duration in MID:
        s["acne"] += 0.5

    # eczema
    if itch >= 6:
        s["eczema"] += 1.5
    if allergy:
        s["eczema"] += 1.0
    if duration in LONG:
        s["eczema"] += 0.7
    if age_group in ("0-1", "2-5", "6-12"):
        s["eczema"] += 0.5

    # folliculitis
    if age_group in ("13-17", "18-30", "31-45"):
        s["folliculitis"] += 0.7
    if 1 <= itch <= 6:
        s["folliculitis"] += 0.5
    if duration in ("lt_1d", "1_3d", "4_7d", "1_2w"):
        s["folliculitis"] += 0.6

    # impetigo
    if age_group in ("2-5", "6-12"):
        s["impetigo"] += 2.0
    elif age_group == "0-1":
        s["impetigo"] += 1.0
    if duration in ("lt_1d", "1_3d", "4_7d", "1_2w"):
        s["impetigo"] += 0.7
    if swelling:
        s["impetigo"] += 0.5

    # melasma
    if age_group in ("18-30", "31-45", "46-60"):
        s["melasma"] += 1.0
    if itch == 0:
        s["melasma"] += 1.5
    if not swelling:
        s["melasma"] += 0.3
    if duration in LONG:
        s["melasma"] += 1.0
    if itch >= 5:
        s["melasma"] -= 0.8

    # psoriasis
    if age_group in ("18-30", "31-45", "46-60", "61+"):
        s["psoriasis"] += 0.7
    if duration in LONG:
        s["psoriasis"] += 1.2
    if 2 <= itch <= 7:
        s["psoriasis"] += 0.5

    # scabies
    if itch >= 7:
        s["scabies"] += 2.0
    if duration in ("1_2w", "3_4w", "1_3m"):
        s["scabies"] += 0.8

    # tinea
    if 3 <= itch <= 7:
        s["tinea"] += 1.0
    if duration in MID:
        s["tinea"] += 0.7

    # urticaria
    if itch >= 6:
        s["urticaria"] += 1.3
    if swelling:
        s["urticaria"] += 1.1
    if allergy:
        s["urticaria"] += 1.2
    if duration in ("lt_1d", "1_3d", "4_7d"):
        s["urticaria"] += 1.1

    for c, words in KEYWORDS.items():
        hits = sum(1 for w in words if w in d)
        s[c] += 1.2 * min(hits, 3)
    return {c: max(v, 0.1) for c, v in s.items()}


def rule_probs(*args, **kw) -> dict:
    raw = raw_scores(*args, **kw)
    total = sum(raw.values())
    return {c: v / total for c, v in raw.items()}


# Without a photo model the rules alone are weak evidence, so the shown confidence is capped.
RULES_ONLY_CAP = 0.55


def combine(rules: dict, model: dict | None, other_prob: float = 0.0) -> dict:
    """Return {code: confidence}. With a model: 40% photo, 60% symptoms."""
    if model is None:
        return {c: min(p, RULES_ONLY_CAP) for c, p in rules.items()}
    # The trained model may know more conditions than the rules do: those get a
    # neutral rule score. Probability the model gives to 'other' simply lowers every confidence.
    neutral = 1.0 / max(len(rules), 1)
    keys = set(rules) | set(model)
    return {c: 0.4 * model.get(c, 0.0) + 0.6 * rules.get(c, neutral) for c in keys}
