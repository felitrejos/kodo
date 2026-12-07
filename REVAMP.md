# Kodo revamp: research and plan

Draft, December 2026. Nothing here is built yet. It combines four research passes: an audit of Kodo's code, a study of Magi's menu bar app, a survey of competing Mac audio apps, and a survey of what Kodo could add on macOS 26.

## Context

**Why.** You stopped using Kodo. It only earns its place when you're playing through several speakers, so the icon sits idle the rest of the day. The menu is busy: two glass cards, a switch, a pop-up for groups, a Fine-tune button, hidden hover buttons and popovers. It also feels less polished than Magi.

**What exists.**
- About 5,500 lines of Swift, a 1,000-line virtual audio driver, and a Control Center toggle.
- `KodoModel.swift` is 1,500 lines and handles about 12 separate jobs.
- Tests cover only the math in KodoCore. Nothing in the app itself is tested.
- CPU is about 0.3% with the menu closed and about 3% with it open.

**What Kodo has that others don't.** Several speakers playing in sync, lined up automatically by listening through the microphone. No free or open-source app does this.
- FineTune (free, 10.4k stars) has no AirPlay, and someone asked it for exactly this on Dec 6, 2026 ([#505](https://github.com/ronitsingh10/FineTune/issues/505)).
- Tutti keeps AirPlay speakers out of its groups and is closed source.
- Audiout (€25), Airfoil and SoundSource 6 ($49) are paid, and none of them calibrates with the microphone.

Per-app volume, on the other hand, is now crowded: FineTune, Background Music, Mixbar, MacMix and Fader all do it for free.

**Constraints.**
- macOS 26+, public APIs only. Today's app scanner uses one private function through dlsym (`AudioAppCatalog.swift:77`); replace it or put it behind a clearly marked switch.
- Idle CPU close to Magi's (0.018% of a core with the panel closed).
- Magi's rules apply: one status item, one panel, one store, no polling, no comments, no dead code, no fallbacks.

## What Magi actually does (slightly different from how you described it)

- **The right-click menu holds only Settings and Quit.** A left click opens a custom glass `NSPanel`, not an `NSMenu`.
- **It isn't completely free of buttons.** It still has machine tiles, monitor cards and a Move card with glass buttons.
- **What makes it feel calm:**
  - The main list is plain rows: a state symbol, a title, a grey subtitle and a value on the right. No cards, no toolbar, no footer.
  - A status sentence at the top ("2 waiting on you").
  - The selection is a soft pill. Groups are separated by space and tone, not lines.
  - Only the panel itself is glass; nothing inside it is.
  - It behaves like a menu: the arrow keys work, and it closes on Escape or any click outside.
- **What makes it fast:**
  - The SwiftUI view exists only while the panel is open. Kept around while hidden, it cost 5% of a core.
  - Updates are pushed, never polled.
  - The menu bar icon only changes when its state really changes.
  - No `numericText` and no SF Symbol Variable Color (each leaked memory or burned CPU).
  - Charts are drawn with Shapes.
- **Release:** a stable self-signed certificate, so macOS keeps its permissions across updates. Kodo signs ad hoc, so **the microphone permission resets with every update**.

So the plan copies Magi's structure. Plain rows carry the content, and actions go in a right-click menu. It also goes one step further than Magi, as you asked: groups, Fine-tune, settings and Quit all move to the right-click menu, so the panel holds only things you look at or slide.

## Product direction

One focus, so the icon earns its place every day:

> **Kodo: one beat for everything your Mac hears and plays.** Rooms of speakers in sync, a volume for every app, and the mic, all in one native menu.

**Keep and lead with (what only Kodo does):**
- Rooms. Rename "groups" to rooms; each is a set of speakers in sync.
- Automatic alignment. Merge Fine-tune and Keep in Sync into one action.

**Keep, with less on screen:**
- Per-app volume and routing.

**Add, ranked by everyday value per unit of work (all public APIs):**
1. **Microphone.**
   - Pick the input device.
   - Mute with a global hotkey (Carbon hotkey, no Accessibility permission).
   - Show which apps are using the mic (`kAudioProcessPropertyIsRunningInput`).
   - The icon shows when the mic is live or muted, which gives it a reason to stay in the menu bar.
   - Covers a top request: stop AirPods from taking over the mic.
   - Done in step 8's first series: the panel's mic row with its input menu, a mute that follows the Mac to each mic, the apps recording, the icon's badge and a shortcut. A mic with no mute switch of its own, like an iPhone's, can't be muted. Kodo can't tell whether another app already uses a shortcut, because macOS accepts the same one from every app.
2. **Device priority.** "Prefer AirPods when connected, never use the monitor." A whole set of single-purpose apps exists for this (SoundAnchor, AudioWrangler, MicGuard).
   - Done in step 8's second series: a list each for speakers and mics in Settings, off until you turn it on, that remembers every device seen. Kodo switches only when a device connects or leaves, so a pick you make yourself stays, and it leaves the output alone while Sync is on. When Sync turns off, the Mac goes to your highest speaker.
3. **Scenes.** A saved room, app volumes and routes, plus the mic. Switch by hand, when a device connects, or with a Focus filter. App Intents give Shortcuts support for free.
   - Done in step 8's third series: the right-click Scenes menu to save, apply and delete, and an Apply Scene action for Shortcuts, Spotlight and Siri. A scene sets only the apps it saved, so apps opened later keep their volume. Left out for now: switching on a device connecting, which device priority covers, and a Focus filter.
4. **Volume for HDMI and DisplayPort outputs.** Software volume for monitors that have none. It works through the taps Kodo already makes.
5. **Control Center controls.** Mic mute and scene, next to the existing Sync toggle.

**Later, and only as options you switch on (they cost CPU when on):** headphone EQ with AutoEq presets, and a "night mode" limiter. **Unknown:** AirPlay speakers as members of a room. That's the most-requested gap, but Apple has no public way to pick AirPlay speakers, so it needs a prototype before any promise.

**Cut or merge:**

| Today | Change |
|---|---|
| Four ways to turn Sync on (switch, Control Center, picking Kodo in the Sound menu, the offer card) | One idea of "on": a room is playing. Keep the panel and the Control Center control. The Sound menu keeps the driver: picking Kodo there plays the room. |
| Fine-tune, plus Keep in Sync in the ⋯ menu, plus ±2 ms Nudge in the details popover | One "Align" action. Keep in Sync becomes how it works, not a hidden switch. Drop Nudge (the trims it stores have no reset). Done in step 7: the Align row and its sync check have no switch, and saved trims carry over as automatic corrections. |
| Sample-rate picker in the details popover | Removed in step 1 (21b5959). The popover shows the rate read-only. |
| One-time "Add Kodo to the Sound menu" card | Move to the first launch and the right-click menu. Done in step 7: an alert at launch until answered, and a right-click item while Kodo isn't in the Sound menu. |
| Hover-only ⓘ and route buttons (invisible but still clickable) | Remove. Details and routing move to the row's right-click menu. |
| Boost and Reset only in the right-click menu | Boost becomes the slider going past 100%, with a notch at 100%. Drop Reset. Done in step 7: 100% sits at three quarters of the slider, and drags snap to it. |
| Hide in three places | Hide only from the row's right-click menu, and Show Hidden only from Settings. Done in step 7. |
| The ⋯ menu inside the panel | Removed. Its items move to the icon's right-click menu. |

## The new panel (left click)

```
Living Room · 2 in sync                      ← status line, like "2 waiting on you"
  🔈 MacBook Pro Speakers     ──────●─────    plain rows, no cards
  🔊 Klipsch KD-400           ────●───────    subtitle: "waits 19 ms" / "cutting out"
  ○  AirPods Pro              Bluetooth       not in the room, dimmed
Apps
  Dia                         ───●────────
  Discord        muted        ●───────────
  Music                       ────────●──|    past the notch = boosted
Mic
  🎙 MacBook Pro Microphone · in use by Zoom      live/muted state, click to mute
```

- **Clicks:** click a speaker to add it to or remove it from the room. Drag or scroll to set volume. Right-click a row for Details, Play Through…, Hide.
- **Look:** Magi's grid. 360 pt wide; title3 semibold status line; body titles; secondary subheadline subtitles; monospaced digits; soft-pill hover; no lines between sections; a single glass surface.
- **Playing indicator:** Apple-style bars bouncing on a fixed loop, drawn by Core Animation, so they cost Kodo next to nothing and exist only while the panel is open. Never driven by the audio: metering every app's sound just to draw it would bring back the CPU cost the earlier versions had. Still under Reduce Motion.
- **Keyboard:** arrows move between rows, left and right change volume, Return toggles, Escape closes.

**Right-click menu on the icon** (a real `NSMenu`, as the HIG asks):

```
Rooms ▸   ✓ Living Room / Desk / New Room… / Rename… / Delete
Scenes ▸  …
Align Speakers
Turn Sync Off
───
Settings…   ⌘,
Quit Kodo   ⌘Q
```

**Settings window** (new; today there's none): login item, Sound-menu driver, hotkeys, device priority, hidden devices and apps.

## Identity

Not a generated logo. The mark is drawn by hand from the style of three posts you picked:
- [MarceloDesignX](https://x.com/MarceloDesignX/status/2129162845036421297): a 4-point star, a swirl, a sphere cut into horizontal stripes, a hexagon with a tripod cut out.
- [ui_jaymez](https://x.com/ui_jaymez/status/2128822955992088854): four arrows pointing inward, a toggle switch, an 8-point star with a gradient fill, stacked bars with a red dot.
- [jurree](https://x.com/jurree/status/2128504843983859734): Lio Studio's running horse, drawn as horizontal slices, on grainy sky and motion-blur photos.

What they share, and what Kodo takes from it:
- **One bold, flat, white glyph**, centred and small, built from simple geometry. No outline, no detail, no mascot face.
- **Horizontal slicing** (the striped sphere, the horse, the stacked bars). For Kodo it doubles as sound: a taiko drum seen side-on, drawn as horizontal slices that read as a waveform or speaker grille.
- **A grainy gradient background**, dark at the top and glowing at the bottom (purple, green, orange, blue), with film-grain noise.

Their marks are other studios' work, so Kodo's is original and only shares the style. Chosen: **Barrel in slices** (`assets/brand/recipe.json`): the barrel's bulging sides from two overlapping circles, flat top and bottom, five 2-unit cuts on a 48 grid. Wordmark in Space Grotesk 600. Palette: ink #16121f, paper #f6f1ec, coral accent #ff6a4d. Deliverables:
- **The app icon**, made in Icon Composer: the white sliced drum on a grainy dark-to-coral gradient, with light, dark and tinted variants.
- **The menu bar glyph**: the same sliced drum as a custom template symbol set, like Magi's `orbit`. States: playing, room in sync, mic muted, mic live. Nothing animates in the bar.
- **A new README and screenshots** once the panel is in place.

Every place the old drum appears, all replaced by the sliced barrel:
- `Sources/Kodo/Views/MenuBarIcon.swift`: the menu bar glyph drawn in code, in three styles (filled, outlined, muted). It becomes the custom symbol set.
- `Resources/AppIcon.icns`: the app icon, which `scripts/build-app.sh` also copies onto the Sound-menu driver. It becomes the Icon Composer icon.
- `Controls/Assets.xcassets/taiko.symbolset`: the Control Center Speaker Sync glyph.
- `README.md`: `assets/logo.png` at the top, and the "little taiko drum" wording.

## Engineering plan

Each step is a commit or a small series, merged only on your yes.

1. **Baseline and two bug fixes, with failing tests first.**
   - Measure idle CPU and memory with the menu closed and open: `top -l` and an Instruments sample over 5 minutes, the same scenario before and after.
   - Fix the cancelled admin prompt showing a generic error (`KodoOutput.swift:123`).
   - Remove the sample-rate picker, whose change is undone right away.
2. **Project foundation.**
   - Generate the project with XcodeGen, as Magi does: Swift 6, warnings as errors.
   - Add a test target for the app, so its policy logic is tested alongside KodoCore.
   - Build a universal app binary; today only the driver is universal.
   - Sign with a stable self-signed certificate, so permissions survive updates. Releases stay a DMG on GitHub Releases.
   - Let CI cache XcodeGen and stop running the tests twice.
3. **Split `KodoModel`** into focused, tested types, with no behaviour change:
   - `Rooms` (groups and alignment)
   - `Mixer` (app volume and routes)
   - `Devices` (device list, default output, volume keys)
   - `SoundMenuDriver` (install and remove)
   - `Settings` (persistence)
   - `Engines` (reconciling the audio engines)

   While doing that, cut:
   - the shared `problem` string
   - the `settings.didSet` fan-out
   - the write-only `listeners` array
   - dead code: `resetTrim`, `diagnostics`, `hasProperty`, `rowSliderWidth`, `Measurement.strength`
   - the duplicated FFT code
4. **Push instead of polling.**
   - Drop the 5 s timer that runs while the menu is closed. Debounce the process-list listener, and scan apps only when processes change.
   - Read hardware levels from listeners while the panel is open.
   - Target with the menu closed: under 0.05% of a core.
5. **The new shell.**
   - Replace `MenuBarExtra` with an `NSStatusItem`, a glass `NSPanel` and a right-click `NSMenu`.
   - Build the hosting view on open and throw it away on close.
   - Close from a global click monitor.
   - Add the Settings window.
6. **The new panel.** Rows as sketched above, the keyboard model, and the accessibility checks Magi runs (Increase Contrast, Reduce Motion, Reduce Transparency).
7. **Cuts and merges** from the table above.
8. **Microphone section, then device priority, then scenes with App Intents, then the new Control Center controls.** Each is its own series of commits.
9. **Identity:** glyph, app icon, README, screenshots.

**Verification for every step:**
- `xcodebuild test`.
- The build script.
- Idle CPU and memory measured the same way as the baseline.
- A manual check in the real app with the built-in speakers plus one Bluetooth speaker.
- Snapshots in light and dark.
- An independent reviewer on each diff, and a council at the end of steps 3, 5 and 8.

## Decisions for you

1. **Direction.** Decided: rooms, apps and mic in one menu, as above.
2. **The Sound-menu driver.** Decided: keep it. Kodo selected in the Sound menu means the room is playing; that is the one meaning of "on".
3. **Sample-rate picker.** Decided: drop it (step 1 removes it instead of fixing it).
4. **Updates.** Decided: keep downloading the new DMG from GitHub Releases. No Sparkle.
5. **Logo.** Decided: "Barrel in slices", an original taiko drum seen side-on and cut into six slices, in the style of the three X posts. Built from grid shapes, not generated. The package is in `assets/brand/` (SVGs, PNGs, recipe, trademark search sheet, app icon preview); the logo book is `build/logo/book/logobook.pdf`.
