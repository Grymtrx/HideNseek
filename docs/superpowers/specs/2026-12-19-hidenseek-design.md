# HideNseek: design

Status: built 2026-12-20, with the play area left out for now.

Points marked **(my call)** were not decided by the owner. They are proposals and easy to change.

## What it is and why

A WoW Forever addon for playing hide and seek with a raid group. It exists because the game's own tools
(minimap, raid frames, `/tar`) make cheating easy. The addon hides those tools, watches for what it can't
hide, and runs the round: ready check, hiding time, finds, score, timer and winners.

## Goals

- Anyone in the raid can play, whatever guild they're in.
- Everyone stays in one raid, so players don't end up on different layers.
- Cheating is blocked where the game allows it, and announced by name where it doesn't.
- The round runs itself once it starts. Nobody has to referee.
- Every player's screen shows the same score, finds and winners.

## Not goals

- Catching voice chat tips, second accounts, or someone editing the addon.
- Moving players between raids. Teams exist only inside the addon.
- Rounds in dungeons, raids, battlegrounds or arenas.
- Catching raid target markers placed on hiders.
- A play area. The owner left it out for now, so hiders can go anywhere on foot. It may come later.
- Stopping hiders from using `/tar` on seekers.

## What would make it a failure

- Honest players being called cheaters.
- A player's minimap, frames or settings staying hidden after a round.
- Screens disagreeing about who was found or who won.

## Constraints

- WoW Forever, interface 16001. Plain Lua, no libraries, like the owner's ChaChaSlide addon.
- Everyone playing must install it.
- Addons can't block `/tar`, change or clear a target, or run in place of a player's key press.
- The game doesn't let addons change protected frames, such as raid frames, during combat.
- Addon messages are rate limited, so keep them small and infrequent.
- Addons reportedly can't read layers any more, so the addon can only warn that a player isn't visible.
- Characters have a first name and a surname, and the game can return the surname where a realm name would
  be. Identify players by GUID, never by comparing names.

## Approaches considered

| | How | Good | Bad |
|---|---|---|---|
| A | The raid leader's addon is the referee | One score, simplest | Finds stall if the leader disconnects |
| **B (picked)** | **No referee: every addon keeps the score** | **Survives anyone leaving** | **More work to keep screens in agreement** |
| C | Only the leader installs it | Nothing to download | Can't hide anything or catch `/tar` |

The assistant recommended A. The owner picked B.

## On and off

Installing the addon changes nothing. It has an on/off switch for each player, and starts off.

- **Turning it on** (`/hns on`, or the On button) saves the player's current settings. Nothing is hidden yet.
- **Hiding time** is the first moment anything is changed.
- **Turning it off**, or the round ending, puts the player's own settings back.
- When someone opens a ready check, players who have it off are asked to turn it on. Clicking Ready does
  that too **(my call)**. Until then they show as `turned off` in the ready check, which blocks the start.
- Turning it off during a round counts as the addon going quiet, so it's treated like logging out.
- It stays on until the player turns it off **(my call)**.

### 1. Setup

The raid leader or an assistant types `/hns` and opens the ready check. Teams are random: two seekers to
three hiders, as near as the numbers allow, and always at least one of each. They can shuffle again, or
click names to change the teams. Every round gets new teams.

Setup is refused in an instance, outside a raid, or while another round is running.

### 2. Ready check

Everyone with the addon gets this window. Each player clicks Ready for themselves.

```
 HIDE & SEEK                 Ready 2/4
 ✓ Bob (seeker)     ✓ Amy
   Dan                Zoe  (no addon)
              [ Ready ]
```

- Notes beside a name: `no addon`, `turned off`, `old version`, `in combat`, or `not nearby` (the starter's game can't
  see them: too far away, or possibly on another layer).
- Hiding time starts by itself once everyone playing has checked in.
- `no addon`, `turned off`, `old version` and `in combat` block the start. `not nearby` is only a warning.
- The starter can click a name to sit that player out, so one AFK player can't block the game. Offline
  players sit out automatically **(my call)**.
- The starter can cancel.
- Anyone who joins the raid after the ready check sits out until the next round **(my call)**.

### 3. Hiding: 30 seconds

- Seekers' screens fade to black with a countdown, then fade back to normal.
- The black screen still covers everything if the player hides their interface or reloads.
- The minimap and the rest of the list below are hidden for everyone.
- Hider rules apply from here on.

### 4. Seeking: 10 minutes

```
 HIDE & SEEK     8:42
 Hiders 11    Seekers 4
```

Hiders can move at any time, on foot.

**A find** needs both of these:

1. The seeker targeted the hider by clicking their character in the world.
2. The seeker is within 5 yards while that hider is still their target. Clicking from further away and
   then running up counts **(my call)**.

Then the announcement goes out, "Zoe has been found by Bob!", and Zoe becomes a seeker straight away.

### 5. The end

- **Time runs out:** the remaining hiders are announced by name as the winners.
- **No hiders left:** the seekers win, announced straight away.
- **Stopped:** the raid leader or an assistant can type `/hns stop`. Nobody wins.

Everything hidden comes back. Windows show the result until closed.

## Hidden from hiding time until the end

For everyone, seekers and hiders alike:

- Minimap
- World map, because it shows raid members as dots
- Raid and party frames
- Friendly nameplates, and the names over friendly players' heads **(names are my call)**

Save each player's settings before changing them and put them back at the end. Never save over them while
they're changed, or the hidden state would become the "original".

Also put them back on every logout and reload, and hide things again at login if the round is still going.
An addon that's been unticked in the AddOns list can't run, so it has to clean up before it stops. If a
logout couldn't do it, put them back at the next login. If the round ends while
a player is in combat, put protected frames back when combat ends.

Frames added by other addons might stay visible. Using them to target a hider still gets called out,
because it isn't a click in the world.

## Rules and calling out

### Hiders

| Not allowed | Includes |
|---|---|
| Mounting | Any mount, and flight paths. Druid travel forms and Ghost Wolf are allowed **(my call)** |
| Entering an instance | Dungeons, raids and battlegrounds. Nobody could find them there **(my call)** |
| Going unseen | Stealth, Prowl, Shadowmeld, invisibility potions, cloaking devices |

Breaking one shows the hider a large 5-second warning with a countdown. If they stop in time, nothing is
announced. If they don't, they're announced and become a seeker. Each new break gets a fresh 5 seconds
**(my call)**.

**Logging out or turning the addon off:** no warning is possible, so they have 60 seconds to come back.
After that they're announced and become a seeker. Leaving the raid is announced and takes them out of the
round.

**Dying:** the hider becomes a seeker. It's announced as a death, not as cheating **(my call)**.

### Seekers

Announced each time, and never counted as a find:

- Targeting a hider any way other than clicking their character: `/tar`, macros, `/assist`, targeting
  keys, and clicks on any interface frame.
- Setting a hider as focus the same way, if the client has focus.
- Using `/follow` on a hider.

The same seeker is announced at most once every 10 seconds, so chat doesn't flood **(my call)**. Seekers
get no other penalty.

If a quick click in the world doesn't clearly match the player who got targeted, it's neither a find nor an
accusation **(my call)**. A hider can run under the mouse mid-click, and honest players come first.

A hider who was already targeted before seeking starts isn't flagged, but must be clicked again to count
**(my call)**.

A seeker whose addon goes quiet for 30 seconds is announced. Their finds can't count, because finds come
from the addon.

### Wrong calls

The raid leader or an assistant can type `/hns undo Name` to make someone a hider again. It's announced
**(my call)**.

## Staying in agreement without a referee

**Each player's own addon has the final word on that player's status.** Nobody votes, and no single player
is needed once the round starts.

1. **The start.** The starter's addon sends the round ID, teams and start time. All later times
   are worked out from that start time using the server clock. After this the starter isn't special.
2. **Status.** Each player has a status (hider, seeker, out), a reason, and a number that goes up with
   every change. The highest number always wins. Each addon sends its own player's status when it changes
   and every 10 seconds, which also repairs missed messages and catches up anyone who reloaded.
3. **Finds.** The seeker's addon checks the click and the distance, then sends a claim to the raid. The
   hider's addon accepts the first claim it receives and sends its new status. It may refuse only if it's
   no longer a hider in this round. The seeker's distance check is the one that counts.
4. **A hider's addon that doesn't answer.** After 3 seconds, every addon accepts the claim. If there were
   several, the earliest sent time wins, then the lowest GUID. Accepting it raises the hider's number by
   one, so the hider's own addon takes the result when it's back.
5. **The last seconds.** A claim counts if it was sent before time ran out. Addons wait 5 seconds after
   0:00 before naming winners, so late messages land.
6. **Players who can't speak for themselves.** Exactly one addon, the *speaker*, makes the call for a
   hider who is offline or silent. The speaker is the raid leader if they're online and in the round, then
   the assistants, then everyone else, in GUID order within each group. Every addon works this out from
   the raid roster, so if the speaker leaves, the next one takes over.
7. **Returning players.** A player who reloads loads the saved round and takes any status for themselves
   that has a higher number. If time has run out, they restore everything.

Accept a status only from the player it's about, from the speaker for an offline or silent player, or from
the leader or an assistant for an undo. Ignore messages from other rounds or from outside the raid.

## Announcements

- Every addon shows the announcement on its own screen, in raid warning style with a sound.
- The speaker also posts it to chat: raid warning if they're the leader or an assistant, otherwise raid
  chat. Only one addon posts, so there are no duplicates.
- Split long winner lists to stay under 255 characters a message.

`/i` isn't used, because it only works in instance groups.

## Music and sounds

Added in 1.3.0, all from the game's own files: Rogue Stealth when hiding begins, Troll Gong when seekers are
released, a shuffled playlist during the round, Headless Horseman's laugh for a find, C'Thun for cheating, a
fade into Zul'Gurub Voodoo for the last 30 seconds, then Horde Victory Fanfare and Loot Gold for the winners.

Music and effects play at 30%. Addons can only move the player's own sliders, so those are saved, borrowed for
the round, and put back after the fanfare. All sound off stays off, and `/hns sound off` opts out
**(my call)**. A stopped round gets no fanfare **(my call)**.

## Commands

| Command | Does |
|---|---|
| `/hns` | Opens the window |
| `/hns on`, `/hns off` | Turns the addon on or off for you. Off restores your settings |
| `/hns sound on`, `/hns sound off` | Music and sounds, for you only |
| `/hns stop` | Ends the round (leader or assistant) |
| `/hns undo Name` | Reverses a wrong call (leader or assistant) |

## What the in-game test showed (2026-12-20, build 1.60.1.71542)

- 17 of 17 real clicks were recognised. None of 7 other ways (`/tar`, `/tar` with the mouse resting on the
  player, raid frame clicks) read as a click.
- Raid members' positions can be read outdoors, to a fraction of a yard. Use them for the find distance.
- The minimap, raid and party frames, nameplates and names hide and come back. The map can be covered.
- The black screen survives the hide-interface key.
- Raid chat, raid warnings and addon messages go out from a timer.
- Flight paths are noticed.
- **Not tested:** hiding during combat, stealth, Shadowmeld, invisibility potions, an ordinary mount.

## Tests for the real addon

Run the real Lua under pytest and lupa with a stand-in for the game, as ChaChaSlide does. The important
tests run several copies of the addon at once and deliver messages late, out of order, twice or not at all.
All copies must end with the same score and winners. Cover:

- two seekers finding the same hider at once
- a claim in the last second
- the leader or the speaker disconnecting
- a reload during hiding time and during seeking
- a hider whose addon never answers

Finish with a short checklist for a real round in game.

## Left to the builder

File layout, message format, how frames are hidden, the exact spell list for going unseen, and the look of
the windows. Match ChaChaSlide's flat dark style. Keep the times and distances together at the top of one
file so they're easy to change.
