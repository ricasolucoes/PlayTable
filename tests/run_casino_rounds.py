"""Reconcile one-coin plays in the four individual games after a restart."""
import hashlib
import json
import os
import secrets
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, HTTPServer
from math import comb
from fractions import Fraction
from pathlib import Path
from threading import Thread

from run_casino_network import ROOT, SERVER


def verify_keno(config):
    """Fix the ticket and count draws, independently of Rust's ticket counts."""
    assert config["paytable_version"] == 2
    rows = config["multipliers_tenths"]
    assert len(rows) == 10
    draws = comb(80, 20)
    doc = (ROOT / "docs/keno.md").read_text(encoding="utf-8").splitlines()
    for n, row in enumerate(rows, 1):
        assert len(row) == n + 1
        counts = [comb(n, k) * comb(80 - n, 20 - k) for k in range(n + 1)]
        assert sum(counts) == draws
        rtp = Fraction(sum(c * t for c, t in zip(counts, row)), 10 * draws)
        assert abs(rtp - Fraction(19, 20)) <= Fraction(1, 2000), (n, rtp)
        factors = " · ".join(str(t // 10) if t % 10 == 0 else f"{t // 10},{t % 10}" for t in row)
        percent = f"{float(rtp * 100):.6f}".replace(".", ",")
        assert f"| {n} | {factors} | {percent}% |" in doc
    print(f"Keno verified for 65 outcomes across {draws} draws per ticket")


def sync(url, token, **command):
    request = urllib.request.Request(url + "/api/v1/casino/sync", json.dumps(command).encode(),
                                     {"Content-Type": "application/json", "Authorization": "Bearer " + token})
    with urllib.request.urlopen(request, timeout=3) as response:
        return json.load(response)


@contextmanager
def drop_first_receipt(url, token):
    """Simulate a lost response *after* the server has committed a debit."""
    attempts = []

    class Relay(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_POST(self):
            if self.headers.get("Authorization") != "Bearer " + token:
                self.send_error(401)
                return
            command = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            data = sync(url, token, **command)
            if "receipt" in data:
                attempts.append((command["play"], data["receipt"]))
                if len(attempts) == 1:
                    self.close_connection = True
                    return
            body = json.dumps(data).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    with HTTPServer(("127.0.0.1", 0), Relay) as server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f"http://127.0.0.1:{server.server_port}"
        finally:
            server.shutdown()
            thread.join(timeout=3)
    assert len(attempts) == 5 and attempts[0] == attempts[1]


@contextmanager
def serving(path, token):
    with socket.socket() as picker:
        picker.bind(("127.0.0.1", 0))
        port = picker.getsockname()[1]
    url = f"http://127.0.0.1:{port}"
    env = dict(os.environ, PLAYTABLE_STATE=str(path), PLAYTABLE_PORT=str(port),
               PLAYTABLE_METRICS_TOKEN=secrets.token_hex(32))
    server = subprocess.Popen([SERVER], env=env)
    try:
        for _ in range(100):
            if server.poll() is not None:
                raise RuntimeError("Server exited")
            try:
                snapshot = sync(url, token, action="state")
                break
            except urllib.error.HTTPError:
                raise
            except urllib.error.URLError:
                time.sleep(.05)
        else:
            raise TimeoutError("Server not ready")
        yield url, snapshot
    finally:
        server.terminate()
        server.wait(timeout=10)


def run():
    os.chdir(ROOT)
    godot = subprocess.check_output(["scripts/godot_bin.sh"], text=True).strip()
    subprocess.run(["cargo", "build", "--manifest-path", "rust/Cargo.toml", "--locked",
                    "--features", "server", "--bin", "casino-server"], check=True)
    subprocess.run(["scripts/build_casino.sh"], check=True)
    token, key = secrets.token_hex(32), secrets.token_hex(32)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)
        (path / "devices.json").write_text(json.dumps({hashlib.sha256(token.encode()).hexdigest(): key}))
        home = path / "client"
        home.mkdir()
        with serving(path, token) as (url, initial):
            assert initial["status"]["balance"] == 0
            env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home), XDG_DATA_HOME=str(home),
                       PLAYTABLE_TOKEN=token, PLAYTABLE_DEVICE_KEY=key, PLAYTABLE_CASINO_URL=url)
            with drop_first_receipt(url, token) as relay:
                env["PLAYTABLE_CASINO_URL"] = relay
                client = subprocess.run([godot, "--headless", "--path", ".", "-s", "tests/casino_rounds_client.gd"],
                                        env=env, timeout=60, text=True, stdout=subprocess.PIPE, check=True)
            verify_keno(json.loads(next(line[5:] for line in client.stdout.splitlines() if line.startswith("KENO "))))
            receipts = json.loads(next(line[7:] for line in client.stdout.splitlines() if line.startswith("ROUNDS ")))
        with serving(path, token) as (url, replay):
            assert replay["history"] == receipts
            assert len({r["request_id"] for r in receipts}) == 4
            status = replay["status"]
            assert status["rounds"] == 4 and status["matches"] == 15
            assert status["earned"] == 60 and status["spent"] == 4
            assert status["paid"] == sum(r["payout"] for r in receipts)
            assert status["balance"] == 56 + status["paid"]
            first = receipts[-1]
            assert first["game"] == "keno" and first["paytable_version"] == 2
            result = first["result"]
            assert len(set(result["drawn"])) == len(result["drawn"]) == 20
            assert set(result["drawn"]) <= set(range(1, 81))
            hits = len(set(first["picks"]).intersection(result["drawn"]))
            assert result["hits"] == hits
            assert result["multiplier_tenths"] == (0, 0, 32, 365)[hits]
            wheel, slots, baccarat, keno = receipts
            returns = [
                keno["result"]["multiplier_tenths"] * 10,
                {"player": 0, "tie": 100, "banker": 195}[baccarat["result"]["winner"]],
                slots["result"]["multiplier"] * 100,
                wheel["result"]["half_units"] * 50,
            ]
            fraction = 0
            for ticket, cents in zip(reversed(receipts), returns):
                assert ticket["stake"] == 1 and ticket.get("fraction_before", 0) == fraction
                whole, fraction = divmod(fraction + cents, 100)
                assert ticket["payout"] == whole and ticket.get("fraction_after", 0) == fraction
            assert status.get("fraction", 0) == fraction
            fields = ("game", "request_id", "bets", "picks", "rules_version", "paytable_version")
            play = {field: first[field] for field in fields}
            play["revision"] = first["id"] - 1
            retry = sync(url, token, action="play", play=play)
            assert retry["receipt"] == first and retry["status"] == status
            print("4/4 individual games at 1 PT, wallet reconciled after dropped response and restart")


if __name__ == "__main__":
    run()
