"""Six real Godot processes at each shared table on a loopback server."""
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
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SERVER = ROOT / "rust/target/debug/casino-server"


def run():
    os.chdir(ROOT)
    godot = subprocess.check_output(["scripts/godot_bin.sh"], text=True).strip()
    subprocess.run(["cargo", "build", "--manifest-path", "rust/Cargo.toml", "--locked",
                    "--features", "server", "--bin", "casino-server"], check=True)
    subprocess.run(["scripts/build_casino.sh"], check=True)
    for game in ("roleta_americana", "dragon_tiger"):
        run_table(godot, game)


def run_table(godot, game):
    clients = []
    devices = {secrets.token_hex(32): secrets.token_hex(32) for _ in range(6)}
    admin = secrets.token_hex(32)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)
        # Três perfis legados e três instalações sem provisionamento compartilham a mesa.
        (path / "devices.json").write_text(json.dumps({
            hashlib.sha256(t.encode()).hexdigest(): k for t, k in list(devices.items())[:3]
        }))
        with socket.socket() as port_picker:
            port_picker.bind(("127.0.0.1", 0))
            port = port_picker.getsockname()[1]
        url = f"http://127.0.0.1:{port}"

        def metrics(token):
            req = urllib.request.Request(url + "/api/v1/casino/metrics",
                                         headers={"Authorization": "Bearer " + token})
            with urllib.request.urlopen(req, timeout=3) as response:
                return json.load(response)

        server = subprocess.Popen([SERVER], env=dict(os.environ, PLAYTABLE_STATE=tmp,
                                  PLAYTABLE_METRICS_TOKEN=admin, PLAYTABLE_PORT=str(port)))
        try:
            for _ in range(100):
                if server.poll() is not None:
                    raise RuntimeError("Server exited")
                try:
                    metrics(admin)
                    break
                except urllib.error.URLError:
                    time.sleep(.05)
            try:
                metrics(next(iter(devices)))
                raise AssertionError("Player accessed administrative data")
            except urllib.error.HTTPError as exc:
                assert exc.code == 403
            for i, (token, key) in enumerate(devices.items()):
                home = str(path / str(i))
                Path(home).mkdir()
                env = dict(os.environ, HOME=home, CFFIXED_USER_HOME=home, XDG_DATA_HOME=home,
                           PLAYTABLE_TOKEN=token, PLAYTABLE_DEVICE_KEY=key, PLAYTABLE_CASINO_URL=url,
                           PLAYTABLE_TEST_GAME=game, PLAYTABLE_TEST_SIDE=("dragon", "tie", "tiger")[i % 3])
                if i >= 3:
                    env.pop("PLAYTABLE_TOKEN")
                    env.pop("PLAYTABLE_DEVICE_KEY")
                display = ["--headless"]
                if i == 0 and env.get("PLAYTABLE_SCREENSHOTS"):
                    display = ["--audio-driver", "Dummy", "--resolution", "720x1280"]
                else:
                    env.pop("PLAYTABLE_SCREENSHOTS", None)
                with (path / f"{i}.log").open("w") as log:
                    clients.append(subprocess.Popen([godot, *display, "--path", ".", "-s",
                                                      "tests/casino_client.gd"], env=env,
                                                     stdout=log, stderr=subprocess.STDOUT))
            deadline = time.monotonic() + 55
            while any(c.poll() is None for c in clients) and time.monotonic() < deadline:
                if any(c.poll() not in (None, 0) for c in clients):
                    break
                time.sleep(.2)
            reports = [(path / f"{i}.log").read_text() for i in range(6)]
            if any(c.poll() != 0 for c in clients):
                print([c.poll() for c in clients], metrics(admin))
                for log in set(reports):
                    print(log[-1100:])
                raise AssertionError("Client failed")
            receipts = [l for log in reports for l in log.splitlines() if l.startswith("RECEIPT ")]
            assert len(receipts) == 6 and len(set(receipts)) == 1, receipts
            data = metrics(admin)
            assert data["profiles"] == 6
            assert data["usage"]["peak"] == data["participations"] == data["accepted"] == 6
            assert data["games"]["jogo_da_velha"][:2] == [18, 18]
            stake = 6 if game == "dragon_tiger" else 60
            assert data["earned"] == 72 and data["spent"] == stake
            assert data["balance"] == 72 - stake + data["paid"]
            assert data["simulations"][game] == [6, stake, data["paid"]]
            if game == "dragon_tiger":
                deal = json.loads(receipts[0].split(" ", 2)[2])
                assert data["usage"]["dragon_tiger"] == {deal["winner"]: 1}
                assert not data["usage"]["outcomes"]
            elif os.environ.get("PLAYTABLE_GESTAO_DIR"):
                views = path / "views"
                views.mkdir()
                test_env = dict(os.environ, APP_ENV="testing", SESSION_DRIVER="array",
                                DB_CONNECTION="disabled", CACHE_STORE="array", LOG_CHANNEL="stderr",
                                VIEW_COMPILED_PATH=str(views), PLAYTABLE_TEST_SERVER=url,
                                PLAYTABLE_TEST_METRICS_TOKEN=admin)
                subprocess.run(["vendor/bin/phpunit", "--do-not-cache-result",
                                "tests/Feature/PlayTableCasinoTest.php"], check=True,
                               cwd=os.environ["PLAYTABLE_GESTAO_DIR"], env=test_env)
            print(game, "6/6 clients", receipts[0], "18 wins, ledger and metrics reconciled")
        finally:
            for child in [*clients, server]:
                if child.poll() is None:
                    child.terminate()
                child.wait(timeout=10)


if __name__ == "__main__":
    run()
