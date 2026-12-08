<p align="center">
  <img src="assets/icon.png" alt="Kodo's app icon: a white drum cut into six slices on a dark-to-coral gradient" width="160">
</p>

<h1 align="center">Kodo</h1>

<p align="center">
  <b>Every speaker, one beat.</b><br>
  Play your Mac through several speakers at once, in sync, and give every app its own volume.
</p>

<p align="center">
  <a href="https://github.com/felitrejos/kodo/releases/latest"><b>Download for macOS</b></a>
</p>

<p align="center">
  <a href="https://github.com/felitrejos/kodo/actions/workflows/ci.yml"><img src="https://github.com/felitrejos/kodo/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black" alt="macOS 26+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/menu-sync-dark.png">
    <img src="assets/screenshots/menu-sync-light.png" alt="Kodo's menu: the MacBook speakers and a Bluetooth speaker ticked and playing together, with a volume for each speaker and for Dia, Discord, Music and Zoom, which plays on AirPods Pro" width="307">
  </picture>
</p>

Kodo lives in your menu bar as a drum cut into slices. Click it to pick your
speakers and set each app's volume.

## Features

- **Tick the speakers you want.** One ticked speaker plays like any Mac output.
  Tick more and they play together, lined up, and the volume keys move them all.
  Option-click a speaker to play only there.
- **Align for an exact match.** Speakers line up on their own. Click Align
  Speakers and Kodo plays a short chirp through each one, listens with your
  Mac's microphone, and remembers the result.
- **A volume for every app.** Mute an app, boost a quiet one up to 200%, or send
  it to other speakers, like a call on your AirPods.
- **A volume for your monitor**, even on HDMI or DisplayPort, where macOS has
  none.
- **Works with the Sound menu.** Pick a speaker there and Kodo plays it alone.
  Add Kodo to the list, and picking it brings back the speakers you last played
  together.
- **Stays out of the way.** Right-click an app or speaker you never use to hide
  it; Settings brings it back.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/menu-output-dark.png">
    <img src="assets/screenshots/menu-output-light.png" alt="Kodo playing through one ticked Bluetooth speaker, with per-app volumes below" width="307">
  </picture>
</p>

## Install

1. Download `Kodo-<version>.dmg` from the
   [latest release](https://github.com/felitrejos/kodo/releases/latest) and
   drag Kodo into Applications.
2. Open Kodo. The first time, macOS stops it: go to
   **System Settings → Privacy & Security** and click **Open Anyway**.
3. Allow Kodo to record system audio when macOS asks.

Kodo needs macOS 26 or later.

## Questions

**Do I have to align?** No. Aligning measures your speakers for an exact match,
which helps most with cheap Bluetooth speakers or one across the room.

**Why does Kodo record system audio?** To play what your apps play on each
speaker at the right volume and moment. Nothing is saved or sent anywhere.

**Why the microphone?** To hear your speakers while you align them, and for a
few seconds every ten minutes while they play after that. Kodo never keeps what
it hears.

**Does it add delay?** Speakers playing together wait for the slowest one,
usually a Bluetooth speaker at about a quarter of a second. That's fine for
music, but video can look slightly out of sync while a Bluetooth speaker plays
with the others.

**What happens when I quit Kodo?** Your Mac's audio goes back to normal. If it
was playing to Kodo, it moves to one of your speakers.

**Why does adding Kodo to the Sound menu ask for my password?** It installs a
small audio driver in a system folder. Add or remove it from Settings or the
menu bar icon's right-click menu; Kodo restarts afterwards.

## The name

鼓動 (*kodō*) means heartbeat, and Kodō is the taiko group known for playing in
perfect unison.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md)
for building from source, how Kodo works under the hood, and how releases are
made.

## License

[MIT](LICENSE)
