"""Six isolated installations, a real Godot transport and a local casino-server.

Use the same server and host extension builds as run_casino_network.py.
"""
import json
import os
import secrets
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SERVER = ROOT / "rust/target/debug/casino-server"
STAGES = ("open", "bid", "reveal", "next")


def validate(logs):
    seats = set()
    public = {}
    hidden = {}
    for log in logs:
        records = [line.split(" ", 2) for line in log.splitlines() if line.startswith("BLUFF ")]
        assert tuple(stage for _, stage, _ in records) == STAGES, log[-1200:]
        seat = json.loads(records[0][2])["me"]
        seats.add(seat)
        for _, stage, payload in records:
            state = json.loads(payload)
            assert state.pop("me") == seat and state.pop("ms") > 0
            assert state["players"] == 6 and state["bots"] == [False] * 6
            assert not state["over"] and state["winner"] is None
            assert len(state["hands"]) == 6
            for player, hand in enumerate(state["hands"]):
                if stage != "reveal" and player != seat:
                    assert set(hand) == {"count"}, (stage, seat, player)
                    continue
                dice = hand["dice"]
                assert len(dice) == hand["count"] and all(1 <= d <= 6 for d in dice)
                if stage != "reveal":
                    # Compare the first roll with the subsequent public reveal.
                    if stage != "next":
                        assert hidden.setdefault(player, dice) == dice
                    del hand["dice"]
            assert public.setdefault(stage, state) == state, (stage, seat)
    assert seats == set(range(6))
    opened, bid, reveal, after = [public[s] for s in STAGES]
    assert len({s["id"] for s in public.values()}) == 1
    assert [s["version"] for s in public.values()] == list(range(opened["version"], opened["version"] + 4))
    assert [s["round"] for s in public.values()] == [1, 1, 1, 2]
    assert opened["turn"] == 0 and bid["turn"] == reveal["turn"] == 1
    assert opened["bid"] is after["bid"] is None
    assert bid["bid"] == reveal["bid"] == [2, 5, 0]
    assert opened["result"] is bid["result"] is after["result"] is None
    assert all(len(dice) == 5 for dice in hidden.values())
    assert [h["dice"] for h in reveal["hands"]] == [hidden[i] for i in range(6)]
    count = sum(dice.count(5) for dice in hidden.values())
    loser = 1 if count >= 2 else 0
    assert reveal["result"] == [loser, count] and after["turn"] == loser
    assert [h["count"] for h in after["hands"]] == [4 if i == loser else 5 for i in range(6)]


def run():
    os.chdir(ROOT)
    godot = subprocess.check_output(["scripts/godot_bin.sh"], text=True).strip()
    admin = secrets.token_hex(32)
    clients = []
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)
        with socket.socket() as picker:
            picker.bind(("127.0.0.1", 0))
            port = str(picker.getsockname()[1])
        url = "http://127.0.0.1:" + port
        request = urllib.request.Request(url + "/api/v1/casino/metrics",
                                         headers={"Authorization": "Bearer " + admin})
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
                           XDG_DATA_HOME=str(home), PLAYTABLE_CASINO_URL=url, PLAYTABLE_BLUFF_SYNC=tmp)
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
            validate(reports)
            with urllib.request.urlopen(request, timeout=3) as response:
                data = json.load(response)
            assert data["profiles"] == 6 and data["earned"] == data["balance"] == 72
            assert data["spent"] == data["paid"] == data["participations"] == 0
            print("dados_blefe 6/6 • private cups, bid, doubt, reveal, next round • unchanged PT")
        finally:
            for child in [*clients, server]:
                if child.poll() is None:
                    child.terminate()
                child.wait(timeout=10)


if __name__ == "__main__":
    run()
