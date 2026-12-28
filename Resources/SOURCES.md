# Where the word data comes from

## Eastern Armenian

| File | Source | License |
|---|---|---|
| `forms.dawg` | Every word form generated from the [Eastern Armenian Hunspell dictionary](https://github.com/wooorm/dictionaries/tree/main/dictionaries/hy) by araktransfer | [MPL 1.1](https://www.mozilla.org/MPL/1.1/) (one of its three licenses) |
| `frequencies.bin`, `seen.dawg` | Word counts from [Armenian Wikipedia](https://dumps.wikimedia.org/hywiki/) (first 160 MB of the December 2026 dump) and [FrequencyWords](https://github.com/hermitdave/FrequencyWords) (OpenSubtitles 2018) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| `connections.bin` | Which words follow which in all of [Armenian Wikipedia](https://dumps.wikimedia.org/hywiki/) (December 2026 dump) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| `informal.txt` | Written by hand for this project | Same as the code |

## Western Armenian

Written in the classical spelling, where եւ is two letters.

| File | Source | License |
|---|---|---|
| `western-forms.dawg` | Every word form generated from the [Western Armenian Hunspell dictionary](https://github.com/wooorm/dictionaries/tree/main/dictionaries/hyw) by araktransfer | [MPL 1.1](https://www.mozilla.org/MPL/1.1/) (one of its three licenses) |
| `western-frequencies.bin`, `western-seen.dawg` | Word counts from all of [Western Armenian Wikipedia](https://dumps.wikimedia.org/hywwiki/) (December 2026 dump) and from the [Western Armenian ArmTDP treebank](https://github.com/UniversalDependencies/UD_Western_Armenian-ArmTDP) of Universal Dependencies | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| `western-connections.bin` | Which words follow which in all of [Western Armenian Wikipedia](https://dumps.wikimedia.org/hywwiki/) (December 2026 dump) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |

## Licenses

Apart from `informal.txt`, none of these files is an original: the scripts in
`tools/` generated them from the sources named, by counting, filtering and
repacking words. Each generated file is available under the same license as its
source.

- The two dictionaries are in the project unchanged, in `third-party/hunspell-hy`
  and `third-party/hunspell-hyw`, each with the full text of the MPL 1.1. Those
  files are the source of `forms.dawg` and `western-forms.dawg`.
- Wikipedia's text is by its contributors.
- The subtitle counts are from [OpenSubtitles](https://www.opensubtitles.org),
  collected by [OPUS](https://opus.nlpl.eu/OpenSubtitles2018.php) and counted by
  FrequencyWords.
- The treebank is by the ArmTDP team led by Marat M. Yavrumyan at Yerevan State
  University, named in its repository. Its blogs, fiction, news and speech supply the everyday words
  that an encyclopedia has little use for.

## Rebuilding

Rebuild the generated files with `tools/count_words.py` and `tools/build_lexicon.py`,
then `tools/collect_sentences.py` and `swift run -c release BuildConnections`.
`connections.bin` refers to words by their place in `frequencies.bin`, so always rebuild it
after that file changes. Each
script explains its arguments at the top.

For Western Armenian, pass `--western` to the three scripts, count the treebank
with `tools/count_treebank.py` in place of the subtitles, and give
`BuildConnections` the name of the word list as its last argument:

```bash
swift run -c release BuildConnections sentences.bin western-connections.bin 3 4 western-frequencies.bin
```
