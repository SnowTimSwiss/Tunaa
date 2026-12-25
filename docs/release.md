# Tunaa veröffentlichen

## Neue Version

1. Version an zwei Stellen erhöhen. Die Zahl nach dem `+` folgt aus der Version: 1.2.3 wird 10203. Ein Test passt auf, dass alles zusammenpasst.
   - `pubspec.yaml`: `version: 1.2.3+10203`
   - `lib/ui/sheets.dart`: `appVersion = '1.2.3'`
2. Auf GitHub einen Release mit dem Tag `v1.2.3` veröffentlichen.
3. Nach ein paar Minuten hängen die Dateien am Release:

   | Datei | Wofür |
   | --- | --- |
   | `tunaa-1.2.3-play-store.zip` | Alles für Google Play: App (`.aab`), Texte, Grafiken, Screenshots |
   | `tunaa-1.2.3.apk` | Direkt aufs Handy installieren |
   | `tunaa-1.2.3-old-phones.apk` | Dasselbe für alte 32-Bit-Handys |

4. Play Console: neuen Release anlegen und die `.aab`-Datei aus dem ZIP hochladen.

## Einmalig: Schlüssel auf GitHub

Damit GitHub signieren kann, braucht das Repo unter *Settings → Secrets and variables → Actions* das Secret `ANDROID_SIGNING`. Es enthält `android/key.properties` und `android/upload-keystore.jks`, die absichtlich nicht im Repo liegen. Den Wert erzeugt:

```bash
tar cz -C android key.properties upload-keystore.jks | base64 | tr -d '\n'
```

Beide Dateien gut aufbewahren: Updates brauchen denselben Schlüssel. Selbst bauen geht mit `tool/release.sh`, das Ergebnis liegt in `build/release`.

## Einmalig: Google Play einrichten

| Aufgabe | Antwort |
| --- | --- |
| Datenschutzerklärung | https://github.com/SnowTimSwiss/Tunaa/blob/main/PRIVACY.md |
| Anmeldedaten | Alles ist ohne Zugangsdaten nutzbar |
| Anzeigen | Keine Werbung |
| Einstufung des Inhalts | Kategorie „Alle anderen App-Typen“, alle Fragen mit Nein |
| Zielgruppe | ab 13 (jünger zieht die Familienrichtlinien nach sich) |
| Datensicherheit | Es werden keine Daten erhoben oder geteilt |
| Behörden, Finanzen, Gesundheit | Nein, nichts davon |
| Kategorie | Musik & Audio |
| Kontakt | tunaa@timserver.uk |
| Store-Eintrag | `listing.md`, `feature-graphic.png`, `screenshots` und `screenshots-tablet` (für 7 und 10 Zoll) pro Sprache, dazu `icon.png` |

Neue private Entwicklerkonten müssen vor der Veröffentlichung einen geschlossenen Test mit mehreren Testern über mehrere Tage laufen lassen. Die aktuellen Zahlen zeigt die Play Console.

Die App-ID `app.tunaa` lässt sich nach dem ersten Upload nie mehr ändern.

## iPhone

Braucht einen Mac mit Xcode und ein Konto im Apple Developer Program.

1. `ios/Runner.xcworkspace` öffnen, unter *Signing & Capabilities* das eigene Team wählen.
2. Bauen und mit Xcode oder Transporter hochladen:

   ```bash
   flutter build ipa --release
   ```

3. App Store Connect: Texte aus `store/`, beim Datenschutz „Data Not Collected“.

## Bilder neu erzeugen

```bash
flutter test tool/brand_test.dart
```

```bash
flutter test tool/screenshots_test.dart
```

Icons und Grafiken landen direkt am richtigen Ort (braucht ImageMagick), Screenshots in `build/shots/`.
