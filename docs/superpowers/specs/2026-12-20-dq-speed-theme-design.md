# HideNseek: disqualifying cheaters, speed limits, and the haunted look

Status: designed 2026-12-20, after the first test with friends. Changed 2026-12-21 by the owner: no
stalemate (no seekers left means the hiders win), and clicking Ready with a target shows CLEAR YOUR TARGET. Builds on
`2026-12-19-hidenseek-design.md`, and changes it where this says so.

Points marked **(my call)** were not decided by the owner. They are proposals and easy to change.

## Why

The first test worked. The owner and friends found the gaps a real game shows:

- Cheating is too cheap. A hider who cheats just becomes a seeker, and a seeker who cheats is only named in
  chat. The owner wants cheaters out of the round and silenced, as a penalty: they sit it out in silence.
- Speed decides hide and seek, and only mounts were banned, and only for hiders.
- Seekers can target a hider before the round starts and keep that target.
- Pings, pet names and NPC names still give things away or clutter the screen.
- Starting the next round means reopening the window. The owner wants a button.
- The windows look plain. The owner wants dark charcoal with red, spooky.

## Goals

- A player who cheats and doesn't stop within 5 seconds is disqualified (DQ'd) for the round: out, unable to
  win, shown as DQ'd on the scoreboard, and ignored by everyone else until the round is over.
- Nobody, hider or seeker, moves more than 15% faster than normal running.
- Nobody starts a round with something targeted.
- Pings, pet and minion names, and NPC names are off during a round.
- A New round button when a round ends.
- A music volume slider on the scoreboard.
- The "Haunted" look (option B in the mockups) on every window and warning.

## Not goals

- Stopping voice chat. A DQ'd player can still talk on Discord. In-game ignore is all an addon can do.
- Catching a speed boost of 15% or less. The +8% boot enchant is fine.
- Anything in the old design's not-goals list.

## What would make it a failure

- Someone left on another player's ignore list after the round, or someone the player had ignored themselves
  taken off it.
- An honest player DQ'd: the warning must come first, every time, and be clear about how to stop.
- Screens disagreeing about who is DQ'd or how the round ended.
- Anything from the old design's failure list.

## Constraints

Everything in the old design's constraints still holds. Also:

- The ignore list is the game's own, stored by the server for each character, and has a size limit.
- Ignoring someone may also stop their addon messages reaching you. Nothing may depend on hearing a DQ'd
  player after they're DQ'd.
- Addons can't clear a target or focus, or stop a `/follow`. The player has to.
- Some game settings may not exist in WoW Forever (pings especially). The existing settings helper already
  skips ones the game doesn't have.
- Raise `PROTOCOL`: rounds now carry a new role, a new ready state and a new result.

## Approaches: silencing a DQ'd player

| | How | Good | Bad |
|---|---|---|---|
| **1 (picked)** | **Real ignore: each addon adds the DQ'd player to its own ignore list and takes them off afterwards** | **Total silence: chat, whispers, speech bubbles, trade and duel requests** | **Changes the player's own list; can be left behind by a crash plus deleting the addon; list size limit; may block their addon messages** |
| 2 | The addon filters their lines out of every chat window | Nothing to clean up; never blocks addon messages | Speech bubbles stay (would need turning off for everyone); trade and duel requests still come |

The assistant recommended 2. The owner picked 1.

Other choices had one sensible way and are described below: speed is checked by the speed the game reports,
not by a list of spells, so boosts nobody thought of are caught too **(my call, owner agreed to the rule)**.

## Disqualifying

### What counts as cheating

Each player's own addon watches that player, as now. Every rule below gives a large 5-second warning with a
countdown, in the haunted style. Stopping in time ends it with nothing announced. Not stopping DQs the
player. A new break gets a fresh 5 seconds, as now.

| Who | Rule | Warning text **(my call)** |
|---|---|---|
| Everyone | Faster than 15% over normal running speed, or swimming speed | SLOW DOWN |
| Everyone | Mounted (any mount, whatever its speed) **(my call: a 0% mount still shows you're mounted, and it was banned before)** | GET OFF YOUR MOUNT |
| Everyone | On a flight path **(my call: it's a speed boost for seekers too)** | NO FLIGHT PATHS |
| Hiders | In an instance | LEAVE THE INSTANCE |
| Hiders | Stealthed | LEAVE STEALTH |
| Hiders | Invisible (potions, cloaking devices, Shadowmeld) | CANCEL YOUR INVISIBILITY |
| Seekers | A hider targeted without clicking them in the world | CLEAR YOUR TARGET |
| Seekers | A hider as focus | CLEAR YOUR FOCUS |
| Seekers | Following a hider | STOP FOLLOWING |

Every rule applies from the start of hiding time, for both sides, including seekers behind the black screen.
Seeker rules used to start with seeking. A seeker who still has a hider targeted when hiding starts gets the
warning at once.

**Speed:** read the run and swim speeds the game reports for the player (not how fast they're actually
moving, so falls and knockbacks don't count). Normal running is 7 yards a second and normal swimming about
4.7. More than 15% over either is a break. Exactly 15% is allowed, so the first rank of the druid cat
speed talent is fine. Swiftness potions, Ghost Wolf, travel and aquatic form, Sprint, Dash and Aspect of the
Cheetah or the Pack are all caught this way. Cat form only counts if it's faster than 15%.

Not checked while the player is dead or a ghost **(my call)**.

**Seeker targeting** changes from an instant callout to a warning. A find still needs a click: targeting a
hider any other way is never a find. The `CAUGHT` message and the 10-second callout gap go away
**(my call)**: only the DQ is announced. A quick click that doesn't clearly match the targeted player stays
"unclear": no find, and no warning either.

**Not cheating, unchanged:** dying makes a hider a seeker. Logging out or turning the addon off makes a hider
a seeker after a minute. Leaving the raid takes a player out.

### What a DQ does

- The player gets a new role, DQ'd. Their own addon makes the change and tells everyone, like any other
  change. Announced: "Thrall cheated (went too fast) and is disqualified!"
- They don't count as a hider or a seeker, can't win, and can't find anyone.
- Everything stays hidden for them until the round ends **(my call: otherwise their minimap would show
  everyone's position)**. Their music carries on.
- Their scoreboard says "You're disqualified."
- Everyone's scoreboard lists them: "DQ'd: Thrall, Jaina".

### Ignoring

- When a player becomes DQ'd, every other player in the round whose addon is on ignores them, unless the
  round just ended because of it (below). That includes players sitting out **(my call: the point is
  silence)**, and an addon catching up after a reload or a late join, which learns of the DQ without
  announcing it.
- Before ignoring, check whether that name is already on the list. If it is, leave it alone and never remove
  it later.
- Write down every name the addon added, in the character's saved data, before adding it. Remove exactly
  those names, and nothing else, when:
  - the round ends, is stopped or is cancelled,
  - the player leaves the round or the raid, or turns the addon off,
  - the DQ is undone,
  - the addon starts up and finds no round running (after a crash or a logout).
- If the list is full or the game refuses, skip it quietly. The game's own "now being ignored" and "no longer
  being ignored" lines in chat are fine.
- Ignore by the name the game gives for that raid unit, with the realm when it gives one. Characters can have
  a surname where a realm would be (see the old design), so this is an in-game check.

### Undo

`/hns undo Name` (leader or assistant) also works on a DQ'd player. It puts them back in the role they had
when they were DQ'd **(my call)**, and everyone takes them off their ignore list. The leader's addon sends
it, so it works even if the DQ'd player's own messages are blocked by the ignore.

### How a round ends

| | Result | Announced |
|---|---|---|
| No hiders left (found, or the last one DQ'd) | Seekers win **(my call for the DQ case)** | as now |
| Time's up, hiders left | Hiders win | as now |
| No seekers left, hiders left | **Stalemate.** Nobody wins, nobody is ignored | "Stalemate! The last seeker was disqualified." (or "...left the raid.") |
| `/hns stop` | Stopped | as now |

Stalemate came from the owner for the last seeker being DQ'd. It also covers the last seeker leaving the
raid **(my call, proposed and not objected to)**. A seeker whose addon has only gone quiet still counts as a
seeker. A stalemate gets no fanfare, like a stopped round **(my call)**. If no hiders and no seekers are
left at once, it's a stalemate **(my call)**. These apply from the start of hiding time.

If the last seeker is DQ'd, nobody adds them to their ignore list at all, rather than adding and removing
them a moment later.

## Before the round: no targets

The ready check gets one more blocking note: `has a target`, for anyone with a target or a focus
**(my call to include focus)**. They clear it themselves (Escape, or `/cleartarget`), and it clears. Like
`in combat`, it blocks the start.

## Hidden during a round, added

Added to what's already hidden, for everyone, saved and put back the same way:

- Pings, if WoW Forever has the ping system (the setting may be called `enablePings`; check in game).
- Names over friendly pets, minions, guardians and totems, and their nameplates.
- NPC names: friendly, hostile, interactive, special and non-combat creatures.

## New round button

When a round is over, the scoreboard shows **New round** to the raid leader and assistants. It does exactly
what Open ready check does: new random teams, and the ready check pops up for everyone. Players marked as
sitting out stay sitting out, as now. If it can't start (not in a raid, in an instance, and so on), it says
why in chat, as now.

## Music slider

Under the scoreboard, a **Music** slider from 0 to 100%, starting at 30%. It sets how loud this player's
music is during rounds, and changes it straight away. Saved for each character. It only moves the music:
sound effects stay at the `VOLUME` in `Config.lua` **(my call: the owner asked for music)**. The fade into
the last 30 seconds scales from the slider's level. The player's own sliders still come back after the round.

## The haunted look

Option B from the mockups, for the lobby, the scoreboard, the black screen's text and the big warnings:

- Charcoal panels, darker at the edges, with a faint red glow at the top and around the border.
- Titles and the clock in glowing red, in the game's quest-title font (`Fonts\MORPHEUS.TTF`).
- A pair of glowing red eyes under the scoreboard's title.
- Red buttons with a dark red fill. Hiders' text stays pale; seekers' text red.
- The role line in italic grey-pink.
- Warnings in large glowing red.

The mockup is in `.superpowers/brainstorm/` (not committed). It's a guide, not a pixel spec: the builder
picks textures and sizes that work in game.

## Left to the builder

- How the DQ role and stalemate result are stored and sent, within the existing "highest rev wins" scheme.
- Exact text of announcements and warnings, keeping the meaning above.
- Textures, glow, and layout of the haunted look.
- Tests: extend the stand-in game (`tests/wow_stub.lua`) with speed, the ignore list and the new settings,
  and cover DQ, ignore clean-up (including after a reload), stalemate, undo of a DQ, and `has a target`.
- README: rules, the speed limit, DQ and ignore, stalemate, the slider, New round, and new in-game checks.

## Check in game

The tests can't check these:

- [ ] The ping setting exists and turns pings off, and comes back after
- [ ] Pet, minion and NPC names hide and come back
- [ ] Ignore works on a raid member, by the name the addon uses, and is removed after the round
- [ ] Someone you'd already ignored stays ignored after a round
- [ ] Ghost Wolf, travel form and a swiftness potion each give the speed warning; the boot enchant doesn't
- [ ] Falling off something high doesn't give the speed warning
- [ ] A seeker with a target can't ready up until they clear it
- [ ] The slider changes the music during a round
- [ ] New round opens the ready check for everyone
