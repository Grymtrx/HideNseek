# HideNseek: the play area

Status: designed and approved 2026-12-21. Builds on `2026-12-20-dq-speed-theme-design.md`.

Points marked **(my call)** were not decided by the owner.

## Why

Hiders can go anywhere on foot, so a round can spread over a whole zone. The owner wants a boundary: a middle
point and a distance, with everyone's distance shown, and leaving it treated like any other rule.

## Approach

One sensible way: each player's addon reads its own exact position (`UnitPosition`, as finds already do) and
measures the distance to a saved middle point. Not considered further: an NPC as the middle (addons can't read an
NPC's position), a `/wm` world marker (the owner found it annoying; addons can't read one either), map
coordinates (less exact).

## Design

- **Setting it:** the raid leader or an assistant, outside a round, gets a **Drop waypoint** button and a
  **Boundary [ ] yds** box in the lobby. The waypoint is where they stand when they click. Both are saved for that
  character until changed. An empty box means no boundary. Less than 20 yards is refused **(my call)**. The lobby
  says what's set.
- **Sharing it:** the ready check carries the waypoint and boundary (in the team list, so late joiners and
  reloads get it too). A round without both has no boundary.
- **Ready check:** anyone outside shows `out of bounds`, which blocks the start **(my call)**.
- **The rule:** from the start of hiding, for hiders and seekers: further than the boundary, or in another zone
  (map), gives OUT OF BOUNDS with 5 seconds to get back, then a DQ: "Name cheated (went out of bounds) and is
  disqualified!" Owner's decision.
- **Scoreboard:** "142 / 200 yds", red in the last 10% **(my call)**. "? / 200 yds" when the position is
  unknown.
- **Unknown position:** never checked, never a DQ **(my call)**.
- Height isn't counted: a flat circle.
- Raise `PROTOCOL`.

## Check in game

- [ ] Drop waypoint works, and the distance counts up as you walk away
- [ ] Walking past the boundary gives OUT OF BOUNDS
