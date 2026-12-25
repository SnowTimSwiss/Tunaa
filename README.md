# Tunaa

Der schnelle Tuner für Gitarre, Bass und Ukulele. Android und iPhone, ohne Werbung, ohne Konto, ohne Internet.

<img src="store/screenshots/de-1-flat.png" width="180"> <img src="store/screenshots/de-2-tuned.png" width="180"> <img src="store/screenshots/de-3-smart.png" width="180"> <img src="store/screenshots/de-6-dark.png" width="180">

## Bedienung

- **Saite spielen.** Der Fisch zeigt, wo dein Ton liegt. Er zieht eine Spur hinter sich her, und die Zahl über ihm sagt, wie viele Cent fehlen. Schwimmt er in die Mitte, wird alles grün.
- **Smart** erkennt am Ton, welches Instrument du spielst, und wechselt mit. Lag es falsch, tippst du auf „Zurück“, dann hält es sich raus.
- **Saite antippen**, um nur sie zu stimmen oder ihren Ton zu hören.

## Aufbau

| Datei | Aufgabe |
| --- | --- |
| `lib/core/pitch.dart` | Tonhöhe: normalisierte Autokorrelation, dann Feinmessung über mehrere Perioden |
| `lib/core/smart.dart` | Welches Instrument passt zu den gehörten Tönen? |
| `lib/core/tuner.dart` | Zustand der App |
| `lib/ui/` | Oberfläche, komplett selbst gezeichnet |
| `android/…/MainActivity.kt`, `ios/Runner/TunaaNative.swift` | Mikrofon, Referenzton, Einstellungen |

Es gibt bewusst keine Fremd-Pakete.

## Entwickeln

```bash
flutter run
```

```bash
flutter test
```

Veröffentlichen: siehe [docs/release.md](docs/release.md).

## Lizenz

Copyright (C) 2026 SnowTimSwiss. [GNU AGPLv3](LICENSE) (nur Version 3).

Die Schriften in `assets/fonts/` stehen unter der SIL Open Font License, die Texte liegen daneben.
