# Build it yourself

You need a Mac with Xcode, and [Theos](https://theos.dev) with the iOS 16.5 SDK.

```sh
export THEOS=$HOME/theos
make package FINALPACKAGE=1               # packages/tweak.sovereign_1.1_iphoneos-arm.deb
mind/build.sh "$PWD/packages/SovereignMind.dylib"   # needs Xcode 26 or later
make clean && make package DIAG=1         # the same tweak with the feed recorder on
```

Then `python3 tools/inject.py TikTok.ipa` puts the newest build into your copy of TikTok.

Every build first writes the list of hooks that the Health screen checks
(`re/hooklist.py`). The feed recorder logs what TikTok attached to each video, adds
*Report a missed ad* to the menu, and exports one file with the log and the Health
report. That file is how a missed ad gets fixed.

## Tests

No phone needed.

```sh
tests/run.sh                    # every tests/*_test.m, on this Mac
tests/run.sh home               # one of them
tests/shot.sh out SovHomeScreen HomeHealth     # real screens in the simulator, as PNGs
SOV_STYLE=light tests/shot.sh out HomeAds       # light mode
tests/shot.sh out SovChecks SovRulesPress       # checks that need a window; read the picture
```

`run.sh` builds the plain Objective-C for Mac Catalyst and runs it against stand-ins
for TikTok's models. `shot.sh` puts the tweak's screens over a fake feed
(`tests/host/main.m`), with the rows and menu actions the modules really register;
`tests/previews*.m` say what each screen shows. Logic goes
in `.m` files so it can be tested. `.x` files hold only hooks.

## Checking hooks against TikTok

TikTok renames things constantly, and a hook on a name that does not exist installs
silently and does nothing: 172 of this project's first 295 hooks were dead that way.
A property read with the wrong name is just as quiet. `re/` makes both visible.

```sh
MC=.../TikTok.app/Frameworks/MusicallyCore.framework/MusicallyCore
python3 re/objcdump.py $MC > cd.txt
python3 re/sdkdump.py $THEOS/sdks/iPhoneOS16.5.sdk/System/Library/Frameworks >> cd.txt
python3 re/verify.py cd.txt src           # does every hooked method exist?
python3 re/kvc.py cd.txt src              # does TikTok have every property we read?
python3 re/drift.py $OLD_MC $MC src       # same types as in the last version?
```

| Tool | Answers |
| --- | --- |
| `objcdump.py`, `sdkdump.py` | Every class and method, one class per line, from the binary and from the SDK |
| `verify.py` | Which hooks name something that is not there |
| `kvc.py` | Which property names no TikTok class has, and which class has the rest |
| `drift.py` | Which hooked methods changed their types between two versions. This is what crashes phones |
| `sig.py` | The type encodings of one class. Write them above the hook |
| `tkdis.py` | What a method really does: disassembly with names filled in. Needs capstone |
| `xref.py` | Who calls a selector. Finds the gate worth hooking. Needs numpy |
| `hooklist.py` | Writes `src/Settings/SovHomeHooks.h`, the list the Health screen checks. `make` runs it |

Three hooks on private system methods (`CTCarrier`, `UIButton`,
`AVPlayerViewController`) always show up as missing, because the SDK headers leave
them out. If two on `TTKABTest` do as well, the dump is an old one: that class has
21,929 class methods in 48.3.0, and `objcdump.py` used to skip lists that long.

For a new TikTok version: dump it, run `verify.py`, `kvc.py` and `drift.py`, find
the new home of whatever moved with `xref.py` and `tkdis.py`, and remove a switch
whose hook has nowhere to go.

## Layout

Everything here is in `src/`, except `mind/`.

| File | What |
| --- | --- |
| `SovereignCore.*` | What modules share: the verdict on a video, shown and blocked events, the feed filter and its reasons, the button's menu, the settings registry |
| `SovereignLens.*` | The button on the feed, its menu, and About this video |
| `SovereignNews.*` | Asks GitHub once a day if there is a newer version, and reads the announcements in `news.json`. The version number is here and in `control` |
| `SovereignRules.*` | Less like this: mutes, quiet hours, age and language |
| `SovereignJournal.*` | History and Stats, in SQLite |
| `SovereignSession.*` | How long, and the end of the feed |
| `SovereignPlayer.*` | Playback controls and speed per creator |
| `SovereignAdvance.*` | Moving on after repeats, or a minute on a photo post or LIVE |
| `SovereignSave.*` | The save button and its menu |
| `SovereignPictures.*` | Photos and stickers from comments and messages: TikTok's own Save where it has one, and GIFs |
| `SovereignGuard.*` | Off after two failed starts, or when you say so |
| `SovereignManager.*` | Every setting and what it starts as |
| `SovereignMove.m` | The names settings had in BHTikTok++, so whoever comes from there keeps theirs |
| `SovereignAdShield.x`, `SovereignFeed.*` | Filtering For You: ads, length and type, videos you've seen |
| `SovereignAdsX.x`, `SovereignShop.x`, `SovereignExtra.x` | Ads, Shop surfaces, launch ads |
| `SovereignFeedAlgo.x`, `SovereignPrivacy.x`, `SovereignStealth.x`, `SovereignComments.x` | Autoplay and refresh, trackers, being seen, comments |
| `SovereignWellbeing*`, `SovereignMediaX.x`, `SovereignCreator.x` | Time limit and clutter, picture quality, camera and posting |
| `SovereignInspector.*`, `SovereignRecorder.*`, `SovereignDiag.x` | Tools for finding out what something on screen is |
| `SovereignCalm.*` | Knowing when to stop: last one, asleep, bedtime fade, the color that drains, and the lines that offer to stop |
| `SovereignPlace.m` | Remember your place in videos |
| `SovereignFar.*`, `SovereignFarScreen.m` | How far you scrolled, and what that is as far as |
| `SovereignAfter.*` | One small, kind idea on the card when the feed stops |
| `SovereignClipboard.*` | Hide what you copied |
| `SovereignPack.*`, `SovereignPackScreen.*` | Pack for a flight: choosing, TikTok's store, and the sheet |
| `SovereignGood.*` | Just the good ones: the best ten of about a hundred, then the feed rests |
| `SovereignRecap.*` | What stayed with you, on the cards that end a sitting |
| `SovereignBreath.*` | One breath before the feed, when TikTok is opened out of habit |
| `SovereignPoint.*`, `mind/` | Get to the point: the language model in the iPhone reads the captions and jumps there |
| `SovereignGray.*` | Takes the color out of everything on screen, all or part of it |
| `SovereignSpoken.*`, `SovereignPace.*`, `SovereignNote.*` | Captions: reading, searching, talking speed, recipes |
| `SovereignListen.*`, `SovereignAhead.*`, `SovereignHands.*`, `SovereignVoice.*` | Listen, what the next videos cost, headphones, voice |
| `SovereignKeep*`, `SovereignParts.*`, `SovereignNextPart.*`, `SovereignPosts.*`, `SovereignPeople.*`, `SovereignSent.*`, `SovereignReel.*` | Go back, watch later, reminders, next part, my people, what somebody sent |
| `SovereignTopics.*`, `SovereignCopies.*`, `SovereignUseful.*` | Topic rules and hours, re-uploads, useful comments first |
| `SovereignSheet.*`, `SovereignMoments.*`, `SovereignRewind.m`, `SovereignFlip.m`, `SovereignHush.m` | Pictures of long videos; rewind after a call, flip to pause, quiet start |
| `SovereignShare.*`, `SovereignSend.*`, `SovereignShot.*`, `SovereignLinks.*` | Send and open, clean screenshots, private links |
| `SovereignPortrait.*`, `SovereignLog*`, `SovereignExperiments*` | What TikTok thinks, logs and tries on you |
| `SovereignTraces.*` | Keeps the names of Sovereign's screens out of TikTok's records |
| `SovereignSwitches.x` | Features TikTok finished and left off: screen-off play, picking up where you left off, the Not interested button, no AI button, fewer prompts. Read once, when TikTok opens |
| `SovereignGlass.*` | The glass look TikTok built for iOS 26: which of its flags decide what, and what to answer |
| `SovereignScreen.*` | What happens when a video comes on screen, and the way into these settings |
| `SovereignRegion.*` | Another region for the feed |
| `SovereignProfiles.*` | Profiles: pictures, bios, dates and counts on the thumbnails |
| `SovereignAsk.*`, `SovereignPlaying.*` | Asking before a like or a follow; covers, warnings, progress bar, clean view |
| `SovereignFiles.*`, `SovereignHUD.*` | Downloads, and the card that shows how far they are |
| `SovereignLock.*` | Face ID in front of TikTok |
| `Settings/SovHomeScreen.*` | The settings home screen |
| `Settings/SovHomeCatalog.*` | Every switch in plain words; search, presets, conflicts, backup |
| `Settings/SovHomeUI.*`, `SovHomeToday.*`, `SovHomeHealth.*` | The other screens, today's count, the health check |
| `re/`, `tests/` | See above |

### Adding something

Give it a `sov_` switch and read it when it is used. In a `+install` method, called
from the `%ctor` of its `.x` file, register its rows with
`+[SovereignRegistry addSection:rows:]`; they show up in the group that fits, in
search and in backups. Put actions in the feed's menu with
`+[SovereignHub addAction:symbol:order:visible:handler:]`, and call `+install` from
`sovInstallModules` in `tests/previews_home.m` too, so the simulator shows it. Check
the class, the method and its types in the binary first.

## License

[GPL-3.0](LICENSE). Use it, change it, share it. If you share your version, share its source too.

Sovereign isn't made or endorsed by TikTok or ByteDance. It changes how the app behaves on your
own phone. That's probably against TikTok's terms, and TikTok could limit or ban an account for
it. Use it at your own risk.
