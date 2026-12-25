//! Salas online do PlayTable. Uma conexão WebSocket por aparelho faz tudo:
//! abre ou encontra a sala, joga e volta depois de uma queda.
//!
//! O servidor ordena e entrega. As regras ficam nos aparelhos, com o de quem
//! abriu a sala respondendo pelas cadeiras da máquina.
pub mod friends;
pub mod hub;
pub mod room;
pub mod wire;

use axum::{
    Router,
    body::Bytes,
    extract::{
        ConnectInfo, DefaultBodyLimit, Query, State,
        ws::{CloseFrame, Message, WebSocket, WebSocketUpgrade},
    },
    http::{HeaderMap, StatusCode, header},
    response::{IntoResponse, Response},
    routing::{get, post},
};
use friends::Friends;
use futures_util::SinkExt;
use hub::{Hub, Session};
use room::Out;
use serde::Deserialize;
use std::{
    collections::HashMap,
    net::{IpAddr, SocketAddr},
    sync::{
        Arc, Mutex, PoisonError,
        atomic::{AtomicUsize, Ordering::Relaxed},
    },
    time::{Duration, Instant, SystemTime},
};
use tokio::{
    sync::{mpsc, watch},
    time::{MissedTickBehavior, interval, timeout},
};
use wire::{Control, FINAL, HEADER, Hello, MAX_FRAME, Refusal};

/// Mensagens esperando por um aparelho lento antes de ele perder a conexão.
const QUEUE: usize = 128;
const HELLO_WAIT: Duration = Duration::from_secs(10);
const PULSE: Duration = Duration::from_secs(20);
const FLUSH_WAIT: Duration = Duration::from_secs(10);

#[derive(Clone, Debug)]
pub struct Config {
    pub max_rooms: usize,
    pub max_links: usize,
    /// Operadoras de celular põem muita gente atrás do mesmo endereço.
    pub links_per_ip: usize,
    pub hellos_per_minute: u32,
    /// Só com o serviço em loopback atrás do proxy, que preenche o cabeçalho.
    pub trust_proxy: bool,
    /// O mesmo segredo do RicaGames. Vazio desliga a presença dos amigos.
    pub friends_secret: String,
    pub max_people: usize,
    pub friend_calls_per_minute: u32,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            max_rooms: 10_000,
            max_links: 20_000,
            links_per_ip: 256,
            hellos_per_minute: 240,
            trust_proxy: false,
            friends_secret: String::new(),
            max_people: 5_000,
            friend_calls_per_minute: 1_200,
        }
    }
}

struct Visitor {
    links: usize,
    minute: u64,
    hellos: u32,
}

pub struct App {
    pub hub: Hub,
    pub friends: Friends,
    config: Config,
    links: AtomicUsize,
    visitors: Mutex<HashMap<IpAddr, Visitor>>,
    boot: Instant,
    stop: watch::Sender<bool>,
}

impl App {
    pub fn new(config: Config) -> Arc<Self> {
        Arc::new(Self {
            hub: Hub::new(config.max_rooms),
            friends: Friends::new(
                &config.friends_secret,
                config.max_people,
                config.friend_calls_per_minute,
            ),
            config,
            links: AtomicUsize::new(0),
            visitors: Mutex::default(),
            boot: Instant::now(),
            stop: watch::channel(false).0,
        })
    }

    /// Pede que todas as conexões fechem com "serviço reiniciando".
    pub fn stop(&self) {
        self.stop.send_replace(true);
    }

    pub fn links(&self) -> usize {
        self.links.load(Relaxed)
    }

    fn admit(self: &Arc<Self>, ip: IpAddr) -> Option<Link> {
        let minute = self.boot.elapsed().as_secs() / 60;
        let mut visitors = self.visitors.lock().unwrap_or_else(PoisonError::into_inner);
        if visitors.len() >= 65_536 {
            visitors.retain(|_, v| v.links > 0 || v.minute == minute);
        }
        let v = visitors.entry(ip).or_insert(Visitor {
            links: 0,
            minute,
            hellos: 0,
        });
        if v.minute != minute {
            (v.minute, v.hellos) = (minute, 0);
        }
        if v.links >= self.config.links_per_ip
            || v.hellos >= self.config.hellos_per_minute
            || self.links.load(Relaxed) >= self.config.max_links
        {
            return None;
        }
        v.links += 1;
        v.hellos += 1;
        self.links.fetch_add(1, Relaxed);
        Some(Link {
            app: self.clone(),
            ip,
        })
    }
}

/// Vaga de conexão. Volta sozinha, inclusive se o upgrade não terminar.
struct Link {
    app: Arc<App>,
    ip: IpAddr,
}

impl Drop for Link {
    fn drop(&mut self) {
        self.app.links.fetch_sub(1, Relaxed);
        let mut visitors = self
            .app
            .visitors
            .lock()
            .unwrap_or_else(PoisonError::into_inner);
        if let Some(v) = visitors.get_mut(&self.ip) {
            v.links -= 1;
        }
    }
}

pub fn router(app: Arc<App>) -> Router {
    Router::new()
        .route("/health", get(health))
        .route("/api/v2/rooms", get(list))
        .route("/api/v2/rooms/play", get(play))
        .route(
            "/api/v2/friends",
            post(friends_call).layer(DefaultBodyLimit::max(16 * 1024)),
        )
        .with_state(app)
}

/// Relógio das salas. Um só para o processo.
pub async fn keep_time(app: Arc<App>) {
    let mut clock = interval(Duration::from_secs(1));
    clock.set_missed_tick_behavior(MissedTickBehavior::Delay);
    loop {
        clock.tick().await;
        app.hub.sweep(Instant::now());
        app.friends.sweep(Instant::now());
    }
}

async fn health(State(app): State<Arc<App>>) -> Response {
    let mut status = app.hub.status();
    status["links"] = app.links().into();
    status["friends"] = app.friends.online().into();
    status["uptime"] = app.boot.elapsed().as_secs().into();
    json(status.to_string().into(), "no-store")
}

#[derive(Deserialize)]
struct Wanted {
    #[serde(default)]
    game: String,
    /// Aplicativo que não diz a versão é da 2, a primeira com esta lista.
    #[serde(default = "first_listed")]
    v: u32,
}

fn first_listed() -> u32 {
    2
}

async fn list(State(app): State<Arc<App>>, Query(wanted): Query<Wanted>) -> Response {
    json(
        app.hub.list(&wanted.game, wanted.v, Instant::now()),
        "no-store",
    )
}

async fn friends_call(
    State(app): State<Arc<App>>,
    ConnectInfo(peer): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
    body: Bytes,
) -> Response {
    let ip = address(&headers, peer, app.config.trust_proxy);
    let unix = SystemTime::UNIX_EPOCH
        .elapsed()
        .map_or(u64::MAX, |d| d.as_secs());
    match app.friends.call(&body, ip, Instant::now(), unix) {
        Ok(answer) => json(answer.into(), "no-store"),
        Err(no) => StatusCode::from_u16(no.status())
            .expect("status")
            .into_response(),
    }
}

fn json(body: bytes::Bytes, cache: &'static str) -> Response {
    let headers = [
        (header::CONTENT_TYPE, "application/json; charset=utf-8"),
        (header::CACHE_CONTROL, cache),
    ];
    (headers, body).into_response()
}

fn address(headers: &HeaderMap, peer: SocketAddr, trust: bool) -> IpAddr {
    if trust
        && let Some(ip) = headers
            .get("x-real-ip")
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.trim().parse().ok())
    {
        return ip;
    }
    peer.ip()
}

async fn play(
    State(app): State<Arc<App>>,
    ConnectInfo(peer): ConnectInfo<SocketAddr>,
    headers: HeaderMap,
    ws: WebSocketUpgrade,
) -> Response {
    let ip = address(&headers, peer, app.config.trust_proxy);
    let Some(link) = app.admit(ip) else {
        return StatusCode::TOO_MANY_REQUESTS.into_response();
    };
    ws.read_buffer_size(4096)
        .write_buffer_size(4096)
        .max_write_buffer_size(256 * 1024)
        .max_message_size(MAX_FRAME)
        .max_frame_size(MAX_FRAME)
        .on_upgrade(move |socket| serve(socket, link))
}

/// Balde de fichas por conexão: folga para rajadas de uma mesa viva e corte
/// para quem tenta inundar a sala.
struct Budget {
    tokens: f32,
    at: Instant,
}

impl Budget {
    const RATE: f32 = 30.0;
    const BURST: f32 = 120.0;

    fn new(now: Instant) -> Self {
        Self {
            tokens: Self::BURST,
            at: now,
        }
    }

    /// Um quadro custa 1 ponto mais 1 a cada 2 KiB.
    fn spend(&mut self, bytes: usize, now: Instant) -> bool {
        let gained = now.saturating_duration_since(self.at).as_secs_f32() * Self::RATE;
        self.at = now;
        self.tokens = (self.tokens + gained).min(Self::BURST) - 1.0 - bytes as f32 / 2048.0;
        self.tokens >= 0.0
    }
}

async fn serve(mut socket: WebSocket, link: Link) {
    // O Godot manda um ping logo que o socket abre, antes da apresentação.
    let first = async {
        loop {
            match socket.recv().await {
                Some(Ok(Message::Ping(_) | Message::Pong(_))) => {}
                other => return other,
            }
        }
    };
    let hello = match timeout(HELLO_WAIT, first).await {
        Ok(Some(Ok(Message::Text(raw)))) => serde_json::from_str::<Hello>(&raw).ok(),
        Ok(Some(Ok(_))) => None,
        _ => return,
    };
    let (tx, rx) = mpsc::channel(QUEUE);
    let entered = hello
        .ok_or(Refusal::BadRequest)
        .and_then(|hello| link.app.hub.enter(hello, tx, Instant::now()));
    match entered {
        Ok(session) => {
            let end = talk(&mut socket, rx, &session, &link.app).await;
            match end {
                End::Left => session.leave(Instant::now()),
                _ => session.lost(Instant::now()),
            }
            goodbye(&mut socket, end).await;
        }
        Err(refusal) => goodbye(&mut socket, End::Refused(refusal)).await,
    }
}

enum End {
    Lost,
    Left,
    Stopping,
    Refused(Refusal),
    Over(&'static str),
}

async fn goodbye(socket: &mut WebSocket, end: End) {
    let (code, reason) = match end {
        End::Lost => return,
        End::Left => (1000, "left"),
        End::Stopping => (1012, "restart"),
        End::Refused(refusal) => (FINAL, refusal.code()),
        End::Over(reason) => (FINAL, reason),
    };
    let frame = CloseFrame {
        code,
        reason: reason.into(),
    };
    let _ = timeout(FLUSH_WAIT, socket.send(Message::Close(Some(frame)))).await;
}

async fn talk(
    socket: &mut WebSocket,
    mut rx: mpsc::Receiver<Out>,
    session: &Session,
    app: &App,
) -> End {
    let mut stop = app.stop.subscribe();
    let mut pulse = interval(PULSE);
    pulse.set_missed_tick_behavior(MissedTickBehavior::Delay);
    pulse.tick().await;
    let mut alive = true;
    let mut budget = Budget::new(Instant::now());
    loop {
        tokio::select! {
            biased;
            // O bloco solta a trava do aviso antes de qualquer outra espera.
            () = async { let _ = stop.wait_for(|stop| *stop).await; } => return End::Stopping,
            out = rx.recv() => {
                // Canal solto: outra conexão assumiu este lugar, ou a sala fechou.
                let Some(first) = out else { return End::Lost };
                let sent = timeout(FLUSH_WAIT, write(socket, first, &mut rx)).await;
                match sent {
                    Ok(Ok(None)) => {}
                    Ok(Ok(Some(reason))) => return End::Over(reason),
                    _ => return End::Lost,
                }
            }
            _ = pulse.tick() => {
                if !std::mem::take(&mut alive) { return End::Lost }
                let ping = socket.send(Message::Ping(Default::default()));
                if !matches!(timeout(FLUSH_WAIT, ping).await, Ok(Ok(()))) { return End::Lost }
            }
            incoming = socket.recv() => {
                alive = true;
                let now = Instant::now();
                match incoming {
                    Some(Ok(Message::Binary(frame))) => {
                        if !budget.spend(frame.len(), now) { return End::Refused(Refusal::Rate) }
                        if frame.len() < HEADER { return End::Refused(Refusal::BadRequest) }
                        if let Err(refusal) = session.forward(frame, now) {
                            return End::Refused(refusal);
                        }
                        app.hub.moves.fetch_add(1, Relaxed);
                    }
                    Some(Ok(Message::Text(raw))) => {
                        if !budget.spend(raw.len(), now) { return End::Refused(Refusal::Rate) }
                        match serde_json::from_str(&raw) {
                            Ok(Control::Start) => session.start(now),
                            Ok(Control::Leave) => return End::Left,
                            Err(_) => return End::Refused(Refusal::BadRequest),
                        }
                    }
                    Some(Ok(Message::Ping(_) | Message::Pong(_))) => {
                        if !budget.spend(0, now) { return End::Refused(Refusal::Rate) }
                    }
                    Some(Ok(Message::Close(_)) | Err(_)) | None => return End::Lost,
                }
            }
        }
    }
}

/// Junta tudo o que já está na fila num envio só. Devolve o motivo se a sala
/// acabou.
async fn write(
    socket: &mut WebSocket,
    first: Out,
    rx: &mut mpsc::Receiver<Out>,
) -> Result<Option<&'static str>, axum::Error> {
    let mut next = Some(first);
    while let Some(out) = next {
        match out {
            Out::One(message) => socket.feed(message).await?,
            Out::Many(batch) => {
                for message in batch {
                    socket.feed(message).await?;
                }
            }
            Out::End(reason) => {
                socket.flush().await?;
                return Ok(Some(reason));
            }
        }
        next = rx.try_recv().ok();
    }
    socket.flush().await?;
    Ok(None)
}
