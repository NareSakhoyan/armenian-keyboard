#!/usr/bin/env python3
"""Count the words of a Universal Dependencies treebank read from stdin.

    cat hyw_armtdp-ud-*.conllu | python3 tools/count_treebank.py everyday.txt

Writes "word count" lines, as the subtitle counts for Eastern Armenian are. The
Western Armenian treebank has blogs, fiction, news and speech: the everyday
words an encyclopedia has little use for.
"""
import sys
from collections import Counter

sys.dont_write_bytecode = True
from count_words import WORD, spell  # noqa: E402


def main():
    counts = Counter()
    for line in sys.stdin:
        if line.startswith("# text = "):
            counts.update(WORD.findall(spell(line[9:], western=True).lower()))
    with open(sys.argv[1], "w", encoding="utf-8") as out:
        for word, count in sorted(counts.items()):
            out.write(f"{word} {count}\n")
    print(f"{sum(counts.values())} words, {len(counts)} different", file=sys.stderr)


if __name__ == "__main__":
    main()
