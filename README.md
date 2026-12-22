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

**To update:** replace the `HideNseek` folder with the new one, and restart WoW. A `/reload` misses any new files. Everyone playing needs a matching version (1.7.0 or newer for this one). If yours is too old, the ready check shows `old version` beside your name.

**To work on it:** link this folder into the game instead. In PowerShell:

```powershell
New-Item -ItemType Junction -Path "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\HideNseek" -Target "C:\Git\HideNseek"
```

`.\package.ps1` makes `HideNseek.zip`, with the folder already named and only the files the game needs. Unzip it straight into `AddOns`.

## Play

1. Get everyone into one raid, standing near each other.
2. The raid leader or an assistant types `/hns` and clicks **Turn on**. For a play area, they stand in the middle, click **Drop waypoint**, type a boundary in yards (20 or more). Leave it empty for no boundary. Everyone in the raid gets a small **Waypoint** box straight away, showing how far they are (`Waypoint: 142 / 200 yds`, red while outside), so they can walk in before the ready check.
3. Click **Open ready check**. Teams are random. Everyone clears their target (Escape) and clicks **Ready**, which also turns the addon on for them.
4. Hiders get 30 seconds. Seekers see a black screen, and stay where they are.
5. When the 30 seconds are up, hiders see **FREEZE IN PLACE** and must stay on their spot until they're found.
6. Seekers have 5 minutes. Click a hider's character within 5 yards to find them, and they become a seeker.
7. Hiders still hidden at 0:00 win. If everyone's found, the seekers win. If there are no seekers left, the hiders still hidden win straight away.
8. When it's over, the raid leader or an assistant clicks **New round** on the scoreboard to go again.

**Hot or cold:** in the last minute, seekers' screens glow at the edges: blue when the nearest hider is 100 yards or more away, turning red as they get within 20. The person starting the round can switch it off with the **Hot or cold** button at the top of the window. It needs the game to give positions; without them there's no glow.

Everyone moves on foot, at running speed. Seekers can click a hider from further away: it counts once they get within 5 yards, if that hider is still their target.

Random teams are about two seekers to three hiders, with at least one of each, and new ones are dealt every round. The person starting it can press **Shuffle** to deal again, or click a name to change it. If they pick any seekers before opening the ready check, those teams are used instead.

The ready check says who's holding it up: `no addon`, `turned off`, `old version`, `in combat`, `has a target` (a target or a focus) or `out of bounds`. Anyone outside the boundary who clicks **Ready** sees OUTSIDE THE BOUNDARY with their distance, and is ready as soon as they walk in. Clicking **Ready** with a target shows a big CLEAR YOUR TARGET: press Escape and you're ready. The person who opened it can click a name to make that player sit out. `not nearby` is only a warning: that player is far away, or possibly on another layer.

| Command | Does |
| --- | --- |
| `/hns` | Opens or closes the window |
| `/hns on`, `/hns off` | Turns it on or off for you |
| `/hns sound on`, `/hns sound off` | Turns the music and sounds on or off for you |
| `/hns stop` | Ends the round (leader or assistant) |
| `/hns undo Name` | Undoes a wrong call: a found player is a hider again, and a disqualified one gets their old role back (leader or assistant) |

## Your settings

Installing it changes nothing until you turn it on. Turning it on saves your nameplate and name settings, and each round saves your sound settings. They change when hiding starts, and go back when the round ends, when you turn it off, and whenever you log out or reload. So you can untick or delete the addon any time.

Hidden during a round: minimap, world map, raid and party frames, friendly nameplates, the names over friendly players and their pets, minions and totems, NPC names, and pings.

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

An addon can't set the volume of one sound, so your **Music** and **Effects** sliders are borrowed for the round, with music switched on. Music starts at 30%: change it with the **Music** slider on the scoreboard, and it's remembered for next time. Effects are 30%, which makes the game's other effects 30% too. Both go back to yours when the fanfare ends. Your **Master** slider isn't touched, and if you play with all sound off, it stays off.

The files are listed in `Sound.lua`, and the volume is `VOLUME` in `Config.lua`.

## The rules it enforces

Breaking a rule shows a big warning with a 5-second countdown. Stop in time and nothing happens. Don't, and you're **disqualified** for the round.

**Everyone:**

- nothing more than 15% faster than normal running or swimming: swiftness potions, Ghost Wolf, travel and aquatic form, Sprint, Dash, Aspect of the Cheetah. The +8% boot enchant is fine
- no mounts, at any speed, and no flight paths
- with a play area: no further from the waypoint than the boundary, and no other zone. The scoreboard shows how far you are, like `142 / 200 yds`, red near the edge. Height doesn't count

**Frozen:** hiders from the end of hiding until they're found, and seekers while their screen is black. You get 1 second to come to a stop, and wherever you stop is your spot. Turning, looking around and jumping in place are fine; walking more than 2 yards off your spot is a strike:

1. YOU MOVED, with 5 seconds to stop. Still moving when it ends is a DQ.
2. The same, with 3 seconds.
3. Disqualified straight away.

A strike is used up even if you stop in time, and wherever you stop is your new spot.

**Hiders:**

- no stealth, Shadowmeld, invisibility potions or cloaking devices
- no going into an instance

**Seekers:** a hider can only be targeted by clicking their character. Targeting one any other way (`/tar`, macros, raid frames, `/assist`), setting one as focus, or following one gives the warning, and is never a find. So does still having a hider targeted when hiding starts. A find from clearly further than 5 yards is refused by the hider's addon. While you're being warned for anything, you can't find anyone.

**Disqualified** players are announced as "disqualified: rule violation", listed on everyone's scoreboard as DQ'd, and can't win. Everything stays hidden for them until the round ends. Everyone else's game puts them on its ignore list, so they sit the round out in silence. They come off it as soon as the round ends, is stopped, or the DQ is undone, even after a crash. Anyone you had already ignored yourself stays ignored. If your ignore list is full, they're skipped.

If the last hider is disqualified, the seekers win. If the last seeker is, or leaves the raid, the hiders still hidden win straight away, and nobody is ignored.

Dying makes a hider a seeker, announced as "died and is now a seeker", not as a rule violation. Logging out or turning the addon off does the same after a minute.

It can't catch voice chat tips, second accounts, or someone who edits the addon. Ignoring only silences the game's own chat, not Discord.

## How it works

There's no referee. Each player's addon has the final word on that player, and every change has a number, so the newest wins on every screen. If a found hider's addon doesn't answer within 3 seconds, the find counts anyway. One addon posts to chat: the raid leader's, or the next one in line if they leave.

The times and distances are in `Config.lua`. If you change one, raise `PROTOCOL` too, and give everyone the new copy.

## Check in game

The tests can't check these. Try them in your next round:

- [ ] Pings are off during a round, and back after
- [ ] Pet, minion and NPC names hide and come back
- [ ] A disqualified player is ignored by everyone, and taken off after the round
- [ ] Someone you'd already ignored stays ignored after a round
- [ ] Ghost Wolf, travel form and a swiftness potion each give the speed warning; the boot enchant doesn't
- [ ] Falling off something high doesn't give the speed warning
- [ ] A seeker with a target can't ready up until they clear it
- [ ] The music slider changes the music during a round
- [ ] New round opens the ready check for everyone
- [ ] The haunted look: red titles in the spooky font, the glow, the eyes
- [ ] Drop waypoint shows everyone the Waypoint box, and the distance counts up as you walk away
- [ ] Walking past the boundary gives OUT OF BOUNDS
- [ ] FREEZE IN PLACE shows, and walking off your spot gives the strikes
- [ ] Turning and jumping in place don't give a strike
- [ ] Seekers get a strike for walking during the black screen
- [ ] Hot or cold glows blue far away and red up close
- [ ] Messages from every raid member are still accepted (the sender check doesn't drop real ones)
- [ ] A normal find from up close isn't refused

## Tests

They run several copies of the real addon against a stand-in for the game, with late, lost and repeated messages.

```powershell
python -m pip install pytest lupa
python -m pytest tests
```
