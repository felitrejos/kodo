<p align="center">
  <img src="assets/logo.png" alt="Kodo logo: a smiling taiko drum with crossed drumsticks" width="160">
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
    <img src="assets/screenshots/menu-sync-light.png" alt="Kodo's menu: Speaker Sync on with the Living Room group playing the MacBook speakers and a Bluetooth speaker together, and volume sliders for Dia, Discord, Music boosted, and Zoom sent to AirPods" width="340">
  </picture>
</p>

Your Mac can already play to more than one speaker, but every Bluetooth speaker
runs a little late, so together they echo. Kodo lines them up. Turn on Speaker
Sync, pick your speakers, and the MacBook, the speaker on the shelf, and the
one across the room play as one.

It also puts a volume slider next to every app that's making sound, so the
video call stays loud while the music sits quietly underneath.

## Features

**Speakers that play together.** Speaker Sync sends everything your Mac plays
to all the speakers you choose at once, and keeps them in step over hours of
listening. One speaker leads, and the others follow its clock, so a Bluetooth
speaker never has its audio stretched to fit. The volume keys turn the whole
group up and down together, keeping each speaker's balance.

**Groups for every room.** Save sets of speakers, like "Living Room" or "Desk",
each with its own volumes and tuning, and switch between them from the menu bar
icon's right-click menu.
When a group's speaker turns back on, it rejoins by itself.

**Align for a perfect match.** Speakers line up on their own. For an exact
match, press Align: Kodo plays a short chirp through each speaker, listens
with your Mac's microphone, and corrects the difference. From then on it checks
again now and then by listening to the music itself, no chirps needed.

**A volume for every app.** Every app playing sound gets its own slider, and
the speaker inside it mutes that app. Drag past the notch at 100% to boost a
quiet one up to 200%, or scroll over any slider to adjust it. It works whether or not Speaker Sync is on.

**Send an app somewhere else.** Put the video call on your AirPods while the
music keeps playing on the speakers.

**Your mic, one click away.** The menu shows which mic your Mac listens with and
which apps are recording. Click it to switch to another mic, or mute it. Muted
stays muted: when your Mac switches to AirPods, Kodo mutes them too, and the
menu bar drum wears a small crossed-out mic. A mic with no mute switch of its
own, like an iPhone's, can't be muted, and Kodo tells you so. Set a shortcut in
Settings to mute and unmute from any app.

**Your devices, in your order.** In Settings, drag your speakers and mics into
the order you like and turn on Switch Automatically. When a device connects or
leaves, Kodo switches to the highest one there, so the mic stays on your Mac
when AirPods connect, or the monitor never plays. Kodo remembers devices that
aren't connected, so they keep their place. Mark one Never Use to keep it out.
Whatever you pick yourself stays until the next device comes or goes. While
Speaker Sync is on, Kodo leaves the Mac's output alone.

**Scenes for what you're doing.** Set things up for work, say: the desk
group, Zoom on your AirPods, music at 30%, the MacBook mic. Then choose Scenes ▸
Save Current Setup… in the icon's right-click menu. Kodo saves the group and
whether Sync is on, the volume, mute and speaker of every app in the list, and the mic and its
mute. Pick the scene from the same menu to go back to it in one go, or run
Apply Scene from Shortcuts, Spotlight or Siri ("Apply Work in Kodo"). Apps you
open later keep their own volume.

**Right in Control Center.** Add Kodo to your Mac's Sound output list and it
sits next to your other speakers: pick Kodo to play the group, pick anything
else to go back. Its volume slider turns the whole group up and down. There's
also a Speaker Sync control, with the taiko drum, that you can add to Control
Center or the menu bar through Edit Controls.

**Switch outputs in a click.** With Speaker Sync off, the speaker list works
like Control Center's: click a speaker to play through it, and slide to set its
volume.

**Know your devices.** Right-click a speaker and choose Details… to see how
it's connected, its sample rate and format, and how Kodo keeps it in step. If a
speaker keeps cutting out, Kodo says so and suggests what to try.

**Stays out of the way.** Kodo lives in the menu bar as a little taiko drum
that shows at a glance whether Sync is on. Right-click the apps and devices you
never want to see to hide them; Settings brings them back. Kodo remembers
everything between launches.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/menu-output-dark.png">
    <img src="assets/screenshots/menu-output-light.png" alt="Kodo with Speaker Sync off, playing through a Bluetooth speaker, with per-app volumes below" width="340">
  </picture>
  &nbsp;
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/inspector-dark.png">
    <img src="assets/screenshots/inspector-light.png" alt="The device inspector for a Bluetooth speaker, showing its connection, sample rate, format, channels, driver latency, and that it waits 19 ms to line up" width="280">
  </picture>
</p>

## Install

1. Download `Kodo-<version>.dmg` from the
   [latest release](https://github.com/felitrejos/kodo/releases/latest) and
   drag Kodo into Applications.
2. Open Kodo. The first time, macOS stops it from opening: go to
   **System Settings → Privacy & Security** and click **Open Anyway**.
3. Allow Kodo to record system audio when macOS asks.

Kodo needs macOS 26 or later.

## Getting started

1. Click the speaker icon in your menu bar.
2. Drag an app's slider to set its volume, or click the speaker inside it to
   mute it.
3. To play through several speakers, turn on **Speaker Sync** and click each
   speaker you want in the group.
4. Optionally, press **Align** with your Mac where you usually listen.

## Questions

**Do I have to align?**
No. Speakers in Sync line up on their own from what each one reports about
itself. Aligning measures them for an exact match, which matters most with
cheaper Bluetooth speakers or a speaker on the other side of the room.

**Why does Kodo need to record system audio?**
That's how it captures what your apps play, so it can replay it at the right
volume and the right moment on each speaker. Nothing is saved or sent
anywhere; everything stays on your Mac.

**Why the microphone?**
To hear your speakers: while you align them, and after that for a few seconds
every ten minutes while they play music. Kodo doesn't use the
microphone at any other time, and never keeps what it hears.

**Does it add delay?**
In a group, every speaker plays as late as the slowest one, usually a
Bluetooth speaker at about a quarter of a second. That's unnoticeable for
music, but videos can look slightly out of sync while a Bluetooth speaker is in
the group.

**What happens when I quit Kodo?**
Your Mac's audio goes straight back to normal. If it was playing to Kodo, it
moves back to the speaker you used before.

**Why does adding Kodo to the Sound list ask for my password?**
Kodo's entry there comes from a small audio driver, which lives in a system
folder. Kodo offers to add it the first time it opens; if you said Not Now,
right-click Kodo's menu bar icon and choose **Add Kodo to Sound Menu…**, or click
**Add…** under Sound Menu in Settings. **Remove…** there takes it out again.
Either way, your audio pauses for a second while macOS reloads its drivers.

## The name

鼓動 (*kodō*) means heartbeat. Kodō is also the taiko drumming group known for
playing in perfect unison, which is what Kodo asks of your speakers.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md)
for building from source, how Kodo works under the hood, and how releases are
made.

## License

[MIT](LICENSE)
