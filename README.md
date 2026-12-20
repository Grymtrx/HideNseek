![Hide N Seek: Booty Bay Cartel game night](docs/banner.png)

# HideNseek

Hide and seek for your raid in WoW Forever. The addon hides the minimap and everything else that gives hiders away, calls out cheaters, and keeps score.

Everyone playing needs it. Nobody has to be in the same guild, and everyone stays in one raid.

## Install

**To play:**

1. On GitHub, click **Code > Download ZIP**, and unzip it.
2. Rename the `HideNseek-main` folder to `HideNseek`. The game won't load it otherwise.
3. Move it into `World of Warcraft\_forever_\Interface\AddOns`, so that `AddOns\HideNseek\HideNseek.toc` exists.
4. Restart WoW, and check **HideNseek** is ticked under **AddOns**.

**To update:** replace the `HideNseek` folder with the new one, and restart WoW. A `/reload` misses any new files. Everyone playing needs a matching version. If yours is too old, the ready check shows `old version` beside your name.

**To work on it:** link this folder into the game instead. In PowerShell:

```powershell
New-Item -ItemType Junction -Path "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\HideNseek" -Target "C:\Git\HideNseek"
```

`.\package.ps1` makes `HideNseek.zip`, with the folder already named and only the files the game needs. Unzip it straight into `AddOns`.

## Play

1. Get everyone into one raid, standing near each other.
2. The raid leader or an assistant types `/hns` and clicks **Turn on**.
3. Click **Open ready check**. Teams are random. Everyone clicks **Ready**, which also turns the addon on for them.
4. Hiders get 30 seconds. Seekers see a black screen.
5. Seekers have 10 minutes. Click a hider's character within 5 yards to find them, and they become a seeker.
6. Hiders still hidden at 0:00 win. If everyone's found, the seekers win.

Hiders can move whenever they like, on foot. Seekers can click a hider from further away: it counts once they get within 5 yards, if that hider is still their target.

Random teams are about two seekers to three hiders, with at least one of each, and new ones are dealt every round. The person starting it can press **Shuffle** to deal again, or click a name to change it. If they pick any seekers before opening the ready check, those teams are used instead.

The ready check says who's holding it up: `no addon`, `turned off`, `old version` or `in combat`. The person who opened it can click a name to make that player sit out. `not nearby` is only a warning: that player is far away, or possibly on another layer.

| Command | Does |
| --- | --- |
| `/hns` | Opens or closes the window |
| `/hns on`, `/hns off` | Turns it on or off for you |
| `/hns sound on`, `/hns sound off` | Turns the music and sounds on or off for you |
| `/hns stop` | Ends the round (leader or assistant) |
| `/hns undo Name` | Makes someone a hider again after a wrong call (leader or assistant) |

## Your settings

Installing it changes nothing until you turn it on. Turning it on saves your nameplate and name settings, and each round saves your sound settings. They change when hiding starts, and go back when the round ends, when you turn it off, and whenever you log out or reload. So you can untick or delete the addon any time.

Hidden during a round: minimap, world map, raid and party frames, friendly nameplates, and the names over friendly players.

## Music and sounds

Everything comes from the game's own files.

| When | Plays |
| --- | --- |
| Hiding begins | Rogue Stealth |
| Seekers are let loose | Troll Gong |
| During the round | Five music tracks in a random order |
| A hider is found | Headless Horseman's laugh |
| Someone cheats | C'Thun: "You will betray..." |
| Last 30 seconds | The music fades into Zul'Gurub Voodoo |
| The round is over | Horde Victory Fanfare, then Loot Gold for the winners |

An addon can't set the volume of one sound, so your **Music** and **Effects** sliders go to 30% for the round, with music switched on. That makes the game's other effects 30% too. They go back to yours when the fanfare ends. Your **Master** slider isn't touched, and if you play with all sound off, it stays off.

The files are listed in `Sound.lua`, and the volume is `VOLUME` in `Config.lua`.

## The rules it enforces

**Hiders** get a 5-second warning, then they're announced and become a seeker, for:

- mounts and flight paths (druid forms and Ghost Wolf are fine)
- stealth, Shadowmeld, invisibility potions and cloaking devices
- going into an instance

Dying makes you a seeker too, without the word "cheated". Logging out or turning the addon off does the same after a minute.

**Seekers** are announced for targeting a hider any way except clicking their character: `/tar`, macros, raid frames, `/assist`, focus and `/follow`. It never counts as a find.

It can't catch voice chat tips, second accounts, or someone who edits the addon.

## How it works

There's no referee. Each player's addon has the final word on that player, and every change has a number, so the newest wins on every screen. If a found hider's addon doesn't answer within 3 seconds, the find counts anyway. One addon posts to chat: the raid leader's, or the next one in line if they leave.

The times and distances are in `Config.lua`. If you change one, raise `PROTOCOL` too, and give everyone the new copy.

## Check in game

The tests can't check these. Try them in your first round:

- [ ] A fight mid-round: everything stays hidden, and comes back after the round
- [ ] Stealth and Shadowmeld show the hider a warning
- [ ] `/follow` on a hider is called out
- [ ] Druid travel form doesn't count as a mount
- [ ] 5 yards feels right for a find (`FIND_YARDS` in `Config.lua`)
- [ ] The music and every sound play, and your sliders go back to where they were
- [ ] Everyone's score matches

## Tests

They run several copies of the real addon against a stand-in for the game, with late, lost and repeated messages.

```powershell
python -m pip install pytest lupa
python -m pytest tests
```
