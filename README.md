# ԱԲԳ: Armenian Keyboard for Mac, iPhone and iPad

An open source Armenian keyboard with suggestions and autocorrect, for macOS and
for iPhone and iPad. Every letter has its own key, as in the Armenian phonetic
layout of Windows and Linux, and it writes Eastern or Western Armenian. The two
keyboards share one dictionary and one set of typing rules, and neither connects
to the internet.

| | |
|---|---|
| **Mac** | [Install the download](#install-on-a-mac) from the latest release. Needs macOS 13 or later. |
| **iPhone and iPad** | [The app](#iphone-and-ipad) is not on the App Store yet; until then it runs from Xcode. Needs iOS 16 or later. |

![The Mac keyboard's layout](docs/layout.png)

## Install on a Mac

Needs macOS 13 or later, on Apple or Intel Macs.

1. Download the zip from the
   [latest release](https://github.com/NareSakhoyan/armenian-keyboard/releases/latest)
   and open it.
2. Open **Armenian Keyboard** and click **Install**. It installs for your account
   only and asks for no password.
3. Pick **ԱԲԳ** from the keyboard menu in the menu bar.

![The window after installing](docs/setup.png)

Test builds are not signed by Apple yet, so macOS blocks them the first time. Open
the app, then go to System Settings > Privacy & Security and click **Open Anyway**.
On macOS 13 and 14, right-click the app and choose **Open**.

To update, download the new version and click **Update**. To remove the keyboard,
open the downloaded app again and click **Remove**.

## Privacy

- The keyboard never connects to the internet. It has no accounts, no analytics
  and no update checks.
- It learns phrases you type more than once, to suggest them later. They are saved
  as plain text on your Mac, in `~/Library/Application Support/Armenian Keyboard`,
  readable only by your account.
- **Learn Phrases I Use** in the keyboard menu turns learning off, and
  **Forget Learned Phrases…** erases what was learned.
- Removing the keyboard leaves that folder in place. Delete it to remove your
  words and phrases too.
- The iPhone keyboard keeps what it learns inside the keyboard on the device and
  does not ask for Full Access. [docs/PRIVACY.md](docs/PRIVACY.md) is the privacy
  policy for both.

## Typing on a Mac

| To type | Press |
|---|---|
| Digits | Option + number key |
| `! @ # $ % ^ & * ( )` | Option + Shift + number key |
| Many digits in a row | Double-tap Option to turn digit lock on or off |
| ։ | Shift + `;` |
| ՞ | Shift + `/` |
| ՜ | Shift + `` ` `` |
| « » | Shift + `,` and Shift + `.` |
| ֏ | Shift + 7 |
| ԵՎ | Caps Lock + 7 |
| `[ ] \ ; ' , . / =` and `` ` `` | Option + that key |

The letters are where Windows Armenian Phonetic has them; « » and ֏ follow the
Linux layout. ր is far more common than ռ, so if you would rather have it on R,
pick **ր on the R Key, ռ on 8** from the ԱԲԳ menu.

## Suggestions and corrections

These are the Mac's keys. On the [iPhone and iPad](#iphone-and-ipad) the same
suggestions show in a bar above the keys.

- The rest of the word appears in grey after the cursor. **Tab** takes it.
- Suggestions take the previous two words into account: մեծ նշ… offers նշանակություն.
- The plain word comes before its longer forms: այսօ… offers այսօր, then այսօրվա.
- The keyboard learns phrases you type more than once. See [Privacy](#privacy).
- **↓** opens a list with other choices. **↓** and **↑** move, and **Return** takes one.
- The list opens by itself for corrections, in the middle of a line, and in apps
  that don't report where the cursor is.
- **Space** or punctuation fixes a misspelled word when the keyboard is confident.
  The fix is marked `space` in the list before it happens.
  It can undo several slips in one long word, and splits joined words like գնումեմ.
- Everyday slang and loanwords are left alone. Add more to
  [Resources/informal.txt](Resources/informal.txt).
- **Delete** right after a fix brings back what you typed. The word is remembered
  and not corrected again.
- **Esc** hides suggestions for the current word.
- **Return** never changes a word, so chat messages are sent as you see them.

The keyboard menu turns suggestions off for one app, turns off corrections or the
grey text, shows the layout, and opens your personal dictionary. Suggestions start off in terminals.

### Western Armenian

Pick **Western Armenian (Classical Spelling)** from the keyboard menu. The keys
stay where they are, and the words change:

- Suggestions and corrections use Western Armenian words in the classical
  spelling: աւելի, հայերէն, գոյութիւն.
- The և key types եւ, the two letters the classical spelling writes.
- A word typed in the reformed spelling is put right: ավելի becomes աւելի, and
  մեջ becomes մէջ.
- The keyboard allows for the letters Western Armenian sounds alike, such as
  բ and փ or դ and թ, so փարեւ becomes բարեւ.
- What it learns from your typing is kept apart from what it learned in
  Eastern Armenian.

The Western word list comes mostly from Western Armenian Wikipedia, which is far
smaller than the Eastern one, so it knows fewer everyday words. There is no list
of Western slang yet, and the keys are not rearranged for Western pronunciation.

Corrections need the app to share the text next to the caret. In apps that don't,
typing and completion still work.

## Build from source

Needs the Xcode Command Line Tools.

```bash
scripts/install.sh
```

Run `scripts/uninstall.sh` to remove it.

Keyboard settings shows no layout picture for ԱԲԳ: macOS draws one only for
plain layouts and for a fixed list of Apple's own smart keyboards. Pick
**Show Keyboard Layout** from the ԱԲԳ menu to see the keys.

macOS switches smart keyboards off in password fields, so ԱԲԳ can't type there.

## iPhone and iPad

The `ios` folder holds an app for iPhone and iPad with the same keyboard. It uses
the word data and typing rules of the Mac keyboard, shows suggestions in a bar
above the keys, and does not ask for Full Access.

- Hold a vowel for ՞ ՜ ՛ after it, or a sign such as `,` `-` `«` for its
  relatives. Slide to one and let go.
- Hold `։` for the other signs of a sentence: ՝ ․ ՞ ՜ ՛ nearest the finger, and
  `.` `?` `!` `…` `:` above them. Letting go at once types ՝.
- Slide a finger over the letters of a word without lifting it, and the word is
  written with a space after it. The bar offers what else the line could mean,
  and Delete right after takes the whole word back.
- Hold a key of the top row for its digit, 1 to 0. The digit is in the key's corner.
- Hold the space bar, or slide along it, to move the caret.
- Slide left from Delete to take out a word for each key the finger passes.
- Two quick spaces after a word type «։».
- The ⚙ button beside the suggestions opens the settings: Eastern or
  [Western Armenian](#western-armenian), the phonetic or the
  typewriter layout, autocorrect, the double space, sliding and key sounds, and a
  button that forgets the words learned from your typing. They are kept inside
  the keyboard, so they need no Full Access either.

It is not on the App Store yet. To try it, open `ios/ArmenianKeyboard.xcodeproj`
in Xcode 16 or later, pick an iPhone simulator and run. Then add the keyboard in
Settings > General > Keyboard > Keyboards > Add New Keyboard.

[docs/APP-STORE.md](docs/APP-STORE.md) has the steps and the store text for
publishing it, and [docs/PRIVACY.md](docs/PRIVACY.md) is the privacy policy for
both keyboards.

## Develop

- `Sources/KeyboardCore`: layout, dictionary and typing rules, with no user interface
- `Sources/InputMethod`: the InputMethodKit layer, popup and menu
- `ios`: the iPhone and iPad app and its keyboard extension
- `Sources/AccuracyCheck`: measures autocorrect on a text file
- `tools`: builds the word data. See [Resources/SOURCES.md](Resources/SOURCES.md).
- `scripts/test.sh`: runs the tests
- `DOC_PICTURES=docs scripts/test.sh --filter DocPictures`: redraws the layout
  and setup-window pictures above from the app's own views
- `scripts/package.sh`: makes the download. See [docs/RELEASING.md](docs/RELEASING.md).

## License and credits

The code is under the [MIT License](LICENSE).

The word data has its own licenses: the spelling dictionaries are the Eastern and
Western Armenian Hunspell dictionaries (MPL 1.1), and word frequencies and
connections come from Armenian and Western Armenian Wikipedia, FrequencyWords and
the Western Armenian ArmTDP treebank (CC BY-SA 4.0). Details are in
[Resources/SOURCES.md](Resources/SOURCES.md).
