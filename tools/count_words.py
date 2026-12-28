#!/usr/bin/env python3
"""Count Armenian words in a Wikipedia dump read from stdin (.xml.bz2).

    curl -s DUMP_URL | python3 tools/count_words.py counts.tsv heldout.txt [--western]

Writes "word<TAB>lowercase count<TAB>capitalised count". Capitals at the start
of a sentence are ignored, so names can be told apart from ordinary words.
Every 25th article is left out of the counts and saved for accuracy tests.

--western is for Western Armenian Wikipedia (hywwiki), which is written in the
classical spelling: եւ stays two letters, and the few articles in the reformed
spelling are skipped.
"""
import bz2
import re
import sys
from collections import Counter

MARKS = str.maketrans("", "", "՛՜՞")
WORD = re.compile(r"[Ա-Ֆա-և]+")
SENTENCE = re.compile(r"[։:.!?\n«(]+")
CLEANUP = [
    (re.compile(r"&lt;!--.*?--&gt;", re.S), " "),
    (re.compile(r"&lt;ref.*?(?:/&gt;|&lt;/ref&gt;)", re.S), " "),
    (re.compile(r"&lt;.*?&gt;", re.S), " "),
    (re.compile(r"\{\|.*?\|\}", re.S), " "),
    (re.compile(r"https?://\S+"), " "),
    (re.compile(r"\[\[[^\[\]|]*:[^\[\]]*\]\]"), " "),
    (re.compile(r"\[\[(?:[^\[\]|]*\|)?([^\[\]|]*)\]\]"), r"\1"),
    (re.compile(r"&\w+;"), " "),
    (re.compile(r"'{2,}"), ""),
]
TEMPLATE = re.compile(r"\{\{[^{}]*\}\}", re.S)
# The reformed spelling writes ություն and ավ where the classical has ութիւն and աւ.
REFORMED = re.compile(r"ությ|ավ")
CLASSICAL = re.compile(r"ութի|աւ")


def spell(text, western=False):
    """Drops the marks written inside words and keeps one spelling of եւ: the
    letter և in the reformed spelling, two letters in the classical one."""
    text = text.translate(MARKS)
    return text.replace("և", "եւ") if western else text.replace("եւ", "և")


def is_reformed(text):
    return len(REFORMED.findall(text)) > len(CLASSICAL.findall(text))


def clean(text):
    for _ in range(4):
        text, n = TEMPLATE.subn(" ", text)
        if not n:
            break
    for pattern, replacement in CLEANUP:
        text = pattern.sub(replacement, text)
    return "\n".join(l for l in text.split("\n") if l and l[0] not in "|{}!*#=:;")


def blocks(stream):
    """Decompress, stopping quietly if the dump was cut short."""
    decoder = bz2.BZ2Decompressor()
    while chunk := stream.read(1 << 20):
        while chunk:
            yield decoder.decompress(chunk)
            chunk = b""
            if decoder.eof:
                chunk = decoder.unused_data
                decoder = bz2.BZ2Decompressor()


def articles(stream):
    buffer = b""
    for data in blocks(stream):
        buffer += data
        *pages, buffer = buffer.split(b"</page>")
        for page in pages:
            if b"<ns>0</ns>" not in page or b"<redirect" in page:
                continue
            start = page.find(b"<text")
            if start >= 0:
                body = page[page.find(b">", start) + 1 : page.rfind(b"</text>")]
                yield body.decode("utf-8", "ignore")


def main():
    western = "--western" in sys.argv
    counts_path, heldout_path = [argument for argument in sys.argv[1:] if argument != "--western"]
    lower, upper = Counter(), Counter()
    with open(heldout_path, "w", encoding="utf-8") as heldout:
        for number, raw in enumerate(articles(sys.stdin.buffer)):
            text = spell(clean(raw), western)
            if western and is_reformed(text):
                continue
            if number % 25 == 0:
                heldout.write(text + "\n")
                continue
            for sentence in SENTENCE.split(text):
                for position, word in enumerate(WORD.findall(sentence)):
                    if word == word.lower():
                        lower[word] += 1
                    elif position and word[1:] == word[1:].lower():
                        upper[word.lower()] += 1
    with open(counts_path, "w", encoding="utf-8") as out:
        for word in sorted(lower.keys() | upper.keys()):
            if lower[word] + upper[word] >= 3:
                out.write(f"{word}\t{lower[word]}\t{upper[word]}\n")
    print(f"{number + 1} articles, {sum(lower.values()) + sum(upper.values())} words", file=sys.stderr)


if __name__ == "__main__":
    main()
