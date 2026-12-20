//! Salas efêmeras, sem lançamentos na carteira. Os clientes enviam intenções,
//! nunca rolagens, assentos, contagens ou resultados.
use playtable_casino::social::bluff::{CAPACITY, Game};
use serde::Deserialize;
use serde_json::{Value, json};
use std::collections::BTreeMap;

const TURN: u64 = 20_000;
const REVEAL: u64 = 5_000;
const ABSENCE: u64 = 40_000;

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
}

#[derive(Default)]
struct Room {
    seats: Vec<Player>,
    game: Option<Game>,
    deadline: u64,
    version: u64,
}

impl Room {
    fn schedule(&mut self, now: u64) {
        self.version += 1;
        if let Some(g) = &self.game {
            self.deadline = now
                + if g.revealed() {
                    REVEAL
                } else if self.seats[g.turn()].user.is_empty() {
                    1300
                } else {
                    TURN
                };
        }
    }

    fn tick(&mut self, now: u64) -> bool {
        for p in &mut self.seats {
            if now.saturating_sub(p.seen) > ABSENCE && !p.user.is_empty() {
                p.user.clear();
                self.version += 1;
            }
        }
        if self.game.is_none() {
            self.seats.retain(|p| !p.user.is_empty());
        }
        if self.seats.iter().all(|p| p.user.is_empty()) {
            return false;
        }
        if let Some(g) = &mut self.game {
            if g.over() {
                return now < self.deadline + 90_000;
            }
            if self.seats[g.turn()].user.is_empty() && !g.revealed() {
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
        state["bots"] = json!(
            self.seats
                .iter()
                .map(|s| s.user.is_empty())
                .collect::<Vec<_>>()
        );
        state
    }
}

impl Lobby {
    pub fn tick(&mut self, now: u64) {
        self.rooms.retain(|_, room| room.tick(now));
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
            });
            if room.seats.len() == CAPACITY {
                room.game = Some(Game::new(CAPACITY));
            }
            room.schedule(now);
            (id, seat)
        } else {
            return json!({});
        };
        let room = self.rooms.get_mut(&id).unwrap();
        room.seats[seat].seen = now;
        if req.id == id && req.action == "leave" {
            room.seats[seat].user.clear();
            room.version += 1;
            if !room.tick(now) {
                self.rooms.remove(&id);
            }
            return json!({});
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
        room.snapshot(id, seat, now)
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
        assert!(l.rooms.is_empty());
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
