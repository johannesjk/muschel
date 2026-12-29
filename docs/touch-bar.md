# Muschel für andere Apps

Muschel hält als einzige App den Steuerkanal zu den Buds. Andere Apps (z. B. NeoBar) reden nur mit Muschel, nie direkt mit den Buds.
Der Weg sind lokale `DistributedNotificationCenter`-Meldungen. Der Text (JSON) steht im Feld `object`. Beide Seiten senden mit `deliverImmediately: true`. Die Namen stammen vom ersten Namen der App und bleiben so, damit Apps weiter funktionieren, die sie kennen.

## Zustand: `local.neobuds.state`

Kommt nur, wenn sich etwas ändert, oder als Antwort auf `hello`.

| Feld | Bedeutung |
|---|---|
| `phase` | `connected`, `connecting`, `away` (nicht verbunden), `notPaired`, `unreachable`, `bluetoothOff`, `bluetoothDenied` |
| `mode` | `off`, `transparency`, `adaptive`, `cancelling`; fehlt = kein Bud im Ohr, nicht verbunden oder noch nicht gelesen, dann Tasten dämpfen |
| `left`, `right`, `box` | `{"level":97,"charging":false}`; fehlt = unbekannt, nie als 0 % zeigen. `box` kommt nur, solange ein Bud im Case liegt |
| `leftInCase`, `rightInCase` | Bud liegt im Case |
| `live` | `true`: Kanal offen, Werte frisch. `false`: letzter bekannter Stand |

## Befehle: `local.neobuds.command`

| Text | Wirkung |
|---|---|
| `{"hello":true}` | Zustand sofort schicken, ohne Funk. Beim eigenen Start senden. Höchstens fünfmal pro Sekunde |
| `{"mode":"cancelling"}` | Geräuschmodus setzen. Der neue Zustand kommt sofort, bei Ablehnung danach wieder der alte. Höchstens dreimal pro Sekunde, von schnelleren Wechseln zählt der letzte. Wirkt nur, wenn `mode` gerade bekannt ist |
| `{"refresh":true}` | Kanal kurz öffnen und frisch lesen (rund eine halbe Sekunde), schließt nach 8 s. Höchstens alle 15 s und nur, wenn die Buds verbunden sind |
| `{"panel":true}` | Fenster unter dem Menüleistensymbol öffnen oder schließen. Höchstens zweimal pro Sekunde |

## Regeln

- Nicht in Abständen abfragen. `refresh` nur, wenn jemand die Taste antippt oder die Buds-Ansicht öffnet.
- Kommt auf `hello` binnen einer Sekunde nichts, läuft Muschel nicht: Taste ausblenden.
- Wird der Modus direkt am Bud geändert, steht das erst nach dem nächsten Auffrischen hier.
- Jede App auf dem Mac kann mitlesen, Befehle senden und auch einen falschen Zustand vortäuschen. Verlass dich beim Empfang nicht darauf, dass Felder da oder Werte sinnvoll sind. Umstellen lässt sich deshalb nur der Geräuschmodus.
