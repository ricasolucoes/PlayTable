//! Integração pelo contrato usado tanto pelo servidor quanto pela extensão.
use super::*;

#[test]
fn recent_selection_survives_pagination_and_reopening() {
    let profile = Profile::new();
    let mut w = unlock(&profile);
    earn(
        &mut w,
        Match {
            points: 50000,
            ..done()
        },
    );
    let first = w.play(request(&w, "baccarat", "banker", 20)).unwrap();
    for id in 0..23 {
        w.close_table(bet("0", 10), format!("1:{id}"), "00")
            .unwrap();
    }
    drop(w);
    let w = profile.open();
    assert_eq!(w.history(0).len(), 20);
    assert_eq!(w.history(20).len(), 4);
    assert_eq!(w.recent("baccarat")[0].id, first.id);
    assert_eq!(w.recent("roleta_americana").len(), 8);
    assert_eq!(w.recent("roleta_americana")[0].id, first.id + 23);
}

fn request(w: &Wallet, game: &str, position: &str, amount: u64) -> Play {
    Play {
        game: game.into(),
        revision: w.status().revision,
        request_id: format!("{:032x}", w.status().revision),
        bets: bet(position, amount),
        picks: if game == "keno" {
            vec![1, 42, 80]
        } else {
            vec![]
        },
        rules_version: 1,
        paytable_version: if game == "keno" { 2 } else { 1 },
    }
}

#[test]
fn single_coin_tickets_in_all_six_games() {
    let config = engines::configs();
    for (game, position) in [
        (ROULETTE, "00"),
        ("keno", "stake"),
        ("baccarat", "banker"),
        ("caca_niqueis", "stake"),
        ("roda_da_fortuna", "stake"),
        ("dragon_tiger", "dragon"),
    ] {
        assert_eq!(config[game]["minimum"], 1);
        let profile = Profile::new();
        let mut w = unlock(&profile);
        let r = if game == ROULETTE {
            let r = w.close_table(bet("00", 1), "1:24000".into(), "00").unwrap();
            assert_eq!(r.payout, 36);
            r
        } else {
            w.play(request(&w, game, position, 1)).unwrap()
        };
        assert_eq!(r.stake, 1);
        assert_eq!(w.status().spent, 1);
        assert_eq!(w.status().balance, 9 + r.payout);
        assert_eq!(w.status().fraction, r.fraction_after);
    }
}

#[test]
fn fractions_survive_replay_and_restart_and_cross_game_boundaries() {
    let p = Profile::new();
    let mut w = unlock(&p);
    let ticket = request(&w, "roda_da_fortuna", "stake", 1);
    let r = w
        .settle(ticket.clone(), None, |_, _| {
            Ok((json!({"half_units": 1}), 50))
        })
        .unwrap();
    assert_eq!((r.payout, r.net_cents(), r.balance), (0, -50, 9));
    let tx = w.transactions(0)[0];
    assert_eq!((tx.before, tx.after), (9, 9));
    assert_eq!((tx.fraction_before, tx.fraction_after), (0, 50));
    assert_eq!(
        w.spin(bet("red", 10), r.id).unwrap_err(),
        Error::Insufficient
    );
    drop(w);
    let mut w = p.open();
    assert_eq!(json!(w.play(ticket).unwrap()), json!(r));
    assert_eq!((w.status().balance, w.status().fraction), (9, 50));
    earn(&mut w, done());
    assert_eq!((w.status().balance, w.status().fraction), (10, 50));
    let r = w
        .settle(request(&w, "baccarat", "banker", 1), None, |_, _| {
            Ok((json!({"winner": "banker"}), 195))
        })
        .unwrap();
    assert_eq!((r.payout, r.net_cents(), r.balance), (2, 95, 11));
    assert_eq!((r.fraction_before, r.fraction_after), (50, 45));
    drop(w);
    let w = p.open();
    assert_eq!((w.status().balance, w.status().fraction), (11, 45));
    assert_eq!((w.status().spent, w.status().paid), (2, 2));
}

#[test]
fn one_wallet_six_games_and_replay_after_restart() {
    let p = Profile::new();
    let mut w = unlock(&p);
    earn(
        &mut w,
        Match {
            points: 19_900,
            ..done()
        },
    );
    let owner = w.journal.profile_id();
    let mut receipts = vec![];
    let mut spent = 0;
    let mut paid = 0;
    for (game, position, amount) in [
        ("keno", "stake", 10),
        ("baccarat", "banker", 20),
        ("caca_niqueis", "stake", 30),
        ("roda_da_fortuna", "stake", 40),
        ("dragon_tiger", "dragon", 50),
    ] {
        let command = request(&w, game, position, amount);
        let before = w.status().balance;
        let r = w.play(command.clone()).unwrap();
        assert_eq!(r.game, game);
        assert_eq!(r.user_id, owner);
        assert_eq!(r.request_id, command.request_id);
        assert_eq!(r.id, command.revision + 1);
        assert_eq!(r.bets, command.bets);
        assert_eq!(r.picks, command.picks);
        assert_eq!(r.stake, amount);
        assert_eq!(r.balance, before - r.stake + r.payout);
        assert_eq!(r.net, r.payout as i64 - r.stake as i64);
        assert_eq!(r.state, "completed");
        assert_eq!(
            (r.rules_version, r.paytable_version),
            (1, command.paytable_version)
        );
        assert!(r.timestamp > 0 && r.completed_at >= r.timestamp);
        assert!(r.result.is_object());
        let reference = format!("{game}:{}", r.id);
        let tx = w.transactions(0);
        let debit = tx[usize::from(r.payout > 0)];
        assert_eq!(debit.kind, "casino_debit");
        assert_eq!(debit.source, reference);
        assert_eq!((debit.before, debit.after), (before, before - r.stake));
        if r.payout > 0 {
            assert_eq!(tx[0].kind, "casino_payout");
            assert_eq!(tx[0].source, reference);
            assert_eq!((tx[0].before, tx[0].after), (debit.after, r.balance));
        }
        spent += r.stake;
        paid += r.payout;
        assert_eq!((w.status().spent, w.status().paid), (spent, paid));
        assert_eq!(w.status().balance, 210 - spent + paid);
        assert_eq!(json!(w.play(command.clone()).unwrap()), json!(r));
        receipts.push((command, r));
    }
    // A liquidação de uma mesa compartilhada não pode ser bloqueada pela taxa de comandos.
    let roulette = w
        .close_table(bet("00", 10), "1:24000".into(), "00")
        .unwrap();
    assert_eq!(roulette.payout, 360);
    assert_eq!(w.status().rounds, 6);
    let status = json!(w.status());
    drop(w);
    let mut w = p.open();
    assert_eq!(w.history(0).len(), 6);
    assert_eq!(w.history(0)[0].game, ROULETTE);
    for (index, (command, original)) in receipts.into_iter().rev().enumerate() {
        assert_eq!(json!(w.history(0)[index + 1]), json!(original));
        assert_eq!(json!(w.play(command).unwrap()), json!(original));
    }
    assert_eq!(json!(w.status()), status);
}

#[test]
fn replay_key_cannot_change_ticket_or_spend_from_another_profile() {
    let p = Profile::new();
    let q = Profile::new();
    let mut first = unlock(&p);
    let mut second = unlock(&q);
    let ticket = request(&first, "keno", "stake", 10);
    let a = first.play(ticket.clone()).unwrap();
    assert_eq!(second.status().balance, 10);
    assert!(second.history(0).is_empty());
    let b = second.play(ticket.clone()).unwrap();
    assert_ne!(a.user_id, b.user_id);
    assert_eq!(a.request_id, b.request_id);
    for modified in [
        Play {
            picks: vec![2],
            ..ticket.clone()
        },
        Play {
            bets: bet("stake", 20),
            ..ticket.clone()
        },
        Play {
            game: "roda_da_fortuna".into(),
            picks: vec![],
            ..ticket.clone()
        },
        Play {
            revision: a.id,
            ..ticket.clone()
        },
        Play {
            rules_version: 2,
            ..ticket.clone()
        },
        Play {
            paytable_version: 1,
            ..ticket.clone()
        },
        Play {
            request_id: "b".repeat(32),
            ..ticket
        },
    ] {
        assert_eq!(first.play(modified).unwrap_err(), Error::Stale);
    }
    assert_eq!(first.status().balance, a.balance);
    assert_eq!(first.status().rounds, 1);
    assert_eq!(second.status().rounds, 1);
}

#[test]
fn no_debit_on_wrong_version_invalid_stake_or_unaccepted_notice() {
    let p = Profile::new();
    let mut w = p.open();
    earn(
        &mut w,
        Match {
            points: 900,
            ..done()
        },
    );
    assert_eq!(
        w.play(request(&w, "dragon_tiger", "tiger", 10))
            .unwrap_err(),
        Error::Locked
    );
    w.accept().unwrap();
    let slot = request(&w, "caca_niqueis", "stake", 10);
    for invalid in [
        Play {
            rules_version: 0,
            ..slot.clone()
        },
        Play {
            paytable_version: 2,
            ..slot.clone()
        },
        Play {
            request_id: String::new(),
            ..slot.clone()
        },
        Play {
            request_id: "g".repeat(32),
            ..slot.clone()
        },
        Play {
            bets: Bets::new(),
            ..slot.clone()
        },
        request(&w, "unavailable", "stake", 10),
        request(&w, ROULETTE, "red", 10),
        Play {
            paytable_version: 1,
            ..request(&w, "keno", "stake", 10)
        },
        request(&w, "keno", "stake", 0),
        request(&w, "baccarat", "banker", 0),
        request(&w, "caca_niqueis", "stake", 0),
        request(&w, "roda_da_fortuna", "stake", 0),
        request(&w, "dragon_tiger", "tie", 0),
    ] {
        assert_eq!(w.play(invalid).unwrap_err(), Error::Invalid);
    }
    assert_eq!(
        w.play(request(&w, "caca_niqueis", "stake", u64::MAX))
            .unwrap_err(),
        Error::Insufficient
    );
    let both = Play {
        bets: Bets::from([("tiger".into(), 10), ("dragon".into(), 10)]),
        ..request(&w, "dragon_tiger", "tiger", 10)
    };
    assert_eq!(w.play(both).unwrap_err(), Error::Insufficient);
    for id in engines::configs().as_object().unwrap().keys() {
        w.begin(id.clone());
        assert_eq!(
            w.finish(Match {
                game: id.clone(),
                ..done()
            }),
            Err(Error::Invalid)
        );
    }
    assert_eq!(
        (w.status().balance, w.status().rounds, w.status().revision),
        (10, 0, 2)
    );
    assert_eq!(w.transactions(0).len(), 1);
    // O mesmo identificador ainda está disponível para um comando válido.
    assert_eq!(w.play(slot).unwrap().id, 3);
}

#[test]
fn command_rejects_injected_outcomes_amounts_and_owners() {
    let ticket = json!({"game": "caca_niqueis", "bets": {"stake": 10}, "picks": [],
        "revision": 2, "request_id": "a".repeat(32), "rules_version": 1, "paytable_version": 1});
    assert!(serde_json::from_value::<Play>(ticket.clone()).is_ok());
    for field in ["payout", "result", "balance", "user_id", "state", "net"] {
        let mut bad = ticket.clone();
        bad[field] = json!(1000);
        assert!(serde_json::from_value::<Play>(bad).is_err());
    }
    for value in [json!(-10), json!(1.5), json!("10"), Value::Null] {
        let mut bad = ticket.clone();
        bad["bets"]["stake"] = value;
        assert!(serde_json::from_value::<Play>(bad).is_err());
    }
}

#[test]
fn legacy_roulette_receipt_survives_mixed_history_without_rewriting_it() {
    let p = Profile::new();
    let mut w = unlock(&p);
    // Evento v1 anterior ao registro de motores, gravado pelo mesmo diário autenticado.
    let old = json!({
        "id":3,"timestamp":123,"remainder":0,"notice":null,
        "transactions":[
            {"id":2,"timestamp":123,"kind":"casino_debit","source":"roleta_americana:3",
                "before":10,"after":0,"details":{}},
            {"id":3,"timestamp":123,"kind":"casino_payout","source":"roleta_americana:3",
                "before":0,"after":360,"details":{}}
        ],
        "round":{"id":3,"timestamp":123,"bets":{"00":10},"pocket":"00","color":"green",
            "stake":10,"payout":360,"balance":360}
    });
    w.journal.append(serde_json::to_vec(&old).unwrap()).unwrap();
    drop(w);
    let bytes = fs::read(p.0.join("events")).unwrap();
    let mut w = p.open();
    let r = w.history(0)[0];
    assert_eq!(r.user_id, w.journal.profile_id());
    assert_eq!(r.game, ROULETTE);
    assert_eq!(r.result, "00");
    assert_eq!((r.net, r.completed_at), (350, 123));
    assert_eq!((r.rules_version, r.paytable_version), (1, 1));
    w.play(request(&w, "baccarat", "banker", 20)).unwrap();
    drop(w);
    let mut w = p.open();
    let replay = w
        .spin_with(bet("00", 10), 2, || panic!("second draw"))
        .unwrap();
    assert_eq!((replay.id, replay.payout), (3, 360));
    assert_eq!(w.status().rounds, 2);
    assert!(fs::read(p.0.join("events")).unwrap().starts_with(&bytes));
}
