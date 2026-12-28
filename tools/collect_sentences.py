#!/usr/bin/env python3
"""Turn a Wikipedia dump into word numbers, to learn which words go together.

    curl -s DUMP_URL | python3 tools/collect_sentences.py frequencies.txt sentences.bin heldout.txt [--western]

Writes little-endian UInt32s. A word is its line number in frequencies.txt,
counting from 0. With N words, N starts a sentence and N + 1 is any other word.
Repeated sentences are skipped, because thousands of articles share templates.
Every 25th article is left out and saved as text for accuracy tests.
"""
import itertools
import multiprocessing
import sys
from array import array

sys.dont_write_bytecode = True
from count_words import SENTENCE, WORD, articles, clean, is_reformed, spell  # noqa: E402

BATCH = 4000
numbers = {}
western = False


def load_words(path, is_western):
    global western
    western = is_western
    with open(path, encoding="utf-8") as file:
        for number, line in enumerate(file):
            numbers[line.split("\t")[0].lower()] = number


def read_article(raw):
    """The article's sentences as bytes, and how many words they have."""
    start, unknown = len(numbers), len(numbers) + 1
    sentences = []
    text = spell(clean(raw), western)
    if western and is_reformed(text):
        return sentences
    for sentence in SENTENCE.split(text.lower()):
        words = WORD.findall(sentence)
        if len(words) > 1:
            sentences.append(array("I", [start] + [numbers.get(w, unknown) for w in words]).tobytes())
    return sentences


def main():
    is_western = "--western" in sys.argv
    words_path, out_path, heldout_path = [argument for argument in sys.argv[1:] if argument != "--western"]
    load_words(words_path, is_western)
    seen, total, count = set(), 0, 0
    stream = articles(sys.stdin.buffer)
    with multiprocessing.Pool(initializer=load_words, initargs=(words_path, is_western)) as pool, \
            open(out_path, "wb") as out, open(heldout_path, "w", encoding="utf-8") as heldout:
        while batch := list(itertools.islice(stream, BATCH)):
            kept = []
            for raw in batch:
                if count % 25 == 0:
                    heldout.write(spell(clean(raw), is_western) + "\n")
                else:
                    kept.append(raw)
                count += 1
            for sentences in pool.imap(read_article, kept, chunksize=50):
                for sentence in sentences:
                    key = hash(sentence)
                    if key not in seen:
                        seen.add(key)
                        out.write(sentence)
                        total += len(sentence) // 4 - 1
            print(f"{count} articles, {total} words", file=sys.stderr, flush=True)


if __name__ == "__main__":
    main()
