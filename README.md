<p align="center">
  <img src="docs/assets/dynamac-app-icon-1024.png" width="128" height="128" alt="DynaMac icon">
</p>

<h1 align="center">DynaMac</h1>

<p align="center"><b>Your music, your day and your files, at the Mac notch.</b><br>
Free and open source, by Surface Tension.</p>

<p align="center">
  <a href="https://dynamac.app">dynamac.app</a> ·
  <a href="LICENSE">MIT licence</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

---

Hover the notch and it opens. Move away and it is gone.

| | |
|---|---|
| **Now Playing** | Artwork, controls, seek and lyrics for Apple Music, Spotify, YouTube Music (Pear Desktop) and the system Now Playing, on a Metal backdrop coloured by the album. |
| **Intent** | Today, calendar, reminders, a focus timer and the weather. |
| **Shelf** | Drop files, links or text onto the notch. Drag them out later, or send them with AirDrop. |
| **Agents** | See when Claude, Codex or Cursor is working, needs you, or is done. |
| **System** | Volume, brightness and keyboard backlight HUDs, battery notices and a camera mirror. |

Several of these are off until you turn them on in Settings.

## Requirements

macOS 14 or later.

## Privacy

No account and no analytics. Weather (Open-Meteo) and lyrics (LRCLIB) are opt-in and are the only features that send anything to a third-party service: a rounded location or city for weather, and track details for lyrics. Calendar, reminders, camera and Accessibility are used on your Mac and only after you allow them.

## Build from source

```sh
git clone https://github.com/prxatt/dynamac-app.git
cd dynamac-app
```

You need Xcode 26 with the Metal toolchain (`xcodebuild -downloadComponent MetalToolchain`).

```sh
xcodebuild -project Dynamac.xcodeproj -scheme Dynamac -configuration Release \
  -destination 'platform=macOS' -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO build
```

Or open `Dynamac.xcodeproj`, choose your own signing team and press Run. Run the tests with `swift test`. More in [docs/TESTING.md](docs/TESTING.md) and [docs/INSTALL.md](docs/INSTALL.md).

## Licence

The code is [MIT](LICENSE). The DynaMac and Surface Tension names, logos and welcome music are not; see [TRADEMARKS.md](TRADEMARKS.md). Third-party components are listed in [NOTICES.md](NOTICES.md). Please report security problems privately, as described in [SECURITY.md](SECURITY.md).
