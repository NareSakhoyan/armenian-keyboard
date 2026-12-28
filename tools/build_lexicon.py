#!/usr/bin/env python3
"""Build the word files that the keyboard ships.

    python3 tools/build_lexicon.py AFF DIC WIKI_COUNTS SUBTITLE_COUNTS OUT_DIR
    python3 tools/build_lexicon.py --western AFF DIC WIKI_COUNTS TREEBANK_COUNTS OUT_DIR

The second form builds the Western Armenian files, named western-forms.dawg
and so on. Its everyday words come from tools/count_treebank.py, as there are
no subtitles in Western Armenian.

forms.dawg       every form the spelling dictionary accepts (yes/no lookups)
frequencies.bin  common words and how often they occur (ranking and completion)
seen.dawg        rare words that the dictionary lacks but real text contains, so
                 the keyboard is more careful about correcting them

Dictionary and Wikipedia data stay separate because their licenses differ.
"""
import math
import os
import re
import struct
import sys

sys.dont_write_bytecode = True
from expand_hunspell import expand  # noqa: E402

ARMENIAN = re.compile(r"[ա-և]+")
# One code per letter: U+0561 (ա) is 1 ... U+0587 (և) is 39.
FIRST = 0x0560


# What the reformed spelling writes, and the classical spelling in its place.
# Dialect.swift has the same list, for fixing these as they are typed.
REFORMED = [("յու", "իւ"), ("յա", "եա"), ("յո", "եօ"), ("ավ", "աւ"), ("եվ", "եւ"), ("իվ", "իւ"), ("ույ", "ոյ")]


def classical_guesses(word):
    """What a word in the reformed spelling may be in the classical one: աւելի
    for ավելի, մէջ for մեջ, վրայ for վրա. Western Armenian Wikipedia quotes
    enough reformed text for such words to look common."""
    base = word
    for old, new in REFORMED:
        base = base.replace(old, new)
    guesses = {base}
    # One place at a time too: only the second յու of գոյություն is reformed.
    for old, new in REFORMED:
        at = word.find(old)
        while at >= 0:
            guesses.add(word[:at] + new + word[at + len(old) :])
            at = word.find(old, at + 1)
    if base[-1] in "աո":
        guesses.add(base + "յ")
    for old, new in ("եէ", "ոօ"):
        guesses.update(base[:i] + new + base[i + 1 :] for i, letter in enumerate(base) if letter == old)
    return guesses - {word}


def write_dawg(words, path):
    """Minimal word graph. Each edge is a little-endian UInt32:

    bits 0-5 letter, bit 6 ends a word, bit 7 last edge of its node,
    bits 8-31 index of the next node's first edge (0 means none).
    """
    registry, edges = {}, [0]

    def freeze(node):
        key = tuple(node)
        if key not in registry:
            registry[key] = len(edges) if key else 0
            for i, (letter, final, child) in enumerate(key):
                edges.append(letter | final << 6 | (i == len(key) - 1) << 7 | child << 8)
        return registry[key]

    stack, previous = [[]], ""  # stack[i]: edges of the node at depth i

    def close(depth):
        while len(stack) - 1 > depth:
            child = freeze(stack.pop())
            letter, final, _ = stack[-1][-1]
            stack[-1][-1] = (letter, final, child)

    for word in words:
        shared = len(os.path.commonprefix((word, previous)))
        close(shared)
        for i in range(shared, len(word)):
            stack[-1].append((ord(word[i]) - FIRST, i == len(word) - 1, 0))
            stack.append([])
        previous = word
    close(0)
    root = freeze(stack[0])
    assert len(edges) < 1 << 24
    with open(path, "wb") as out:
        out.write(b"HYDAWG1\0" + struct.pack("<I", root))
        out.write(struct.pack(f"<{len(edges)}I", *edges))
    print(f"{path}: {len(edges)} edges")


def write_frequencies(kept, path):
    """Sorted (word, score, is a name) entries, packed. All numbers are little-endian.

    "HYFREQ1" and a zero byte, the number of words and the number of letters as
    UInt32s, then each word as a three-byte number and its new letters, a byte
    each. Sorted words mostly repeat the start of the word before, so only the
    rest is stored:

    bits 0-4 letters shared with the word before, bits 5-9 new letters that
    follow, bit 10 the word is a name, bits 11-23 its score.
    """
    out = bytearray(b"HYFREQ1\0" + struct.pack("<II", len(kept), sum(len(word) for word, *_ in kept)))
    before = ""
    for word, score, name in kept:
        shared = 0
        while shared < min(len(before), len(word), 31) and before[shared] == word[shared]:
            shared += 1
        new = len(word) - shared
        if not (word and new < 32 and score < 8192):
            raise ValueError(f"{word} does not fit the format")
        out += (shared | new << 5 | bool(name) << 10 | score << 11).to_bytes(3, "little")
        out += bytes(ord(letter) - FIRST for letter in word[shared:])
        before = word
    with open(path, "wb") as file:
        file.write(out)


def main():
    western = "--western" in sys.argv
    aff, dic, wiki_path, subtitles_path, out_dir = [argument for argument in sys.argv[1:] if argument != "--western"]
    prefix = "western-" if western else ""
    # How often a word the dictionary lacks, or such a name, must occur to count
    # as a word. Western Armenian Wikipedia has a tenth of the text to count in.
    common, common_name = (8, 4) if western else (60, 15)
    forms = {form for form, _ in expand(aff, dic, western)}
    write_dawg(sorted(forms), os.path.join(out_dir, prefix + "forms.dawg"))

    counts = {}
    for line in open(wiki_path, encoding="utf-8"):
        word, lower, upper = line.rstrip("\n").split("\t")
        counts[word] = (int(lower), int(upper))

    def is_reformed(word):
        """True if the dictionary has the word's classical spelling and the text
        uses that one more. The keyboard should fix such a word, not offer it."""
        return word not in forms and any(
            guess in forms and sum(counts.get(guess, ())) > sum(counts[word]) for guess in classical_guesses(word)
        )

    wiki, names = {}, set()
    for word, (lower, upper) in counts.items():
        if western and is_reformed(word):
            continue
        wiki[word] = lower + upper
        if upper > 4 * lower:
            names.add(word)
    subtitles = {}
    for line in open(subtitles_path, encoding="utf-8"):
        word, _, count = line.strip().rpartition(" ")
        word = word.lower().translate(str.maketrans("", "", "՛՜՞"))
        word = word.replace("և", "եւ") if western else word.replace("եւ", "և")
        if ARMENIAN.fullmatch(word):
            word = "և" if word == "եվ" and not western else word
            subtitles[word] = subtitles.get(word, 0) + int(count)

    # Wikipedia is formal and subtitles are spoken, but the subtitle sample is
    # tiny, so it only nudges the score and can't promote rare words far.
    wiki_total, subtitle_total = sum(wiki.values()), sum(subtitles.values())
    kept = []
    for word in wiki.keys() | subtitles.keys():
        seen_wiki, seen_subtitles = wiki.get(word, 0), subtitles.get(word, 0)
        # Unknown words must be common to count as words and not typos.
        if word not in forms and seen_wiki < common and not (seen_wiki >= common_name and word in names):
            continue
        if len(word) == 1 and word not in "աեէըիոօև":
            continue
        wiki_rate = seen_wiki / wiki_total * 1e6
        subtitle_rate = seen_subtitles / subtitle_total * 1e6
        per_million = wiki_rate + min(0.2 * subtitle_rate, 50 + 5 * wiki_rate)
        score = round(100 * math.log10(1 + 100 * per_million))
        if score > 0:
            kept.append((word, score, word in names))
    kept.sort()
    write_frequencies(kept, os.path.join(out_dir, prefix + "frequencies.bin"))
    listed = {word for word, *_ in kept}
    seen = sorted(word for word in wiki if word not in forms and word not in listed and len(word) > 2)
    write_dawg(seen, os.path.join(out_dir, prefix + "seen.dawg"))
    print(f"{prefix}seen.dawg: {len(seen)} words")
    print(f"{prefix}frequencies.bin: {len(kept)} words, {sum(n for *_, n in kept)} names")


if __name__ == "__main__":
    main()
