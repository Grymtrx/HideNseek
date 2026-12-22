# HideNseek: competitive Hide & Seek

Status: designed and approved 2026-12-21. Builds on `2026-12-21-play-area-design.md` (v1.6.0).

Points marked **(my call)** were not decided by the owner. Everything else was.

## Why

Game nights are more fun with a scoreboard. The owner wants matches of one or three rounds that end with a
scoreboard and awards. Hiders should freeze where they hide instead of running around. Seekers get a hot-or-cold
clue in the last minute. A few anti-cheat holes get closed so that one edited copy of the addon can't spoil a
night.

This is the first step of a longer roadmap: then an arena builder, then Jailbreak, then **Cartel Arcade**
with several game modes. Only this step is designed here.

## Goals

- **Quick Play** (1 round) and **Classic** (3 rounds) matches, with points per round and a final scoreboard.
- Balanced teams across the rounds of a match.
- Freeze in place for hiders after hiding time, and for seekers during their black screen.
- Hot or cold for seekers in the last minute.
- Five anti-cheat fixes (listed below).

## Non-goals

- Prizes. There are none, and nothing should be framed around them.
- A referee or host whose addon decides results for everyone. Today each player's addon has the final word on
  that player, and every change has a number, so the newest one wins everywhere. That stays.
- Splitting the code into a shared engine and game modes. That happens with Jailbreak, when there are two
  games to design it against.
- Saved arenas, more than one waypoint, sudden death, all-time leaderboards, Discord results, history between
  matches.
- The other anti-cheat ideas: spotting nameplates being turned back on, limits on teleports and blinks, an event
  log, making the ignore list optional, and the duel-range fallback for finds.

## Anti-goals

- One player who is slow or away from the keyboard holds up thirty others.
- Different players' screens show different scores.
- A modified addon can simply report its own score, or find hiders from across the map (where positions work).
  Two gaps are knowingly accepted: an edited hider's addon can refuse to be found, because each addon keeps the
  final word on its own player; and without positions, an edited seeker's finds can't be checked.

## Constraints

- WoW Forever, `## Interface: 16001`. The game allows 255 characters per addon message, ten in a burst, then
  about one a second (`Net.lua`).
- `UnitPosition` is not yet confirmed to work in game. Freeze must still work without it. Hot or cold can't,
  and switches itself off.
- Any change to timing or the message format raises `PROTOCOL`.
- The tests run several copies of the real addon against `tests/wow_stub.lua`. New behaviour gets tests there.

## Approaches considered

- **A. Build beside the current code now, and split it into an engine and game modes with Jailbreak
  (chosen).** Add new files for the match, the scoring, hot or cold and the final scoreboard. Freeze goes into
  `Watch.lua` with the other rules. `Game.lua` and `Round.lua` keep running hide and seek. Trade-off: some of
  this code moves later.
- **B. Split into an engine and game modes first.** Rejected. It means rewriting about 1,000 lines of
  `Game.lua` with only one game to design against. It delays everything players would notice, and it reshuffles
  v1.6.0 before anyone has played it.
- **Scores (my call, explained to the owner):** every addon already ends up agreeing on everyone's role, who
  found them and when. So each one works out everyone's points from that, and needs no extra messages. Rejected
  instead: each player's addon reporting its own score, which would let an edited copy give itself 100 points.

## Design

### Matches

- **Picking.** The lobby gets **Quick Play** and **Classic** choices **(my call: Quick Play is the default)**
  and a **Hot or cold** tick box **(my call: ticked by default)**. They're saved with the starter's character.
- **Times.** Hiding 30 seconds and seeking 5 minutes for both (`SEEK_TIME` drops from 600 to 300).
- **Round 1** starts as today: the leader or an assistant opens the ready check, and *everyone* must be ready.
- **The break, between rounds of Classic only.** It lasts 30 seconds and shows a small results panel: this
  round's points and the running totals. A **Ready** button is on it.
  - When the 30 seconds end, the next round starts by itself.
  - If 90% of the players in the match click Ready first, it starts straight away. The 90% counts players
    who are online and not sitting out, rounded up **(my call)**.
  - Nobody is sat out for not clicking Ready. The usual warnings catch anyone outside the boundary or holding a
    target once the round starts. Offline players and players with no addon sit out, as today.
- **Who deals.** The match starter deals each round's teams and sends them, as with the ready check today. If
  they leave, the next leader or assistant in line (the same order `Game.Speaker` uses) takes over **(my
  call)**.
- **Late joiners** play the rounds that are left. Rounds they missed show `–` and score 0 **(my call)**.
  Someone counts as present for dealing if their addon has been heard from in the last `BEAT` × 2 seconds
  **(my call)**.
- **Stopping.** `/hns stop` during a match stops the whole match **(my call)**. The final scoreboard then shows
  the rounds that finished, titled "2/3 rounds".
- **Nothing blocks the automatic start.** Combat, a target or the addon being off don't hold it up. The usual
  rules apply once it starts **(my call)**.
- **Reloads.** The match, including every finished round's points, is saved in `HideNseekCharDB`. Someone who
  reloads, or joins partway through, asks (`NEED`) and is sent the match so far **(my call)**.
- **Single rounds.** There's no separate single round any more: one round is Quick Play, with a scoreboard at
  the end.

### Teams across rounds

- Round 1 is random, or uses the leader's picks, as today.
- Rounds 2 and 3: the dealer works out how many seekers are needed (`SEEKER_SHARE`, as today). The players who
  have *started* the fewest rounds as a seeker get the seeker spots, and ties are broken at random **(my call:
  this counts starting roles, not time spent seeking)**. With two seekers in five players, everyone seeks at
  least once in a Classic match.

### Scoring

Each player can score up to 100 points per round. Points are worked out on every addon from the round's
shared state when the round ends.

**Players who start as hiders:**

| | Points |
| --- | --- |
| Survival: 80 × the share of seek time they stayed hidden | up to 80 |
| Still hidden when the round ends | +20 |
| Each find after becoming a seeker | +5, at most 10 points a round (owner's decision) |
| Disqualified | 0 for the round |

- Survival time runs from the end of hiding until they were found, died or logged out. It counts up to the end
  of the round, even if the round ended early (everyone found, or no seekers left).
- Dying or logging out keeps the survival points earned so far, with no +20 **(my call)**.
- A hider still hidden when the round ends early because no seekers are left gets the full 80 + 20 **(my call)**.

**Players who start as seekers:**

| | Points |
| --- | --- |
| The share of starting hiders the whole team legitimately found | up to 60 |
| Their own finds against a target | up to 40 |
| Disqualified | 0 for the round |

- "Legitimately found" means found by a click. Deaths, disqualifications and logouts don't count. Finds by hiders
  who became seekers count for the team too **(my call)**.
- The target is the number of starting hiders divided by the number of starting seekers, rounded up **(my
  call)**. Reaching it earns all 40. Fewer earns that share of 40.
- Everyone's total is capped at 100 per round. Rounding is to the nearest whole point **(my call)**.
- A player who is disqualified and then undone (`/hns undo`) is scored as if it never happened.

**Shared state this needs.** Each player's change must carry the time it happened as well as its reason and who
did it: `found` + finder + time. `STATUS`, `FORCE` and the catch-up `TEAM` list must carry all three, so that
late joiners compute the same scores. Today the catch-up list only carries role and number. Who found whom and
when is kept for scoring even after that player changes again, such as a converted seeker being disqualified
later **(my call)**.

**Order on the scoreboard.** Highest total first. Ties are broken by the best single round, then by name **(my
call)**.

### Round highlights

When a round ends, the addon that posts to raid chat posts one line, for example: "Round 2: top score Plushy
(100). Longest hidden: Gwen (4:12). Most finds: Snoz (3)." **(my call: these three)**

### The final scoreboard

![The owner's mockup](2026-12-21-scoreboard-mockup.png)

- It shows after round 1 of Quick Play, or after round 3 of Classic. Everyone sees it.
- The layout follows the owner's mockup:
  - a header: "BOOTY BAY CARTEL", "HIDE & SEEK", and "Championship results · 3/3 rounds" (Quick Play:
    "Results · 1/1 round")
  - a podium: 2nd on the left, 1st in the middle and highlighted as Champion, 3rd on the right
  - a table: Player, R1, R2, R3, Total, with DQ in red and `–` for missed rounds
  - match awards
- It scrolls for big raids. It can be closed. The leader or an assistant gets a **New match** button on it.
- Colours: the gold and brown of the mockup. Titles use the addon's existing haunted font **(my call)**.

**Match awards** (each one only shown if someone earned it):

| Award | Goes to |
| --- | --- |
| Master of Disguise | longest total time hidden |
| The Predator | most finds |
| First Blood | fastest find of the match, counted from the start of seeking |
| Public Enemy | most rule violations: disqualifications, then warnings as a tie-break **(my call)** |
| Untouchable | hid at least once and was never found, killed or disqualified. Everyone who earns it is listed |

Warnings only happen on the player's own screen, so each addon counts its own player's warnings and sends the
count in `STATUS` **(my call)**. It's self-reported, which is acceptable for a joke award.

### Freeze in place

- **Hiders.** When hiding time ends, every hider sees **FREEZE IN PLACE** in big blue letters for 3 seconds.
  From then on they stay frozen until found or the round ends. A found hider becomes a seeker and can move.
- **Seekers** are frozen during their black screen, from the start of hiding **(my call: the black screen's
  text adds "Stay where you are")**.
- **Grace (owner's call):** 1 second (`FREEZE_GRACE`) to come to a stop once frozen. The spot is wherever
  you are when it ends.
- **Moving** means walking off your spot. Turning, looking around and jumping in place are fine.
  - With positions: leaving a circle of 2 yards (`FREEZE_YARDS`) around your spot. Height doesn't count.
  - Without positions: the game says you're moving (`GetUnitSpeed("player")` above 0).
- **Strikes**, counted per player per round:
  1. A warning, "YOU MOVED", with 5 seconds to stop moving. Still moving when it ends means disqualified.
  2. The same, with 3 seconds.
  3. Disqualified straight away.
- A strike is used up even if you stop in time. Wherever you stop becomes your new spot.
- "Still moving" is judged when the countdown ends: moving at that moment means disqualified **(my call)**.
- The disqualification reason is "moved while frozen".

### Hot or cold

- Only for seekers, only in the last 60 seconds, and only if Hot or cold was ticked for the match.
- A glow around the edges of the screen, like the low-health glow but drawn by the addon. It's blue when the
  nearest still-hidden hider is 100 or more yards away, and blends to full red at 20 yards or closer.
- Distance comes from `UnitPosition` for the seeker and each hider. If no hider's position can be read, there's
  no glow **(my call)**.

### Anti-cheat fixes

1. **The real sender.** Each message is checked against the sender name the game reports in `CHAT_MSG_ADDON`.
   It's dropped if that name belongs to a raid member other than the one the message claims to be from. If
   the game's name can't be matched to anyone, the message is still accepted **(my call)**: names on Forever
   come in two parts and the game isn't consistent about joining them, so being strict could break every game.
2. **Only seekers find.** A `CLAIM` is ignored unless its sender is a seeker in that round.
   **The found hider checks the distance** (owner approved). When a claim for this player arrives, their own
   addon reads both positions. If the seeker is clearly further than 5 yards (`FIND_YARDS` + 3 for lag **(my
   call)**), it refuses the find and says it's still hiding, using the final word it already has, so no referee
   is needed. If either position can't be read, the find is accepted, as today.
3. **No finds during a warning.** A seeker who is being warned for any rule can't find anyone until the warning
   clears.
4. **Seekers freeze during the black screen.** This is part of freeze in place above.
5. **Wording.** Raid chat says "Name is disqualified: rule violation (got on a mount)" instead of "Name cheated
   (got on a mount) and is disqualified!".

### Settings

New `Config.lua` values (my call on the names): `SEEK_TIME = 300`, `BREAK = 30`, `BREAK_READY = 0.9`,
`ROUNDS = { quick = 1, classic = 3 }`, `FREEZE_YARDS = 2`, `STRIKES = { 5, 3 }`, `HOT_TIME = 60`,
`HOT_FAR = 100`, `HOT_NEAR = 20`, `FREEZE_SHOW = 3`. `PROTOCOL` is 6 for v1.7.0 and 7 for v1.8.0.

## Building it

In two steps, each one playable on its own **(my call: v1.6.0 hasn't been played yet, so smaller steps make
in-game problems easier to trace)**:

1. **v1.7.0:** the anti-cheat fixes, freeze in place, hot or cold, and 5-minute seek time.
2. **v1.8.0:** matches, the break, team rotation, scoring, highlights, the final scoreboard and awards.

## Check in game

- [ ] FREEZE IN PLACE shows for hiders, and walking off your spot gives the strikes
- [ ] Turning and jumping in place don't give a strike
- [ ] Seekers get a strike for walking during the black screen
- [ ] Hot or cold glows blue far away and red up close
- [ ] Messages from every raid member are still accepted (the sender check doesn't drop real ones)
- [ ] A normal find from up close isn't refused by the hider's distance check
- [ ] A Classic match: the break, starting early at 90% ready, the final scoreboard

## Left to the builder

The file layout within approach A, message formats, the scoreboard's exact sizes, how the edge glow is drawn,
and test structure.
