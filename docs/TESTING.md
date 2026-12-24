# Test and run DynaMac

The app project is `Dynamac.xcodeproj`, scheme **Dynamac**. The root `Package.swift` is a small regression harness, not the application. Building a downloaded library does not build or launch DynaMac.

## Automated checks

```sh
swift test
cd tools/dynamac-status-mcp
npm ci --ignore-scripts
npm test
```

Swift tests cover the existing timer plus the status decoder, lifecycle expiry, independent session payloads, unknown usage, and explicit attention states. Node tests exercise real independent MCP server processes against temporary test documents, concurrent updates, atomic reads, scoped/all clears, corrupt document protection and abandoned-lock recovery. These checks do not grant macOS permissions or certify the UI.

Status reports expire after 120 seconds without an update. Refresh while work is active, or let the UI honestly mark the last report stale. `state: "needsYou"` must represent a real request, never background inactivity. Legacy `live` reports remain supported. All updated writers use the same cross-process lock settings; restart/reconnect old MCP processes after installing the updated server so legacy unlocked writers cannot race new ones.

## Build without installing

### Codex helper recovery regression

```sh
zsh scripts/test-codex-account-reader.sh
```

This runs the actual helper reader against local fake app-server processes. It checks account-change notifications followed by obsolete replies, authentication metadata changes during a request, coalesced timeouts, malformed output, reconnection and bounded cache reuse. It does not sign out, read credentials, contact a provider or spend account usage. Production still resolves and verifies the official signed OpenAI CLI; the injected executable exists only in the internal test initializer.

```sh
xcodebuild -project Dynamac.xcodeproj -scheme Dynamac \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

This validates compilation and bundled resources. It does not replace the running app, prove notarization or grant Accessibility.

## Run

Open `Dynamac.xcodeproj` in Xcode, select **Dynamac / My Mac**, and run. The menu-bar notch is the main interface; a conventional app window may not open.

`scripts/run-dynamac.sh` also builds, signs and installs to `/Applications/Dynamac.app`, stops the current process, and may configure local signing. Use it deliberately; it is more than a compile check.

## Manual checks

- Open the notch; check all three tabs and placement at actual size.
- Now Playing: music controls; useful agent task; missing usage says unavailable; stale reports do not animate as current work; clear the last test session and confirm removal.
- Intent: Today and Calendar; navigate dates and return to today; create/edit/complete a task and create an event; category colors/custom choices; Focus and randomized blocks; break/stop behavior.
- Shelf: drop/select/preview/share a disposable test file; empty/unavailable states; AirDrop keyboard action.
- Settings and onboarding: permissions, saved choices, existing audio, dismissal and recovery.
- Light/dark Liquid Glass, bright/dark/busy wallpaper, Reduce Transparency, Increase Contrast, Reduce Motion, keyboard and VoiceOver.
- Crash/disconnect, sleep/wake, multiple sessions, displays and fullscreen.

Archived local-AI experiments are not current shipped features. Optional AI work must have separate acceptance checks before being represented as available.
