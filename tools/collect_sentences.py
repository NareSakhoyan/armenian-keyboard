#!/usr/bin/env python3
"""Turn a Wikipedia dump into word numbers, to learn which words go together.

    curl -s DUMP_URL | python3 tools/collect_sentences.py frequencies.bin sentences.bin heldout.txt [--western]

Writes little-endian UInt32s. A word is its place in frequencies.bin,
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


def read_words(path):
    """The words of frequencies.bin in order. tools/build_lexicon.py describes the file."""
    with open(path, "rb") as file:
        data = file.read()
    if data[:8] != b"HYFREQ1\0":
        raise ValueError(f"{path} is not a frequencies.bin")
    words, word, position = [], "", 16
    for _ in range(int.from_bytes(data[8:12], "little")):
        header = int.from_bytes(data[position:position + 3], "little")
        shared, new = header & 31, header >> 5 & 31
        position += 3
        word = word[:shared] + "".join(chr(code + 0x0560) for code in data[position:position + new])
        position += new
        words.append(word)
    return words


def load_words(path, is_western):
    global western
    western = is_western
    for number, word in enumerate(read_words(path)):
        numbers[word] = number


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
