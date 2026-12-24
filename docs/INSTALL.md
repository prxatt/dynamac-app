# Install and uninstall

## Install

Download the DMG from [dynamac.app](https://dynamac.app), open it and drag **Dynamac** to Applications. To build it yourself, see the [README](../README.md#build-from-source).

Keep one copy, in `/Applications`. macOS grants permissions to each copy separately.

## Permissions

Each is requested only when you turn on the feature that needs it, in **System Settings → Privacy & Security**: Accessibility (volume and brightness HUDs, agent window titles), Calendars and Reminders, Camera (mirror), Location (weather) and Automation (Apple Music and Spotify).

## Where data lives

| What | Where |
|------|-------|
| Settings, to-dos, Shelf | `~/Library/Containers/com.dynamac.app/` |

## Uninstall

Quit DynaMac, then:

```sh
rm -rf /Applications/Dynamac.app
rm -rf ~/Library/Containers/com.dynamac.app
rm -f ~/Library/Preferences/com.dynamac.app.plist
```
