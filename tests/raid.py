"""A pretend raid: one real copy of the addon per player, on Lua 5.1, sharing a clock and a raid channel."""

import random
from pathlib import Path

import lupa.lua51 as lua51

HERE = Path(__file__).parent
ADDON = HERE.parent
STEP = 0.1
HIDE, SEEK, SETTLE = 30, 300, 5


def toc_files():
    lines = (ADDON / "HideNseek.toc").read_text(encoding="utf-8").splitlines()
    return [line.strip() for line in lines if line.strip() and not line.startswith("#")]


def as_list(table):
    return [table[i] for i in range(1, len(table) + 1)]


class Client:
    def __init__(self, raid, guid, saved=None, cvars=None, on=True, protocol=None, ignored=None):
        self.raid, self.guid = raid, guid
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        self.lua.execute((HERE / "wow_stub.lua").read_text(encoding="utf-8"))
        self.g, self.stub = self.lua.globals(), self.lua.globals().STUB
        self.stub.me = guid
        self.stub.now, self.stub.server = raid.now, raid.server
        for name, value in (cvars or {}).items():
            self.stub.cvars[name] = value
        for name, value in (ignored or {}).items():
            self.stub.ignored[name] = value
        if saved is not None:
            self.g.HideNseekCharDB = self.copy(saved)
        self.sync()
        self.ns = self.lua.table()
        load = self.lua.eval('function(src, name, ns) assert(loadstring(src, name))("HideNseek", ns) end')
        for name in toc_files():
            load((ADDON / name).read_text(encoding="utf-8"), name, self.ns)
        if protocol:
            self.ns.Config.PROTOCOL = protocol
        self.lua.execute(f"math.randomseed({raid.ids.index(guid) + 1})")
        self.stub.fire("ADDON_LOADED", "HideNseek")
        if on and saved is None:
            self.slash("on")
        self.stub.fire("PLAYER_ENTERING_WORLD", saved is None, saved is not None)

    def copy(self, value):
        """The way SavedVariables survive a reload."""
        if lua51.lua_type(value) != "table":
            return value
        out = self.lua.table()
        for key, inner in value.items():
            out[key] = self.copy(inner)
        return out

    def sync(self):
        self.stub.raid = self.lua.table_from([self.lua.table_from(m) for m in self.raid.members])

    def slash(self, text=""):
        self.g.SlashCmdList.HIDENSEEK(text)

    def target(self, guid, how="click"):
        """how: click, tar, frame (a raid frame), camera (turning it while using /tar), near (a quick miss)."""
        s = self.stub
        s.target = None
        s.fire("PLAYER_TARGET_CHANGED")
        s.mouseover = guid if how in ("click", "frame") else None
        s.focusFrame = self.g.PartyFrame if how == "frame" else None
        if how == "tar":
            s.now += 1
        else:
            s.fire("GLOBAL_MOUSE_DOWN")
            s.now += 2 if how == "camera" else 0.1
        s.target = guid
        s.fire("PLAYER_TARGET_CHANGED")
        if how != "tar":
            s.fire("GLOBAL_MOUSE_UP")
        s.mouseover = s.focusFrame = None

    def clear_target(self):
        self.stub.target = None
        self.stub.fire("PLAYER_TARGET_CHANGED")

    @property
    def round(self):
        return self.ns.Game.Round()

    @property
    def phase(self):
        return self.ns.Game.Phase()

    @property
    def role(self):
        return self.ns.Game.MyRole()

    def score(self):
        return self.ns.Round.Count(self.round)

    def result(self):
        return self.round and self.round.result

    def winners(self):
        return [self.ns.Roster.Name(g) for g in as_list(self.round.winners)]

    def printed(self):
        return "\n".join(as_list(self.stub.printed))

    def hidden(self):
        """Whether everything is hidden. Fails if it's half and half."""
        settings = [self.stub.cvars.UnitNameFriendlyPlayerName, self.stub.cvars.nameplateShowFriendlyPlayers]
        shown = [self.g[n].shown for n in ("Minimap", "MinimapCluster", "PartyFrame", "CompactRaidFrameManager")]
        if settings == ["0", "0"] and not any(shown):
            return True
        assert settings == ["1", "1"] and all(shown), (settings, shown)
        return False


class Raid:
    """Player 0 leads and seeks. Messages can be late, lost or doubled."""

    def __init__(self, count=4, seekers=1, off=(), missing=(), old=(), start=True, delay=(0, 0)):
        self.now, self.server = 1000.0, 500000.0
        self.rng = random.Random(7)
        self.delay, self.lose, self.double = (0, 0), 0, 0
        self.mail, self.said, self.channels = [], [], []
        self.longest = 0  # the longest addon message sent
        self.members = [
            dict(guid=f"5826-0A{i:06X}", first=f"P{i}", surname="Og", online=True, leader=i == 0,
                 x=i * 100.0, y=0.0) for i in range(count)
        ]
        self.ids = [m["guid"] for m in self.members]
        self.clients = {
            g: Client(self, g, on=i not in off, protocol=99 if i in old else None)
            for i, g in enumerate(self.ids) if i not in missing
        }
        if start:
            self.open(seekers)
            self.ready()
            self.run(3)
            assert self.lead.phase == "hiding", self.lead.printed()
        self.delay = delay

    def __getitem__(self, i):
        return self.clients[self.ids[i]]

    @property
    def lead(self):
        return self[0]

    def all(self):
        return list(self.clients.values())

    def sync(self):
        for client in self.all():
            client.sync()

    def open(self, seekers=1):
        for guid in self.ids[:seekers]:
            self.lead.ns.Game.Cycle(guid)
        problem = self.lead.ns.Game.Open()
        assert problem is None, problem
        self.run(1)

    def ready(self, but=()):
        for i, guid in enumerate(self.ids):
            if guid in self.clients and i not in but:
                self[i].ns.Game.Ready()

    def run(self, seconds):
        for _ in range(round(seconds / STEP)):
            self.now += STEP
            self.server += STEP
            for client in self.all():
                client.stub.now += STEP
                client.stub.server = self.server
                client.stub.tick(STEP)
                self.post(client)
            self.deliver()

    def post(self, client):
        i = self.ids.index(client.guid)
        name = f"P{i}-Og"  # members can be removed, so not looked up there
        out, chat = as_list(client.stub.out), as_list(client.stub.chat)
        if out:
            client.stub.out = client.lua.table()
        if chat:
            client.stub.chat = client.lua.table()
        for text in out:
            self.longest = max(self.longest, len(text))
            for other in self.all():
                for _ in range(2 if self.rng.random() < self.double else 1):
                    if other is client or self.rng.random() >= self.lose:
                        self.mail.append((self.now + self.rng.uniform(*self.delay), other, text, name))
        for message in chat:
            self.said.append(message.text)
            self.channels.append(message.channel)
            if message.channel == "RAID_WARNING":
                for other in self.all():
                    other.stub.fire("CHAT_MSG_RAID_WARNING", message.text)

    def deliver(self):
        due = [m for m in self.mail if m[0] <= self.now]
        self.mail = [m for m in self.mail if m[0] > self.now]
        for _, client, text, name in sorted(due, key=lambda m: m[0]):
            if client in self.clients.values():
                client.stub.fire("CHAT_MSG_ADDON", "HideNseek", text, "RAID", name)

    def forge(self, text, name):
        """Sends text to everyone as if from a player whose game name is name. It lands on the next run."""
        for client in self.all():
            self.mail.append((self.now, client, text, name))

    def seek(self):
        self.run(HIDE)
        assert self.lead.phase == "seeking"

    def near(self, seeker, hider, yards=5):
        self.members[seeker]["x"] = self.members[hider]["x"] + yards
        self.sync()

    def catch(self, seeker, hider):
        self.near(seeker, hider)
        self[seeker].target(self.ids[hider])

    def log_out(self, i, crash=False):
        client = self.clients.pop(self.ids[i])
        if not crash:
            client.stub.fire("PLAYER_LOGOUT")
        self.members[i]["online"] = False
        self.sync()
        return client

    def log_in(self, i, client, keep=True):
        self.members[i]["online"] = True
        saved = client.g.HideNseekCharDB if keep else client.lua.eval("{ on = true }")
        self.clients[self.ids[i]] = Client(self, self.ids[i], saved=saved, cvars=dict(client.stub.cvars.items()),
                                           ignored=dict(client.stub.ignored.items()))
        self.sync()

    def agreed(self):
        scores = {c.score() for c in self.all()}
        assert len(scores) == 1, scores
        return scores.pop()

    def about(self, words):
        return [text for text in self.said if words in text]
