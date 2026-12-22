"""The real addon, several copies at once, against a stand-in WoW. Needs pytest and lupa."""

import random

import pytest
from raid import HIDE, SEEK, SETTLE, STEP, Client, Raid, as_list

FOUND = "P1 Og has been found by P0 Og!"
DQ = "P1 Og is disqualified: rule violation ({})"
NO_SEEKERS = "No seekers left! The winning hiders: P1 Og, P2 Og, P3 Og"
HIDE_SOUND, GONG, LAUGH, CTHUN, FANFARE, GOLD = 569423, 565564, 551682, 546623, 567495, 567413


def sounds(client):
    return [s.file for s in as_list(client.stub.sounds)]

# ---------------------------------------------------------------- the ready check


def test_seeking_lasts_five_minutes():
    raid = Raid()
    raid.seek()
    assert 295 <= raid.lead.ns.Round.Left(raid.lead.round, raid.lead.ns.Game.Now()) <= 300
    assert raid.lead.ns.Config.PROTOCOL == 6


def test_everyone_ready_starts_hiding():
    raid = Raid(start=False)
    raid.open()
    assert raid[2].phase == "ready"
    raid.ready(but=[3])
    raid.run(5)
    assert raid.lead.phase == "ready"
    raid[3].ns.Game.Ready()
    raid.run(2)
    assert {c.phase for c in raid.all()} == {"hiding"}
    assert raid[0].role == "S" and raid[1].role == "H"
    assert raid.agreed() == (3, 1)


@pytest.mark.parametrize("setup,problem", [
    (dict(missing=[2]), "no addon"), (dict(off=[2]), "turned off"), (dict(old=[2]), "old version"),
])
def test_ready_check_blocks_and_says_why(setup, problem):
    raid = Raid(start=False, **setup)
    raid.open()
    raid.ready(but=[2])
    raid.run(5)
    assert raid.lead.phase == "ready"
    assert raid.lead.ns.Game.Problem(raid.ids[2]) == problem
    raid.lead.ns.Game.Cycle(raid.ids[2])  # seeker
    raid.lead.ns.Game.Cycle(raid.ids[2])  # sitting out
    raid.run(3)
    assert raid.lead.phase == "hiding"
    assert raid.lead.score() == (2, 1)


def test_combat_blocks_the_start():
    raid = Raid(start=False)
    raid[1].stub.combat = True
    raid.open()
    raid.ready()
    raid.run(4)
    assert raid.lead.phase == "ready" and raid.lead.ns.Game.Problem(raid.ids[1]) == "in combat"
    raid[1].stub.combat = False
    raid.run(3)
    assert raid.lead.phase == "hiding"


def test_clicking_ready_with_a_target_says_so():
    raid = Raid(start=False)
    raid[2].stub.target = raid.ids[1]
    raid.open()
    raid.ready(but=[2])
    raid[2].stub.click("HideNseekMain")  # the Ready button
    raid.run(1)
    assert raid[2].g.HideNseekMain.text == "Clear your target"
    alert = raid[2].g.HideNseekAlert
    assert alert.shown and alert.text.text.startswith("CLEAR YOUR TARGET")
    assert "clear your target" in raid[2].printed()
    assert not raid[1].g.HideNseekAlert.shown
    raid[2].clear_target()
    raid.run(3)
    assert raid.lead.phase == "hiding" and not raid[2].g.HideNseekAlert.shown  # ready without clicking again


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


def test_far_away_only_warns_and_offline_sits_out():
    raid = Raid(start=False)
    raid.members[1]["visible"] = False
    raid.log_out(3)
    raid.open()
    raid[1].ns.Game.Ready()
    raid.run(1)
    assert raid.lead.ns.Game.Problem(raid.ids[1]) == ("not nearby", True)
    raid.ready(but=[3])
    raid.run(3)
    assert raid.lead.phase == "hiding" and raid.agreed() == (2, 1)


def test_opening_is_refused_when_it_should_be():
    raid = Raid(start=False)
    assert "leader" in raid[1].ns.Game.Open()
    for guid in raid.ids:
        raid.lead.ns.Game.Cycle(guid)
    assert "hide" in raid.lead.ns.Game.Open()  # all seekers
    for guid in raid.ids[1:]:
        raid.lead.ns.Game.Cycle(guid)
    assert "two people" in raid.lead.ns.Game.Open()  # all but one sitting out
    raid.lead.stub.flags.instance = True
    assert "world" in raid.lead.ns.Game.Open()
    raid.lead.stub.flags.instance = False
    raid.lead.slash("off")
    assert "turn HideNseek on" in raid.lead.ns.Game.Open()


def test_cancel_and_leader_vanishing_close_the_check():
    raid = Raid(start=False)
    raid.open()
    raid.lead.ns.Game.Stop()
    raid.run(1)
    assert all(c.phase is None for c in raid.all())
    assert raid.lead.ns.Game.Open() is None
    raid.run(1)
    assert raid[1].phase == "ready"
    raid.log_out(0)
    raid.run(2)
    assert all(c.phase is None for c in raid.all())


@pytest.mark.parametrize("count,teams", [
    (2, (1, 1)), (3, (2, 1)), (4, (2, 2)), (5, (3, 2)), (10, (6, 4)), (25, (15, 10)), (40, (24, 16)),
])
def test_random_teams_keep_the_ratio(count, teams):
    raid = Raid(count=count, start=False)
    assert raid.lead.ns.Game.Open() is None
    raid.run(1)
    raid.ready()
    raid.run(3)
    assert raid.lead.phase == "hiding" and raid.agreed() == teams


def test_teams_are_different_each_round():
    raid = Raid(count=10, start=False)
    seen = set()
    for _ in range(8):
        assert raid.lead.ns.Game.Open() is None
        raid.run(1)
        raid.ready()
        raid.run(3)
        seen.add(tuple(i for i in range(10) if raid[i].role == "S"))
        raid.lead.slash("stop")
        raid.run(1)
    assert len(seen) > 4


def test_shuffle_button_and_changing_it_after():
    raid = Raid(count=5, start=False)
    raid.lead.ns.Game.Cycle(raid.ids[4])
    raid.lead.ns.Game.Cycle(raid.ids[4])  # sitting out
    raid.lead.slash()
    raid.lead.stub.click("HideNseekShuffle")
    picked = dict(raid.lead.ns.Game.setup.items())
    assert sorted(picked.values()) == ["H", "H", "S", "S", "X"] and picked[raid.ids[4]] == "X"
    raid.lead.stub.click("HideNseekMain")  # opens with the teams that were shown
    raid.run(1)
    assert {g: p.role for g, p in raid[2].round.players.items()} == picked
    raid.lead.stub.click("HideNseekShuffle")  # again, during the ready check
    hider = next(g for g, p in raid.lead.round.players.items() if p.role == "H")
    raid.lead.ns.Game.Cycle(hider)
    raid.ready()
    raid.run(3)
    assert raid.agreed() == (1, 3) and raid[4].role == "X"


def test_two_ready_checks_at_once():
    raid = Raid(start=False)
    raid.members[2]["assistant"] = True
    raid.sync()
    for i in (2, 0):
        raid[i].ns.Game.Cycle(raid.ids[i])
        assert raid[i].ns.Game.Open() is None
    raid.run(1)
    assert {c.round.starter for c in raid.all()} == {raid.ids[0]}
    raid.ready()
    raid.run(3)
    assert raid.agreed() == (3, 1)


def test_ready_turns_it_on():
    raid = Raid(start=False, off=[2])
    raid.open()
    assert not raid[2].hidden()
    raid[2].stub.click("HideNseekMain")
    raid.ready(but=[2])
    raid.run(3)
    assert raid[2].ns.Game.On() and raid[2].phase == "hiding"


def test_forty_players():
    raid = Raid(count=40, seekers=3)
    assert raid.agreed() == (37, 3)
    raid.run(HIDE)
    raid.catch(0, 20)
    raid.run(2)
    assert raid.agreed() == (36, 4)


def test_someone_who_joins_late_sits_out():
    raid = Raid()
    late = "5826-0A0000FF"
    raid.members.append(dict(guid=late, first="Late", surname="Og", online=True, leader=False, x=0.0, y=0.0))
    raid.ids.append(late)
    raid.sync()
    raid.clients[late] = Client(raid, late)
    raid.run(30)
    assert raid[4].phase is None and not raid[4].hidden()
    assert raid.lead.score() == (3, 1)


# ---------------------------------------------------------------- finding


def test_a_find_reaches_everyone_and_is_posted_once():
    raid = Raid()
    raid.seek()
    raid.catch(0, 1)
    raid.run(3)
    assert raid.agreed() == (2, 2)
    assert raid[1].role == "S"
    assert raid.said.count(FOUND) == 1
    assert set(raid.channels) == {"RAID_WARNING"}
    assert all(FOUND not in as_list(c.stub.notices) for c in raid.all())  # the raid warning was enough
    raid.catch(1, 2)  # and the found player can now find others
    raid.run(2)
    assert raid.agreed() == (1, 3)


def test_five_yards():
    raid = Raid()
    raid.seek()
    raid.near(0, 1, 6)
    raid[0].target(raid.ids[1])
    raid.run(2)
    assert raid.agreed() == (3, 1)
    raid.near(0, 1, 5)  # clicked from further away, then walked up
    raid.run(2)
    assert raid.agreed() == (2, 2)
    raid.members[0]["map"] = 1  # same spot on another continent
    raid.catch(0, 2)
    raid.run(2)
    assert raid.agreed() == (2, 2)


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


def test_duel_range_when_positions_are_hidden():
    raid = Raid()
    raid.seek()
    for client in raid.all():  # the hider's addon can't measure either, so it doesn't refuse
        client.stub.noPositions = True
    raid[0].stub.duel = False
    raid[0].target(raid.ids[1])
    raid.run(1)
    assert raid.agreed() == (3, 1)
    raid[0].stub.duel = True
    raid.run(1)
    assert raid.agreed() == (2, 2)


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


def test_a_late_refusal_still_wins():
    raid = Raid(count=3, seekers=2)  # P2 is the last hider, 200 yards from P0
    raid.seek()
    raid[2].stub.throttled = True  # P2's answer is held up
    raid.forge(claim_text(raid, 0, 2), "P0-Og")
    raid.run(3.3)
    raid[2].stub.throttled = False
    raid.run(6)
    assert {c.result() for c in raid.all()} == {None}  # the round goes on everywhere
    assert raid.agreed() == (1, 2)
    assert raid.about("too far away")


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


def test_an_unclear_click_is_neither_a_find_nor_an_accusation():
    raid = Raid()
    raid.seek()
    raid.near(0, 1)
    raid[0].target(raid.ids[1], "near")
    raid.run(4)
    assert raid.agreed() == (3, 1) and not raid.about("disqualified")
    assert not raid[0].g.HideNseekAlert.shown


def test_hiders_may_target_anyone():
    raid = Raid()
    raid.seek()
    raid[1].target(raid.ids[2], "tar")
    raid[1].target(raid.ids[0], "tar")
    raid.run(2)
    assert not raid.about("disqualified")


def test_two_seekers_at_once():
    raid = Raid(count=5, seekers=2, delay=(0.1, 1.5))
    raid.seek()
    raid.catch(0, 3)
    raid.catch(1, 3)
    raid.run(6)
    assert raid.agreed() == (2, 3)
    assert len({c.round.players[raid.ids[3]].by for c in raid.all()}) == 1
    assert len(raid.about("has been found")) == 1


def test_a_hider_who_never_answers_is_still_found():
    raid = Raid()
    raid.seek()
    raid[1].stub.throttled = True
    raid[1].ns.Game.Receive = raid[1].lua.eval("function() end")
    raid.catch(0, 1)
    raid.run(2)
    assert raid.lead.score() == (3, 1)
    raid.run(2)
    assert {raid[i].score() for i in (0, 2, 3)} == {(2, 2)}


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
    assert "P1 Og is disqualified: rule violation (went too fast)" in raid.said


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
    assert "P1 Og is disqualified: rule violation (targeted a hider without clicking them)" in raid.said


def test_clearing_the_target_in_time():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid[1].target(raid.ids[2], "tar")
    raid.run(3)
    raid[1].clear_target()
    raid.run(5)
    assert raid[1].role == "S" and not raid.about("disqualified")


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
    assert "P1 Og is disqualified: rule violation (set a hider as focus)" in raid.said


def test_found_during_a_warning_is_found():
    raid = Raid()
    raid.seek()
    raid[1].stub.flags.mounted = True
    raid.run(2)
    raid.catch(0, 1)
    raid[1].stub.flags.mounted = False
    raid.run(6)
    assert raid[1].role == "S" and raid[1].round.players[raid.ids[1]].reason == "found"


# ---------------------------------------------------------------- freeze in place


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


def walk(raid, i, seconds, step=0.7):
    """Keeps walking: a little further every tick."""
    for _ in range(round(seconds / STEP)):
        move(raid, i, step)
        raid.run(STEP)


def test_still_moving_when_the_countdown_ends_disqualifies():
    raid = Raid()
    raid.seek()
    walk(raid, 1, 5.5)
    assert raid[1].role == "D"


def test_jumping_when_the_countdown_ends_is_fine():
    raid = Raid()
    raid.seek()
    move(raid, 1, 3)
    raid.run(1)
    fast(raid[1], current=7)  # stopped on the new spot, but jumping: speed above 0, position unchanged
    raid.run(5)
    assert raid[1].role == "H" and raid[1].ns.Watch.Strikes() == 1


def test_a_second_of_grace_to_stop_when_the_freeze_starts():
    raid = Raid()
    to_seeking(raid)
    walk(raid, 1, 0.8)  # still running when FREEZE IN PLACE comes up, and stops within the second
    fast(raid[1], current=0)
    raid.run(3)
    assert raid[1].ns.Watch.Strikes() == 0 and raid[1].role == "H"
    move(raid, 1, 3)  # the spot is where they stopped
    raid.run(1)
    assert raid[1].ns.Watch.Strikes() == 1


def test_walking_into_the_round_is_one_strike():
    raid = Raid(start=False)
    raid.open()
    raid.ready()
    while raid.lead.phase != "hiding":
        walk(raid, 0, STEP)
    walk(raid, 0, 1.5)  # the seeker is still walking when the screen goes black
    rule, _ = raid.lead.ns.Watch.Warning()
    assert raid.lead.ns.Watch.Strikes() == 1 and rule == "moved"


def test_a_refused_find_does_not_cancel_a_countdown():
    raid = Raid()
    raid.seek()
    move(raid, 1, 3)
    raid.run(0.5)
    raid.forge(claim_text(raid, 0, 1), "P0-Og")  # refused: P0 is far away
    raid.run(1)
    rule, _ = raid[1].ns.Watch.Warning()
    assert raid[1].ns.Watch.Strikes() == 1 and rule == "moved"


def test_a_countdown_ends_with_the_round():
    raid = Raid()
    raid.seek()
    move(raid, 1, 3)
    raid.run(1)
    raid.lead.slash("stop")
    raid.run(1)
    assert raid[1].ns.Watch.Warning() is None and not raid[1].g.HideNseekAlert.shown


def test_strikes_survive_a_reload():
    raid = Raid()
    raid.seek()
    move(raid, 1, 3)
    raid.run(1)
    fast(raid[1], current=0)
    raid.run(5)
    assert raid[1].ns.Watch.Strikes() == 1
    raid.log_in(1, raid.log_out(1))
    raid.run(2)
    assert raid[1].ns.Watch.Strikes() == 1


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


# ---------------------------------------------------------------- hot or cold


def test_hot_or_cold_colours():
    hc = Raid(start=False).lead.ns.HotCold
    colour = lambda yards: [round(v, 3) for v in hc.Color(yards)]
    assert colour(150) == colour(100) == [0.2, 0.45, 1]
    assert colour(20) == colour(5) == [1, 0.1, 0.1]
    assert colour(60) == [0.6, 0.275, 0.55]


def test_hot_or_cold_in_the_last_minute_for_seekers():
    raid = Raid()
    to_seeking(raid)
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


# ---------------------------------------------------------------- hider rules


@pytest.mark.parametrize("flag,words", [
    ("mounted", "got on a mount"), ("taxi", "took a flight path"), ("stealth", "used stealth"),
    ("instance", "went into an instance"),
])
def test_five_second_warning_then_disqualified(flag, words):
    raid = Raid()
    raid[1].stub.flags[flag] = True
    raid.run(4)
    assert raid[1].g.HideNseekAlert.shown
    assert raid.agreed() == (3, 1)
    raid[1].stub.flags[flag] = False
    raid.run(2)
    assert not raid[1].g.HideNseekAlert.shown
    raid[1].stub.flags[flag] = True
    raid.run(4)
    assert raid.agreed() == (3, 1)  # a fresh five seconds
    raid.run(3)
    assert raid.agreed() == (2, 1)
    assert {c.round.players[raid.ids[1]].role for c in raid.all()} == {"D"}
    assert raid.said.count(DQ.format(words)) == 1
    assert raid[1].hidden()  # still hidden for them until the round ends


@pytest.mark.parametrize("buff", [dict(spellId=3680, name="x"), dict(spellId=1, name="Spell 11392")])
def test_invisibility(buff):
    raid = Raid()
    table = raid[1].lua.table_from
    raid[1].stub.buffs = table([table(dict(spellId=1243, name="Fortitude")), table(buff)])
    raid.run(7)
    assert raid.agreed() == (2, 1)


def test_death_swaps_but_feign_death_does_not():
    raid = Raid()
    raid[1].stub.flags.dead = raid[1].stub.flags.feign = True
    raid.run(2)
    assert raid.agreed() == (3, 1)
    raid[1].stub.flags.feign = False
    raid.run(2)
    assert raid.agreed() == (2, 2)
    assert "P1 Og died and is now a seeker." in raid.said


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


def test_the_last_seeker_dq_means_the_hiders_win():
    raid = Raid()
    raid.seek()
    raid.lead.ns.Game.Break("mounted")
    raid.run(2)
    assert {c.result() for c in raid.all()} == {"hiders"}
    assert raid[1].winners() == ["P1 Og", "P2 Og", "P3 Og"]
    assert raid.said.count(NO_SEEKERS) == 1


def test_the_last_seeker_leaving_means_the_hiders_win():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid.lead.ns.Game.Break("mounted")
    raid.run(2)
    assert raid.lead.result() is None  # P1 still seeks
    raid.clients.pop(raid.ids[1])  # P1 leaves, as in test_leaving_the_raid
    del raid.members[1]
    raid.sync()
    raid.run(8)
    assert {c.result() for c in raid.all()} == {"hiders"}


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
    assert "P1 Og is a seeker again." in raid.said and "P3 Og is a hider again." in raid.said


def test_a_dq_leader_stops_speaking():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid.lead.ns.Game.Break("mounted")
    raid.run(2)
    assert {c.ns.Game.Speaker() for c in raid.all()} == {raid.ids[1]}


# ---------------------------------------------------------------- ignoring the disqualified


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


def test_coming_back_to_a_round_won_while_away():
    raid = Raid(count=5, seekers=2)
    dq_p3(raid)
    away = raid.log_out(4, crash=True)
    raid.seek()
    raid.catch(0, 2)
    raid.run(4)
    raid.members[4]["online"] = True  # the game says they're back before the addon loads
    raid.sync()
    raid.run(1)
    raid.catch(1, 4)
    raid.run(9)  # never answered, so the round waits a little longer for a refusal
    assert raid.lead.result() == "seekers"
    raid.log_in(4, away)
    raid.run(3)
    assert 4 not in ignoring(raid) and raid[4].result() == "seekers" and not raid[4].hidden()


def test_undo_and_turning_off_take_it_back():
    raid = Raid(count=5, seekers=2)
    dq_p3(raid)
    raid[2].slash("off")
    raid.run(1)
    assert 2 not in ignoring(raid)
    raid.lead.slash("undo p3")
    raid.run(2)
    assert ignoring(raid) == []


def test_the_last_seeker_dq_ignores_nobody():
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


# ---------------------------------------------------------------- ending


def test_time_runs_out():
    raid = Raid()
    raid.seek()
    raid.catch(0, 1)
    raid.run(SEEK + SETTLE + 1)
    assert {c.result() for c in raid.all()} == {"hiders"}
    assert raid[3].winners() == ["P2 Og", "P3 Og"]
    assert raid.said.count("Time's up! The winning hiders: P2 Og, P3 Og") == 1
    assert not any(c.hidden() for c in raid.all())


def test_everyone_found():
    raid = Raid(count=2)
    raid.seek()
    raid.catch(0, 1)
    raid.run(2)
    assert {c.result() for c in raid.all()} == {"seekers"}
    assert raid.said.count("Every hider has been found. The seekers win!") == 1


def test_a_find_in_the_last_second_counts():
    raid = Raid(delay=(1.5, 2))
    raid.run(raid.lead.round.start + HIDE + SEEK - raid.server - 0.6)
    raid.catch(0, 1)
    raid.run(0.3)
    assert raid.lead.phase == "seeking"
    raid.run(SETTLE + 4)
    assert {tuple(c.winners()) for c in raid.all()} == {("P2 Og", "P3 Og")}


def test_a_long_list_of_winners_is_split():
    raid = Raid(count=40)
    for i, member in enumerate(raid.members):
        member["first"] = f"Longishname{i}"
    raid.sync()
    raid.run(HIDE + SEEK + SETTLE + 3)
    lists = raid.about("Longishname")
    assert len(lists) > 1
    assert sum(text.count("Longishname") for text in lists) == 39


def test_stop():
    raid = Raid()
    raid[1].slash("stop")
    raid.run(1)
    assert raid.lead.phase == "hiding" and "leader" in raid[1].printed()
    raid.lead.slash("stop")
    raid.run(1)
    assert {c.result() for c in raid.all()} == {"stopped"}
    assert not any(c.hidden() for c in raid.all())
    assert raid.lead.ns.Game.Open() is None  # and another can start
    raid.run(1)
    assert raid[2].phase == "ready"


# ---------------------------------------------------------------- nobody in charge


def test_the_leader_leaving_does_not_stop_the_round():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid.log_out(0)
    raid.members[2]["leader"], raid.members[0]["leader"] = True, False
    raid.sync()
    raid.run(40)
    raid.catch(1, 3)
    raid.run(2)
    assert raid.agreed() == (2, 3)
    assert raid.said.count("P3 Og has been found by P1 Og!") == 1
    assert len(raid.about("P0 Og's HideNseek went quiet")) == 1
    raid.run(SEEK)
    assert {c.result() for c in raid.all()} == {"hiders"}


def test_logging_out_has_a_minute():
    raid = Raid()
    raid.seek()
    away = raid.log_out(1)
    raid.run(45)
    raid.log_in(1, away)
    raid.run(30)
    assert raid.agreed() == (3, 1)
    away = raid.log_out(1)
    raid.run(75)
    assert raid.agreed() == (2, 2)
    assert len(raid.about("P1 Og logged out")) == 1
    raid.log_in(1, away)  # comes back still thinking they're a hider
    raid.run(15)
    assert raid[1].role == "S" and raid.agreed() == (2, 2)


def test_turning_it_off_counts_as_logging_out():
    raid = Raid()
    raid.seek()
    raid[1].slash("off")
    raid.run(1)
    assert not raid[1].hidden() and raid[1].phase is None
    raid.run(75)
    assert raid.lead.score() == (2, 2)


def test_leaving_the_raid():
    raid = Raid()
    raid.seek()
    leaver = raid.clients.pop(raid.ids[3])
    del raid.members[3]
    raid.sync()
    raid.run(8)
    assert raid.agreed() == (2, 1)
    assert raid.said.count("P3 Og left the raid.") == 1
    leaver.stub.raid = leaver.lua.table()
    for _ in range(80):
        leaver.stub.server += STEP
        leaver.stub.tick(STEP)
    assert leaver.phase is None and leaver.stub.cvars.UnitNameFriendlyPlayerName == "1"
    assert leaver.g.Minimap.shown and not leaver.g.CompactRaidFrameManager.shown  # no raid, no raid frames


@pytest.mark.parametrize("keep", [True, False])  # False: the game crashed and saved nothing
def test_coming_back_mid_round(keep):
    raid = Raid()
    raid.seek()
    away = raid.log_out(2, crash=not keep)
    raid.catch(0, 1)
    raid.run(5)
    raid.log_in(2, away, keep)
    raid.run(12)
    assert raid.agreed() == (2, 2)
    assert raid[2].role == "H" and raid[2].phase == "seeking"


def test_reloading_does_not_clear_the_black_screen():
    raid = Raid()
    raid.run(5)
    assert raid[0].g.HideNseekBlackout.alphaSet == 1
    raid.log_in(0, raid.log_out(0))
    raid.run(0.8)
    assert raid[0].g.HideNseekBlackout.shown and raid[0].g.HideNseekBlackout.alphaSet == 1
    assert raid[1].g.HideNseekBlackout is None
    raid.run(30)
    assert not raid[0].g.HideNseekBlackout.shown


def test_a_long_loading_screen_is_not_everyone_else_leaving():
    raid = Raid()
    raid.seek()
    me = raid.clients.pop(raid.ids[0])
    raid.run(40)
    me.stub.server = raid.server
    raid.clients[raid.ids[0]] = me
    raid.run(12)
    assert raid.agreed() == (3, 1) and not raid.about("logged out and")


def test_undo():
    raid = Raid(count=12)
    raid.seek()
    for hider in (1, 10):
        raid.catch(0, hider)
        raid.run(2)
    assert raid.agreed() == (9, 3)
    raid[2].slash("undo P1 Og")
    raid.lead.slash("undo p1")
    raid.run(1)
    assert raid.agreed() == (9, 3) and "which one" in raid.lead.printed()
    raid.lead.slash("undo p1 og")
    raid.run(2)
    assert raid.agreed() == (10, 2) and raid[1].role == "H"
    raid.catch(0, 1)  # and can be found again
    raid.run(6)
    assert raid.agreed() == (9, 3)


@pytest.mark.parametrize("seed", range(6))
def test_everyone_agrees_on_a_bad_connection(seed):
    raid = Raid(count=10, seekers=2)
    raid.rng = random.Random(seed)
    raid.delay, raid.lose, raid.double = (0, 2), 0.1, 0.2
    raid.run(HIDE)
    for n, hider in enumerate(range(2, 8)):
        raid.catch(n % 2, hider)
        if n % 2:
            raid.catch(0, hider)
        raid.run(raid.rng.uniform(3, 20))
    raid.run(30)
    assert raid.agreed() == (2, 8)
    raid.run(SEEK)
    assert {tuple(c.winners()) for c in raid.all()} == {("P8 Og", "P9 Og")}


def test_messages_sent_too_fast_are_tried_again():
    raid = Raid()
    raid.seek()
    raid[0].stub.throttled = True
    raid.catch(0, 1)
    raid.run(1.5)
    raid[0].stub.throttled = False
    raid.run(2)
    assert raid.agreed() == (2, 2)


# ---------------------------------------------------------------- putting settings back


def test_turning_it_on_changes_nothing():
    raid = Raid(start=False)
    assert not any(c.hidden() for c in raid.all())
    assert raid[1].g.HideNseekCharDB.saved.UnitNameFriendlyPlayerName == "1"
    raid.open()
    raid.run(2)
    assert not any(c.hidden() for c in raid.all())


def test_hidden_for_the_round_then_back():
    raid = Raid()
    assert all(c.hidden() for c in raid.all())
    assert raid[1].g.HideNseekMapCover.shown
    raid[1].g.Minimap.shown = True  # another addon brings it back
    raid.run(1)
    assert not raid[1].g.Minimap.shown
    raid.lead.slash("stop")
    raid.run(1)
    assert not any(c.hidden() for c in raid.all())
    assert not raid[1].g.HideNseekMapCover.shown


MORE_HIDDEN = ["enablePings", "UnitNameFriendlyPetName", "UnitNameNPC", "UnitNameHostleNPC",
               "nameplateShowFriendlyPets", "UnitNameNonCombatCreatureName"]


def test_pings_pets_and_npc_names_are_hidden_then_back():
    raid = Raid()
    assert all(raid[1].stub.cvars[n] == "0" for n in MORE_HIDDEN)
    assert raid[1].stub.cvars.UnitNameFriendlyMinionName is None  # not in this client: left alone
    raid.lead.slash("stop")
    raid.run(1)
    assert all(raid[1].stub.cvars[n] == "1" for n in MORE_HIDDEN)


def test_logging_out_leaves_nothing_changed():
    raid = Raid()
    away = raid.log_out(1)  # they could untick the addon now, and it would never run again
    assert away.stub.cvars.UnitNameFriendlyPlayerName == "1"
    assert away.stub.cvars.nameplateShowFriendlyPlayers == "1"
    raid.log_in(1, away)
    raid.run(2)
    assert raid[1].hidden()
    raid.lead.slash("stop")
    raid.run(1)
    assert not raid[1].hidden()


def test_hidden_settings_are_never_saved_as_the_originals():
    raid = Raid()
    raid[1].stub.cvarsLocked = True  # the game refuses to put them back, as in combat
    away = raid.log_out(1)
    assert away.stub.cvars.UnitNameFriendlyPlayerName == "0"
    raid.log_in(1, away)
    raid.run(2)
    for command in ("off", "on", "off"):
        raid[1].slash(command)
    assert not raid[1].hidden()


def test_a_round_that_ended_while_away():
    raid = Raid()
    raid[1].stub.cvarsLocked = True
    away = raid.log_out(1)
    raid.lead.slash("stop")
    raid.now += 5000
    raid.server += 5000
    raid.log_in(1, away)
    raid.run(1)
    assert not raid[1].hidden() and raid[1].phase is None


def test_protected_frames_are_left_alone_in_combat():
    raid = Raid()
    raid[1].stub.combat = True
    raid.lead.slash("stop")
    raid.run(1)
    assert len(raid[1].stub.protectedTouched) == 0
    assert raid[1].stub.cvars.UnitNameFriendlyPlayerName == "0"
    raid[1].stub.combat = False
    raid[1].stub.fire("PLAYER_REGEN_ENABLED")
    assert not raid[1].hidden()


# ---------------------------------------------------------------- music and sounds

PLAYLIST, VOODOO = {53234, 53235, 53232, 53217, 539003}, 53254
OWN_SOUND = ("0", "1", "0.20999999642372", "0.9")


def sliders(client):
    c = client.stub.cvars
    return c.Sound_EnableMusic, c.Sound_EnableSFX, c.Sound_MusicVolume, c.Sound_SFXVolume


def test_a_round_has_its_sounds():
    raid = Raid()
    for client in raid.all():
        assert sounds(client) == [HIDE_SOUND]
        assert sliders(client) == ("1", "1", "0.30", "0.30")
        assert client.stub.music in PLAYLIST
        assert as_list(client.stub.sounds)[0].volume == "0.30"
    raid.seek()
    raid.catch(0, 1)
    raid.run(5)
    raid[0].target(raid.ids[2], "tar")
    raid.run(1)
    raid[3].stub.flags.mounted = True
    raid.run(7)
    for client in raid.all():
        assert sounds(client) == [HIDE_SOUND, GONG, LAUGH, CTHUN, CTHUN]


def test_the_playlist_is_shuffled_without_repeats():
    raid = Raid()
    raid.run(HIDE + SEEK - 60)
    for client in raid.all():
        tracks = as_list(client.stub.tracks)
        files = [t.file for t in tracks]
        assert set(files[:5]) == PLAYLIST and set(files) == PLAYLIST
        assert all(a != b for a, b in zip(files, files[1:]))
        assert 39 < tracks[1].at - tracks[0].at < 86
    assert len({tuple(t.file for t in as_list(c.stub.tracks)) for c in raid.all()}) > 1


def test_the_last_thirty_seconds_fade_into_voodoo_then_the_fanfare():
    raid = Raid()
    raid.run(raid.lead.round.start + HIDE + SEEK - 31 - raid.server)
    assert raid[1].stub.music in PLAYLIST
    raid.run(2.5)
    assert float(raid[1].stub.cvars.Sound_MusicVolume) < 0.25
    raid.run(4)
    assert raid[1].stub.music == VOODOO and raid[1].stub.cvars.Sound_MusicVolume == "0.30"
    assert as_list(raid[1].stub.tracks)[-1].volume == "0.00"  # it started silent
    raid.run(31)
    assert raid[1].result() == "hiders" and raid[1].stub.music is None
    raid.run(3)
    assert sounds(raid[1])[-2:] == [FANFARE, GOLD]
    assert sliders(raid[1])[3] == "0.30"  # still playing
    raid.run(12)
    assert sliders(raid[1]) == OWN_SOUND


def test_the_fanfare_waits_for_the_last_laugh():
    raid = Raid(count=2)
    raid.seek()
    raid.catch(0, 1)
    raid.run(8)
    laugh, fanfare, gold = as_list(raid[1].stub.sounds)[-3:]
    assert (laugh.file, fanfare.file, gold.file) == (LAUGH, FANFARE, GOLD)
    assert fanfare.at - laugh.at > 3.5


@pytest.mark.parametrize("command", ["stop", "off", "sound off"])
def test_stopping_is_quiet_at_once(command):
    raid = Raid()
    raid.lead.slash(command)
    raid.run(1)
    assert sliders(raid.lead) == OWN_SOUND and raid.lead.stub.music is None
    assert FANFARE not in sounds(raid.lead)


def test_sound_off_stays_off():
    raid = Raid(start=False)
    raid[1].slash("sound off")
    raid[2].stub.cvars.Sound_EnableAllSound = "0"
    raid.open()
    raid.ready()
    raid.run(5)
    for i in (1, 2):
        assert sounds(raid[i]) == [] and sliders(raid[i]) == OWN_SOUND and raid[i].stub.music is None
        assert raid[i].hidden()


def test_own_volume_comes_back_after_logging_out():
    raid = Raid()
    raid.run(5)
    away = raid.log_out(1)
    assert sliders(away) == OWN_SOUND and away.stub.music is None
    raid.log_in(1, away)
    raid.run(2)
    assert sliders(raid[1])[2] == "0.30" and raid[1].stub.music in PLAYLIST
    assert sounds(raid[1]) == []  # the stealth sound isn't repeated
    raid[1].stub.cvarsLocked = True
    crashed = raid.log_out(1)  # the game kept our volume
    raid.now += 5000
    raid.server += 5000
    raid.log_in(1, crashed)
    assert sliders(raid[1]) == OWN_SOUND


def test_a_new_round_during_the_fanfare():
    raid = Raid(count=2)
    raid.seek()
    raid.catch(0, 1)
    raid.run(5)
    raid.lead.clear_target()
    assert raid.lead.ns.Game.Open() is None
    raid.run(1)
    raid.ready()
    raid.run(20)
    assert raid.lead.phase == "hiding" and raid.lead.stub.music in PLAYLIST
    assert sliders(raid.lead)[2:] == ("0.30", "0.30")
    raid.lead.slash("stop")
    assert sliders(raid.lead) == OWN_SOUND


# ---------------------------------------------------------------- windows


def test_the_windows():
    raid = Raid(start=False)
    raid.lead.slash()
    raid.lead.stub.click("HideNseekRow1")
    assert "(seeker)" in raid.lead.g.HideNseekRow1.text.text
    raid.lead.stub.click("HideNseekMain")
    raid.run(4)
    assert raid[1].g.HideNseekLobby.shown
    raid[1].stub.click("HideNseekMain")
    raid.run(1)
    assert "Ready 1/4" in raid.lead.g.HideNseekInfo.text
    for i in (0, 2, 3):
        raid[i].stub.click("HideNseekMain")
    raid.run(3)
    assert not raid[1].g.HideNseekLobby.shown
    assert raid[1].g.HideNseekScore.shown
    assert raid[1].g.HideNseekClock.text.startswith("0:2")
    raid.seek()
    assert raid[1].g.HideNseekClock.text.startswith("4:5")
    assert "3" in raid[1].g.HideNseekCounts.text
    raid[1].g.HideNseekScore.Hide(raid[1].g.HideNseekScore)
    raid.run(1)
    assert not raid[1].g.HideNseekScore.shown  # stays closed
    raid[1].slash()
    raid.run(1)
    assert raid[1].g.HideNseekScore.shown and raid[1].g.HideNseekLobby.shown
    raid.run(SEEK + SETTLE)
    assert raid[2].g.HideNseekRole.text == "Winners: P1 Og, P2 Og, P3 Og"


def test_the_scoreboard_lists_dqs():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid[3].ns.Game.Break("stealth")
    raid.run(2)
    assert raid[2].g.HideNseekDQ.text == "DQ'd: P3 Og" and raid[2].g.HideNseekDQ.shown
    assert "Hiders |cff40ff402|r" in raid[2].g.HideNseekCounts.text  # bright green
    assert raid[3].g.HideNseekRole.text == "You're disqualified."
    for i in (0, 1):
        raid[i].ns.Game.Break("mounted")
    raid.run(2)
    assert raid[2].g.HideNseekRole.text == "Winners: P2 Og, P4 Og"


def test_new_round_button():
    raid = Raid()
    raid.run(HIDE + SEEK + SETTLE)
    assert raid.lead.g.HideNseekNewRound.shown and not raid[1].g.HideNseekNewRound.shown
    assert raid[1].g.HideNseekWaiting.shown and not raid.lead.g.HideNseekWaiting.shown
    assert raid[1].g.HideNseekWaiting.text == "Waiting for the raid leader to start a new round"
    raid.lead.stub.click("HideNseekNewRound")
    raid.run(2)
    assert {c.phase for c in raid.all()} == {"ready"} and raid[1].g.HideNseekLobby.shown


def test_music_slider():
    raid = Raid()
    raid.run(1)
    slider = raid[1].g.HideNseekMusic
    assert slider.mouse  # or clicks fall through to the window
    slider.scripts.OnValueChanged(slider, 0.5, True)
    assert sliders(raid[1])[2:] == ("0.50", "0.30")
    raid.lead.slash("stop")
    raid.run(1)
    assert sliders(raid[1]) == OWN_SOUND
    assert raid[1].g.HideNseekCharDB.musicLevel == 0.5


# ---------------------------------------------------------------- after the review


def test_warnings_show_over_the_black_screen():
    raid = Raid(count=5, seekers=2)
    raid[1].stub.flags.mounted = True
    raid.run(2)
    alert, black = raid[1].g.HideNseekAlert, raid[1].g.HideNseekBlackout
    assert alert.shown and black.shown
    assert alert.strata == "TOOLTIP" and alert.level > black.level


def test_warnings_show_with_the_scoreboard_closed():
    raid = Raid()
    raid.seek()
    raid[1].g.HideNseekScore.Hide(raid[1].g.HideNseekScore)
    raid.run(1)
    raid[1].stub.flags.mounted = True
    raid.run(2)
    assert not raid[1].g.HideNseekScore.shown and raid[1].g.HideNseekAlert.shown


def test_a_dq_leader_cannot_stop_or_undo():
    raid = Raid(count=5, seekers=2)
    raid.seek()
    raid.lead.ns.Game.Break("mounted")
    raid.run(2)
    raid.lead.slash("stop")
    raid.lead.slash("undo p0")
    raid.run(2)
    assert {c.phase for c in raid.all()} == {"seeking"} and raid.lead.role == "D"
    assert "disqualified" in raid.lead.printed()
    raid.lead.ns.Net.Send("STOP", True, "STOP", raid.lead.round.id)  # an edited addon, or an old message
    raid.run(2)
    assert raid[2].phase == "seeking"


def test_a_seeker_dq_while_hiding_stays_in_the_dark():
    raid = Raid(count=5, seekers=2)
    raid[1].target(raid.ids[2], "tar")
    raid.run(7)
    assert raid[1].role == "D"
    raid.run(3)
    assert raid[1].g.HideNseekBlackout.shown


# ---------------------------------------------------------------- the play area


def play_area(raid, yards="200"):
    assert raid.lead.ns.Game.SetWaypoint() is None
    assert raid.lead.ns.Game.SetBoundary(yards) is None


def started_with_area(count=4):
    raid = Raid(count=count, start=False)
    raid.members[3]["x"] = 150.0
    raid.sync()
    play_area(raid)
    raid.open()
    raid.ready()
    raid.run(3)
    assert raid.lead.phase == "hiding", raid.lead.printed()
    return raid


def test_out_of_bounds_blocks_the_ready_check():
    raid = Raid(start=False)  # P3 stands 300 yards from the leader
    play_area(raid)
    raid.open()
    raid.ready()
    raid.run(4)
    assert raid.lead.ns.Game.Problem(raid.ids[3]) == "out of bounds" and raid.lead.phase == "ready"
    assert raid[2].round.area.yards == 200
    raid.members[3]["x"] = 150.0
    raid.sync()
    raid.run(3)
    assert raid.lead.phase == "hiding"


def test_going_out_of_bounds_warns_then_disqualifies():
    raid = started_with_area()  # while hiding, when hiders may still walk
    raid.members[2]["x"] = 250.0
    raid.sync()
    raid.run(4)
    assert raid[2].g.HideNseekAlertText.text.startswith("OUT OF BOUNDS") and raid.agreed() == (3, 1)
    raid.run(3)
    assert raid[2].role == "D"
    assert "P2 Og is disqualified: rule violation (went out of bounds)" in raid.said


def test_coming_back_in_time():
    raid = started_with_area()
    raid.members[2]["x"] = 250.0
    raid.sync()
    raid.run(3)
    raid.members[2]["x"] = 100.0
    raid.sync()
    raid.run(5)
    assert raid[2].role == "H" and not raid.about("disqualified")


def test_another_zone_is_out_of_bounds():
    raid = started_with_area()
    raid.members[2]["map"] = 9
    raid.sync()
    raid.run(7)
    assert raid[2].role == "D"


def test_an_unknown_position_is_never_out_of_bounds():
    raid = started_with_area()
    raid[2].stub.noPositions = True
    raid.members[2]["x"] = 500.0
    raid.sync()
    raid.run(8)
    assert raid[2].role == "H"


def test_the_area_survives_a_reload():
    raid = started_with_area()
    raid.log_in(2, raid.log_out(2))
    raid.run(2)
    assert raid[2].round.area.yards == 200
    raid.members[2]["x"] = 250.0
    raid.sync()
    raid.run(7)
    assert raid[2].role == "D"


def test_waypoint_without_a_position_is_refused():
    raid = Raid(start=False)
    raid.lead.stub.noPositions = True
    assert raid.lead.ns.Game.SetWaypoint() is not None
    assert raid.lead.ns.Game.Area() is None


def test_a_boundary_under_twenty_is_refused():
    raid = Raid(start=False)
    play_area(raid)
    assert "at least 20" in raid.lead.ns.Game.SetBoundary("2")
    assert raid.lead.ns.Game.Area().yards == 200


def test_lobby_sets_the_play_area():
    raid = Raid(start=False)
    raid.lead.slash()
    g = raid.lead.g
    assert g.HideNseekArea.text == "No waypoint."
    raid.lead.stub.click("HideNseekWaypoint")
    box = g.HideNseekBoundary
    box.SetText(box, "200")
    box.scripts.OnEnterPressed(box)
    raid.run(1)
    assert g.HideNseekArea.text == "Waypoint set. Boundary 200 yds."
    box.SetText(box, "5")
    box.scripts.OnEnterPressed(box)
    raid.run(1)
    assert "at least 20" in raid.lead.printed() and g.HideNseekArea.text == "Waypoint set. Boundary 200 yds."
    raid[1].slash()
    raid.run(1)
    assert raid[1].g.HideNseekLobby.shown and not raid[1].g.HideNseekWaypoint.shown  # leaders only


def test_the_scoreboard_shows_the_distance():
    raid = started_with_area()
    raid.seek()
    assert raid[1].g.HideNseekDistance.text == "100 / 200 yds"
    raid.members[1]["x"] = 190.0
    raid.sync()
    raid.run(1)
    assert raid[1].g.HideNseekDistance.text == "|cffff4d4d190 / 200 yds|r"
    raid[1].stub.noPositions = True
    raid.run(1)
    assert raid[1].g.HideNseekDistance.text == "? / 200 yds"


def test_no_area_no_distance():
    raid = Raid()
    raid.run(1)
    assert not raid[1].g.HideNseekDistance.shown


def test_a_full_raid_with_a_far_away_area_still_starts():
    raid = Raid(count=40, start=False)
    raid.server = 1797000000.0  # a real server clock: ten digits
    for i, member in enumerate(raid.members):
        member["x"], member["y"] = -14354.1 + i * 0.5, -518.2
    raid.sync()
    raid.run(0.2)  # so the round ID has the real clock in it
    play_area(raid, "9999")
    raid.open(10)
    for _ in range(12):  # a leader who shuffles a lot: more digits in every team list
        assert raid.lead.ns.Game.Shuffle() is None
        raid.run(0.6)
    raid.ready()
    raid.run(8)  # all that shuffling uses up the game's burst of messages: the start waits its turn
    assert {c.phase for c in raid.all()} == {"hiding"}
    assert raid.longest <= 245  # room to spare under the game's 255


def test_a_boundary_typed_without_enter_still_counts():
    raid = Raid(start=False)
    raid.lead.slash()
    raid.lead.stub.click("HideNseekWaypoint")
    box = raid.lead.g.HideNseekBoundary
    box.SetText(box, "5")
    raid.lead.stub.click("HideNseekMain")
    assert raid.lead.phase is None and "at least 20" in raid.lead.printed()
    box.SetText(box, "235")
    raid.lead.stub.click("HideNseekMain")
    raid.run(1)
    assert raid[2].round.area.yards == 235


def test_a_focus_is_cleared_with_clearfocus():
    raid = Raid(start=False)
    raid[2].stub.focus = raid.ids[1]
    raid.open()
    raid.ready(but=[2])
    raid[2].stub.click("HideNseekMain")
    raid.run(1)
    assert raid[2].g.HideNseekAlertText.text.startswith("CLEAR YOUR FOCUS")
    assert "/clearfocus" in raid[2].printed()


def test_the_lobby_says_when_the_waypoint_is_far_away():
    raid = Raid(start=False)
    play_area(raid)
    raid.lead.slash()
    raid.members[0]["x"] = 1500.0
    raid.sync()
    raid.run(1)
    assert raid.lead.g.HideNseekArea.text == "Waypoint is 1500 yds from you. Boundary 200 yds."
    raid.members[0]["map"] = 9
    raid.sync()
    raid.run(1)
    assert raid.lead.g.HideNseekArea.text == "Waypoint is on another continent. Boundary 200 yds."


# ---------------------------------------------------------------- the waypoint box


def box(client):
    frame = client.g.HideNseekWaypointBox
    return client.g.HideNseekWaypointDistance.text if frame and frame.shown else None


def test_dropping_a_waypoint_shows_everyone_their_distance():
    raid = Raid(start=False, off=[2])
    play_area(raid)
    raid.run(1)
    assert box(raid.lead) == "Waypoint: 0 / 200 yds"
    assert box(raid[1]) == "Waypoint: 100 / 200 yds"
    assert box(raid[2]) == "Waypoint: 200 / 200 yds"  # the addon is off, but they still see it
    assert box(raid[3]) == "Waypoint: |cffff4d4d300 / 200 yds|r"
    raid.members[3]["x"] = 150.0
    raid.sync()
    raid.run(1)
    assert box(raid[3]) == "Waypoint: 150 / 200 yds"
    assert raid.lead.ns.Game.SetBoundary("") is None
    raid.run(1)
    assert box(raid[3]) == "Waypoint: 150 yds"


def test_the_box_hides_during_a_round_and_comes_back():
    raid = started_with_area()
    raid.run(1)
    assert box(raid[1]) is None
    raid.lead.slash("stop")
    raid.run(1)
    assert box(raid[1]) == "Waypoint: 100 / 200 yds"


def test_closing_the_box_until_a_new_waypoint():
    raid = Raid(start=False)
    play_area(raid)
    raid.run(1)
    b = raid[1].g.HideNseekWaypointBox
    b.Hide(b)
    raid.run(1)
    assert box(raid[1]) is None
    assert raid.lead.ns.Game.SetBoundary("150") is None
    raid.run(1)
    assert box(raid[1]) == "Waypoint: 100 / 150 yds"


def test_a_reload_gets_the_waypoint_back():
    raid = Raid(start=False)
    play_area(raid)
    raid.run(1)
    raid.log_in(1, raid.log_out(1))
    raid.run(2)
    assert box(raid[1]) == "Waypoint: 100 / 200 yds"


def test_only_leaders_set_the_waypoint():
    raid = Raid(start=False)
    play_area(raid)
    raid.run(1)
    raid[1].ns.Net.Send("AREA", True, "AREA", "-", "0/900.0/0.0/50")
    raid.run(1)
    assert box(raid[2]) == "Waypoint: 200 / 200 yds"


def test_leaving_the_raid_clears_the_box():
    raid = Raid(start=False)
    play_area(raid)
    raid.run(1)
    leaver = raid.clients.pop(raid.ids[3])
    del raid.members[3]
    raid.sync()
    leaver.stub.raid = leaver.lua.table()
    for _ in range(20):
        leaver.stub.tick(STEP)
    assert box(leaver) is None


def test_ready_outside_the_boundary():
    raid = Raid(start=False)  # P3 stands 300 yards away
    play_area(raid)
    raid.open()
    raid.ready(but=[3])
    raid[3].stub.click("HideNseekMain")
    raid.run(1)
    assert raid[3].g.HideNseekAlertText.text == "OUTSIDE THE BOUNDARY\n300 / 200 yds"
    assert raid[3].g.HideNseekMain.text == "Get inside the boundary"
    raid.members[3]["x"] = 150.0
    raid.sync()
    raid.run(3)
    assert raid.lead.phase == "hiding" and not raid[3].g.HideNseekAlert.shown


def test_hiding_the_interface_does_not_close_the_box():
    raid = Raid(start=False)
    play_area(raid)
    raid.run(1)
    b = raid[1].g.HideNseekWaypointBox
    b.scripts.OnHide(b)  # Alt-Z: the box's parent hides, the box itself stays shown
    raid.run(1)
    assert box(raid[1]) == "Waypoint: 100 / 200 yds"


def test_a_resend_does_not_reopen_a_closed_box():
    raid = Raid(start=False)
    play_area(raid)
    raid.run(1)
    b = raid[1].g.HideNseekWaypointBox
    b.Hide(b)
    raid.log_in(2, raid.log_out(2))  # asks for the waypoint, so it's sent again
    raid.run(3)
    assert box(raid[2]) == "Waypoint: 200 / 200 yds" and box(raid[1]) is None


def test_someone_joining_later_gets_the_waypoint():
    raid = Raid(count=5, start=False)
    joiner, member = raid.clients.pop(raid.ids[4]), raid.members.pop(4)
    joiner.stub.out = joiner.lua.table()  # logged in long ago: nothing left to say
    raid.sync()
    play_area(raid)
    raid.run(1)
    raid.members.append(member)
    raid.clients[raid.ids[4]] = joiner
    raid.sync()
    raid.run(3)
    assert box(raid[4]) == "Waypoint: |cffff4d4d400 / 200 yds|r"


def test_an_addon_off_reload_gets_the_waypoint_back():
    raid = Raid(start=False, off=[2])
    play_area(raid)
    raid.run(1)
    raid.log_in(2, raid.log_out(2))
    raid.run(3)
    assert box(raid[2]) == "Waypoint: 200 / 200 yds"


def test_the_dropper_reloading_shares_it_again():
    raid = Raid(start=False)
    play_area(raid)
    raid.run(1)
    raid.log_in(0, raid.log_out(0))
    raid.run(5)
    assert box(raid.lead) == "Waypoint: 0 / 200 yds"
    raid.log_in(1, raid.log_out(1))
    raid.run(3)
    assert box(raid[1]) == "Waypoint: 100 / 200 yds"


def test_opening_shares_the_waypoint_it_uses():
    raid = Raid(start=False)
    raid.lead.g.HideNseekCharDB.area = raid.lead.lua.table_from(dict(x=0.0, y=0.0, map=0, yards=200))
    raid.run(1)
    assert box(raid[1]) is None  # saved from another day: nobody has seen it yet
    raid.open()
    raid.run(1)
    assert box(raid[1]) == "Waypoint: 100 / 200 yds"

