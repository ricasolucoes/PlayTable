//! Carga local: `cargo run --release --example load -- [mesas] [lugares] [segundos] [jogadas por mesa por segundo]`.
//! Mede o tempo entre mandar uma jogada e o último aparelho da mesa recebê-la.
//! Sobe o servidor no mesmo processo. Com `LOAD_SERVER=127.0.0.1:8092` usa um
//! que já esteja de pé, para medir a memória e a CPU só dele; esse servidor
//! precisa de `ROOMS_LINKS_PER_IP` e `ROOMS_HELLOS_PER_MINUTE` altos. Só aceita
//! loopback: carga em servidor de produção derruba quem está jogando.
use futures_util::{SinkExt, StreamExt};
use playtable_rooms::{App, Config, keep_time, router};
use serde_json::{Value, json};
use std::{
    net::SocketAddr,
    time::{Duration, Instant},
};
use tokio::sync::mpsc;
use tokio_tungstenite::{connect_async, tungstenite::Message};

#[tokio::main]
async fn main() {
    let arg = |i: usize, default: usize| {
        std::env::args()
            .nth(i)
            .map_or(default, |v| v.parse().expect("número"))
    };
    let (tables, seats, seconds, rate) = (arg(1, 250), arg(2, 4), arg(3, 10), arg(4, 2));
    if let Ok(raw) = std::env::var("LOAD_SERVER") {
        let at: SocketAddr = raw.parse().expect("endereço");
        assert!(at.ip().is_loopback(), "só loopback");
        return measure(at, tables, seats, seconds, rate).await;
    }
    let app = App::new(Config {
        links_per_ip: usize::MAX,
        hellos_per_minute: u32::MAX,
        ..Config::default()
    });
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let at = listener.local_addr().unwrap();
    let service = router(app.clone()).into_make_service_with_connect_info::<SocketAddr>();
    // Uma thread só para o servidor, como na configuração de produção.
    let clock = app.clone();
    std::thread::spawn(move || {
        tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap()
            .block_on(async move {
                let listener = {
                    let raw = listener.into_std().unwrap();
                    tokio::net::TcpListener::from_std(raw).unwrap()
                };
                tokio::spawn(keep_time(clock));
                axum::serve(listener, service).await.unwrap();
            })
    });
    measure(at, tables, seats, seconds, rate).await;
}

async fn measure(at: SocketAddr, tables: usize, seats: usize, seconds: usize, rate: usize) {
    let (report, mut reports) = mpsc::unbounded_channel::<Vec<f32>>();
    let opening = Instant::now();
    for batch in 0..tables.div_ceil(25) {
        let mut jobs = vec![];
        for _ in (batch * 25)..((batch + 1) * 25).min(tables) {
            jobs.push(tokio::spawn(table(
                at,
                seats,
                seconds,
                rate,
                report.clone(),
            )));
        }
        for job in jobs {
            job.await.unwrap();
        }
    }
    let opened = opening.elapsed();
    drop(report);
    let mut all = vec![];
    while let Some(part) = reports.recv().await {
        all.extend(part);
    }
    all.sort_by(f32::total_cmp);
    let at = |q: f32| all[((all.len() - 1) as f32 * q) as usize];
    println!(
        "{}",
        json!({
            "tables": tables, "phones": tables * seats, "opened_in_s": opened.as_secs_f32(),
            "moves": all.len(), "expected": tables * seconds * rate,
            "ms_p50": at(0.5), "ms_p95": at(0.95), "ms_p99": at(0.99), "ms_max": at(1.0),
        })
    );
}

async fn table(
    at: SocketAddr,
    seats: usize,
    seconds: usize,
    rate: usize,
    report: mpsc::UnboundedSender<Vec<f32>>,
) {
    let url = format!("ws://{at}/api/v2/rooms/play");
    let mut code = String::new();
    let mut phones = vec![];
    for i in 0..seats {
        let (mut ws, _) = connect_async(&url).await.unwrap();
        let hello = if i == 0 {
            json!({"op":"create","v":3,"game":"load","name":"h","seats":seats})
        } else {
            json!({"op":"join","v":3,"code":code,"name":"g"})
        };
        ws.send(Message::text(hello.to_string())).await.unwrap();
        while code.is_empty() {
            if let Some(Ok(Message::Text(t))) = ws.next().await {
                let v: Value = serde_json::from_str(&t).unwrap();
                code = v["code"].as_str().unwrap().to_owned();
            }
        }
        phones.push(ws);
    }
    tokio::spawn(async move {
        let origin = Instant::now();
        let (got, mut gets) = mpsc::unbounded_channel::<f32>();
        let mut host = phones.remove(0);
        for mut phone in phones {
            let got = got.clone();
            tokio::spawn(async move {
                while let Some(Ok(m)) = phone.next().await {
                    if let Message::Binary(b) = m {
                        let sent = u64::from_le_bytes(b[5..13].try_into().unwrap());
                        let now = origin.elapsed().as_nanos() as u64;
                        let _ = got.send((now - sent) as f32 / 1e6);
                    }
                }
            });
        }
        drop(got);
        // Começo espalhado: mesas de verdade não jogam todas no mesmo instante.
        let spread = std::process::id() as u64
            ^ at.port() as u64
            ^ code.bytes().fold(7, |a, b| a * 31 + b as u64);
        tokio::time::sleep(Duration::from_millis(spread % 1000)).await;
        let mut clock = tokio::time::interval(Duration::from_millis(1000 / rate as u64));
        let mut worst = vec![];
        for n in 1..=(seconds * rate) as u32 {
            clock.tick().await;
            let mut frame = vec![0];
            frame.extend(n.to_le_bytes());
            frame.extend((origin.elapsed().as_nanos() as u64).to_le_bytes());
            frame.extend([0; 48]);
            host.send(Message::binary(frame)).await.unwrap();
            let mut last = 0f32;
            for _ in 1..seats {
                last = last.max(gets.recv().await.expect("jogada perdida"));
            }
            worst.push(last);
        }
        let _ = report.send(worst);
    });
}
