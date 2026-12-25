<p align="center"><img src="store/graphics/feature-en.png" alt="Tunaa: guitar, bass and ukulele. No ads."></p>

<p align="center">
  <b><a href="https://github.com/SnowTimSwiss/Tunaa/releases/latest">Download for Android</a></b>
  &nbsp;·&nbsp; <a href="README.de.md">Deutsch</a>
  &nbsp;·&nbsp; <a href="mailto:tunaa@timserver.uk">Feedback</a>
</p>

Open the app, pluck a string, done. Tunaa is a tuner that tunes, and nothing else.

<p align="center">
  <img src="store/screenshots/en-1-flat.png" width="19%" alt="-13">
  <img src="store/screenshots/en-2-tuned.png" width="19%" alt="0">
  <img src="store/screenshots/en-3-smart.png" width="19%" alt="Smart">
  <img src="store/screenshots/en-4-ukulele.png" width="19%" alt="Ukulele">
  <img src="store/screenshots/en-6-dark.png" width="19%" alt="Dark">
</p>

## What it does

- **Shows how far off you are.** The fish swims to where your note is, the number above it counts the cents, and its wake shows which way the pitch is moving. In tune, the whole screen turns green.
- **Smart switch.** Put down the guitar, pick up the bass and play. Tunaa hears the difference and switches by itself.
- **Only your instruments.** Hide the ones you do not play.
- **Tunings.** Drop D, DADGAD, open tunings and more. 7-string guitar, 5- and 6-string bass, baritone ukulele.
- **By ear, too.** Tap a string to tune only that one or to hear its note.
- **Your way.** Concert pitch from 415 to 466 Hz, note names as A B C, A H C or La Si Do, light and dark. In English, German, French, Italian and Spanish.

## What it does not do

No ads, no account, no tracking. On Android the app does not even have permission to use the internet. The sound is analysed on your phone and never saved. [Privacy](docs/privacy.html)

## Build it yourself

Tunaa is written in [Flutter](https://flutter.dev) and uses no third-party packages.

```bash
flutter run
```

```bash
flutter test
```

| File | Job |
| --- | --- |
| `lib/core/pitch.dart` | Pitch: normalised autocorrelation, refined over several periods |
| `lib/core/smart.dart` | Which instrument fits the notes heard so far? |
| `lib/core/tuner.dart` | The state of the app |
| `lib/ui/` | The interface, drawn from scratch |
| `MainActivity.kt`, `TunaaNative.swift` | Microphone, reference tone, settings |

The code also builds for iPhone, but it is not in the App Store yet. How releases are made: [docs/release.md](docs/release.md) (German).

## Licence

Copyright (C) 2026 SnowTimSwiss. [GNU AGPLv3](LICENSE), version 3 only. The fonts in `assets/fonts/` are under the SIL Open Font License.
