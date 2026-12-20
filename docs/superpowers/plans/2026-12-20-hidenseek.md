# HideNseek Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans. The owner asked for it to be built directly, in one session.

**Goal:** The addon described in the spec, playable in WoW Forever.

**Architecture:** `Round.lua` is the whole game state and its rules, with no game calls, so several copies can be tested against each other. `Game.lua` wires it to messages, the roster and the clock. Everything that touches the client (hiding, watching, windows) sits in its own file.

**Tech Stack:** Lua 5.1, no libraries. Tests: pytest + lupa.

**Spec:** `docs/superpowers/specs/2026-12-19-hidenseek-design.md`

## Global Constraints

- Interface 16001. Plain Lua, no libraries.
- Hiding 30 s, seeking 600 s, find range 8 yd, warning 5 s, logged-out hider 60 s, quiet seeker 30 s, unanswered claim 3 s, settling 5 s, status every 10 s, one callout per seeker per 10 s.
- Players are identified by GUID, never by name. Chat and addon messages are at most 255 characters.
- Any value from the game may be a secret value. Check before comparing.
- Protected frames are never changed in combat.

## Review Focus

- Turning the addon on twice, or reloading mid-round, must never save hidden settings as the originals.
- A long loading screen must not make everyone else look offline.
- A 40-player raid: teams don't fit in one message.
- Only one person online in the round (the speaker) still sees an ending.
- Two people whose names match an `/hns undo` must not be confused.

## Files

| File | Job |
|---|---|
| `Config.lua` | Every time and distance |
| `Round.lua` | Teams, status, claims, phases, result. No game calls |
| `Net.lua` | Packing messages, rate limit, retries |
| `Roster.lua` | Raid units, names, positions, who leads |
| `Hide.lua` | Saves, hides and restores a player's settings |
| `Blackout.lua` | The black screen |
| `Watch.lua` | Clicks, finds, seeker and hider rules |
| `Announce.lua` | On-screen notice and the one chat post |
| `Game.lua` | Ready check, messages in and out, the tick, rejoining |
| `Widgets.lua`, `Window.lua` | The lobby and the score window |
| `Core.lua` | Saved data, events, commands |

### Task 1: Round rules (`Round.lua`)

Produces: `Round.New(id, starter)`, `Round.Phase(r, now)` -> `ready|hiding|seeking|settling|over`, `Round.Merge(r, guid, role, rev, reason, by)` -> changed, `Round.Claim(r, hider, rev, by, sent, now)`, `Round.DueClaims(r, now)`, `Round.Count(r)`, `Round.Finish(r, now)` -> `hiders|seekers|nil`.

- [ ] Tests: highest rev wins in any order; a claim sent before the end counts and one sent after doesn't; two claims pick the earliest then the lowest GUID; no hiders left ends at once; time up ends after settling.

### Task 2: Messages and the raid (`Net.lua`, `Roster.lua`, `Game.lua`)

- [ ] Tests with several copies on one simulated raid channel: ready check blocks on no addon, turned off, old version and combat; 40 players start with the same teams; a find reaches everyone; two seekers at once give one answer; messages late, reordered, repeated and dropped still end with the same score; the leader leaving doesn't stop the round; a hider who never answers; logging out for 60 s; reload in hiding and in seeking; undo and stop need the leader or an assistant.

### Task 3: The player's own screen (`Hide.lua`, `Blackout.lua`, `Watch.lua`)

- [ ] Tests: settings saved once and restored on end, off, stop, logout and next login; nothing protected touched in combat; click, `/tar`, frame click and unclear click; 8 yards; each hider rule warns for 5 s, clears when stopped, then swaps; death.

### Task 4: Windows, announcements, commands

- [ ] Tests: exactly one chat post per event; long winner lists split under 255; commands refuse politely; window states.

### Task 5: README, in-game checklist, link into AddOns, remove the probe
