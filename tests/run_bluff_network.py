"""Six isolated installations, a real Godot transport and a local casino-server.

Use the same server and host extension builds as run_casino_network.py.
"""
import json
import os
import secrets
import socket
import subprocess
import tempfile
import threading
import time
import urllib.error
import urllib.request
from contextlib import closing
from http.client import HTTPConnection
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SERVER = ROOT / "rust/target/debug/casino-server"
FIRST = ("open", "bid", "reveal", "next")


class LostReply(BaseHTTPRequestHandler):
    """Drop the first challenge reply after its successful commit on loopback."""

    def log_message(self, *_args):
        pass

    def do_POST(self):
        if self.path != "/api/v1/casino/sync":
            self.send_error(404)
            return
        body = self.rfile.read(int(self.headers["Content-Length"]))
        with closing(HTTPConnection("127.0.0.1", self.server.backend, timeout=3)) as upstream:
            upstream.request("POST", self.path, body, {
                "Content-Type": "application/json", "Authorization": self.headers["Authorization"]})
            response = upstream.getresponse()
            data = response.read()
        action = json.loads(body).get("bluff", {})
        if response.status == 200 and action.get("action") == "doubt":
            snapshot = json.loads(data)["bluff"]
            snapshot.pop("ms")
            self.server.challenges.append((action, snapshot))
            if len(self.server.challenges) == 1:
                self.close_connection = True
                return
        self.send_response(response.status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def validate(logs, challenges):
    assert len(challenges) == 3, "Expected a single automatic retry for the first lost reply"
    assert challenges[0] == challenges[1], "Retry must preserve the command and its result"
    assert [view["me"] for _, view in challenges] == [1, 1, 0]
    seats = set()
    public = {}
    hidden = {}
    for log in logs:
        records = [line.split(" ", 2) for line in log.splitlines() if line.startswith("BLUFF ")]
        stages = tuple(stage for _, stage, _ in records)
        assert stages[:4] == FIRST, log[-1200:]
        first_bidder = json.loads(records[3][2])["turn"]
        raises = tuple(f"raise{i}" for i in range(first_bidder, 6))
        assert stages == FIRST + raises + ("reveal2", "end"), stages
        seat = json.loads(records[0][2])["me"]
        seats.add(seat)
        for _, stage, payload in records:
            state = json.loads(payload)
            assert state.pop("me") == seat and state.pop("ms") > 0
            assert state["players"] == 6 and state["bots"] == [False] * 6
            assert not state["over"] and state["winner"] is None
            assert len(state["hands"]) == 6
            for player, hand in enumerate(state["hands"]):
                if not stage.startswith("reveal") and player != seat:
                    assert set(hand) == {"count"}, (stage, seat, player)
                    continue
                dice = hand["dice"]
                assert len(dice) == hand["count"] and all(1 <= d <= 6 for d in dice)
                if not stage.startswith("reveal"):
                    assert hidden.setdefault((state["round"], player), dice) == dice
                    del hand["dice"]
            assert public.setdefault(stage, state) == state, (stage, seat)
    assert seats == set(range(6))
    opened, bid, reveal, after = [public[s] for s in FIRST]
    assert len({s["id"] for s in public.values()}) == 1
    assert [s["version"] for s in public.values()] == list(range(opened["version"], opened["version"] + len(public)))
    assert [s["round"] for s in public.values()] == [1] * 3 + [2] * (len(public) - 4) + [3]
    assert opened["turn"] == 0 and bid["turn"] == reveal["turn"] == 1
    assert opened["bid"] is after["bid"] is None
    assert bid["bid"] == reveal["bid"] == [2, 5, 0]
    assert opened["result"] is bid["result"] is after["result"] is None
    for i in range(after["turn"], 6):
        step = public[f"raise{i}"]
        assert step["bid"] == [i + 1, 3, i] and step["turn"] == (i + 1) % 6
        assert step["result"] is None
    counts = [5] * 6
    for number, (proof, following, challenger, expected) in enumerate((
            (reveal, after, 1, [2, 5, 0]),
            (public["reveal2"], public["end"], 0, [6, 3, 5])), start=1):
        quantity, face, bidder = expected
        assert proof["bid"] == expected and proof["turn"] == challenger
        dice = [hidden[number, i] for i in range(6)]
        assert [len(cup) for cup in dice] == counts
        assert [h["dice"] for h in proof["hands"]] == dice
        count = sum(cup.count(face) for cup in dice)
        loser = challenger if count >= quantity else bidder
        assert proof["result"] == [loser, count] and following["turn"] == loser
        assert following["bid"] is following["result"] is None
        counts[loser] -= 1
        assert [h["count"] for h in following["hands"]] == counts


def run():
    os.chdir(ROOT)
    godot = subprocess.check_output(["scripts/godot_bin.sh"], text=True).strip()
    admin = secrets.token_hex(32)
    clients = []
    with tempfile.TemporaryDirectory() as tmp, ThreadingHTTPServer(("127.0.0.1", 0), LostReply) as relay:
        path = Path(tmp)
        with socket.socket() as picker:
            picker.bind(("127.0.0.1", 0))
            port = str(picker.getsockname()[1])
        url = "http://127.0.0.1:" + port
        request = urllib.request.Request(url + "/api/v1/casino/metrics",
                                         headers={"Authorization": "Bearer " + admin})
        relay.backend = int(port)
        relay.challenges = []
        thread = threading.Thread(target=relay.serve_forever, daemon=True)
        thread.start()
        client_url = f"http://127.0.0.1:{relay.server_port}"
        server = subprocess.Popen([SERVER], env=dict(os.environ, PLAYTABLE_STATE=tmp,
                                  PLAYTABLE_PORT=port, PLAYTABLE_METRICS_TOKEN=admin))
        try:
            for _ in range(100):
                if server.poll() is not None:
                    raise RuntimeError("Server exited")
                try:
                    with urllib.request.urlopen(request, timeout=3):
                        break
                except urllib.error.URLError:
                    time.sleep(.05)
            else:
                raise TimeoutError("Local server did not start")
            logs = []
            for i in range(6):
                home = path / str(i)
                home.mkdir()
                env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home),
                           XDG_DATA_HOME=str(home), PLAYTABLE_CASINO_URL=client_url, PLAYTABLE_BLUFF_SYNC=tmp)
                env.pop("PLAYTABLE_TOKEN", None)
                env.pop("PLAYTABLE_DEVICE_KEY", None)
                logs.append(home / "client.log")
                with logs[-1].open("w") as log:
                    clients.append(subprocess.Popen([godot, "--headless", "--path", ".", "-s",
                                                      "tests/bluff_client.gd"], env=env,
                                                     stdout=log, stderr=subprocess.STDOUT))
            deadline = time.monotonic() + 45
            while any(c.poll() is None for c in clients) and time.monotonic() < deadline:
                if any(c.poll() not in (None, 0) for c in clients):
                    break
                time.sleep(.1)
            reports = [log.read_text() for log in logs]
            if any(c.poll() != 0 for c in clients):
                for i, log in enumerate(reports):
                    print(i, clients[i].poll(), log[-1200:])
                raise AssertionError("Client failed or timed out")
            validate(reports, relay.challenges)
            with urllib.request.urlopen(request, timeout=3) as response:
                data = json.load(response)
            assert data["profiles"] == 6 and data["earned"] == data["balance"] == 72
            assert data["spent"] == data["paid"] == data["participations"] == 0
            print("dados_blefe 6/6 • two rounds, private cups, lost challenge reply, one retry • unchanged PT")
        finally:
            relay.shutdown()
            thread.join(timeout=3)
            for child in [*clients, server]:
                if child.poll() is None:
                    child.terminate()
                child.wait(timeout=10)


if __name__ == "__main__":
    run()
