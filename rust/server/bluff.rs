//! Salas efêmeras, sem lançamentos na carteira. Os clientes enviam intenções,
//! nunca rolagens, assentos, contagens ou resultados.
use playtable_casino::social::bluff::{CAPACITY, Game};
use serde::Deserialize;
use serde_json::{Value, json};
use std::collections::BTreeMap;

const TURN: u64 = 20_000;
const REVEAL: u64 = 5_000;
const REPLAY_GRACE: u64 = 15_000;
const ABSENCE: u64 = 40_000;
const RECONNECT: u64 = 90_000;

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Request {
    action: String,
    id: u64,
    version: u64,
}

#[derive(Default)]
pub struct Lobby {
    next: u64,
    rooms: BTreeMap<u64, Room>,
}

struct Player {
    user: String,
    seen: u64,
    away: bool,
}

struct Reveal {
    version: u64,
    expires: u64,
    view: Value,
}

#[derive(Default)]
struct Room {
    seats: Vec<Player>,
    game: Option<Game>,
    deadline: u64,
    version: u64,
    reveal: Option<Reveal>,
}

impl Room {
    fn schedule(&mut self, now: u64) {
        self.version += 1;
        if let Some(g) = &self.game {
            self.deadline = now
                + if g.revealed() {
                    REVEAL
                } else if self.seats[g.turn()].away {
                    1300
                } else {
                    TURN
                };
            // O histórico dura só até a rodada seguinte e contém exclusivamente
            // a visão já pública. A versão é a do início da revelação, mesmo
            // se uma saída mudar a versão da sala durante esses cinco segundos.
            if g.revealed() {
                self.reveal = (!g.over()).then(|| Reveal {
                    version: self.version,
                    expires: self.deadline + REPLAY_GRACE,
                    view: self.snapshot(0, 0, self.deadline),
                });
            }
        }
    }

    fn tick(&mut self, now: u64) -> bool {
        if self.reveal.as_ref().is_some_and(|r| r.expires <= now) {
            self.reveal = None;
        }
        for p in &mut self.seats {
            let age = now.saturating_sub(p.seen);
            if age > ABSENCE && !p.away {
                p.away = true;
                self.version += 1;
            }
            // O robô assume o turno, mas uma queda curta não expulsa o dono
            // da mão. A saída explícita apaga o vínculo imediatamente.
            if age > RECONNECT {
                p.user.clear();
            }
        }
        if self.game.is_none() {
            self.seats.retain(|p| !p.away);
        }
        if self.seats.iter().all(|p| p.user.is_empty()) {
            return false;
        }
        if let Some(g) = &mut self.game {
            if g.over() {
                return now < self.deadline + 90_000;
            }
            if self.seats[g.turn()].away && !g.revealed() {
                self.deadline = self.deadline.min(now + 1300);
            }
            if now >= self.deadline {
                g.advance();
                self.schedule(now);
            }
        }
        true
    }

    fn snapshot(&self, id: u64, seat: usize, now: u64) -> Value {
        let mut state = self
            .game
            .as_ref()
            .map_or_else(|| json!({"me":seat}), |g| g.view(seat));
        state["id"] = json!(id);
        state["version"] = json!(self.version);
        state["ms"] = json!(self.deadline.saturating_sub(now));
        state["players"] = json!(self.seats.len());
        state["bots"] = json!(self.seats.iter().map(|s| s.away).collect::<Vec<_>>());
        state
    }

    fn response(&self, req: &Request, id: u64, seat: usize, now: u64) -> Value {
        let mut state = self.snapshot(id, seat, now);
        // Um retry de DUVIDO! pode chegar depois de os copos se fecharem.
        // A resposta principal sempre acompanha a versão e o relógio atuais.
        if let Some(last) = &self.reveal
            && now < last.expires
            && req.id == id
            && (1..last.version).contains(&req.version)
            && (matches!(req.action.as_str(), "watch" | "doubt") || req.action.starts_with("bid/"))
            && self.game.as_ref().is_some_and(|g| !g.revealed())
        {
            let mut replay = last.view.clone();
            replay["id"] = json!(id);
            replay["me"] = json!(seat);
            state["replay"] = replay;
        }
        state
    }
}

impl Lobby {
    pub fn tick(&mut self, now: u64) {
        self.rooms.retain(|_, room| room.tick(now));
    }

    pub fn metrics(&self) -> Value {
        let (mut rooms, mut humans, mut max_humans) = (0, 0, 0);
        for room in self.rooms.values() {
            let n = room.seats.iter().filter(|p| !p.away).count();
            if n > 0 {
                rooms += 1;
                humans += n;
                max_humans = max_humans.max(n);
            }
        }
        json!({"rooms":rooms, "humans":humans, "max_humans":max_humans})
    }

    pub fn request(&mut self, user: &str, req: Request, now: u64) -> Value {
        let current = self.rooms.iter().find_map(|(&id, room)| {
            room.seats
                .iter()
                .position(|s| s.user == user)
                .map(|seat| (id, seat))
        });
        let (id, seat) = if let Some(pair) = current {
            pair
        } else if req.action == "join" {
            let id = self
                .rooms
                .iter()
                .find(|(_, room)| room.game.is_none() && room.seats.len() < CAPACITY)
                .map(|(&id, _)| id)
                .unwrap_or_else(|| {
                    self.next += 1;
                    self.next
                });
            let room = self.rooms.entry(id).or_default();
            let seat = room.seats.len();
            room.seats.push(Player {
                user: user.into(),
                seen: now,
                away: false,
            });
            if room.seats.len() == CAPACITY {
                room.game = Some(Game::new(CAPACITY));
            }
            room.schedule(now);
            (id, seat)
        } else {
            return json!({});
        };
        if req.action != "join" && req.id != id {
            return json!({});
        }
        let room = self.rooms.get_mut(&id).unwrap();
        if req.action == "leave" {
            room.seats[seat].user.clear();
            room.seats[seat].away = true;
            room.version += 1;
            if !room.tick(now) {
                self.rooms.remove(&id);
            }
            return json!({});
        }
        room.seats[seat].seen = now;
        if room.seats[seat].away {
            room.seats[seat].away = false;
            room.version += 1;
            if room
                .game
                .as_ref()
                .is_some_and(|g| !g.revealed() && g.turn() == seat)
            {
                room.deadline = now + TURN;
            }
            // Não aplique uma intenção anterior à substituição pelo robô.
            return room.response(&req, id, seat, now);
        }
        // Uma repetição ou uma jogada de outra vez só atualiza a tela.
        if req.id == id && req.version == room.version {
            if let Some(game) = &mut room.game {
                if game.act(seat, &req.action) {
                    room.schedule(now)
                }
            } else if req.action == "start" && room.seats.len() >= 2 {
                room.game = Some(Game::new(room.seats.len()));
                room.schedule(now);
            }
        }
        room.response(&req, id, seat, now)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn ask(lobby: &mut Lobby, user: &str, action: &str, version: u64, now: u64) -> Value {
        lobby.request(
            user,
            Request {
                action: action.into(),
                id: 1,
                version,
            },
            now,
        )
    }

    #[test]
    fn joins_privacy_replay_disconnect_and_ttl() {
        let mut l = Lobby::default();
        for n in 1..=7 {
            let r = ask(&mut l, &n.to_string(), "join", 0, 0);
            assert_eq!(r["players"], (n - 1) % 6 + 1);
            assert_eq!(r["id"], if n == 7 { 2 } else { 1 });
        }
        let v = ask(&mut l, "3", "join", 0, 100);
        assert_eq!(v["me"], 2);
        assert!(v["hands"][0].get("dice").is_none());
        assert_eq!(v["hands"][2]["dice"].as_array().unwrap().len(), 5);
        assert_eq!(ask(&mut l, "3", "bid/2/5", 6, 200)["turn"], 0);
        assert_eq!(ask(&mut l, "1", "bid/2/5", 6, 200)["turn"], 1);
        assert_eq!(ask(&mut l, "2", "doubt", 6, 300)["version"], 7);
        let reveal = ask(&mut l, "2", "doubt", 7, 400);
        assert!(
            reveal["hands"]
                .as_array()
                .unwrap()
                .iter()
                .all(|h| h.get("dice").is_some())
        );
        l.tick(5500);
        let next = ask(&mut l, "3", "watch", 8, 5500);
        assert_eq!(next["round"], 2);
        assert!(next["hands"][0].get("dice").is_none());
        ask(&mut l, "1", "leave", 1, 6000);
        assert_eq!(ask(&mut l, "3", "watch", 0, 7000)["bots"][0], true);
        l.tick(26000);
        assert!(
            ask(&mut l, "3", "watch", 0, 26000)["version"]
                .as_u64()
                .unwrap()
                > 10
        );
        l.tick(80_000);
        assert_eq!(l.metrics(), json!({"rooms":0,"humans":0,"max_humans":0}));
        l.tick(26_000 + RECONNECT + 1);
        assert!(l.rooms.is_empty());
    }

    fn full_room() -> Lobby {
        let mut l = Lobby::default();
        for n in 1..=6 {
            ask(&mut l, &n.to_string(), "join", 0, 0);
        }
        l
    }

    #[test]
    fn delayed_watch_and_retry_replay_only_the_last_public_reveal() {
        let mut l = full_room();
        ask(&mut l, "1", "bid/2/5", 6, 200);
        let reveal = ask(&mut l, "2", "doubt", 7, 400);
        assert_eq!(reveal["version"], 8);
        assert!(reveal.get("replay").is_none());
        ask(&mut l, "6", "leave", 8, 900);
        l.tick(400 + REVEAL);
        let timely = ask(&mut l, "4", "watch", 8, 5500);
        assert_eq!(timely["version"], 10);
        assert!(timely.get("replay").is_none());
        for (user, action, seat) in [("3", "watch", 2), ("2", "doubt", 1), ("1", "bid/2/5", 0)] {
            let now = ask(&mut l, user, action, 7, 5600);
            assert_eq!(now["round"], 2);
            assert_eq!(now["version"], timely["version"]);
            assert!(now["result"].is_null() && now["bid"].is_null());
            for (i, hand) in now["hands"].as_array().unwrap().iter().enumerate() {
                assert_eq!(hand.get("dice").is_some(), i == seat);
            }
            let mut expected = reveal.clone();
            expected["me"] = json!(seat);
            expected["ms"] = json!(0);
            assert_eq!(now["replay"], expected);
            let current = ask(&mut l, user, "watch", 10, 5600);
            assert!(current.get("replay").is_none());
        }
        assert_eq!(ask(&mut l, "6", "watch", 7, 6000), json!({}));
        assert!(ask(&mut l, "4", "watch", 0, 6000).get("replay").is_none());
        let expired = 400 + REVEAL + REPLAY_GRACE;
        l.tick(expired);
        assert!(
            ask(&mut l, "5", "watch", 7, expired)
                .get("replay")
                .is_none()
        );
    }

    #[test]
    fn server_challenge_during_timeout_is_also_replayable() {
        let mut l = full_room();
        ask(&mut l, "1", "bid/30/6", 6, 0);
        l.tick(TURN);
        let reveal = ask(&mut l, "2", "watch", 7, TURN);
        assert!(reveal["result"].is_array());
        l.tick(TURN + REVEAL);
        let next = ask(&mut l, "3", "watch", 7, TURN + REVEAL);
        assert_eq!(next["replay"]["hands"], reveal["hands"]);
        assert_eq!(next["replay"]["me"], 2);
        assert!(next["hands"][1].get("dice").is_none());
    }

    #[test]
    fn returning_owner_reclaims_the_same_hand_without_playing_a_stale_action() {
        let mut l = full_room();
        let original = ask(&mut l, "2", "watch", 6, 0);
        for user in ["1", "3", "4", "5", "6"] {
            ask(&mut l, user, "watch", 6, ABSENCE - 1);
        }
        l.tick(ABSENCE - 1);
        l.tick(ABSENCE + 1);
        assert_eq!(l.metrics(), json!({"rooms":1,"humans":5,"max_humans":5}));
        let watching = ask(&mut l, "3", "watch", 7, ABSENCE + 2);
        assert_eq!(watching["bots"][1], true);
        assert_eq!(watching["turn"], 1);
        let returned = ask(&mut l, "2", "doubt", 7, ABSENCE + 3);
        assert_eq!(returned["bots"][1], false);
        assert_eq!(returned["hands"], original["hands"]);
        assert_eq!(returned["ms"], TURN);
        assert_eq!(returned["version"], 9);
        assert_eq!(returned["turn"], 1);
        assert!(returned["result"].is_null());
        assert_eq!(l.metrics(), json!({"rooms":1,"humans":6,"max_humans":6}));
        assert!(ask(&mut l, "2", "doubt", 9, ABSENCE + 4)["result"].is_array());
    }

    #[test]
    fn watch_never_joins_another_room_after_expiry_or_explicit_leave() {
        let mut l = full_room();
        ask(&mut l, "1", "leave", 6, 1);
        l.tick(ABSENCE + 1);
        assert_eq!(ask(&mut l, "1", "watch", 6, ABSENCE + 2), json!({}));
        let v = ask(&mut l, "2", "watch", 6, ABSENCE + 2);
        assert_eq!(v["me"], 1);
        assert_eq!(v["bots"][1], false);
        l.tick(RECONNECT + 1);
        assert_eq!(ask(&mut l, "3", "watch", 6, RECONNECT + 1), json!({}));
        assert_eq!(ask(&mut l, "3", "join", 0, RECONNECT + 2)["id"], 2);
        assert_eq!(ask(&mut l, "3", "watch", 6, RECONNECT + 3), json!({}));
        assert_eq!(l.metrics(), json!({"rooms":1,"humans":1,"max_humans":1}));
    }

    #[test]
    fn two_players_manual_start() {
        let mut l = Lobby::default();
        ask(&mut l, "a", "join", 0, 0);
        assert!(ask(&mut l, "a", "start", 1, 1).get("hands").is_none());
        ask(&mut l, "b", "join", 0, 2);
        assert_eq!(ask(&mut l, "a", "start", 2, 3)["round"], 1);
        assert_eq!(ask(&mut l, "c", "join", 0, 4)["id"], 2);
    }
}
