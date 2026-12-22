"""Partidas em rede de verdade: um processo do Godot por aparelho.

    python3 tests/run_rooms_network.py damas ludo          # Wi-Fi e internet
    python3 tests/run_rooms_network.py --door lan damas
    python3 tests/run_rooms_network.py --people 3 --quit 2 ludo
    python3 tests/run_rooms_network.py --cut 2 damas       # o lugar 2 perde o sinal
    python3 tests/run_rooms_network.py --all

Cada aparelho joga sozinho pelo caminho do toque (`tests/net/<jogo>.gd`). No fim
de cada rodada todos escrevem a mesa que estão vendo, e qualquer diferença
reprova. O servidor roda em loopback; nada sai desta máquina.
"""
import argparse
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SERVER = ROOT / "rust/rooms/target/debug/playtable-rooms"


def catalog():
    """Jogo -> (mínimo, máximo, a máquina assume a cadeira de quem sai)."""
    text = (ROOT / "core/configs/GameCatalog.gd").read_text()
    games = {}
    entry = re.compile(r'res://games/(\w+)/[^\n]*\n[^\n]*\.networked\(([^)]*)\)')
    for game, args in entry.findall(text):
        parts = [p.strip() for p in args.split(",") if p.strip()]
        games[game] = (int(parts[0]) if parts else 2, int(parts[1]) if len(parts) > 1 else 2,
                       len(parts) > 2 and parts[2] == "true")
    return games


def free_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


class Server:
    def __enter__(self):
        subprocess.run(["cargo", "build", "--locked", "--manifest-path", "rust/rooms/Cargo.toml"],
                       cwd=ROOT, check=True)
        port = free_port()
        self.api = f"http://127.0.0.1:{port}/api/v2"
        self.process = subprocess.Popen([SERVER], env=dict(os.environ, ROOMS_PORT=str(port)),
                                        stdout=subprocess.DEVNULL)
        for _ in range(200):
            try:
                self.health()
                return self
            except OSError:
                time.sleep(0.05)
        raise RuntimeError("O servidor não subiu")

    def health(self):
        with urllib.request.urlopen(self.api[:-7] + "/health", timeout=5) as response:
            return json.load(response)

    def __exit__(self, *_):
        self.process.terminate()
        self.process.wait(10)


def match(godot, game, door, people, options, api):
    """Uma partida. Devolve a lista de problemas."""
    low, high, bots = catalog()[game]
    leaver = (1 if options.host_quits else people) if options.quit else 0
    # Sem máquina para assumir a cadeira, a saída encerra a partida.
    total_rounds = options.rounds if bots or not options.quit else 1
    stay = [str(s) for s in range(1, people + 1) if s != leaver]
    problems, events = [], []
    with tempfile.TemporaryDirectory() as tmp:
        phones = []
        for seat in range(1, people + 1):
            home = Path(tmp) / f"home{seat}"
            home.mkdir()
            env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home), XDG_DATA_HOME=str(home),
                       NETTEST_OUT=tmp, NETTEST_GAME=game, NETTEST_DOOR=door, NETTEST_SEAT=str(seat), NETTEST_QUICK=str(int(options.quick)), NETTEST_PUBLIC=str(int(options.public)),
                       NETTEST_PEOPLE=str(people), NETTEST_CAP=str(max(people, low)), NETTEST_SEED=str(options.seed),
                       NETTEST_ROUNDS=str(total_rounds), NETTEST_STAY=",".join(stay),
                       NETTEST_QUIT_AFTER=str(options.quit if seat == leaver else 0),
                       NETTEST_CUT_AFTER=str(options.cut if seat == min(2, people) else 0))
            for name in ("PLAYTABLE_CASINO_URL", "PLAYTABLE_TOKEN", "PLAYTABLE_DEVICE_KEY", "PLAYTABLE_API"):
                env.pop(name, None)
            if api:
                env["PLAYTABLE_API"] = api
            log = open(Path(tmp) / f"{seat}.log", "w")
            phones.append(subprocess.Popen([godot, "--headless", "--path", str(ROOT), "-s", "tests/net/client.gd"],
                                           env=env, stdout=log, stderr=subprocess.STDOUT))
            # A ordem de chegada é a dos lugares.
            wait_seat(tmp, phones, seat)
        for seat, phone in enumerate(phones, 1):
            try:
                code = phone.wait(options.limit)
            except subprocess.TimeoutExpired:
                phone.kill()
                code = "sem resposta"
            text = (Path(tmp) / f"{seat}.log").read_text(errors="replace")
            notes = [json.loads(line[4:]) for line in text.splitlines() if line.startswith("NET ")]
            events.append(notes)
            if code != 0:
                problems.append(f"lugar {seat} terminou com {code}: "
                                + "; ".join(n["why"] for n in notes if n["event"] == "fail"))
            errors = re.findall(r"SCRIPT ERROR:.*(?:\n\s+at:.*)?", text)
            problems += [f"lugar {seat}: {e}" for e in errors[:3]]
            if options.verbose or code != 0:
                print(f"--- lugar {seat}\n" + text[-2500:])
    rounds = {}
    for seat, notes in enumerate(events, 1):
        for note in notes:
            if note["event"] == "round":
                rounds.setdefault(note["round"], {})[seat] = json.dumps([note["seed"], note["table"]], sort_keys=True)
    for number in range(1, total_rounds + 1):
        tables = {s: t for s, t in rounds.get(number, {}).items() if str(s) in stay}
        if len(tables) != len(stay):
            problems.append(f"rodada {number}: só {sorted(tables)} terminaram")
        elif len(set(tables.values())) != 1:
            problems.append(f"rodada {number}: mesas diferentes\n" + "\n".join(f"  {s}: {t}" for s, t in tables.items()))
    seen = [n["event"] for notes in events for n in notes]
    if options.cut and not any(n["event"] == "link" and not n["on"] for notes in events for n in notes):
        problems.append("a queda não aconteceu")
    if options.quit and ("player_left" if bots else "peer_left") not in seen:
        problems.append("ninguém soube da saída")
    return problems


def wait_seat(tmp, phones, seat):
    """Espera o aparelho entrar na sala antes de abrir o próximo."""
    mark = Path(tmp) / ("room" if seat == 1 else f"seated-{seat}")
    limit = time.time() + 120
    while time.time() < limit and phones[-1].poll() is None and not mark.exists():
        time.sleep(0.05)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("games", nargs="*")
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--door", choices=["lan", "server", "both"], default="both")
    parser.add_argument("--people", type=int, default=0, help="padrão: a mesa cheia")
    parser.add_argument("--rounds", type=int, default=2)
    parser.add_argument("--seed", type=int, default=7)
    parser.add_argument("--quit", type=int, default=0, help="o último lugar sai depois de N jogadas")
    parser.add_argument("--host-quits", action="store_true",
                        help="com --quit, sai quem abriu a sala; no Wi-Fi isso fecha a sala, use --door server")
    parser.add_argument("--quick", action="store_true", help="partida rápida em vez de código; use --door server")
    parser.add_argument("--public", action="store_true",
                        help="sala pública, achada pela lista em vez de código; use --door server")
    parser.add_argument("--api", default="", help="servidor já publicado, com --door server; poucas partidas por vez")
    parser.add_argument("--cut", type=int, default=0, help="o lugar 2 perde a conexão depois de N jogadas")
    parser.add_argument("--limit", type=int, default=280)
    parser.add_argument("--verbose", action="store_true")
    options = parser.parse_args()
    known = catalog()
    games = sorted(known) if options.all else options.games
    unknown = [g for g in games if g not in known]
    if not games or unknown:
        parser.error(f"Jogos em rede: {', '.join(sorted(known))}. Desconhecidos: {unknown}")
    godot = subprocess.check_output([ROOT / "scripts/godot_bin.sh"], text=True).strip()
    doors = ["lan", "server"] if options.door == "both" else [options.door]
    failed = False

    def run(door, api):
        nonlocal failed
        for game in games:
            people = options.people or known[game][1]
            began = time.time()
            problems = match(godot, game, door, people, options, api)
            failed = failed or bool(problems)
            print(f"{'FALHOU' if problems else 'ok':6} {game} · {door} · {people} aparelhos · "
                  f"{options.rounds} rodadas · {time.time() - began:.0f} s", flush=True)
            for problem in problems:
                print("   ", problem[:3000], flush=True)

    if "lan" in doors:
        run("lan", "")
    if options.api:
        run("server", options.api)
    elif "server" in doors:
        with Server() as server:
            run("server", server.api)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
