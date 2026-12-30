# Publishing the iPhone app

The app is in `ios/`. Its ID is `io.github.armkeyboard.ios` and the keyboard inside
it is `io.github.armkeyboard.ios.keyboard`. Never change either after the first
release: people who have the app would stop getting updates.

## Before the first upload

1. Publish this repository at `https://github.com/NareSakhoyan/armenian-keyboard`.
   The app links to the privacy policy there, and App Review opens that link. If
   the address is different, change `Links` in `ios/App/ArmenianKeyboardApp.swift`
   and the addresses below.
2. Try the keyboard on a real iPhone (step 4 of the next list does this through
   TestFlight). The simulator can't show how fast typing with two thumbs feels.

## On the Apple developer account

The account needs a paid Apple Developer Program membership. These steps are done
by the account's owner, signed in to Xcode on a Mac that has this folder.

1. In [App Store Connect](https://appstoreconnect.apple.com), choose **Apps**, then
   **+** and **New App**: platform iOS, the name below, primary language English,
   bundle ID `io.github.armkeyboard.ios`, SKU `abg-keyboard-ios`. If the bundle ID
   is not in the list yet, do step 2 first; Xcode registers it.
2. Open `ios/ArmenianKeyboard.xcodeproj` in Xcode. For both targets,
   **ArmenianKeyboard** and **Keyboard**, open **Signing & Capabilities** and pick
   the team.
3. Choose **Any iOS Device** as the destination, then **Product > Archive**. In the
   window that opens, choose **Distribute App**, **App Store Connect**, **Upload**.
4. In App Store Connect, open **TestFlight**, add yourselves as internal testers
   and install the build from the TestFlight app on a phone. Type with it in a few
   apps before going further.
5. Fill in the store page with the text and screenshots below, attach the build,
   and choose **Add for Review**.

The first release is version 1.0.0, build 1. If an upload is refused or replaced
before the release, raise `CURRENT_PROJECT_VERSION` alone: the store takes each
build number once. For a later version, raise `MARKETING_VERSION` and
`CURRENT_PROJECT_VERSION` in the project's build settings and repeat steps 3 to 5.

## Store page

| Field | Value |
|---|---|
| Name | ԱԲԳ – Armenian Keyboard |
| Subtitle | Autocorrect and suggestions |
| Category | Utilities |
| Price | Free |
| Age rating | 4+ (answer "none" to every question) |
| Privacy Policy URL | `https://github.com/NareSakhoyan/armenian-keyboard/blob/main/docs/PRIVACY.md` |
| Support URL | `https://github.com/NareSakhoyan/armenian-keyboard/issues` |
| Marketing URL | `https://github.com/NareSakhoyan/armenian-keyboard` |
| App Privacy | Data Not Collected |
| Keywords | `հայերեն,ստեղնաշար,հայկական,hayeren,armenia,autocorrect,phonetic,typing,abg` |
| Screenshots | iPhone: the six pictures in `docs/app-store/`, in their numbered order (1206 × 2622, the required iPhone size). iPad: the five in `docs/app-store/ipad/` (2064 × 2752, the required 13-inch size) |
| Copyright | `2026 armkeyboard and contributors`, as in `LICENSE` |
| Content Rights | Yes, it contains third-party content (the word lists), and you have the rights: their open licenses are credited in the app |
| App Review contact | The name, email and phone number (with `+` and the country code) of whoever answers Apple's questions |

The store shows the account owner's name as the seller.

The keyword field holds 100 bytes, and an Armenian letter takes two; the list above
is 98. It leaves out "armenian" and "keyboard" because the store already searches
the app's name.

The first submission also asks whether the account is a **trader** under the EU
Digital Services Act. The account's owner has to answer that; Apple's page on it
says a hobbyist with no plan to earn from the app may not be one.

### Description (English)

> ԱԲԳ is an Armenian keyboard for iPhone that fixes typos and suggests words as
> you type.
>
> • Every Armenian letter has its own key, in the phonetic order known from
> Windows and Linux.
> • Space fixes a misspelled word. Delete brings back what you typed.
> • Three suggestions above the keys finish the word for you, and learn the
> phrases you use.
> • Armenian punctuation is one tap away: ։ ՝ ՞ ՜ ՛ « »
> • Eastern or Western Armenian: the Western setting suggests and corrects in
> the classical spelling.
> • Works in every app, in light and dark mode.
>
> Private by design: the keyboard never uses the internet and does not ask for
> Full Access. What it learns stays on your phone.
>
> ԱԲԳ is free and open source. This app adds a keyboard to your iPhone; turn it on
> in Settings > General > Keyboard > Keyboards.

### Description (Armenian)

The store has no Armenian language to add, and people in Armenia see the English
page. Paste this under the English text in the same Description field; together
they are about 1,600 of the 4,000 characters allowed.

> ԱԲԳ-ն հայերեն ստեղնաշար է iPhone-ի համար, որն ուղղում է վրիպակները և գրելիս
> առաջարկում բառեր։
>
> • Յուրաքանչյուր տառ ունի իր ստեղնը՝ Windows-ից և Linux-ից ծանոթ հնչյունային
> դասավորությամբ։
> • Բացատը ուղղում է սխալ գրված բառը, իսկ ջնջելու ստեղնը վերադարձնում է ձեր գրածը։
> • Ստեղների վերևում երեք առաջարկ ավարտում են բառը և սովորում ձեր հաճախ գրած
> արտահայտությունները։
> • Հայերեն կետադրությունը մեկ հպումով՝ ։ ՝ ՞ ՜ ՛ « »
> • Արևելահայերեն կամ արևմտահայերեն. արևմտահայերենի առաջարկներն ու ուղղումները
> դասական ուղղագրությամբ են։
> • Աշխատում է բոլոր ծրագրերում՝ բաց և մուգ ռեժիմներում։
>
> Գաղտնիությունը՝ ի սկզբանե. ստեղնաշարը երբեք ինտերնետ չի օգտագործում և Full Access
> չի պահանջում։ Սովորածը մնում է ձեր հեռախոսում։
>
> ԱԲԳ-ն անվճար է և բաց կոդով։ Ծրագիրը ստեղնաշար է ավելացնում ձեր iPhone-ին.
> միացրեք այն Settings > General > Keyboard > Keyboards բաժնում։

### Notes for App Review

> This app adds a custom keyboard. To try it: open Settings > General > Keyboard >
> Keyboards > Add New Keyboard and choose "ԱԲԳ Keyboard". Then open the app, tap
> the text field at the top, hold the globe key and choose ԱԲԳ. No account or
> network connection is needed, and the keyboard does not request Full Access.

## Remaking the pictures

- Icon: `swift scripts/make-app-icon.swift ios/App/Assets.xcassets/AppIcon.appiconset`
  draws its three looks: on white, on black for a dark Home Screen, and in greys
  for a tinted one.
- Screenshots: run the app on the iPhone 17 simulator and on the iPad Pro 13-inch
  one, which have the required sizes, and save the screen with
  `xcrun simctl io booted screenshot`. `xcrun simctl status_bar booted override
  --time 9:41` tidies the status bar first. Convert to JPEG, because the store
  refuses pictures with transparency.

## What was checked, and what was not

Checked in the simulator: typing, autocorrect, suggestions, numbers, dark mode and
landscape on an iPhone 17. Also there: held keys (the `։` key opens two rows of
signs, the top row gives the digits), the space-bar caret, Delete slid left taking
a word, forgetting the learned words from the settings, the double
space, the settings and the typewriter layout, and writing a word by sliding over
its letters (the line behind the finger, the other guesses in the bar, Delete
taking the word back, the switch that turns it off). Western Armenian: choosing
it in the settings, the եւ key, a reformed spelling put right on Space, classical
suggestions, sliding over the եւ key, and going back to Eastern, on the phonetic
and the typewriter layout. On an iPad (A16): the larger keys,
the key that hides the keyboard, and both ways of holding the iPad. On an iPad Pro
13-inch: typing, autocorrect, suggestions, dark mode and Western Armenian with
the iPad upright, and the settings both ways. Upright, the settings make the
keyboard a little taller so that every row shows. The release
version builds and archives for real iPhones and iPads. The keyboard keeps its
settings in `UserDefaults`, an API Apple wants a reason for, so the app and the
keyboard each carry a privacy manifest (`PrivacyInfo.xcprivacy`) that gives reason
`CA92.1`: read and written only by the keyboard itself. If the settings ever move
to an App Group, the reason becomes `1C8F.1`. The keyboard used 41 MB of memory in the
simulator after a few typed words, against 45 MB before the word frequencies were
packed into `frequencies.bin`; iPhones close a keyboard that uses too much, and Apple doesn't publish
the limit. It holds the words of one dialect at a time: 30 MB with the Western
ones, and no more than before after switching back to Eastern.

Not checked: a real phone, the signed upload, and where the **Open Settings**
button lands on a real phone. In the simulator it opens the main Settings page, so
the app also names the long way round. Also not checked: the folding iPhone Duo, and sliding with a real finger. The simulator draws straight lines from key to key;
a thumb does not.
From April 2027 Apple asks for iPhone Duo screenshots from apps built with the
iOS 27.1 SDK or later, which this Xcode uses.
