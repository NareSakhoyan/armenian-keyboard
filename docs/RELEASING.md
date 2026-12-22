# Releasing

## A test build for a few people

```bash
scripts/package.sh
```

This makes `build/Armenian-Keyboard-<version>.zip`. It is not signed by Apple, so
macOS blocks it the first time. Testers have to allow it once:

- macOS 15 or later: open the app, then go to System Settings > Privacy &
  Security, scroll down and click **Open Anyway**.
- macOS 13 and 14: right-click the app and choose **Open**.

## A public release

Needs a paid Apple Developer account and full Xcode. These steps have not been
run yet for this project.

1. Create a **Developer ID Application** certificate in the Apple Developer
   account and install it in the keychain.
2. Store a notarization login once:
   `xcrun notarytool store-credentials armkeyboard`
3. Raise `CFBundleShortVersionString` and `CFBundleVersion` in
   `Resources/Info.plist`.
4. Build and zip with the certificate:
   `SIGN_IDENTITY="Developer ID Application: NAME (TEAMID)" scripts/package.sh`
5. Send the zip to Apple and wait for the answer:
   `xcrun notarytool submit build/Armenian-Keyboard-<version>.zip --keychain-profile armkeyboard --wait`
6. Attach Apple's ticket to the app, then zip it again:
   `xcrun stapler staple "build/Armenian Keyboard.app"` and
   `ditto -c -k --norsrc --noextattr --noacl --keepParent "build/Armenian Keyboard.app" build/Armenian-Keyboard-<version>.zip`
7. Upload the zip to a GitHub release.

## Never change

The app ID, `io.github.armkeyboard.inputmethod.ArmenianKeyboard`. macOS files the
keyboard and its settings under it, so a change would make everyone add the
keyboard again.
