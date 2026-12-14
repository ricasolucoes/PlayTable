use super::*;
#[path = "casino_tests.rs"]
mod casino_tests;
use std::fs;
use std::io::Write;
use std::path::PathBuf;

struct Profile(PathBuf);

impl Profile {
    fn new() -> Self {
        let path = std::env::temp_dir().join(format!("playtable-{}", getrandom::u64().unwrap()));
        fs::create_dir(&path).unwrap();
        Self(path)
    }
    fn open(&self) -> Wallet {
        Wallet::open(&self.0).unwrap()
    }
}

impl Drop for Profile {
    fn drop(&mut self) {
        fs::remove_dir_all(&self.0).unwrap();
    }
}

fn done() -> Match {
    Match {
        game: "memoria".into(),
        ..Match::default()
    }
}

fn earn(wallet: &mut Wallet, result: Match) {
    wallet.begin(result.game.clone());
    wallet.finish(result).unwrap();
}

fn unlock(profile: &Profile) -> Wallet {
    let mut w = profile.open();
    earn(
        &mut w,
        Match {
            points: 900,
            ..done()
        },
    );
    w.accept().unwrap();
    w
}

fn bet(id: &str, amount: u64) -> Bets {
    Bets::from([(id.into(), amount)])
}

#[test]
fn boundary_acceptance_version_and_permanent_unlock() {
    let p = Profile::new();
    let mut w = p.open();
    assert_eq!(w.status().balance, 0);
    for _ in 0..9 {
        earn(&mut w, done());
    }
    assert_eq!(w.accept(), Err(Error::Locked));
    assert!(w.status().unlocked_at.is_none());
    earn(&mut w, done());
    assert_eq!(w.status().balance, 10);
    assert!(w.status().unlocked_at.is_some());
    assert_eq!(w.spin(bet("0", 10), 10).unwrap_err(), Error::Locked);
    w.accept().unwrap();
    w.accept().unwrap();
    assert_eq!(w.status().revision, 11);
    w.state.status.notice_version = NOTICE - 1;
    assert_eq!(w.spin(bet("0", 10), 11).unwrap_err(), Error::Locked);
    w.accept().unwrap();
    let r = w.spin_with(bet("0", 10), 12, || Ok("00")).unwrap();
    assert_eq!((r.balance, r.payout), (0, 0));
    drop(w);
    let mut w = p.open();
    assert_eq!(w.status().balance, 0);
    assert_eq!(w.status().notice_version, NOTICE);
    assert!(w.status().accepted_at.is_some() && w.status().unlocked_at.is_some());
    assert_eq!(w.spin(bet("1", 10), 13).unwrap_err(), Error::Insufficient);
}

#[test]
fn match_claims_and_accumulated_points_survive_restart() {
    let p = Profile::new();
    let mut w = p.open();
    let result = || Match {
        win: true,
        stage: 2,
        record: true,
        points: 75,
        achievements: BTreeSet::from(["ACH_FIRST_BLOOD".into()]),
        objectives: BTreeSet::from(["daily:2026-12-14:d_win_1".into()]),
        ..done()
    };
    assert_eq!(w.finish(result()), Err(Error::Stale));
    earn(&mut w, result());
    assert_eq!(w.status().balance, 1 + 3 + 2 + 5 + 5 + 2);
    assert_eq!(w.finish(result()), Err(Error::Stale));
    drop(w);
    let mut w = p.open();
    earn(&mut w, result());
    assert_eq!(w.status().balance, 30);
    assert_eq!(w.status().entries, 4);
    assert_eq!(w.state.remainder, 50);
    w.begin("poker".into());
    assert_eq!(w.finish(result()), Err(Error::Invalid));
    w.begin("roleta_americana".into());
    assert_eq!(
        w.finish(Match {
            game: "roleta_americana".into(),
            ..done()
        }),
        Err(Error::Invalid)
    );
    assert_eq!(w.status().balance, 30);
}

#[test]
fn rng_rejects_excess_bytes_and_has_exactly_six_inputs_per_pocket() {
    let mut counts = BTreeMap::new();
    for byte in 0..=255u8 {
        let mut stream = [byte].into_iter();
        let pocket = draw(|| stream.next().ok_or(Error::Random));
        if byte >= 228 {
            assert_eq!(pocket, Err(Error::Random));
        } else {
            *counts.entry(pocket.unwrap()).or_insert(0) += 1;
        }
    }
    assert_eq!(counts.len(), 38);
    assert!(counts.values().all(|&n| n == 6));
}

#[test]
fn locked_writer_duplicate_confirmation_and_lost_reply() {
    let p = Profile::new();
    let mut w = unlock(&p);
    assert!(std::thread::scope(|s| s
        .spawn(|| Wallet::open(&p.0).is_err())
        .join()
        .unwrap()));
    let r = w.spin_with(bet("00", 10), 2, || Ok("00")).unwrap();
    assert_eq!(r.balance, 360);
    drop(w);
    let mut w = p.open();
    let replay = w
        .spin_with(bet("00", 10), 2, || panic!("second draw"))
        .unwrap();
    assert_eq!(r.id, replay.id);
    assert_eq!(w.spin(bet("0", 10), 2).unwrap_err(), Error::Stale);
    assert_eq!(w.status().balance, 360);
    assert_eq!(w.status().spent, 10);
    assert_eq!(w.status().paid, 360);
    assert_eq!(w.status().rounds, 1);
    assert_eq!(w.history(0)[0].pocket, "00");
    assert_eq!(w.transactions(0).len(), 3);
    assert_eq!(w.transactions(0)[1].after, 0);
    assert_eq!(w.transactions(0)[0].before, 0);
}

#[test]
fn invalid_bets_or_rng_failure_never_commit() {
    let p = Profile::new();
    let mut w = unlock(&p);
    for bad in [
        Bets::new(),
        bet("1-5", 10),
        bet("red", 0),
        bet("00", 11),
        bet("red", u64::MAX),
        bet("0", 20),
        Bets::from([("1".into(), 10), ("red".into(), 10)]),
    ] {
        assert!(w.spin_with(bad, 2, || panic!("unvalidated draw")).is_err());
    }
    assert_eq!(
        w.spin_with(bet("00", 10), 2, || Err(Error::Random))
            .unwrap_err(),
        Error::Random
    );
    for raw in [r#"{"1":-10}"#, r#"{"1":10.5}"#, r#"{"1":"10"}"#] {
        assert!(serde_json::from_str::<Bets>(raw).is_err());
    }
    assert!(serde_json::from_str::<Match>(r#"{"game":"nim","win":true,"credit":123}"#).is_err());
    assert_eq!((w.status().balance, w.status().revision), (10, 2));
}

#[test]
fn recovers_uncommitted_tail_and_rejects_modified_history() {
    let p = Profile::new();
    drop(unlock(&p));
    let events = p.0.join("events");
    fs::OpenOptions::new()
        .append(true)
        .open(&events)
        .unwrap()
        .write_all(b"{partial")
        .unwrap();
    let mut w = p.open();
    assert_eq!(w.status().balance, 10);
    earn(&mut w, done());
    drop(w);
    assert_eq!(p.open().status().balance, 11);
    let mut tampered = fs::read_to_string(&events).unwrap();
    tampered = tampered.replace("memoria", "reversi");
    fs::write(events, tampered).unwrap();
    assert!(Wallet::open(&p.0).is_err());
}

#[test]
fn interrupted_commit_is_not_a_debit() {
    let p = Profile::new();
    let mut w = unlock(&p);
    fs::create_dir(p.0.join("pending")).unwrap();
    assert_eq!(
        w.spin_with(bet("red", 10), 2, || Ok("0")).unwrap_err(),
        Error::Storage
    );
    assert!(!w.healthy);
    drop(w);
    let w = p.open();
    assert_eq!(w.status().balance, 10);
    assert_eq!(w.status().rounds, 0);
}

#[test]
fn limits_and_pages_have_stable_ids() {
    let p = Profile::new();
    let mut w = p.open();
    for _ in 0..20 {
        earn(&mut w, done());
    }
    drop(w);
    let mut w = p.open();
    w.begin("memoria".into());
    assert_eq!(w.finish(done()), Err(Error::Rate));
    earn(
        &mut w,
        Match {
            game: "nim".into(),
            ..done()
        },
    );
    assert_eq!(w.transactions(0).len(), 20);
    assert_eq!(w.transactions(20)[0].id, 1);
    assert_eq!(w.transactions(0)[0].id, 21);
    w.accept().unwrap();
    for i in 0..5 {
        w.spin_with(bet("red", 10), 22 + i, || Ok("1")).unwrap();
    }
    assert_eq!(w.spin(bet("red", 10), 27).unwrap_err(), Error::Rate);
}
