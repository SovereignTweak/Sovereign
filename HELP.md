# Help

## Getting it installed

**Which file do I need?** The `.ipa` from the [latest release](https://github.com/SovereignTweak/Sovereign/releases/latest). The
other three are for adding Sovereign to a TikTok file of your own.

**What's a decrypted copy?** You only need one if you're using your own file. Apps from the App Store are locked to the account
that downloaded them. A decrypted copy has that lock removed, which is what makes it possible to add a tweak.

**Does it have to be 48.3.0?** That's the one it's made for. Others may work. The Health screen tells you what doesn't.

**I'm on Windows.** You can install the `.ipa` like anyone else. Only `inject.py` needs Linux, and Windows can run that too: open PowerShell, run `wsl --install`, restart, and
use `python3 inject.py` in there.

**What's `SovereignMind.dylib`?** It talks to the AI model and the translator on your iPhone. Without it, *Get to the
point*, the one-sentence summary of the comments and *Translate* don't show up. Everything else works.

**How do I update?** Download the new `.ipa` and install it over the old one, the same way as the first time. Your
settings stay, and you should still be logged in. In LiveContainer, choose to replace the app you have.

**It stopped opening after a week.** With a free Apple account, apps have to be refreshed every 7 days. SideStore does
that. Before a flight, Sovereign reminds you.

## Something in TikTok doesn't work

People who sideload TikTok run into these a lot, with any tweak:

- **"Maximum number of attempts reached" when logging in.** That's how TikTok responds to a phone it doesn't trust.
  Waiting a few hours, keeping the original app identifier and turning off a DNS ad blocker have helped some people.
  Nobody knows for sure.
- **Follows and likes undo themselves, or search stays empty.** TikTok's server decides that. If it shows you a
  puzzle, solve it. Sovereign doesn't hide it.
- **No notifications.** An app that's been re-signed usually can't get them.
- **TikTok links open the App Store version.** Copy the link, then use *Open copied link* in the crown.

These are Sovereign, and each one is a switch:

- **Find contacts comes up empty.** TikTok can't see your address book: *Privacy* > *Keep your contacts private*.
- **The sound stops when you lock your phone.** Without headphones, that's on purpose: *Playing and saving* >
  *Keep playing on the speaker, too*.
- **The Shop, LIVEs or videos you've seen are gone from For You.** *Ads and shopping* and *Your feed*.

## TikTok won't open

If TikTok crashes twice in a row while opening, Sovereign turns itself off for the next start and tells you. The settings
screen then lists what you changed since it last worked, and can undo just that.

Still stuck? [Open an issue](https://github.com/SovereignTweak/Sovereign/issues/new/choose) and paste the report from
crown > *Settings* > *Health* > *Copy the full report*. It lists hook names, nothing about you.

## Will I get banned?

Nobody can promise you won't. Sovereign leaves TikTok's own security checks alone. Other tweaks turn them off, which also
breaks the report of what you watched, so the feed keeps serving the same videos. The trade-off is that TikTok can notice
that the app has been changed.

## What isn't certain

- Nearly every switch has been tried in TikTok on an iPhone by an automated test. Anything that would like, follow, post or
  send was only checked against TikTok's code.
- What the AI model writes can be wrong. That's why the real words are next to it.
- The number of blocked ads can be too low. Ads that TikTok labels itself are often dropped before anything can count them.
- TikTok staff can push a video to a set number of views. When TikTok sends that record, *About this video* shows it. In the
  one recording made so far, it never did.
