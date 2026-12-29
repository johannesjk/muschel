# Muschel

*Muschel* is German for shell.

Control Pixel Buds Pro 2 from the macOS menu bar: battery, noise control, equalizer. [Deutsche Fassung](README.de.md)

> **Early version, unofficial.** Not made, endorsed or supported by Google. "Pixel Buds" is a trademark of Google LLC and is used here only to say what the app works with. Tested with one pair of Pixel Buds Pro 2 on a MacBook Pro (M2) with macOS 26.6. The interface is in German.
>
> **Not tried yet:** taking an earbud out or putting it into the case while the panel is open, and closing the lid of the Mac while the earbuds are connected. Both are built in, but nobody has checked them on real earbuds.

![The panel in its different states, drawn with sample values](Design/uebersicht-dunkel.png)

## What it does

- Battery of both earbuds, and of the case while an earbud is in it
- Noise cancelling, adaptive, transparency, off
- Five-band equalizer: drag the points or pick a preset. Your own values are kept under "Meiner": the first ones the app reads that match no preset
- Conversation detection and multipoint
- Tells other apps on your Mac about battery and mode and takes the mode from them, see [docs/touch-bar.md](docs/touch-bar.md) (German)

It never touches firmware, setup or diagnostics, and writes only the settings listed above.

## Power

There is no polling. macOS reports when the earbuds connect; Muschel then reads their state once and closes its channel. Otherwise the channel is open only while the panel is, or for a moment when another app changes the mode or asks for fresh values, and eight seconds longer. Measured at rest with the earbuds connected: 0.0 % CPU and no idle wake-ups in 45 seconds. The price: a mode you change on the earbud itself shows up the next time you open the panel.

## Install

You need macOS 26 and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/johannesjk/muschel.git
cd muschel
Scripts/build-app.sh
open build/Muschel.app
```

Pair the earbuds in the Bluetooth settings first. macOS then asks once whether Muschel may use Bluetooth. Without a certificate the app is signed ad hoc and macOS asks again after every new build; `MUSCHEL_IDENTITY="name of your certificate" Scripts/build-app.sh` avoids that.

To remove it, switch off "Bei der Anmeldung starten", quit it and delete the folder. `defaults delete local.neobuds` removes the stored equalizer values. (`local.neobuds` is the app's identifier, from its first name.) Only one program at a time can hold the control channel, so close other tools for the earbuds.

## Privacy

Muschel makes no internet connections and writes no logs. It stores one thing: your equalizer values. Any app on your Mac can read what it announces: battery, mode, whether the earbuds are connected and whether they are in the case, and so roughly whether you are wearing them. Any app can also change the noise mode this way, but nothing else. Muschel does not run in the macOS sandbox.

## Development

`Scripts/test.sh` runs the tests, none of which touches Bluetooth. `swift run Pictures` redraws the pictures. `Scripts/build-probe.sh` builds a small connection test that only reads unless told otherwise.

| Module | Job |
|---|---|
| `BudsKit` | wire format, remote calls, channel, and when to open it |
| `BudsUI` | panel and menu bar symbol, no Bluetooth |
| `Muschel` | puts both together, and talks to other apps |

## Thanks

The earbuds' protocol is not documented by Google. How it works was learned from [hpctl / pbpctrl](https://github.com/qzed/hpctl) by Maximilian Luz (Apache-2.0 or MIT) and from the notes of [MagicBuds](https://github.com/artistro08/MagicBuds) by Devin Green (MIT) and [OpenControl](https://github.com/tedsluis/opencontrolpixelbudspro2) by tedsluis (AGPL-3.0-or-later). For the pitfalls of Bluetooth on the Mac we also looked at [PixelBudsMacOS](https://github.com/KashaMalaga/PixelBudsMacOS), [pixel-buds-manager](https://github.com/heyaaakash/pixel-buds-manager), [buds](https://github.com/3kh0/buds), [SonyBar](https://github.com/SaadhJawwadh/SonyBar) and [pixelbuds-probe](https://github.com/zchalmers/pixelbuds-probe-public). Muschel is written from scratch in Swift and contains no code from any of them.

[MIT licence](LICENSE)
