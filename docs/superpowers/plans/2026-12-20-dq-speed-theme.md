# DQ, Speed Limits and the Haunted Look: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cheaters are warned, then disqualified and ignored for the round; nobody goes more than 15% faster than running; no targets at the ready check; more is hidden; New round button, music slider, and the haunted look.

**Architecture:** A new role `"D"` rides the existing "highest rev wins" scheme in `Round.lua`, so every screen agrees on who is DQ'd and on the new `"stalemate"` result. `Watch.lua` checks one rule list per role, every tick, so a rule broken before or during hiding is caught without needing an event. A new `Silence.lua` keeps the ignore list matching "the DQ'd players in the round I'm playing", reconciled twice a second, so ending, stopping, undo, crashes and turning off all clean up the same way.

**Tech Stack:** Lua 5.1, no libraries. Tests: pytest + lupa, several real copies of the addon against `tests/wow_stub.lua`.

**Spec:** `docs/superpowers/specs/2026-12-20-dq-speed-theme-design.md` (builds on `2026-12-19-hidenseek-design.md`)

## Global Constraints

- Interface 16001. Plain Lua, no libraries. Players are identified by GUID, never by name, except the name handed to the ignore list.
- Warning 5 s (`C.WARNING`), unchanged. Speed limit: more than 15% over run 7 yd/s or swim 4.722 yd/s is a break; exactly 15% is allowed.
- Raise `PROTOCOL` from 2 to 3.
- Never remove a name from the ignore list that this addon didn't add. Record a name in saved data before adding it.
- Nothing may depend on hearing a DQ'd player after their DQ.
- Any value from the game may be a secret value: go through `ns.Ask` / `ns.Plain`.
- Protected frames are never changed in combat. Game settings go through `ns.Settings`, which skips ones the client lacks.
- Copy is plain English, like the existing announcements.

## Review Focus

- A DQ'd raid leader must stop being the speaker, or chat gets two posts or none once others ignore them. (Task 1)
- Someone who reloads mid-round learns of a DQ by catching up: they must ignore without announcing it again. (Task 3)
- A target left over from the last round's find must block the next ready check, and clear as soon as they press Escape. (Task 4)
- On a flight path the reported speed is huge: the warning must say flight path, not speed. (Task 2)
- A hider found during their 5-second warning becomes a seeker and is not DQ'd once they stop. (Task 2)

## Files

| File | Change |
|---|---|
| `Config.lua` | `PROTOCOL = 3`, `RUN_SPEED`, `SWIM_SPEED`, `SPEED_LIMIT` |
| `Round.lua` | Role `"D"`, `player.was`, result `"stalemate"` |
| `Game.lua` | Break → DQ, undo of a DQ, speaker skips DQ'd, `has a target`, silence list, stalemate ending; `CAUGHT` removed |
| `Announce.lua` | DQ and stalemate wording; `Caught` removed |
| `Watch.lua` | One rule check for both roles: speed, mount, flight, hider rules, seeker target/focus/follow |
| `Silence.lua` (new) | Keeps the ignore list in step with a wanted set of names |
| `Roster.lua` | `Roster.IgnoreName(guid)` |
| `Hide.lua` | More settings hidden: pings, pet/minion/NPC names |
| `Sound.lua` | Music level per character |
| `Window.lua` | Warnings, DQ list, stalemate, New round, music slider |
| `Widgets.lua`, `Blackout.lua` | Haunted look |
| `Core.lua` | Load `Silence`, `AUTOFOLLOW_END`, drop nothing else |
| `HideNseek.toc` | `Silence.lua` after `Roster.lua`; version 1.4.0 |
| `tests/wow_stub.lua`, `tests/raid.py`, `tests/test_addon.py` | Stand-ins and tests below |
| `README.md` | Rules, DQ, ignore, stalemate, slider, New round, in-game checks |

---

### Task 1: The DQ role, stalemate, and undo of a DQ

**Files:**
- Modify: `Config.lua`, `Round.lua`, `Game.lua`, `Announce.lua`
- Test: `tests/test_addon.py`

**Interfaces:**
- Produces: role `"D"` (counted as neither side by `Round.Count`; `Round.Is(r, guid, "D")` works). `player.was`: the role a player had when they became `"D"`, set by `Round.Merge` on the change into `"D"`, nil if learned by catching up. `r.result == "stalemate"`. `Game.Break(reason)`: `"died"` → seeker as now; any cheat reason → `"D"`. `Announce.Change(name, reason, byName)` for a cheat returns `"<name> cheated (<words>) and is disqualified!"`. Cheat reasons and words: `speed` "went too fast", `mounted` "got on a mount", `flight` "took a flight path", `instance` "went into an instance", `stealth` "used stealth", `invisible` "went invisible", `target` "targeted a hider without clicking them", `focus` "set a hider as focus", `follow` "followed a hider".

- [ ] **Step 1: Get the tests running, and branch**

Run: `python -m pip install pytest lupa` then `python -m pytest tests -q`
Expected: all pass (the suite as of commit 974ec41). Then `git switch -c dq-speed-theme`.

- [ ] **Step 2: Write the failing tests**

Replace `test_five_second_warning_then_seeker` and `test_invisibility`'s last line; add the rest.

```python
DQ = "P1 Og cheated ({}) and is disqualified!"
STALEMATE = "Stalemate! There are no seekers left, so nobody wins."

# test_five_second_warning_then_disqualified: same steps as the old test, ending with
    assert raid.agreed() == (2, 1)
    assert {c.round.players[raid.ids[1]].role for c in raid.all()} == {"D"}
    assert raid.said.count(DQ.format(words)) == 1
    assert raid[1].hidden()  # still hidden for them until the round ends

# test_invisibility ends with: assert raid.agreed() == (2, 1)

def test_a_dq_cannot_win():
    raid = Raid()
    raid[1].stub.flags.mounted = True
    raid.run(6)
    raid[1].stub.flags.mounted = False
    raid.run(HIDE + SEEK + SETTLE)
    assert raid[2].result() == "hiders" and raid[2].winners() == ["P2 Og", "P3 Og"]

def test_the_last_hider_dq_means_the_seekers_win():
    raid = Raid(count=2)
    raid[1].stub.flags.mounted = True
    raid.run(6)
    assert {c.result() for c in raid.all()} == {"seekers"}

def test_the_last_seeker_dq_is_a_stalemate():
    raid = Raid()
    raid.seek()
    raid.lead.ns.Game.Break("mounted")
    raid.run(2)
    assert {c.result() for c in raid.all()} == {"stalemate"}
    assert raid.said.count(STALEMATE) == 1
    assert FANFARE not in sounds(raid[1])

def test_the_last_seeker_leaving_is_a_stalemate():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid.lead.ns.Game.Break("mounted")
    raid.run(2)
    assert raid.lead.result() is None  # P1 still seeks
    raid.clients.pop(raid.ids[1])  # P1 leaves, as in test_leaving_the_raid
    del raid.members[1]
    raid.sync()
    raid.run(8)
    assert {c.result() for c in raid.all()} == {"stalemate"}

def test_undo_a_dq_gives_back_the_old_role():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid[1].ns.Game.Break("mounted")
    raid[3].ns.Game.Break("stealth")
    raid.run(2)
    assert raid.agreed() == (2, 1)
    raid.lead.slash("undo p1")
    raid.lead.slash("undo p3")
    raid.run(2)
    assert raid[1].role == "S" and raid[3].role == "H" and raid.agreed() == (3, 2)

def test_a_dq_leader_stops_speaking():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid.lead.ns.Game.Break("mounted")
    raid.run(2)
    assert {c.ns.Game.Speaker() for c in raid.all()} == {raid.ids[1]}
```

`FANFARE` and `sounds` are defined further down the file; move them to the top.

- [ ] **Step 3: Run them to make sure they fail**

Run: `python -m pytest tests -q -k "dq or stalemate or disqualified or invisibility"`
Expected: FAIL (roles are `"S"`, no `"stalemate"`).

- [ ] **Step 4: Implement**

- `Config.lua`: `PROTOCOL = 3`.
- `Round.Merge`: when the new role is `"D"` and the old one isn't, set `player.was = old role`.
- `Round.Finish(r, now)`: once started and not over: no seekers → `"stalemate"` (this includes no seekers and no hiders); else no hiders → `"seekers"`; else time's up → `"hiders"`. `r.winners` stays the hiders, so it's empty for a stalemate.
- `Game.Break(reason)`: `changeMe(reason == "died" and "S" or "D", reason)`.
- `Game.Undo`: look in `Round.Guids(r, "S")` with `rev > 0` *and* `Round.Guids(r, "D")`. New role: `player.was or "H"` for a DQ'd player, `"H"` otherwise.
- `Game.Speaker`: skip players whose role is `"X"` or `"D"`.
- `finish("stalemate")`: say `STALEMATE`, and `ns.Sound.Finish(false)` (no fanfare, as for stopped).
- `Announce.lua`: the new `CHEATS` table above and the DQ wording.

- [ ] **Step 5: Run the whole suite**

Run: `python -m pytest tests -q`
Expected: the new tests pass. Fix older tests that assumed a cheating hider becomes a seeker; leave the seeker-targeting tests for Task 2.

- [ ] **Step 6: Commit**

```bash
git add Config.lua Round.lua Game.lua Announce.lua tests/test_addon.py
git commit -m "Cheaters are disqualified; no seekers left is a stalemate"
```

---

### Task 2: One rule check for both sides: speed, mounts, and seekers' targets

**Files:**
- Modify: `Config.lua`, `Watch.lua`, `Game.lua` (remove `Game.Caught`, `handlers.CAUGHT`, `lastCaught`), `Announce.lua` (remove `Announce.Caught`), `Core.lua` (`AUTOFOLLOW_END` → `ns.Watch.StoppedFollowing()`), `Window.lua` (`WARNINGS`)
- Test: `tests/wow_stub.lua`, `tests/raid.py`, `tests/test_addon.py`

**Interfaces:**
- Consumes: `Game.Break(reason)` and the cheat reasons from Task 1.
- Produces: `Config.RUN_SPEED = 7`, `Config.SWIM_SPEED = 4.722`, `Config.SPEED_LIMIT = 1.15`. `Watch.StoppedFollowing()`. `Watch.Warning()` unchanged (reason, seconds left). Warning text in `Window.WARNINGS`: `speed` "SLOW DOWN", `target` "CLEAR YOUR TARGET", `focus` "CLEAR YOUR FOCUS", `follow` "STOP FOLLOWING", others as now.

- [ ] **Step 1: Stand-ins**

`wow_stub.lua`: `function GetUnitSpeed() local s = STUB.speed or {} return s.current or 0, s.run or 7, s.flight or 7, s.swim or 4.722 end`.
`raid.py` `Client`: `def clear_target(self)`: set `stub.target = None`, fire `PLAYER_TARGET_CHANGED`.

- [ ] **Step 2: Write the failing tests**

Replace `test_cheating_by_target_is_called_out_and_never_a_find`, `test_targeted_before_seeking_needs_a_click`, `test_follow_and_focus` and `test_rules_are_for_hiders_only` with:

```python
def fast(client, **speed):
    client.stub.speed = client.lua.table_from(speed)

@pytest.mark.parametrize("kind", ["run", "swim"])
def test_too_fast_on_either_side(kind):
    raid = Raid(count=5, seekers=2)
    raid.seek()
    fast(raid[1], **{kind: 8.2 if kind == "run" else 5.5})  # a seeker
    fast(raid[2], **{kind: 8.2 if kind == "run" else 5.5})  # a hider
    raid.run(4)
    assert raid[1].g.HideNseekAlertText.text.startswith("SLOW DOWN") and raid.agreed() == (3, 2)
    raid.run(3)
    assert raid.agreed() == (2, 1)
    assert "P1 Og cheated (went too fast) and is disqualified!" in raid.said

def test_fifteen_percent_and_falling_are_fine():
    raid = Raid()
    raid.seek()
    fast(raid[1], run=7 * 1.15, swim=4.722 * 1.15, current=60)
    raid.run(8)
    assert raid.agreed() == (3, 1) and not raid[1].g.HideNseekAlert.shown

def test_a_flight_path_is_called_a_flight_path():
    raid = Raid()
    raid[1].stub.flags.taxi = True
    fast(raid[1], run=30)
    raid.run(7)
    assert DQ.format("took a flight path") in raid.said

def test_seekers_may_not_mount_but_may_stealth():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid[1].stub.flags.mounted = True
    raid[0].stub.flags.stealth = True
    raid.run(7)
    assert raid[1].role == "D" and raid[0].role == "S"

def test_the_dead_are_not_checked():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid[1].stub.flags.dead = True
    fast(raid[1], run=10)
    raid.run(7)
    assert raid[1].role == "S"

@pytest.mark.parametrize("how", ["tar", "frame", "camera"])
def test_a_wrong_target_warns_then_disqualifies(how):
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid.near(1, 2)
    raid[1].target(raid.ids[2], how)
    raid.run(4)
    assert raid[1].g.HideNseekAlertText.text.startswith("CLEAR YOUR TARGET")
    assert raid.agreed() == (3, 2)  # never a find
    raid.run(3)
    assert raid[1].role == "D"
    assert "P1 Og cheated (targeted a hider without clicking them) and is disqualified!" in raid.said

def test_clearing_the_target_in_time():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid[1].target(raid.ids[2], "tar")
    raid.run(3)
    raid[1].clear_target()
    raid.run(5)
    assert raid[1].role == "S" and not raid.about("cheated")

def test_targeted_while_the_screen_is_black():
    raid = Raid(count=5, seekers=2)
    raid[1].target(raid.ids[2], "tar")
    raid.run(7)
    assert raid[1].role == "D"

def test_a_target_kept_from_before_the_round():
    raid = Raid(count=5, seekers=2)
    raid[1].stub.target = raid.ids[2]  # no event: it was there all along
    raid.run(7)
    assert raid[1].role == "D"

def test_follow_and_focus():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid[1].stub.fire("AUTOFOLLOW_BEGIN", "P2-Og")
    raid.run(3)
    assert raid[1].g.HideNseekAlertText.text.startswith("STOP FOLLOWING")
    raid[1].stub.fire("AUTOFOLLOW_END")
    raid.run(5)
    assert raid[1].role == "S"
    raid[1].stub.focus = raid.ids[2]
    raid[1].stub.fire("PLAYER_FOCUS_CHANGED")
    raid.run(7)
    assert "P1 Og cheated (set a hider as focus) and is disqualified!" in raid.said

def test_found_during_a_warning_is_found():
    raid = Raid()
    raid.seek()
    raid[1].stub.flags.mounted = True
    raid.run(2)
    raid.catch(0, 1)
    raid[1].stub.flags.mounted = False
    raid.run(6)
    assert raid[1].role == "S" and raid[1].round.players[raid.ids[1]].reason == "found"
```

Keep `test_an_unclear_click_is_neither_a_find_nor_an_accusation` (add: `assert not raid[0].g.HideNseekAlert.shown`) and `test_hiders_may_target_anyone`.

- [ ] **Step 3: Run them to make sure they fail**

Run: `python -m pytest tests -q -k "fast or fifteen or flight or mount or dead or target or follow or found_during"`
Expected: FAIL.

- [ ] **Step 4: Implement in `Watch.lua`**

- `brokenRule(role)` returns the first that holds, in this order: `flight` (`UnitOnTaxi`), `mounted`, `speed` (`GetUnitSpeed`'s 2nd value `> C.RUN_SPEED * C.SPEED_LIMIT + 0.01`, or 4th `> C.SWIM_SPEED * C.SPEED_LIMIT + 0.01`; never the 1st, which includes falling). Hiders only: `instance`, `stealth`, `invisible`. Seekers only: `target`, `focus`, `follow`.
- Seeker `target`: the current target is a hider, and isn't `tagged` (clicked) or `unclear` (a guid kept from `TargetChanged` when `judge` returned `"unclear"`, cleared on the next target change). During hiding nothing can be tagged, so any hider targeted then is a break.
- Seeker `focus`: the focus is a hider. Seeker `follow`: `following` (set by `Watch.Following`, cleared by `Watch.StoppedFollowing`) is still a hider.
- `checkHider` becomes `checkPlayer(role)`: if dead or a ghost (not feigning), a hider breaks with `"died"` and a seeker is skipped. Otherwise the same warning clock as now, ending in `ns.Game.Break(rule)`.
- `Watch.Tick`: `checkPlayer(role)` for `"H"` and `"S"` during `"hiding"` and `"seeking"`.
- `TargetChanged` and `FocusChanged` no longer call out; they only keep `tagged` and `unclear` up to date.

- [ ] **Step 5: Run the whole suite**

Run: `python -m pytest tests -q`
Expected: all pass.

- [ ] **Step 6: Commit**

```bash
git add Config.lua Watch.lua Game.lua Announce.lua Core.lua Window.lua tests/
git commit -m "Speed limit and the same 5-second warning for seekers"
```

---

### Task 3: Ignore DQ'd players until the round is over

**Files:**
- Create: `Silence.lua` (listed in `HideNseek.toc` after `Roster.lua`)
- Modify: `Roster.lua`, `Game.lua`, `Core.lua` (`ns.Silence.Load(HideNseekCharDB)` in `ADDON_LOADED`)
- Test: `tests/wow_stub.lua`, `tests/raid.py`, `tests/test_addon.py`

**Interfaces:**
- Consumes: role `"D"` (Task 1).
- Produces: `Silence.Load(db)`; `Silence.Sync(names)`: `names` is a set `{ [name] = true }`. Adds each wanted name not already ignored, recording it in `db.ignored[name] = true` first; removes each recorded name not wanted (`DelIgnore` only if still ignored), then forgets it. A name already ignored before the addon wanted it is never recorded. A refused add is forgotten. `Roster.IgnoreName(guid)`: `GetUnitName(unit, true)`, or nil. `Game.Tick` ends with `ns.Silence.Sync(wanted)`, where `wanted` holds `IgnoreName` of every `"D"` player other than me when `db.on`, the round is playing (`Game.Playing()`), and I'm in `r.players` (any role, including sitting out); otherwise empty. It runs even when not in a raid.

- [ ] **Step 1: Stand-ins**

`wow_stub.lua`: `STUB.ignored = {}`, `STUB.ignoreCalls = 0`, `STUB.ignoreFull`; `C_FriendList = { AddIgnore, DelIgnore, IsIgnored }` over `STUB.ignored` (`AddIgnore` counts calls and does nothing when `ignoreFull`); `GetUnitName(unit) → first .. "-" .. surname`.
`raid.py`: `Client(..., ignored=None)` copies a dict into `stub.ignored`; `Raid.log_in` passes `dict(client.stub.ignored.items())`, because the ignore list lives on the server.

- [ ] **Step 2: Write the failing tests**

```python
def ignoring(raid, name="P3-Og"):
    return [i for i in range(len(raid.ids)) if raid.ids[i] in raid.clients and raid[i].stub.ignored[name]]

def dq_p3(raid):
    raid[3].stub.flags.mounted = True
    raid.run(6)
    raid[3].stub.flags.mounted = False
    assert raid[3].role == "D"

def test_a_dq_is_ignored_until_the_round_ends():
    raid = Raid(count=5, seekers=2)
    dq_p3(raid)
    assert ignoring(raid) == [0, 1, 2, 4]
    raid.lead.slash("stop")
    raid.run(1)
    assert ignoring(raid) == []

def test_someone_already_ignored_stays_ignored():
    raid = Raid(count=5, seekers=2)
    raid[2].stub.ignored["P3-Og"] = True
    dq_p3(raid)
    raid.run(HIDE + SEEK + SETTLE)
    assert raid.lead.result() == "hiders" and ignoring(raid) == [2]

def test_sitting_out_ignores_too():
    raid = Raid(count=5, seekers=2, start=False)
    for _ in range(2):
        raid.lead.ns.Game.Cycle(raid.ids[4])  # sitting out
    raid.open(2)
    raid.ready()
    raid.run(3)
    dq_p3(raid)
    assert 4 in ignoring(raid)

def test_a_reload_mid_round_keeps_it_quietly():
    raid = Raid(count=5, seekers=2)
    dq_p3(raid)
    raid.log_in(2, raid.log_out(2))
    raid.run(3)
    assert 2 in ignoring(raid) and len(raid.about("disqualified")) == 1

def test_a_crash_cleans_up_at_the_next_login():
    raid = Raid(count=5, seekers=2)
    dq_p3(raid)
    away = raid.log_out(2, crash=True)
    raid.lead.slash("stop")
    raid.run(1)
    raid.log_in(2, away)
    raid.run(2)
    assert 2 not in ignoring(raid)

def test_undo_and_turning_off_take_it_back():
    raid = Raid(count=5, seekers=2)
    dq_p3(raid)
    raid[2].slash("off")
    raid.run(1)
    assert 2 not in ignoring(raid)
    raid.lead.slash("undo p3")
    raid.run(2)
    assert ignoring(raid) == []

def test_a_stalemate_ignores_nobody():
    raid = Raid()
    raid.seek()
    raid.lead.ns.Game.Break("mounted")
    raid.run(2)
    assert all(c.stub.ignoreCalls == 0 for c in raid.all())

def test_a_full_ignore_list_is_skipped():
    raid = Raid(count=5, seekers=2)
    raid[2].stub.ignoreFull = True
    dq_p3(raid)
    assert raid[2].stub.ignoreCalls >= 1 and 2 not in ignoring(raid)
    raid.lead.slash("stop")
    raid.run(1)
    saved = raid[2].g.HideNseekCharDB.ignored
    assert saved is None or not list(saved.keys())
```

- [ ] **Step 3: Run them to make sure they fail**

Run: `python -m pytest tests -q -k "ignore or silence or reload_mid or crash_cleans or stalemate_ignores or undo_and"`
Expected: FAIL (`Silence` missing).

- [ ] **Step 4: Implement `Silence.lua`, `Roster.IgnoreName`, and the call at the end of `Game.Tick`**

Use `C_FriendList.AddIgnore/DelIgnore/IsIgnored` through `ns.Ask`, falling back to the global `AddIgnore/DelIgnore` if `C_FriendList` lacks them. `Game.Tick` must call `Sync` *after* `tickPlaying`, so a stalemate ends the round before anyone would add the last seeker. Move the early `return`s in `Game.Tick` so `Sync` always runs.

- [ ] **Step 5: Run the whole suite**

Run: `python -m pytest tests -q`
Expected: all pass.

- [ ] **Step 6: Commit**

```bash
git add Silence.lua HideNseek.toc Roster.lua Game.lua Core.lua tests/
git commit -m "Ignore disqualified players until the round is over"
```

---

### Task 4: No target at the ready check

**Files:**
- Modify: `Game.lua` (`myState`, `Game.Problem`)
- Test: `tests/wow_stub.lua` (`function UnitExists(unit) return STUB[unit] ~= nil end`), `tests/test_addon.py`

**Interfaces:**
- Produces: ready state `"target"` (sent like `"combat"`), shown as `has a target`, which blocks the start.

- [ ] **Step 1: Write the failing tests**

```python
@pytest.mark.parametrize("unit", ["target", "focus"])
def test_a_target_blocks_the_start(unit):
    raid = Raid(start=False)
    raid[2].stub[unit] = raid.ids[1]
    raid.open()
    raid.ready()
    raid.run(4)
    assert raid.lead.phase == "ready" and raid.lead.ns.Game.Problem(raid.ids[2]) == "has a target"
    raid[2].stub[unit] = None
    raid.run(3)
    assert raid.lead.phase == "hiding"

def test_last_rounds_find_still_targeted_blocks_the_next():
    raid = Raid()
    raid.seek()
    for hider in (1, 2, 3):
        raid.catch(0, hider)
        raid.run(5)
    assert raid.lead.result() == "seekers"
    raid.open()
    raid.ready()
    raid.run(4)
    assert raid.lead.ns.Game.Problem(raid.ids[0]) == "has a target"
    raid.lead.clear_target()
    raid.run(3)
    assert raid.lead.phase == "hiding"
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `python -m pytest tests -q -k "blocks_the"`
Expected: FAIL.

- [ ] **Step 3: Implement**

`myState()`: after `"combat"`, `"target"` if `ns.Ask(UnitExists, "target")` or `ns.Ask(UnitExists, "focus")`. `Game.Problem`: `"target"` → `"has a target"`, blocking. `tickReady` already resends the state twice a second.

- [ ] **Step 4: Run the whole suite**

Run: `python -m pytest tests -q`
Expected: all pass. Older tests that open a new round after a find need `clear_target()` first.

- [ ] **Step 5: Commit**

```bash
git add Game.lua tests/
git commit -m "Clear your target before the ready check"
```

---

### Task 5: Hide pings, pet and minion names, and NPC names

**Files:**
- Modify: `Hide.lua` (`NAMES`)
- Test: `tests/wow_stub.lua` (each new setting at `"1"`, except `UnitNameFriendlyMinionName`, left out to stand for one the client lacks), `tests/test_addon.py`

**Interfaces:**
- Produces: these added to `NAMES`: `enablePings`, `UnitNameFriendlyPetName`, `UnitNameFriendlyGuardianName`, `UnitNameFriendlyTotemName`, `UnitNameFriendlyMinionName`, `nameplateShowFriendlyPets`, `nameplateShowFriendlyGuardians`, `nameplateShowFriendlyTotems`, `nameplateShowFriendlyMinions`, `UnitNameNPC`, `UnitNameHostleNPC` (the game's spelling), `UnitNameInteractiveNPC`, `UnitNameFriendlySpecialNPCName`, `UnitNameNonCombatCreatureName`.

- [ ] **Step 1: Write the failing test**

```python
MORE_HIDDEN = ["enablePings", "UnitNameFriendlyPetName", "UnitNameNPC", "UnitNameHostleNPC",
               "nameplateShowFriendlyPets", "UnitNameNonCombatCreatureName"]

def test_pings_pets_and_npc_names_are_hidden_then_back():
    raid = Raid()
    assert all(raid[1].stub.cvars[n] == "0" for n in MORE_HIDDEN)
    assert raid[1].stub.cvars.UnitNameFriendlyMinionName is None  # not in this client: left alone
    raid.lead.slash("stop")
    raid.run(1)
    assert all(raid[1].stub.cvars[n] == "1" for n in MORE_HIDDEN)
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `python -m pytest tests -q -k pings`
Expected: FAIL.

- [ ] **Step 3: Add the names to `NAMES` in `Hide.lua`**

- [ ] **Step 4: Run the whole suite**

Run: `python -m pytest tests -q`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add Hide.lua tests/
git commit -m "Hide pings, pet names and NPC names during a round"
```

---

### Task 6: Scoreboard: DQ list, stalemate, New round, music slider

**Files:**
- Modify: `Window.lua`, `Sound.lua`
- Test: `tests/wow_stub.lua` (`methods:SetValue(v)` stores `self.value`; `methods:GetValue()` returns it), `tests/test_addon.py`

**Interfaces:**
- Consumes: role `"D"`, result `"stalemate"` (Task 1).
- Produces: `Sound.Level()` → saved `db.musicLevel` or `C.VOLUME`; `Sound.SetLevel(level)` saves it (0 to 1) and, during a round, sets `Sound_MusicVolume` to `("%.2f"):format(level * share)` at once; the fade scales from it; effects stay at `C.VOLUME`. Frames: `HideNseekDQ` (font string, `"DQ'd: <names>"` in `Round.Guids` order, hidden when nobody), `HideNseekNewRound` (button: shown when the phase is `"over"` and `Roster.CanLead(me)`; click → `report(Game.Open())`, then `Window.Open()`), `HideNseekMusic` (slider 0 to 1, step 0.05, labelled Music and its percent; `OnValueChanged(self, value, userInput)` calls `Sound.SetLevel` only when `userInput`). Role line: `"D"` → `"You're disqualified."`; result `"stalemate"` → `"Stalemate! Nobody wins."`.

- [ ] **Step 1: Write the failing tests**

```python
def test_the_scoreboard_lists_dqs_and_stalemates():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid[3].ns.Game.Break("stealth")
    raid.run(2)
    assert raid[2].g.HideNseekDQ.text == "DQ'd: P3 Og" and raid[2].g.HideNseekDQ.shown
    assert raid[3].g.HideNseekRole.text == "You're disqualified."
    for i in (0, 1):
        raid[i].ns.Game.Break("mounted")
    raid.run(2)
    assert raid[2].g.HideNseekRole.text == "Stalemate! Nobody wins."

def test_new_round_button():
    raid = Raid()
    raid.run(HIDE + SEEK + SETTLE)
    assert raid.lead.g.HideNseekNewRound.shown and not raid[1].g.HideNseekNewRound.shown
    raid.lead.stub.click("HideNseekNewRound")
    raid.run(2)
    assert {c.phase for c in raid.all()} == {"ready"} and raid[1].g.HideNseekLobby.shown

def test_music_slider():
    raid = Raid()
    raid.run(1)
    slider = raid[1].g.HideNseekMusic
    slider.scripts.OnValueChanged(slider, 0.5, True)
    assert sliders(raid[1])[2:] == ("0.50", "0.30")
    raid.lead.slash("stop")
    raid.run(1)
    assert sliders(raid[1]) == OWN_SOUND
    assert raid[1].g.HideNseekCharDB.musicLevel == 0.5
```

- [ ] **Step 2: Run them to make sure they fail**

Run: `python -m pytest tests -q -k "scoreboard or new_round_button or music_slider"`
Expected: FAIL.

- [ ] **Step 3: Implement `Sound.Level`, `Sound.SetLevel`, and the three frames in `buildHud`/`refreshHud`**

The slider sits under the role line and DQ list; `hud:SetHeight` grows to fit what's shown. The slider's value is set from `Sound.Level()` when the scoreboard is built.

- [ ] **Step 4: Run the whole suite**

Run: `python -m pytest tests -q`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add Window.lua Sound.lua tests/
git commit -m "Scoreboard: DQ list, stalemate, New round button and music slider"
```

---

### Task 7: The haunted look

**Files:**
- Modify: `Widgets.lua`, `Window.lua` (title and clock fonts, eyes, alert), `Blackout.lua` (text)

**Interfaces:**
- Produces: `ns.RED = { 1, 0.23, 0.23 }` replacing `ns.GOLD` as the accent; `ns.Haunt(fontString, size)` sets `Fonts\MORPHEUS.TTF` at `size` with a red colour and a red shadow (`SetShadowColor(1, 0, 0, 0.6)`, offset 0,0), for titles, the clock, the alert and the black screen's text.

Option B from the mockup, as the spec's "The haunted look" lists it. Values to start from: panel fill `{0.07, 0.07, 0.08}` at 0.95, edge `{0.36, 0.06, 0.06}`; header fill `{0.11, 0.06, 0.07}` and a red line under it; a red glow along the panel's top (a `WHITE8X8` texture with a vertical alpha gradient from 0.25 to 0; use `SetGradient` with `CreateColor` where it exists, else `SetGradientAlpha`, through `pcall`); plain buttons fill `{0.13, 0.10, 0.10}`, edge `{0.30, 0.12, 0.12}`; primary buttons fill `{0.23, 0.05, 0.05}`, hover `{0.35, 0.08, 0.08}`, edge `{0.63, 0.09, 0.09}`, text pale pink. Eyes: two small red dots under the scoreboard title (`Interface\COMMON\Indicator-Red`, or 6×6 red squares if that texture is missing). The role line uses an italic-looking grey-pink colour `{0.79, 0.72, 0.72}`.

- [ ] **Step 1: Restyle `Widgets.lua`, then `Window.lua` and `Blackout.lua`**

- [ ] **Step 2: Run the whole suite**

Run: `python -m pytest tests -q`
Expected: all pass (`test_the_windows` covers that both windows still build and work).

- [ ] **Step 3: Commit**

```bash
git add Widgets.lua Window.lua Blackout.lua
git commit -m "The haunted look: charcoal and glowing red"
```

---

### Task 8: README, version, package

**Files:**
- Modify: `README.md`, `HideNseek.toc` (`## Version: 1.4.0`)

- [ ] **Step 1: Update `README.md`**

The rules section: one list for everyone (speed over 15%, mounts, flight paths), hiders only, seekers only; every rule gives 5 seconds, then a DQ. What a DQ means: out of the round, listed on the scoreboard, ignored by everyone until the round is over, and never someone you'd already ignored. Stalemate. `/hns undo` works on a DQ. The ready check's `has a target`. Hidden list: pings, pet and NPC names. The music slider (the "Music and sounds" section's 30% is now a starting point). New round. Remove "druid forms and Ghost Wolf are fine". Replace the "Check in game" list with the spec's list. Mention that everyone needs 1.4.0.

- [ ] **Step 2: Run the whole suite, then build the zip**

Run: `python -m pytest tests -q` then `powershell -File package.ps1`
Expected: all pass; `HideNseek.zip` holds `HideNseek/Silence.lua`.

- [ ] **Step 3: Commit**

```bash
git add README.md HideNseek.toc
git commit -m "README and version 1.4.0"
```
