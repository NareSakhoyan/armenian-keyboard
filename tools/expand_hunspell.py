"""Generate every word form allowed by the Armenian Hunspell dictionary."""
import re
from collections import defaultdict

MARKS = str.maketrans("", "", "՛՜՞")
ARMENIAN = re.compile(r"[ա-և]+")


def _flags(text):
    return [text[i : i + 2] for i in range(0, len(text), 2)]


def _affix(text):
    body, _, flags = text.partition("/")
    return ("" if body == "0" else body), _flags(flags)


def _load_rules(path):
    prefixes, suffixes = defaultdict(list), defaultdict(list)
    for line in open(path, encoding="utf-8"):
        parts = line.split("#")[0].split()
        if len(parts) < 4 or parts[0] not in ("PFX", "SFX"):
            continue
        if len(parts) == 4 and parts[2] in "YN" and parts[3].isdigit():
            continue  # header line
        strip = "" if parts[2] == "0" else parts[2]
        added, flags = _affix(parts[3])
        condition = parts[4] if len(parts) > 4 else "."
        anchor = condition + "$" if parts[0] == "SFX" else "^" + condition
        table = suffixes if parts[0] == "SFX" else prefixes
        table[parts[1]].append((strip, added, flags, None if condition == "." else re.compile(anchor)))
    return prefixes, suffixes


def expand(aff_path, dic_path, western=False):
    """Yield (form, is_capitalised). Forms may repeat. The Western dictionary is
    in the classical spelling, where եւ stays two letters."""
    prefixes, suffixes = _load_rules(aff_path)

    def forms(stem, flags, depth):
        if "00" not in flags:  # NEEDAFFIX: the bare stem is not a word
            yield stem
        for flag in flags:
            for _, added, _, condition in prefixes.get(flag, ()):
                if condition is None or condition.search(stem):
                    yield added + stem
            if depth == 0:
                continue
            for strip, added, more, condition in suffixes.get(flag, ()):
                if stem.endswith(strip) and (condition is None or condition.search(stem)):
                    yield from forms(stem[: len(stem) - len(strip)] + added, more, depth - 1)

    with open(dic_path, encoding="utf-8") as dictionary:
        next(dictionary)  # word count
        for line in dictionary:
            stem, _, flags = line.strip().partition("/")
            flags = _flags(flags.split()[0]) if flags.split() else []
            stem = stem.strip()
            if not stem or "XX" in flags:
                continue
            capitalised = stem[0] != stem[0].lower()
            for form in forms(stem, flags, 2):
                form = form.lower().translate(MARKS)
                form = form.replace("և", "եւ") if western else form.replace("եւ", "և")
                if ARMENIAN.fullmatch(form):
                    yield form, capitalised
