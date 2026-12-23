# Eastern Armenian Hunspell dictionary

The spelling dictionary that `Resources/forms.dawg` is generated from. It is kept
here unchanged, so the source of that file stays available with the project.

| | |
|---|---|
| Files | `index.aff`, `index.dic` |
| From | [wooorm/dictionaries](https://github.com/wooorm/dictionaries/tree/main/dictionaries/hy), commit `836d7c2` of 3 November 2023, which packages the dictionary by araktransfer |
| License | GPL 2.0, LGPL 2.1 or MPL 1.1, whichever you choose: see `license` |

This project uses the dictionary under the Mozilla Public License 1.1. Its full
text is in `MPL-1.1.txt`.

`Resources/forms.dawg` holds every word form these two files allow, packed so the
keyboard can look words up quickly. It is available under the same license, and
these two files are its source. To generate it again, pass them as the first two
arguments of `tools/build_lexicon.py`; the result is the same file, byte for byte.
