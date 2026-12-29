# Muschel

Pixel Buds Pro 2 aus der macOS-Menüleiste steuern: Akku, Geräuschmodus, Equalizer. [English version](README.md)

> **Frühe Version, inoffiziell.** Nicht von Google gemacht, geprüft oder unterstützt. „Pixel Buds“ ist eine Marke von Google LLC und steht hier nur, damit klar ist, wofür die App gedacht ist. Getestet mit einem Paar Pixel Buds Pro 2 an einem MacBook Pro (M2) mit macOS 26.6.
>
> **Noch nicht ausprobiert:** einen Ohrhörer herausnehmen oder ins Case legen, während das Fenster offen ist, und den Mac zuklappen, während die Ohrhörer verbunden sind. Beides ist eingebaut, aber noch nicht mit echten Ohrhörern geprüft.

![Das Fenster in seinen Zuständen, mit Beispielwerten gezeichnet](Design/uebersicht-dunkel.png)

## Was es kann

- Akku beider Ohrhörer, und der des Case, solange ein Ohrhörer darin liegt
- Geräuschunterdrückung, Adaptiv, Transparenz, Aus
- Equalizer mit fünf Bändern: Punkte ziehen oder Voreinstellung wählen. Deine eigenen Werte bleiben unter „Meiner“ erhalten: die ersten gelesenen, die zu keiner Voreinstellung passen
- Unterhaltungserkennung und Multipoint
- Meldet anderen Apps auf dem Mac Akku und Modus und nimmt von ihnen den Modus an, siehe [docs/touch-bar.md](docs/touch-bar.md)

Firmware, Einrichtung und Diagnose fasst Muschel nie an. Geschrieben werden nur die genannten Einstellungen.

## Stromverbrauch

Muschel fragt nie in Abständen nach. macOS meldet, wenn sich die Ohrhörer verbinden; dann liest die App den Zustand einmal und schließt ihren Kanal. Sonst ist er nur offen, solange das Fenster offen ist, oder kurz, wenn eine andere App den Modus ändert oder frische Werte will, und jeweils acht Sekunden länger. Gemessen in Ruhe mit verbundenen Ohrhörern: 0,0 % CPU und kein Aufwachen in 45 Sekunden. Der Preis: Stellst du den Modus am Ohrhörer selbst um, siehst du das erst beim nächsten Öffnen.

## Installieren

Nötig sind macOS 26 und die Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/johannesjk/muschel.git
cd muschel
Scripts/build-app.sh
open build/Muschel.app
```

Kopple die Ohrhörer vorher in den Bluetooth-Einstellungen. macOS fragt dann einmal, ob Muschel Bluetooth verwenden darf. Ohne Zertifikat wird die App ad hoc unterschrieben, und macOS fragt nach jedem neuen Bau wieder; `MUSCHEL_IDENTITY="Name deines Zertifikats" Scripts/build-app.sh` verhindert das.

Zum Entfernen „Bei der Anmeldung starten“ ausschalten, beenden und den Ordner löschen. `defaults delete local.neobuds` entfernt die gespeicherten Equalizer-Werte. (`local.neobuds` ist die Kennung der App und stammt von ihrem ersten Namen.) Den Steuerkanal kann nur ein Programm gleichzeitig halten: Schließe andere Werkzeuge für die Ohrhörer.

## Datenschutz

Muschel baut keine Internetverbindung auf und schreibt kein Protokoll. Gespeichert werden nur deine Equalizer-Werte. Was es meldet, kann jede App auf deinem Mac mitlesen: Akku, Modus, ob die Ohrhörer verbunden sind und ob sie im Case liegen, also ungefähr auch, ob du sie trägst. Jede App kann auf diesem Weg auch den Geräuschmodus umstellen, aber nichts anderes. Muschel läuft nicht in der Sandbox von macOS.

## Entwicklung

`Scripts/test.sh` startet die Tests, keiner davon benutzt Bluetooth. `swift run Pictures` zeichnet die Bilder neu. `Scripts/build-probe.sh` baut einen kleinen Verbindungstest, der nur liest, solange man nichts anderes sagt.

| Modul | Aufgabe |
|---|---|
| `BudsKit` | Datenformat, Fernaufrufe, Kanal und wann er geöffnet wird |
| `BudsUI` | Fenster und Menüleistensymbol, ohne Bluetooth |
| `Muschel` | verbindet beides und spricht mit anderen Apps |

## Dank

Google dokumentiert das Protokoll der Ohrhörer nicht. Wie es funktioniert, stammt aus [hpctl / pbpctrl](https://github.com/qzed/hpctl) von Maximilian Luz (Apache-2.0 oder MIT) und aus den Notizen von [MagicBuds](https://github.com/artistro08/MagicBuds) von Devin Green (MIT) und [OpenControl](https://github.com/tedsluis/opencontrolpixelbudspro2) von tedsluis (AGPL-3.0-or-later). Für die Tücken von Bluetooth am Mac haben wir außerdem in [PixelBudsMacOS](https://github.com/KashaMalaga/PixelBudsMacOS), [pixel-buds-manager](https://github.com/heyaaakash/pixel-buds-manager), [buds](https://github.com/3kh0/buds), [SonyBar](https://github.com/SaadhJawwadh/SonyBar) und [pixelbuds-probe](https://github.com/zchalmers/pixelbuds-probe-public) geschaut. Muschel ist von Grund auf in Swift geschrieben und enthält keinen Code aus einem dieser Projekte.

[MIT-Lizenz](LICENSE)
