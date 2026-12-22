# Where the word data comes from

| File | Source | License |
|---|---|---|
| `forms.dawg` | Every word form generated from the [Eastern Armenian Hunspell dictionary](https://github.com/wooorm/dictionaries/tree/main/dictionaries/hy) by araktransfer | MPL 1.1 (one of its three licenses) |
| `frequencies.txt`, `seen.dawg` | Word counts from [Armenian Wikipedia](https://dumps.wikimedia.org/hywiki/) (first 160 MB of the December 2026 dump) and [FrequencyWords](https://github.com/hermitdave/FrequencyWords) (OpenSubtitles 2018) | CC BY-SA 4.0 |
| `connections.bin` | Which words follow which in all of [Armenian Wikipedia](https://dumps.wikimedia.org/hywiki/) (December 2026 dump) | CC BY-SA 4.0 |
| `informal.txt` | Written by hand for this project | Same as the code |

Rebuild the generated files with `tools/count_words.py` and `tools/build_lexicon.py`,
then `tools/collect_sentences.py` and `swift run -c release BuildConnections`.
`connections.bin` refers to words by their line in `frequencies.txt`, so always rebuild it
after that file changes. Each
script explains its arguments at the top.
