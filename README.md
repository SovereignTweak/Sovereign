<h1 align="center">Sovereign</h1>

<p align="center">
  <img src="images/sovereign.webp" width="880" alt="Sovereign, a free tweak for TikTok on iPhone. A cat pulls an ad off the screen, a chef gets to the point, a train keeps playing videos with no internet, and the feed ends after ten.">
</p>

<h3 align="center">The TikTok tweak to end all TikTok tweaks.</h3>

<p align="center">
  Blocks ads, works on a plane, and stops when you tell it to.<br>
  Free and open source.
</p>

<p align="center">
  <a href="https://github.com/SovereignTweak/Sovereign/releases/latest"><b>Download</b></a> &nbsp;·&nbsp;
  <a href="#install"><b>Install</b></a> &nbsp;·&nbsp;
  <a href="FEATURES.md"><b>Everything it does</b></a> &nbsp;·&nbsp;
  <a href="HELP.md"><b>Help</b></a>
</p>

<p align="center"><sub>For TikTok 48.3.0 on iOS 16.5 or newer</sub></p>

<table>
  <tr>
    <td width="33%" valign="top"><img src="images/ads.webp" alt="A cat pulls an ad off the screen"><br><b>No ads, even the sneaky ones</b><br>Paid posts, Shop videos, and captions that read like a sales pitch.</td>
    <td width="33%" valign="top"><img src="images/offline.webp" alt="A night train with two hours of videos ready"><br><b>Works with no internet</b><br>Keeps two hours of videos ready. Got a flight? It packs enough for that too.</td>
    <td width="33%" valign="top"><img src="images/stop.webp" alt="That was 10 videos"><br><b>Stops when you say so</b><br>Pick 10 videos or 20 minutes, or let the color and sound fade as you scroll. Only if you want it to.</td>
  </tr>
  <tr>
    <td valign="top"><img src="images/point.webp" alt="Salt the water. That's it. Jump to 3:58"><br><b>Gets to the point</b><br>Sums up a long video and jumps to the part you came for.*</td>
    <td valign="top"><img src="images/ai.webp" alt="A cat that is also a pufferfish, with the line: People say it's AI"><br><b>Warns you about AI videos</b><br>If the comments call a video AI, staged or stolen, you'll see it on the video.</td>
    <td valign="top"><img src="images/part2.webp" alt="Looking for part 2"><br><b>Finds part 2</b><br>One tap. No digging through someone's profile.</td>
  </tr>
  <tr>
    <td valign="top"><img src="images/asleep.webp" alt="A statue asleep under the moon"><br><b>Knows when you're asleep</b><br>Goes quiet and dark, and offers to take you back the next day.</td>
    <td valign="top"><img src="images/far.webp" alt="1,083 feet in 700 videos, at the top of the Eiffel Tower"><br><b>Shows how far you've scrolled</b><br>In feet, giraffes and Eiffel Towers.</td>
    <td valign="top"><img src="images/thinks.webp" alt="What TikTok thinks of you: boats, more than anything"><br><b>Shows what TikTok thinks of you</b><br>Its guesses about you, next to what you really watched.</td>
  </tr>
</table>

**Also in there:** save videos, photos and sounds. Get asked before you send or repost something by
accident. Search everything you've watched. Read messages and watch stories quietly. Translate
comments. Mute a creator, a sound or a word. Skip with your headphones or your voice.
Change all of it by answering a few simple questions, or just pick a preset. **[See everything](FEATURES.md)**

## What it really looks like

| | | | |
| --- | --- | --- | --- |
| ![How should your feed end?](images/settings.jpg) | ![Tap a button to hide it](images/buttons.jpg) | ![Get to the point](images/point.jpg) | ![How far you scrolled](images/distance.jpg) |

<sub>Real screens, made-up numbers.</sub>

## Install

1. Download the `.ipa` from the [latest release](https://github.com/SovereignTweak/Sovereign/releases/latest).
2. Install it with SideStore, AltStore, TrollStore or LiveContainer.
3. Open TikTok and look for the small crown. That's Sovereign.

**Want to use your own copy of TikTok?** You need a decrypted TikTok 48.3.0 and a Mac, Linux, or Windows with
[WSL](https://learn.microsoft.com/windows/wsl/install). Put it in one folder with the other three files from the release and run:

```sh
python3 inject.py TikTok.ipa
```

Then install the `TikTok-Sovereign.ipa` it makes. [Need help?](HELP.md)

## Before you ask

**Is it really free?** Yes. No paid version, no account, no ads.

**Will I get banned?** Nobody can promise you won't. TikTok can tell that the app has been changed. If
losing your account would ruin your week, don't use any tweak.

**How do I get updates?** The crown gets a blue badge when there's a new version. Download it and install it over
the old one. Your settings stay.

**What does it send out?** Nothing to me. It talks to TikTok, and once a day it asks GitHub if there's a new version
or an announcement. You can turn that off. Two others only if you use them: tikwm.com for *Save in HD*, and Open-Meteo if you pick a city
for the weather option.

**Will it nag me to stop scrolling?** No. Sovereign asks if you want TikTok to fade as you scroll, and
everything that stops your feed is off until you turn it on.

**What doesn't work?** Notifications, usually, and TikTok links open the App Store version.
[Here's what helps](HELP.md).

---

[Everything it does](FEATURES.md) · [Help](HELP.md) · [Build it yourself](BUILDING.md) · [Credits](CREDITS.md) · [GPL-3.0](LICENSE)

<sub>*Needs iOS 26 and an iPhone with Apple Intelligence.<br>
Unofficial. TikTok didn't make this and has nothing to do with it.</sub>
