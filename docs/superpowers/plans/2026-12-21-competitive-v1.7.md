# Competitive Hide & Seek, step 1 (v1.7.0) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the cheap anti-cheat holes, make hiders (and seekers in the dark) freeze in place with three strikes, add the hot-or-cold glow for seekers in the last minute, and cut seeking to 5 minutes.

**Architecture:** Everything stays referee-free: each check runs on the addon of the player it concerns (the receiver checks a message's real sender; the found hider checks the finder's distance; each player's own `Watch` enforces freeze). Freeze lives in `Watch.lua` beside the other rules. Hot or cold is a new `HotCold.lua` that only reads state; the on/off choice rides in the `TEAM` message so everyone in a round agrees.

**Tech Stack:** Lua 5.1 (WoW Forever, `## Interface: 16001`); pytest + lupa against `tests/wow_stub.lua` (`python -m pytest tests`).

**Spec:** `docs/superpowers/specs/2026-12-21-competitive-hide-and-seek-design.md` (this plan is the spec's "Building it" step 1; matches, scoring and the scoreboard are step 2, v1.8.0, planned separately).

## Global Constraints

- Version 1.6.0 → **1.7.0** (`HideNseek.toc`, README "1.7.0 or newer"); `C.PROTOCOL` 5 → **6**.
- `C.SEEK_TIME = 300` (5 minutes); hiding stays 30. `tests/raid.py`: `SEEK = 300`.
- DQ announcement: `"<Name> is disqualified: rule violation (<reason words>)"`. No message says "cheated" any more.
- New config: `FIND_SLACK = 3`, `FREEZE_YARDS = 2`, `STRIKES = { 5, 3 }`, `FREEZE_SHOW = 3`, `HOT_TIME = 60`, `HOT_FAR = 100`, `HOT_NEAR = 20`.
- Unknown positions never cause a refusal, a strike by distance, or a glow. Another map counts as infinitely far.
- No referee: no addon decides another player's role except through the existing claim and `FORCE` paths.
- Every addon message stays ≤ 245 characters (`test_a_full_raid_with_a_far_away_area_still_starts`).
- Code comments and README in the project's existing plain style.

## Review Focus

- A hider who was found a moment ago (others still hold a pending claim against them) finds someone else: the find must count, not be dropped as "not a seeker". (Task 3: `test_a_hider_found_a_moment_ago_can_find`)
- The game reports the sender as `Name-Realm`, `Name`, or with a space: real messages must not be dropped. (Task 2: `test_sender_spellings_are_all_accepted`)
- Jumping, turning or falling in place (speed above 0, position unchanged) must not strike a frozen hider. (Task 4: `test_jumping_in_place_is_not_moving`)
- A far-away claim is refused, and the same seeker walking up and clicking afterwards still finds them. (Task 3: `test_a_find_from_far_away_is_refused`)
- A frozen hider who reloads mid-round must not get a strike for the reload. (Task 4: `test_a_reload_is_not_a_strike`)

---

### Task 1: Wording, 5-minute seeking, version

**Files:**
- Modify: `Announce.lua` (`Announce.Change`), `Config.lua`, `HideNseek.toc`, `README.md`
- Test: `tests/raid.py`, `tests/test_addon.py`

**Interfaces:**
- Produces: `Announce.Change(name, reason, byName, role)` returns `name .. " is disqualified: rule violation (" .. CHEATS[reason] .. ")"` for a cheat reason. Later tasks add reasons to `CHEATS`.

- [ ] **Step 1: Update the tests to the new wording and time**

In `tests/raid.py`: `HIDE, SEEK, SETTLE = 30, 300, 5`.
In `tests/test_addon.py`: `DQ = "P1 Og is disqualified: rule violation ({})"`; every literal `"<Name> cheated (<words>) and is disqualified!"` becomes `"<Name> is disqualified: rule violation (<words>)"`; every `raid.about("cheated")` becomes `raid.about("disqualified")`. Add:

```python
def test_seeking_lasts_five_minutes():
    raid = Raid()
    raid.seek()
    assert 295 <= raid.lead.ns.Round.Left(raid.lead.round, raid.lead.ns.Game.Now()) <= 300
    assert raid.lead.ns.Config.PROTOCOL == 6
```

- [ ] **Step 2: Run the tests and see them fail**

Run: `python -m pytest tests -q`
Expected: FAIL in the DQ-wording tests and `test_seeking_lasts_five_minutes`.

- [ ] **Step 3: Change `Announce.Change`, `Config.lua` (`PROTOCOL = 6`, `SEEK_TIME = 300`) and the toc (`## Version: 1.7.0`)**

README: seekers have **5 minutes**; "1.7.0 or newer"; the rules section says players are "announced as disqualified (rule violation)" and drop the sentence about the word "cheated" (dying is announced as "died and is now a seeker").

- [ ] **Step 4: Run the tests and see them pass**

Run: `python -m pytest tests -q`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add Announce.lua Config.lua HideNseek.toc README.md tests
git commit -m "Five-minute seeking, and 'disqualified: rule violation' instead of 'cheated' (1.7.0)"
```

---

### Task 2: Check who really sent each message

**Files:**
- Modify: `Core.lua` (`on.CHAT_MSG_ADDON`), `Game.lua` (`Game.Receive`), `Roster.lua`
- Test: `tests/raid.py` (`Raid.post`, `Raid.deliver`, new `Raid.forge`), `tests/test_addon.py`

**Interfaces:**
- Produces: `Roster.FromSender(name: string|nil) -> guid|nil`: the one raid member whose name matches, else nil (no match, or more than one).
- Produces: `Game.Receive(text, from)`. `from` is the game's sender name (may be nil).
- Produces (tests): `Raid.forge(text, name)` delivers `text` to every client as if sent by a player whose game name is `name`.

- [ ] **Step 1: Teach the pretend raid to pass the sender name**

`Raid.post` stores the author's game name with each piece of mail: `f"{member['first']}-{member['surname']}"` for the posting client. `Raid.deliver` fires `CHAT_MSG_ADDON("HideNseek", text, "RAID", name)`. `Raid.forge(text, name)` queues `text` for every client with that name, delivered on the next `run`.

- [ ] **Step 2: Write the failing tests**

```python
def claim_text(raid, by, hider):
    """The CLAIM message `by` would send for `hider`."""
    r = raid[hider].round
    return ";".join(["CLAIM", str(raid.lead.ns.Config.PROTOCOL), r.id, raid.ids[by], raid.ids[hider],
                     str(r.players[raid.ids[hider]].rev), str(int(raid.server))])


def test_a_forged_sender_is_ignored():
    raid = Raid()
    raid.seek()
    raid.near(0, 1)
    raid.forge(claim_text(raid, 0, 1), "P3-Og")  # P3 pretends to be the seeker
    raid.run(5)
    assert raid.agreed() == (3, 1) and not raid.about("found")
    raid.forge(claim_text(raid, 0, 1), "P0-Og")  # the same words from the real seeker count
    raid.run(5)
    assert raid.agreed() == (2, 2)


@pytest.mark.parametrize("name", ["P0", "P0 Og", "P0-Og", "p0-og", "Stranger-Elsewhere"])
def test_sender_spellings_are_all_accepted(name):
    raid = Raid()
    raid.seek()
    raid.near(0, 1)
    raid.forge(claim_text(raid, 0, 1), name)  # an unknown name is accepted too: being strict could break games
    raid.run(5)
    assert raid.agreed() == (2, 2)
```

- [ ] **Step 3: Run them and see them fail**

Run: `python -m pytest tests -q -k "forged or spellings"`
Expected: `test_a_forged_sender_is_ignored` FAILS (the forged claim counts).

- [ ] **Step 4: Implement**

`Core.lua`: `on.CHAT_MSG_ADDON(prefix, text, channel, sender)` passes `ns.Plain(sender)` as `from`.
`Roster.FromSender`: compare after lowercasing and removing spaces and `-`, against each member's first name, first name + surname (from `readName`'s parts), and `GetUnitName(unit, true)`. Exactly one member matching → their GUID.
`Game.Receive(text, from)`: after reading the message, `local real = Roster.FromSender(from)`; if `real` and `real ~= sender`, drop the message.

- [ ] **Step 5: Run all the tests and see them pass**

Run: `python -m pytest tests -q`
Expected: all pass.

- [ ] **Step 6: Commit**

```bash
git add Core.lua Game.lua Roster.lua tests
git commit -m "Check each message against the sender the game reports"
```

---

### Task 3: Finds: only seekers, the hider checks the distance, none during a warning

**Files:**
- Modify: `Round.lua` (`Round.Claim`), `Game.lua` (`handlers.CLAIM`), `Roster.lua`, `Watch.lua` (`Watch.Tick`), `Config.lua`, `README.md`
- Test: `tests/test_addon.py`

**Interfaces:**
- Consumes: `Raid.forge`, `claim_text` (Task 2).
- Produces: `Roster.Distance(guid) -> yards|math.huge|nil`: from this player to that raid member; `math.huge` on another map; nil if either position is unknown.
- Produces: `Round.Claim(r, hider, rev, by, sent, now)` also returns false unless `by` is a seeker (`Round.Is(r, by, "S")`) or has a claim pending against them (`r.claims[by] ~= nil`, found a moment ago).
- Produces: `C.FIND_SLACK = 3`.

- [ ] **Step 1: Write the failing tests**

```python
def test_only_seekers_can_find():
    raid = Raid()
    raid.seek()
    raid.members[2]["x"] = raid.members[1]["x"] + 2
    raid.sync()
    raid.forge(claim_text(raid, 2, 1), "P2-Og")  # a hider claiming a hider
    raid.run(5)
    assert raid.agreed() == (3, 1)


def test_a_hider_found_a_moment_ago_can_find():
    # P1's own word that they're a seeker can arrive after their first find, on a bad connection.
    raid = Raid()
    raid.seek()
    ns, r, (p0, p1, p2, p3) = raid.lead.ns, raid.lead.round, raid.ids
    now = ns.Game.Now()
    assert not ns.Round.Claim(r, p3, 0, p2, now, now)  # a hider can't find
    assert ns.Round.Claim(r, p1, 0, p0, now, now)  # P0 finds P1: pending here for up to 3 seconds
    assert ns.Round.Is(r, p1, "H")
    assert ns.Round.Claim(r, p2, 0, p1, now, now)  # P1 can already find


def test_a_find_from_far_away_is_refused():
    raid = Raid()
    raid.seek()  # P0 stands 100 yards from P1
    raid.forge(claim_text(raid, 0, 1), "P0-Og")
    raid.run(5)
    assert raid.agreed() == (3, 1) and not raid.about("found")
    raid.catch(0, 1)  # walking up and clicking still works
    raid.run(3)
    assert raid.agreed() == (2, 2)


def test_a_find_just_past_five_yards_is_allowed_for_lag():
    raid = Raid()
    raid.seek()
    raid.near(0, 1, 7)
    raid.forge(claim_text(raid, 0, 1), "P0-Og")
    raid.run(5)
    assert raid.agreed() == (2, 2)


def test_a_far_find_is_accepted_when_the_hider_has_no_position():
    raid = Raid()
    raid.seek()
    raid[1].stub.noPositions = True
    raid.forge(claim_text(raid, 0, 1), "P0-Og")
    raid.run(5)
    assert raid.agreed() == (2, 2)


def test_no_finds_during_a_warning():
    raid = Raid()
    raid.seek()
    raid[0].stub.flags.mounted = True
    raid.run(1)
    raid.catch(0, 1)
    raid.run(2)
    assert raid.agreed() == (3, 1)
    raid[0].stub.flags.mounted = False
    raid.run(2)
    assert raid.agreed() == (2, 2)  # still targeted and close: it counts now
```

Also change `test_duel_range_when_positions_are_hidden` to set `stub.noPositions = True` on **every** client (otherwise P1's addon would see 100 yards and refuse).

- [ ] **Step 2: Run them and see them fail**

Run: `python -m pytest tests -q -k "seekers_can_find or moment_ago or far or warning"`
Expected: `test_only_seekers_can_find`, `test_a_hider_found_a_moment_ago_can_find` (its first line), `test_a_find_from_far_away_is_refused` and `test_no_finds_during_a_warning` FAIL.

- [ ] **Step 3: Implement**

- `Round.Claim`: the seeker check above, before anything else.
- `handlers.CLAIM`: when the claim is good and `hider == Roster.Me()`, read `Roster.Distance(sender)`. Further than `C.FIND_YARDS + C.FIND_SLACK` → `changeMe("H", "refused")` (a new number with the same role wins everywhere, because it's this player's own word) and `ns.Print(("%s's find was refused: they were %d yards away."):format(Roster.Name(sender), yards))` (or "on another continent" for `math.huge`). Otherwise `changeMe("S", "found", sender)` as today. `Announce.Change` returns nil for "refused", so nothing is announced.
- `Watch.Tick`: a tagged hider becomes a find only when `breaking` is nil.
- `Roster.Distance`: built from the same `position` helper `Roster.Within` uses.

README, under "The rules it enforces" for seekers: "A find from clearly further than 5 yards is refused by the hider's addon. While you're being warned for anything, you can't find anyone."

- [ ] **Step 4: Run all the tests and see them pass**

Run: `python -m pytest tests -q`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add Round.lua Game.lua Roster.lua Watch.lua Config.lua README.md tests
git commit -m "Finds: only from seekers, refused from far away, none during a warning"
```

---

### Task 4: Freeze in place

**Files:**
- Modify: `Watch.lua`, `Window.lua` (`WARNINGS`, a new freeze banner), `Blackout.lua` (its text), `Announce.lua` (`CHEATS`), `Config.lua`, `README.md`
- Test: `tests/test_addon.py`

**Interfaces:**
- Produces: `Watch.Strikes() -> number` (this round's strikes for this player).
- Produces: `Watch.Warning()` also returns `"moved", secondsLeft` while a freeze countdown runs. A freeze countdown is shown instead of any other warning.
- Produces: reason `"moved"`: `CHEATS.moved = "moved while frozen"`, `WARNINGS.moved = "YOU MOVED"`.
- Produces: frame `HideNseekFreeze` with font string `HideNseekFreezeText` = `"FREEZE IN PLACE"`.
- Produces (tests): `to_seeking(raid)` runs to the first tick of seeking.

**Rules:**
- Frozen: hiders during `"seeking"`, and seekers during `"hiding"`.
- Walked off your spot: further than `C.FREEZE_YARDS` from it, flat (x, y). Without a position: `GetUnitSpeed("player")` first value above 0.
- The spot is set at the first frozen tick, and again whenever a countdown ends without a DQ.
- Strike n (1 or 2) starts a countdown of `C.STRIKES[n]` seconds. When it ends, moving at that moment (speed above 0) means `ns.Game.Break("moved")`, and otherwise the spot moves to where they are. Strike 3 is `ns.Game.Break("moved")` straight away. Walking during a countdown adds no strikes.
- Strikes are counted per round ID, so `Watch.Reset` (which runs on every phase or role change) doesn't clear them. The spot does clear on `Watch.Reset`, so a reload or role change starts with a fresh spot.

- [ ] **Step 1: Write the failing tests**

```python
def move(raid, i, dx, speed=7):
    raid.members[i]["x"] += dx
    raid.sync()
    fast(raid[i], current=speed)


def to_seeking(raid):
    """Runs to the first tick of seeking, so timings from its start are exact."""
    while raid.lead.phase != "seeking":
        raid.run(STEP)


def test_freeze_in_place_shows_for_hiders():
    raid = Raid()
    to_seeking(raid)
    raid.run(0.4)
    assert raid[1].g.HideNseekFreeze.shown and raid[1].g.HideNseekFreezeText.text == "FREEZE IN PLACE"
    assert not raid[0].g.HideNseekFreeze.shown
    raid.run(3.5)
    assert not raid[1].g.HideNseekFreeze.shown


def test_moving_gives_three_strikes():
    raid = Raid()
    raid.seek()
    move(raid, 1, 3)
    raid.run(1)
    assert raid[1].g.HideNseekAlertText.text.startswith("YOU MOVED") and raid[1].ns.Watch.Strikes() == 1
    fast(raid[1], current=0)
    raid.run(5)
    assert raid[1].role == "H" and not raid[1].g.HideNseekAlert.shown
    move(raid, 1, 3)
    raid.run(1)
    rule, left = raid[1].ns.Watch.Warning()
    assert raid[1].ns.Watch.Strikes() == 2 and rule == "moved" and left <= 3  # 3 seconds this time
    fast(raid[1], current=0)
    raid.run(3)
    move(raid, 1, 3)
    raid.run(1)
    assert raid[1].role == "D"
    assert "P1 Og is disqualified: rule violation (moved while frozen)" in raid.said


def test_still_moving_when_the_countdown_ends_disqualifies():
    raid = Raid()
    raid.seek()
    move(raid, 1, 3)
    raid.run(5.5)
    assert raid[1].role == "D"


def test_jumping_in_place_is_not_moving():
    raid = Raid()
    raid.seek()
    move(raid, 1, 1.5)  # a little drift and a jump: speed above 0, still on the spot
    raid.run(6)
    assert raid[1].ns.Watch.Strikes() == 0 and raid[1].role == "H"


def test_without_positions_any_movement_is_moving():
    raid = Raid()
    raid.seek()
    raid[1].stub.noPositions = True
    fast(raid[1], current=7)
    raid.run(1)
    assert raid[1].ns.Watch.Strikes() == 1


def test_hiders_may_move_while_hiding_and_found_hiders_may_move():
    raid = Raid()
    move(raid, 1, 30)
    raid.run(2)
    assert raid[1].ns.Watch.Strikes() == 0
    fast(raid[1], current=0)
    raid.seek()
    raid.catch(0, 1)
    raid.run(2)
    move(raid, 1, 30)
    raid.run(6)
    assert raid[1].role == "S" and raid[1].ns.Watch.Strikes() == 0


def test_seekers_are_frozen_in_the_dark():
    raid = Raid()
    assert "Stay where you are" in raid.lead.g.HideNseekBlackout.text.text
    move(raid, 0, 3)
    raid.run(1)
    assert raid.lead.ns.Watch.Strikes() == 1


def test_a_reload_is_not_a_strike():
    raid = Raid()
    raid.seek()
    raid.log_in(1, raid.log_out(1))
    raid.run(3)
    assert raid[1].ns.Watch.Strikes() == 0 and raid[1].role == "H"
```

Move the two boundary tests that walk a hider out during seeking into hiding, where hiders may walk: in `test_going_out_of_bounds_warns_then_disqualifies` and `test_coming_back_in_time`, delete `raid.seek()`.

- [ ] **Step 2: Run them and see them fail**

Run: `python -m pytest tests -q -k "freeze or strike or moving or jumping or frozen or reload_is_not"`
Expected: FAIL (`Watch.Strikes` is nil, no `HideNseekFreeze`).

- [ ] **Step 3: Implement the rules above**

- `Watch.lua` holds the freeze state, called from `checkPlayer` before `brokenRule`.
- `Window.lua`: the banner shows while `Game.Phase() == "seeking"`, `Game.MyRole() == "H"`, and `Round.Left(...) > C.SEEK_TIME - C.FREEZE_SHOW`. It's big blue letters (about 0.35, 0.65, 1), above the black screen like the alert.
- `Blackout.lua`: `"The hiders are hiding\nStay where you are\n" .. left`.

README:
- Freeze goes in "The rules it enforces" (hiders after the 30 seconds, seekers during the black screen, the three strikes).
- Add to "Check in game": `- [ ] FREEZE IN PLACE shows, and walking off your spot gives the strikes` and `- [ ] Turning and jumping in place don't give a strike`.

- [ ] **Step 4: Run all the tests and see them pass**

Run: `python -m pytest tests -q`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add Watch.lua Window.lua Blackout.lua Announce.lua Config.lua README.md tests
git commit -m "Freeze in place: hiders after hiding, seekers in the dark, three strikes"
```

---

### Task 5: Hot or cold

**Files:**
- Create: `HotCold.lua` (add to `HideNseek.toc` after `Window.lua`)
- Modify: `Game.lua` (`Game.Open`, `sendTeam`, `handlers.TEAM`, setting), `Window.lua` (lobby toggle), `Core.lua` (refresh job), `Config.lua`, `README.md`
- Test: `tests/test_addon.py`

**Interfaces:**
- Consumes: `Roster.Distance(guid)` (Task 3); test helper `to_seeking(raid)` (Task 4).
- Produces: `Game.HotCold() -> boolean` (saved per character in `db.hotCold`; nil means on) and `Game.SetHotCold(on)`.
- Produces: `r.hot` (boolean), set by `Game.Open` from the setting. `TEAM` carries it as `1`/`0` right after the area field, in the header used to size the pieces as well.
- Produces: `HotCold.Color(yards) -> r, g, b`: blue `(0.2, 0.45, 1)` at `C.HOT_FAR` or more, red `(1, 0.1, 0.1)` at `C.HOT_NEAR` or less, blended in a straight line between.
- Produces: `HotCold.Nearest() -> yards|nil`: the closest player still hiding (`Round.Is(r, guid, "H")`), nil if none can be measured.
- Produces: frame `HideNseekHotCold`, a glow on the screen's edges, refreshed with the 0.2-second jobs. Shown only when `r.hot`, `Game.MyRole() == "S"`, `Game.Phase() == "seeking"`, `Round.Left(...) <= C.HOT_TIME`, and `HotCold.Nearest()` isn't nil.
- Produces: lobby button `HideNseekHotColdButton`, "Hot or cold: on" or "Hot or cold: off". For leaders and assistants, outside a round.

- [ ] **Step 1: Write the failing tests**

```python
def test_hot_or_cold_colours():
    hc = Raid(start=False).lead.ns.HotCold
    colour = lambda yards: [round(v, 3) for v in hc.Color(yards)]
    assert colour(150) == colour(100) == [0.2, 0.45, 1]
    assert colour(20) == colour(5) == [1, 0.1, 0.1]
    assert colour(60) == [0.6, 0.275, 0.55]


def test_hot_or_cold_in_the_last_minute_for_seekers():
    raid = Raid()
    to_seeking(raid)  # from Task 4
    raid.run(SEEK - 62)
    assert not raid.lead.g.HideNseekHotCold.shown
    raid.run(3)
    assert raid.lead.g.HideNseekHotCold.shown and raid.lead.ns.HotCold.Nearest() == 100
    assert not raid[1].g.HideNseekHotCold.shown  # hiders never see it


def test_hot_or_cold_needs_positions():
    raid = Raid()
    to_seeking(raid)
    raid.lead.stub.noPositions = True
    raid.run(SEEK - 58)
    assert not raid.lead.g.HideNseekHotCold.shown


def test_hot_or_cold_can_be_turned_off_for_the_round():
    raid = Raid(start=False)
    raid.lead.slash()
    raid.lead.stub.click("HideNseekHotColdButton")
    raid.run(1)
    assert raid.lead.g.HideNseekHotColdButton.text == "Hot or cold: off"
    raid.open()
    raid.ready()
    raid.run(3)
    assert raid[2].round.hot is False
    to_seeking(raid)
    raid.run(SEEK - 58)
    assert not raid.lead.g.HideNseekHotCold.shown
```

- [ ] **Step 2: Run them and see them fail**

Run: `python -m pytest tests -q -k hot_or_cold`
Expected: FAIL (`HotCold` is nil).

- [ ] **Step 3: Implement as in the Interfaces block**

Draw the glow the way `ns.Glow` draws its gradient, one texture per edge with its colour set from `HotCold.Color`. Its strata and level put it under the alert and above the world.

README:
- Hot or cold goes under "Play" (the lobby toggle, seekers only, the last minute, blue far, red close).
- Add to "Check in game": `- [ ] Hot or cold glows blue far away and red up close`, `- [ ] Messages from every raid member are still accepted (the sender check doesn't drop real ones)`, `- [ ] A normal find from up close isn't refused`, and `- [ ] Seekers get a strike for walking during the black screen`.

- [ ] **Step 4: Run all the tests, including the 40-player message-size test, and see them pass**

Run: `python -m pytest tests -q`
Expected: all pass. `test_a_full_raid_with_a_far_away_area_still_starts` still proves every message is 245 characters or fewer.

- [ ] **Step 5: Build the zip and check HotCold.lua is in it**

Run: `powershell -File package.ps1; python -c "import zipfile; print(sorted(zipfile.ZipFile('HideNseek.zip').namelist()))"`
Expected: the list includes `HideNseek/HotCold.lua` and `HideNseek/HideNseek.toc`.

- [ ] **Step 6: Commit**

```bash
git add HotCold.lua HideNseek.toc Game.lua Window.lua Core.lua Config.lua README.md tests
git commit -m "Hot or cold: a glow for seekers in the last minute, blue far and red close"
```
