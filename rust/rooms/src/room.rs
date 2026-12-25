//! Uma sala: quem está nela, em que ordem as jogadas saíram e o que cada
//! aparelho ainda não recebeu. Não conhece rede nem relógio: o instante chega
//! por parâmetro, e a saída é um canal por aparelho.
use crate::wire::{EVERYONE, HEADER, MAX_SEATS, PROTOCOL, Refusal, header, stamp, text};
use axum::extract::ws::Message;
use bytes::Bytes;
use serde_json::{Value, json};
use std::{
    collections::VecDeque,
    time::{Duration, Instant},
};
use tokio::sync::mpsc;

/// Tempo para quem caiu voltar antes de a sala desistir dele. Quem abre sala
/// por código sai do aplicativo para mandar o código ao amigo, e o sistema
/// corta a conexão nesse meio-tempo: esse caso precisa de minutos.
pub const PUBLIC_GRACE: Duration = Duration::from_secs(20);
pub const PRIVATE_GRACE: Duration = Duration::from_secs(5 * 60);
pub const MATCH_GRACE: Duration = Duration::from_secs(90);
/// Sala que nunca começou e partida sem nenhuma jogada.
pub const LOBBY_TTL: Duration = Duration::from_secs(20 * 60);
pub const IDLE_TTL: Duration = Duration::from_secs(45 * 60);
/// Na partida rápida, quanto a mesa espera mais gente depois do mínimo.
pub const FILL_WAIT: Duration = Duration::from_secs(20);

const LOG_ENTRIES: usize = 2048;
const LOG_BYTES: usize = 256 * 1024;

pub enum Out {
    One(Message),
    /// O que faltou durante a queda, num envio só: não disputa lugar no canal.
    Many(Vec<Message>),
    /// A sala acabou, e este é o motivo.
    End(&'static str),
}
pub type Tx = mpsc::Sender<Out>;

struct Member {
    id: u64,
    token: String,
    name: String,
    /// Conexão atual. Uma conexão velha não pode falar nem derrubar a nova.
    link: Option<(u64, Tx)>,
    lost_at: Option<Instant>,
    gone: bool,
    /// Último `n` recebido deste aparelho.
    got: u32,
}

struct Entry {
    seq: u32,
    to: u8,
    frame: Bytes,
}

pub struct Room {
    pub code: String,
    pub game: String,
    pub public: bool,
    /// Versão do aplicativo de quem abriu. Regras diferentes não se misturam.
    pub version: u32,
    pub opened: Instant,
    cap: usize,
    min: usize,
    auto: bool,
    fill_at: Option<Instant>,
    members: Vec<Member>,
    started: bool,
    /// Sorteio da partida, igual para todos e escolhido por quem não joga.
    seed: u32,
    closed: bool,
    seq: u32,
    log: VecDeque<Entry>,
    log_bytes: usize,
    touched: Instant,
    now: Instant,
}

/// Quem sou eu nesta sala. É o que a conexão guarda.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Pass {
    pub member: u64,
    pub link: u64,
}

impl Room {
    pub fn new(code: String, game: String, cap: usize, min: usize, now: Instant) -> Self {
        let cap = cap.clamp(2, MAX_SEATS);
        Self {
            code,
            game,
            public: false,
            version: PROTOCOL,
            opened: now,
            cap,
            min: min.clamp(2, cap),
            auto: false,
            fill_at: None,
            members: Vec::with_capacity(cap),
            started: false,
            seed: 0,
            closed: false,
            seq: 0,
            log: VecDeque::new(),
            log_bytes: 0,
            touched: now,
            now,
        }
    }

    /// Mesa de partida rápida: aparece na lista e começa sozinha.
    pub fn quick(mut self) -> Self {
        self.public = true;
        self.auto = true;
        self
    }

    pub fn joinable(&self) -> bool {
        !self.closed && !self.started && self.members.len() < self.cap
    }

    pub fn waiting(&self) -> bool {
        !self.closed && !self.started
    }

    pub fn closed(&self) -> bool {
        self.closed
    }

    pub fn close(&mut self) {
        self.closed = true;
        self.members.clear();
        self.log.clear();
    }

    pub fn online(&self) -> usize {
        self.members.iter().filter(|m| m.link.is_some()).count()
    }

    pub fn cap(&self) -> usize {
        self.cap
    }

    pub fn min(&self) -> usize {
        self.min
    }

    pub fn summary(&self) -> Value {
        json!({
            "code": self.code, "game": self.game, "cap": self.cap,
            "players": self.members.len(),
            "host": self.members.first().map_or("", |m| &m.name),
        })
    }

    // ----------------------------------------------------------- entradas

    pub fn join(&mut self, name: String, link: u64, tx: Tx, now: Instant) -> Result<Pass, Refusal> {
        if self.closed {
            return Err(Refusal::NotFound);
        }
        if self.started {
            return Err(Refusal::Started);
        }
        if self.members.len() >= self.cap {
            return Err(Refusal::Full);
        }
        let member = rand::random();
        self.members.push(Member {
            id: member,
            token: format!("{:032x}", rand::random::<u128>()),
            name,
            link: Some((link, tx)),
            lost_at: None,
            gone: false,
            got: 0,
        });
        self.touched = now;
        self.now = now;
        self.arm_fill();
        self.announce();
        if self.members.len() == self.cap {
            self.begin(now);
        }
        Ok(Pass { member, link })
    }

    pub fn resume(
        &mut self,
        token: &str,
        seen: u32,
        link: u64,
        tx: Tx,
        now: Instant,
    ) -> Result<Pass, Refusal> {
        if self.closed {
            return Err(Refusal::NotFound);
        }
        let Some(seat) = self
            .members
            .iter()
            .position(|m| !m.gone && m.token == token)
        else {
            return Err(Refusal::NotFound);
        };
        let oldest = self.log.front().map_or(self.seq + 1, |e| e.seq);
        if seen > self.seq || seen + 1 < oldest {
            return Err(Refusal::Desync);
        }
        let member = {
            let m = &mut self.members[seat];
            // Soltar o canal antigo encerra a conexão que ele servia.
            m.link = Some((link, tx.clone()));
            m.lost_at = None;
            m.id
        };
        self.touched = now;
        self.now = now;
        let mut batch = vec![text(&self.view(seat))];
        batch.extend(
            self.log
                .iter()
                .filter(|e| e.seq > seen && e.to & (1 << seat) != 0)
                .map(|e| Message::Binary(e.frame.clone())),
        );
        let _ = tx.try_send(Out::Many(batch));
        self.presence(seat, true);
        Ok(Pass { member, link })
    }

    // ------------------------------------------------------------ partida

    pub fn start(&mut self, pass: Pass, now: Instant) {
        let host = self.host();
        if self.seat_of(pass) == host && !self.started && self.members.len() >= self.min {
            self.begin(now);
        }
    }

    fn begin(&mut self, now: Instant) {
        self.started = true;
        self.fill_at = None;
        self.touched = now;
        self.now = now;
        self.seed = rand::random_range(1..=u32::MAX);
        self.announce();
    }

    /// Encaminha uma jogada. `Err` derruba só quem mandou.
    pub fn forward(&mut self, pass: Pass, frame: Bytes, now: Instant) -> Result<(), Refusal> {
        let Some(from) = self.seat_of(pass) else {
            return Err(Refusal::NotFound);
        };
        let Some((to, n)) = header(&frame) else {
            return Err(Refusal::BadRequest);
        };
        let known = to == EVERYONE || to as usize <= self.members.len();
        if !self.started || !known || frame.len() == HEADER {
            return Err(Refusal::BadRequest);
        }
        let got = self.members[from].got;
        if n <= got {
            return Ok(()); // reenvio de algo que já tinha chegado
        }
        if n != got + 1 {
            return Err(Refusal::Desync);
        }
        self.members[from].got = n;
        self.touched = now;
        self.now = now;
        let mask = match to {
            EVERYONE => self.present(),
            0 => self.present() & !(1 << from),
            seat => (1 << (seat - 1)) & self.present() & !(1 << from),
        };
        if mask != 0 {
            self.record(from as u8 + 1, mask, frame);
        }
        Ok(())
    }

    /// Lugares que ainda podem receber alguma coisa.
    fn present(&self) -> u8 {
        self.members
            .iter()
            .enumerate()
            .filter(|(_, m)| !m.gone)
            .fold(0, |mask, (seat, _)| mask | (1 << seat))
    }

    /// Numera, entrega e guarda. É o único caminho de tudo o que muda a
    /// partida, por isso quem volta de uma queda vê a mesma ordem dos outros.
    fn record(&mut self, from: u8, mask: u8, frame: Bytes) {
        self.seq += 1;
        let frame = stamp(frame, from, self.seq);
        for seat in 0..self.members.len() {
            if mask & (1 << seat) != 0 {
                self.push(seat, Message::Binary(frame.clone()));
            }
        }
        self.log_bytes += frame.len();
        self.log.push_back(Entry {
            seq: self.seq,
            to: mask,
            frame,
        });
        while self.log.len() > LOG_ENTRIES || self.log_bytes > LOG_BYTES {
            let old = self.log.pop_front().expect("histórico não vazio");
            self.log_bytes -= old.frame.len();
        }
    }

    // ------------------------------------------------------------- saídas

    /// Saída de propósito: o lugar não volta.
    pub fn leave(&mut self, pass: Pass, now: Instant) {
        self.now = now;
        if let Some(seat) = self.seat_of(pass) {
            self.drop_member(seat);
        }
    }

    /// A conexão caiu. O lugar fica guardado por um tempo.
    pub fn lost(&mut self, pass: Pass, now: Instant) {
        self.now = now;
        if let Some(seat) = self.seat_of(pass) {
            let m = &mut self.members[seat];
            m.link = None;
            m.lost_at = Some(now);
            self.presence(seat, false);
        }
    }

    fn drop_member(&mut self, seat: usize) {
        if self.started {
            let m = &mut self.members[seat];
            m.gone = true;
            m.link = None;
            m.lost_at = None;
            let host = self.host().map_or(0, |h| h + 1);
            // A saída entra na ordem das jogadas: a máquina assume o lugar no
            // mesmo ponto da partida em todos os aparelhos.
            let notice = json!({"op": "left", "seat": seat + 1, "host": host}).to_string();
            let mut frame = vec![0; HEADER];
            frame.extend(notice.into_bytes());
            let mask = self.present();
            if mask != 0 {
                self.record(0, mask, frame.into());
            }
        } else {
            // Antes de começar os lugares se reacomodam, sem buraco no meio.
            self.members.remove(seat);
            self.arm_fill();
            self.announce();
        }
        if self.members.iter().all(|m| m.gone) {
            self.close();
        }
    }

    /// Prazos. Devolve `false` quando a sala acabou.
    pub fn tick(&mut self, now: Instant) -> bool {
        self.now = now;
        let grace = match (self.started, self.public) {
            (true, _) => MATCH_GRACE,
            (false, true) => PUBLIC_GRACE,
            (false, false) => PRIVATE_GRACE,
        };
        while let Some(seat) = self.members.iter().position(|m| {
            m.lost_at
                .is_some_and(|t| now.saturating_duration_since(t) >= grace)
        }) {
            self.drop_member(seat);
        }
        if self.fill_at.is_some_and(|at| at <= now) && !self.started {
            self.begin(now);
        }
        let ttl = if self.started { IDLE_TTL } else { LOBBY_TTL };
        if !self.closed && now.saturating_duration_since(self.touched) >= ttl {
            for m in &self.members {
                if let Some((_, tx)) = &m.link {
                    let _ = tx.try_send(Out::End("idle"));
                }
            }
            self.close();
        }
        !self.closed
    }

    // ---------------------------------------------------------- auxiliares

    /// Quem abriu a sala. Se saiu, o primeiro lugar que ainda tem gente.
    fn host(&self) -> Option<usize> {
        self.members.iter().position(|m| !m.gone)
    }

    fn seat_of(&self, pass: Pass) -> Option<usize> {
        self.members.iter().position(|m| {
            m.id == pass.member && m.link.as_ref().is_some_and(|(id, _)| *id == pass.link)
        })
    }

    fn arm_fill(&mut self) {
        if self.auto {
            let ready = self.members.len() >= self.min;
            self.fill_at = ready.then(|| self.fill_at.unwrap_or(self.now + FILL_WAIT));
        }
    }

    fn view(&self, seat: usize) -> Value {
        let me = &self.members[seat];
        json!({
            "op": "room", "code": self.code, "game": self.game,
            "cap": self.cap, "min": self.min, "public": self.public,
            "started": self.started, "seed": self.seed, "seat": seat + 1, "token": me.token, "got": me.got,
            "host": self.host().map_or(0, |h| h + 1),
            "wait": self.fill_at.map(|at| at.saturating_duration_since(self.now).as_secs()),
            "players": self.members.iter().map(|m| json!({
                "name": m.name, "on": m.link.is_some(), "gone": m.gone,
            })).collect::<Vec<_>>(),
        })
    }

    fn announce(&mut self) {
        for seat in 0..self.members.len() {
            let view = text(&self.view(seat));
            self.push(seat, view);
        }
    }

    fn presence(&mut self, seat: usize, on: bool) {
        let notice = text(&json!({"op": "seat", "seat": seat + 1, "on": on}));
        self.everyone(&notice, Some(seat));
    }

    fn everyone(&mut self, message: &Message, except: Option<usize>) {
        for seat in 0..self.members.len() {
            if Some(seat) != except {
                self.push(seat, message.clone());
            }
        }
    }

    /// Canal cheio é aparelho que parou de ler. Ele perde a conexão, não a
    /// partida: ao voltar, recebe o que ficou no histórico.
    fn push(&mut self, seat: usize, message: Message) {
        let m = &mut self.members[seat];
        if let Some((_, tx)) = &m.link
            && tx.try_send(Out::One(message)).is_err()
        {
            m.link = None;
            m.lost_at = Some(self.now);
        }
    }
}

#[cfg(test)]
#[path = "room_tests.rs"]
mod tests;
