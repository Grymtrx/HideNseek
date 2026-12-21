# Waypoint Box Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (the owner chose Native). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The waypoint reaches everyone the moment it's dropped, a floating box shows each player's distance before the round, and nobody outside the boundary can ready up.

**Architecture:** A new `AREA` message (`map/x/y/yards`, the same text as in TEAM) sets a raid-wide `raidArea` on every addon, accepted only from leaders/assistants and even with the addon off. `Window` draws the box from `Game.RaidArea()` and `Game.DistanceTo()`. The ready check reuses the target pattern: state `"bounds"` + `Game.WaitingOn()`.

**Tech Stack:** Lua 5.1; pytest + lupa.

**Spec:** `docs/superpowers/specs/2026-12-21-play-area-design.md` ("Before the round")

## Global Constraints

- `PROTOCOL` 4 → 5; version 1.5.0 → 1.6.0. Box text "Waypoint: 142 / 200 yds", red (`|cffff4d4d…|r`) when over the boundary; "Waypoint: 142 yds" with no boundary. Alert "OUTSIDE THE BOUNDARY" + "\n230 / 200 yds". Button "Get inside the boundary".

## Review Focus

- A non-leader's AREA must be ignored. (Task 1)
- A player with the addon off still gets the box. (Task 1)
- A reloaded player gets the waypoint back. (Task 1)
- The box never sits on top of the scoreboard. (Task 1: hidden while playing; anchored under the scoreboard when it's showing)
- Leaving the raid clears the box. (Task 1)

### Task 1: Share the waypoint, the box, and Ready outside the boundary

**Files:** `Config.lua`, `Game.lua`, `Window.lua`, `HideNseek.toc`, `README.md`; tests `tests/test_addon.py`.

**Interfaces:** `Game.RaidArea()` → `{ map, x, y, yards, from, id }` or nil (`id` counts up with each new one). `Game.WaitingOn()` may return `"bounds"`. Frames `HideNseekWaypointBox`, `HideNseekWaypointDistance`.

- [ ] Failing tests: `test_dropping_a_waypoint_shows_everyone_their_distance` (also with the addon off), `test_the_box_hides_during_a_round_and_comes_back`, `test_closing_the_box_until_a_new_waypoint`, `test_a_reload_gets_the_waypoint_back`, `test_only_leaders_set_the_waypoint`, `test_leaving_the_raid_clears_the_box`, `test_ready_outside_the_boundary`.
- [ ] Run, expect FAIL. Implement. Run the suite, expect all pass. README. Commit.
