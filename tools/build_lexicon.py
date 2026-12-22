#!/usr/bin/env python3
"""Build the word files that the keyboard ships.

    python3 tools/build_lexicon.py AFF DIC WIKI_COUNTS SUBTITLE_COUNTS OUT_DIR

forms.dawg       every form the spelling dictionary accepts (yes/no lookups)
frequencies.txt  common words and how often they occur (ranking and completion)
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


def main():
    aff, dic, wiki_path, subtitles_path, out_dir = sys.argv[1:]
    forms = {form for form, _ in expand(aff, dic)}
    write_dawg(sorted(forms), os.path.join(out_dir, "forms.dawg"))

    wiki, names = {}, set()
    for line in open(wiki_path, encoding="utf-8"):
        word, lower, upper = line.rstrip("\n").split("\t")
        lower, upper = int(lower), int(upper)
        wiki[word] = lower + upper
        if upper > 4 * lower:
            names.add(word)
    subtitles = {}
    for line in open(subtitles_path, encoding="utf-8"):
        word, _, count = line.strip().rpartition(" ")
        word = word.lower().translate(str.maketrans("", "", "՛՜՞")).replace("եւ", "և")
        if ARMENIAN.fullmatch(word):
            word = "և" if word == "եվ" else word
            subtitles[word] = subtitles.get(word, 0) + int(count)

    # Wikipedia is formal and subtitles are spoken, but the subtitle sample is
    # tiny, so it only nudges the score and can't promote rare words far.
    wiki_total, subtitle_total = sum(wiki.values()), sum(subtitles.values())
    kept = []
    for word in wiki.keys() | subtitles.keys():
        seen_wiki, seen_subtitles = wiki.get(word, 0), subtitles.get(word, 0)
        # Unknown words must be common to count as words and not typos.
        if word not in forms and seen_wiki < 60 and not (seen_wiki >= 15 and word in names):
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
    with open(os.path.join(out_dir, "frequencies.txt"), "w", encoding="utf-8") as out:
        for word, score, name in kept:
            out.write(f"{word[0].upper() + word[1:] if name else word}\t{score}\n")
    listed = {word for word, *_ in kept}
    seen = sorted(word for word in wiki if word not in forms and word not in listed and len(word) > 2)
    write_dawg(seen, os.path.join(out_dir, "seen.dawg"))
    print(f"seen.dawg: {len(seen)} words")
    print(f"frequencies.txt: {len(kept)} words, {sum(n for *_, n in kept)} names")


main()
