# Tunaa veröffentlichen

## Google Play

1. **Upload-Schlüssel.** `android/key.properties` und die `.jks`-Datei liegen absichtlich nicht im Repo (`.gitignore`). Ohne sie signiert der Build mit dem Debug-Schlüssel, den Google Play ablehnt. `key.properties`:

   ```properties
   storeFile=upload-keystore.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

   `storeFile` ist relativ zu `android/`. Neuen Schlüssel erzeugen:

   ```bash
   keytool -genkeypair -v -keystore android/upload-keystore.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000
   ```

2. **Version** in `pubspec.yaml` erhöhen (die Zahl nach `+` muss bei jedem Upload steigen), dazu `appVersion` in `lib/ui/sheets.dart`.

3. **Bauen.** Ergebnis: `build/app/outputs/bundle/release/app-release.aab`

   ```bash
   flutter build appbundle --release
   ```

4. **Play Console.** App anlegen, dann ausfüllen:

   | Feld | Antwort |
   | --- | --- |
   | Texte | `store/de/listing.md`, `store/en/listing.md` |
   | Grafiken | `store/graphics/`, `store/screenshots/` |
   | Kategorie | Musik & Audio |
   | Werbung | Nein |
   | Datensicherheit | Es werden keine Daten erhoben oder geteilt |
   | Datenschutzerklärung | öffentliche URL von `docs/privacy.html` (vorher Kontakt eintragen) |
   | Zielgruppe | ab 13 (jünger zieht die Familienrichtlinien nach sich) |

5. **Geschlossener Test.** Neue private Entwicklerkonten müssen vor der Veröffentlichung einen geschlossenen Test mit mehreren Testern über mehrere Tage laufen lassen. Die aktuellen Zahlen zeigt die Play Console.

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
