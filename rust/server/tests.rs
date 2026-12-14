use super::{CUTOFF, CYCLE, Casino, Command, Event};
use crate::{Arc, Mutex, Value, env, fs, hash, secret};
use playtable_casino::economy::{Bets, Match, Wallet};
use std::path::PathBuf;
struct Arena(PathBuf);
impl Arena {
    fn new() -> Self {
        Self(env::temp_dir().join(secret().unwrap()))
    }
    fn open(&self) -> Casino {
        Casino::open(
            &self.0,
            (0..8)
                .map(|i| (i.to_string(), hash(&i.to_string())))
                .collect(),
        )
        .unwrap()
    }
    fn fund(&self, casino: &mut Casino, user: &str) {
        let mut device = Wallet::open(&self.0.join(format!("device-{user}"))).unwrap();
        device.begin("memoria".into());
        device
            .finish(Match {
                game: "memoria".into(),
                points: 9900,
                ..Default::default()
            })
            .unwrap();
        for _ in 0..2 {
            let state = casino
                .request(
                    user,
                    Command {
                        action: "state".into(),
                        proof: device.report(0, &hash(user)),
                        notice: 1,
                        ..Default::default()
                    },
                    0,
                )
                .unwrap();
            assert_eq!(state["status"]["balance"], 100);
        }
    }
}
impl Drop for Arena {
    fn drop(&mut self) {
        fs::remove_dir_all(&self.0).unwrap();
    }
}
fn action(name: &str, table: u64) -> Command {
    Command {
        action: name.into(),
        table,
        ..Default::default()
    }
}
fn bet(id: &str) -> Command {
    Command {
        bets: Bets::from([(id.to_owned(), 10)]),
        ..action("set", 1)
    }
}

fn ticket(id: u8) -> Command {
    Command {
        play: Some(super::Play {
            game: "keno".into(),
            bets: Bets::from([("stake".into(), 10)]),
            picks: vec![1, 3, 5],
            rules_version: 1,
            paytable_version: 2,
            request_id: format!("{id:032x}"),
            revision: 2,
        }),
        ..action("play", 0)
    }
}

#[test]
fn separate_sessions_cannot_double_spend_a_revision_or_reserved_chips() {
    let root = Arena::new();
    let mut c = root.open();
    root.fund(&mut c, "1");
    c.request("1", action("join", 1), 0).unwrap();
    c.request("1", bet("black"), 100).unwrap();
    assert!(c.request("1", ticket(1), 200).is_err());
    c.request("1", action("leave", 1), 300).unwrap();
    let shared = Arc::new(Mutex::new(c));
    let workers: Vec<_> = (1..=4)
        .map(|id| {
            let s = shared.clone();
            std::thread::spawn(move || {
                s.lock()
                    .unwrap()
                    .request("1", ticket(id), 500)
                    .ok()
                    .map(|data| (id, data["receipt"].clone()))
            })
        })
        .collect();
    let winners: Vec<_> = workers
        .into_iter()
        .filter_map(|w| w.join().unwrap())
        .collect();
    assert_eq!(winners.len(), 1);
    let (id, receipt) = &winners[0];
    drop(shared);
    let mut c = root.open();
    let data = c.request("1", ticket(*id), 600).unwrap();
    assert_eq!(&data["receipt"], receipt);
    assert_eq!(data["status"]["rounds"], 1);
    assert_eq!(data["status"]["spent"], 10);
    assert_eq!(c.metrics(600)["simulations"]["keno"][0], 1);
    assert_eq!(c.metrics(600)["positions"], serde_json::json!({}));
    let table = c.request("1", action("join", 0), 650).unwrap();
    let mut chips = bet("red");
    chips.table = table["room"]["id"].as_u64().unwrap();
    chips.round = table["room"]["round"].as_u64().unwrap();
    c.request("1", chips, 660).unwrap();
    let duplicate = c.request("1", ticket(*id), 670).unwrap();
    assert_eq!(&duplicate["receipt"], receipt);
    assert_eq!(&duplicate["recent"]["keno"][0], receipt);
    assert_eq!(duplicate["status"]["spent"], 10);
    assert!(c.request("2", ticket(*id), 700).is_err());
    for field in ["payout", "balance", "result", "user_id", "net"] {
        let mut play = serde_json::json!({"game":"keno","revision":2,"bets":{"stake":10},
            "request_id":"a".repeat(32),"picks":[1],"rules_version":1,"paytable_version":2});
        play[field] = 5.into();
        assert!(serde_json::from_value::<super::Play>(play).is_err());
    }
}

#[test]
fn seats_threshold_six_and_cleanup() {
    let root = Arena::new();
    let mut c = root.open();
    for i in 0..8 {
        root.fund(&mut c, &i.to_string());
    }
    for i in 0..4 {
        let view = c.request(&i.to_string(), action("join", 0), 0).unwrap();
        assert_eq!(
            view["room"]["tables"].as_array().unwrap().len(),
            if i == 3 { 2 } else { 1 }
        );
        if i < 3 {
            assert!(c.request("7", action("join", 2), 0).is_err());
        }
    }
    assert_eq!(
        c.request("4", action("join", 0), 0).unwrap()["room"]["id"],
        2
    );
    c.request("5", action("join", 1), 0).unwrap();
    c.request("6", action("join", 1), 0).unwrap();
    assert!(c.request("7", action("join", 1), 0).is_err());
    assert_eq!(c.metrics(0)["live"][0]["seats"], 6);
    c.tick(12000).unwrap();
    assert_eq!(c.metrics(12000)["online"], 0);
}
#[test]
fn closed_at_70_percent_durable_same_draw_no_rebet() {
    let root = Arena::new();
    let mut c = root.open();
    for user in ["1", "2", "3"] {
        root.fund(&mut c, user);
        c.request(user, action("join", 1), 0).unwrap();
    }
    for user in ["1", "2", "3"] {
        c.request(user, action("watch", 1), 10000).unwrap();
    }
    assert!(c.request("1", bet("1-5"), 11000).is_err());
    let view = c.request("1", bet("red"), CUTOFF - 1).unwrap();
    assert_eq!(view["status"]["balance"], 100);
    assert_eq!(view["room"]["pocket"], "");
    assert!(c.request("1", bet("00"), CUTOFF - 1).is_err());
    c.request("2", bet("black"), CUTOFF - 1).unwrap();
    assert!(c.request("1", bet("00"), CUTOFF).is_err());
    drop(c);
    let mut c = root.open();
    let mut pocket = Value::Null;
    for user in ["1", "2", "3"] {
        let view = c.request(user, action("watch", 1), CUTOFF + 200).unwrap();
        if pocket.is_null() {
            pocket = view["room"]["pocket"].clone();
        }
        assert_eq!(view["room"]["pocket"], pocket);
        if user != "3" {
            assert_eq!(view["history"][0]["pocket"], pocket);
            assert_eq!(view["status"]["spent"], 10);
        } else {
            assert_eq!(view["status"]["spent"], 0);
        }
    }
    for ms in [CYCLE, CYCLE + 9000, CYCLE + CUTOFF] {
        let state = c.request("1", action("watch", 1), ms).unwrap();
        assert!(state["room"]["bets"].as_object().unwrap().is_empty());
        assert_eq!(state["status"]["rounds"], 1);
    }
    let data = c.metrics(42000);
    assert_eq!(data["spent"], 20);
    assert_eq!(data["usage"]["empty_rounds"], 1);
    assert_eq!(data["games"]["memoria"][0], 3);
    assert_eq!(data["positions"]["red"][1], 10);
    assert_eq!(data["visitors"], 3);
}
#[test]
fn server_rejects_client_results_and_unsigned_credits() {
    let root = Arena::new();
    let mut c = root.open();
    root.fund(&mut c, "1");
    assert!(c.request("0", action("join", 0), 0).is_err());
    for body in [
        r#"{"action":"set","pocket":"00"}"#,
        r#"{"balance":10}"#,
        r#"{"action":"set","bets":{"0":-10}}"#,
    ] {
        assert!(serde_json::from_str::<Command>(body).is_err());
    }
    let device = Wallet::open(&root.0.join("device-1")).unwrap();
    let proof = device.report(0, &hash("1"));
    assert!(
        c.request(
            "2",
            Command {
                proof,
                ..action("state", 0)
            },
            0
        )
        .is_err()
    );
    assert_eq!(
        c.request("2", action("state", 0), 0).unwrap()["status"]["balance"],
        0
    );
}
#[test]
fn simultaneous_updates_use_one_revision() {
    let root = Arena::new();
    let mut c = root.open();
    root.fund(&mut c, "1");
    c.request("1", action("join", 1), 0).unwrap();
    let shared = Arc::new(Mutex::new(c));
    let handles: Vec<_> = ["0", "00", "red", "black"]
        .into_iter()
        .map(|id| {
            let s = shared.clone();
            std::thread::spawn(move || s.lock().unwrap().request("1", bet(id), 100).is_ok())
        })
        .collect();
    assert_eq!(
        handles
            .into_iter()
            .map(|h| u8::from(h.join().unwrap()))
            .sum::<u8>(),
        1
    );
    let mut c = shared.lock().unwrap();
    c.tick(CUTOFF).unwrap();
    assert_eq!(c.metrics(CUTOFF)["spent"], 10);
}

#[test]
fn recovery_after_first_wallet_was_paid_reuses_the_committed_draw() {
    let root = Arena::new();
    let mut c = root.open();
    for user in ["1", "2"] {
        root.fund(&mut c, user);
        c.request(user, action("join", 1), 0).unwrap();
        c.request(user, bet("00"), 100).unwrap();
    }
    c.save(Event::Draw {
        table: 1,
        pocket: "00".into(),
    })
    .unwrap();
    c.wallets
        .get_mut("1")
        .unwrap()
        .close_table(bet("00").bets, "1:0".into(), "00")
        .unwrap();
    drop(c);
    for _ in 0..2 {
        let mut recovered = root.open();
        for user in ["1", "2"] {
            let state = recovered.request(user, action("watch", 1), CUTOFF).unwrap();
            assert_eq!(state["status"]["balance"], 450);
            assert_eq!(state["status"]["rounds"], 1);
            assert_eq!(state["room"]["pocket"], "00");
        }
        let report = recovered.metrics(CUTOFF);
        assert_eq!(report["usage"]["rounds"], 1);
        assert_eq!(report["spent"], 20);
        assert_eq!(report["paid"], 720);
    }
}
