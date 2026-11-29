# SaeIt

**An open-source voice keyboard for macOS.** Hold **Fn**, speak, and release. SaeIt puts your words at the cursor in a search, prompt, message, or document.

[**Visit the website and try the demo**](https://getsaeit.vercel.app/) · [Download the macOS preview](https://github.com/ishanaudichya/saeit/releases/tag/v0.4.0-beta.1) · [Build from source](#build-from-source)

[![saeit — On-device dictation for macOS](site/social-preview.jpg)](https://getsaeit.vercel.app/)

## What it does

- **Dictate in place.** Press and hold Fn in a text field. Press Esc to cancel the recording.
- **Use your own vocabulary.** Add preferred spellings or expand spoken shortcuts into phrases.
- **Review recent dictations.** History stays on your Mac and shows the original transcript alongside any cleaned text.
- **Choose how much to edit.** Direct dictation is the default. Optional smart formatting uses Apple Intelligence for filler removal, self-corrections, and punctuation.

Recognition runs on your Mac after macOS installs the speech model for your language. SaeIt requires no account or subscription.

## Install and try it

The current preview is **0.4.0 beta 1**. SaeIt requires **macOS 26 or later** on **Apple silicon**.

1. Download the [preview ZIP](https://github.com/ishanaudichya/saeit/releases/tag/v0.4.0-beta.1), unzip it, and move **SaeIt.app** to **Applications**. This preview is ad-hoc signed and comes without Apple notarization.
2. Open SaeIt and choose **Allow Microphone** in setup. When the speech model is ready, try a first dictation in the practice field.
3. For dictation in other apps, follow the setup path for your macOS version.

| macOS | Cross-app setup |
| --- | --- |
| 27.3 and later | In **Privacy & Security → System & App Protection Override**, add SaeIt and select **Choose Apps** for your destinations. Leave the full override off. Live cross-app verification with this permission model is pending. |
| Earlier versions | Enable SaeIt under **Privacy & Security → Accessibility**. Use **+** if the installed app is missing. |

If macOS intercepts Fn, set **Press 🌐 key to** to **Do Nothing** in **System Settings → Keyboard**.

## Build from source

Use **Xcode 26 or later** and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
git clone https://github.com/ishanaudichya/saeit.git
cd saeit
xcodegen generate
xcodebuild -project SaeIt.xcodeproj -scheme SaeIt -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/SaeIt.app
```

An ad-hoc-signed rebuild may need permission approval again. Open **Settings → Run setup again** to revisit the walkthrough.

## How it works

| Layer | Implementation |
| --- | --- |
| macOS UI | SwiftUI and Liquid Glass for onboarding, history, dictionary, and settings. AppKit hosts the menu bar agent and non-activating recording overlay. |
| Audio and recognition | `AVAudioEngine` streams microphone buffers to Apple’s on-device `SpeechAnalyzer`. |
| Text processing | Deterministic dictionary replacements and optional on-device cleanup through `FoundationModels`. |
| Insertion and storage | SaeIt targets the field that had focus when recording began. History and dictionary entries are stored locally. |

The native app lives in [`Sources/SaeIt/`](Sources/SaeIt/), with its XcodeGen configuration in [`project.yml`](project.yml). The [roadmap](docs/roadmap.md) covers the remaining release checks.

## Marketing site

The [site source](site/) is plain HTML, CSS, and JavaScript. Its interactive demo lets you try sample dictation in Chat, Email, and Prompt without a microphone.

```sh
python3 -m http.server 4173 --bind 127.0.0.1 --directory site
```

Open `http://127.0.0.1:4173` to preview it. Add `?still` to view the settled scroll scenes.

## Feedback

For a dictation issue, include your macOS version, SaeIt version, destination app, and the steps to reproduce it. Leave out any private transcripts. [Open an issue](https://github.com/ishanaudichya/saeit/issues/new)

## License

[MIT](LICENSE)
