//! Quem está online e os convites entre amigos, só em memória.
//!
//! O RicaGames guarda contas e amizades e assina um passe com a lista de
//! amigos. Aqui só se confere a assinatura: não há banco nem consulta a outro
//! servidor. Reiniciar esvazia tudo, e os aparelhos voltam na próxima chamada.
use crate::wire::valid_game;
use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD};
use hmac::{Hmac, Mac};
use serde::{Deserialize, Deserializer};
use serde_json::{Value, json};
use sha2::Sha256;
use std::{
    collections::HashMap,
    net::IpAddr,
    sync::{Mutex, PoisonError},
    time::{Duration, Instant},
};

/// O aparelho chama a cada 15 s. Três faltas e ele saiu.
const ONLINE: Duration = Duration::from_secs(50);
const INVITE: Duration = Duration::from_secs(120);
const INBOX: usize = 5;
const MAX_FRIENDS: usize = 200;
const MAX_ADDRESSES: usize = 65_536;

/// ULID como número: 16 bytes por amigo em vez de um texto de 26.
#[derive(Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord, Debug)]
struct Id(u128);

impl Id {
    const DIGITS: &[u8; 32] = b"0123456789ABCDEFGHJKMNPQRSTVWXYZ";

    fn parse(raw: &str) -> Option<Self> {
        if raw.len() != 26 || raw.as_bytes()[0] > b'7' {
            return None;
        }
        raw.bytes()
            .try_fold(0u128, |sum, c| {
                let digit = Self::DIGITS
                    .iter()
                    .position(|d| *d == c.to_ascii_uppercase())?;
                Some(sum << 5 | digit as u128)
            })
            .map(Id)
    }
}

impl<'de> Deserialize<'de> for Id {
    fn deserialize<D: Deserializer<'de>>(from: D) -> Result<Self, D::Error> {
        let raw = String::deserialize(from)?;
        Id::parse(&raw).ok_or_else(|| serde::de::Error::custom("id"))
    }
}

#[derive(Deserialize)]
struct Ticket {
    id: Id,
    handle: String,
    friends: Vec<Id>,
    exp: u64,
}

#[derive(Deserialize)]
struct Call {
    ticket: String,
    /// O jogo aberto agora; vazio nos menus.
    #[serde(default)]
    game: String,
    #[serde(default)]
    invite: Option<Ask>,
    /// O aplicativo fechou ou a pessoa desligou a presença.
    #[serde(default)]
    leave: bool,
}

#[derive(Deserialize)]
struct Ask {
    to: String,
    code: String,
    game: String,
}

struct Invite {
    from: Id,
    handle: String,
    code: String,
    game: String,
    at: Instant,
}

struct Person {
    seen: Instant,
    game: String,
    friends: Box<[Id]>,
    inbox: Vec<Invite>,
}

impl Person {
    fn knows(&self, id: Id) -> bool {
        self.friends.binary_search(&id).is_ok()
    }
}

#[derive(Debug, PartialEq, Eq, Clone, Copy)]
pub enum No {
    Off,
    BadRequest,
    Expired,
    Rate,
    Full,
}

impl No {
    pub fn status(self) -> u16 {
        match self {
            No::Off | No::Full => 503,
            No::BadRequest => 400,
            No::Expired => 401,
            No::Rate => 429,
        }
    }
}

pub struct Friends {
    secret: Vec<u8>,
    max_people: usize,
    calls_per_minute: u32,
    boot: Instant,
    people: Mutex<HashMap<Id, Person>>,
    addresses: Mutex<HashMap<IpAddr, (u64, u32)>>,
}

impl Friends {
    /// Segredo vazio desliga a presença; as salas seguem iguais.
    pub fn new(secret: &str, max_people: usize, calls_per_minute: u32) -> Self {
        Self {
            secret: secret.as_bytes().to_vec(),
            max_people,
            calls_per_minute,
            boot: Instant::now(),
            people: Mutex::default(),
            addresses: Mutex::default(),
        }
    }

    pub fn call(&self, body: &[u8], ip: IpAddr, now: Instant, unix: u64) -> Result<String, No> {
        if self.secret.is_empty() {
            return Err(No::Off);
        }
        self.admit(ip, now)?;
        let call: Call = serde_json::from_slice(body).map_err(|_| No::BadRequest)?;
        let me = self.open(&call.ticket, unix)?;
        if !(call.game.is_empty() || valid_game(&call.game)) {
            return Err(No::BadRequest);
        }
        // Antes de mexer na lista: pedido torto não pode tirar a pessoa dela.
        let ask = match call.invite {
            Some(ask) => {
                let to = Id::parse(&ask.to).ok_or(No::BadRequest)?;
                if !valid_game(&ask.game) || !valid_code(&ask.code) {
                    return Err(No::BadRequest);
                }
                Some((to, ask))
            }
            None => None,
        };
        let mut people = self.people.lock().unwrap_or_else(PoisonError::into_inner);
        if call.leave {
            people.remove(&me.id);
            return Ok(json!({"online": [], "invites": [], "sent": false}).to_string());
        }
        if !people.contains_key(&me.id) && people.len() >= self.max_people {
            return Err(No::Full);
        }
        let mut friends = me.friends;
        friends.sort_unstable();
        friends.dedup();
        let inbox = people.remove(&me.id).map(|p| p.inbox).unwrap_or_default();
        let mine = Person {
            seen: now,
            game: call.game,
            friends: friends.into(),
            inbox,
        };

        let mut sent = false;
        if let Some((to, ask)) = ask {
            // Vale dos dois lados: quem desfez ou bloqueou deixa de receber
            // assim que o passe dele muda.
            if mine.knows(to)
                && let Some(friend) = people.get_mut(&to)
                && online(friend, now)
                && friend.knows(me.id)
            {
                friend.inbox.retain(|i| i.from != me.id && fresh(i, now));
                if friend.inbox.len() >= INBOX {
                    friend.inbox.remove(0);
                }
                friend.inbox.push(Invite {
                    from: me.id,
                    handle: me.handle,
                    code: ask.code,
                    game: ask.game,
                    at: now,
                });
                sent = true;
            }
        }

        let around: Vec<Value> = mine
            .friends
            .iter()
            .filter_map(|id| Some((id, people.get(id)?)))
            .filter(|(_, p)| online(p, now) && p.knows(me.id))
            .map(|(id, p)| json!({"id": text(*id), "game": p.game}))
            .collect();
        let invites: Vec<Value> = mine
            .inbox
            .iter()
            .filter(|i| fresh(i, now) && mine.knows(i.from))
            .map(|i| json!({"from": text(i.from), "handle": i.handle, "code": i.code, "game": i.game}))
            .collect();
        people.insert(me.id, mine);
        Ok(json!({"online": around, "invites": invites, "sent": sent}).to_string())
    }

    /// Esquece quem parou de chamar.
    pub fn sweep(&self, now: Instant) {
        self.people
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .retain(|_, p| online(p, now));
    }

    pub fn online(&self) -> usize {
        self.people
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .len()
    }

    fn admit(&self, ip: IpAddr, now: Instant) -> Result<(), No> {
        let minute = now.saturating_duration_since(self.boot).as_secs() / 60;
        let mut all = self
            .addresses
            .lock()
            .unwrap_or_else(PoisonError::into_inner);
        if all.len() >= MAX_ADDRESSES && !all.contains_key(&ip) {
            all.retain(|_, (m, _)| *m == minute);
            if all.len() >= MAX_ADDRESSES {
                return Err(No::Rate);
            }
        }
        let entry = all.entry(ip).or_insert((minute, 0));
        if entry.0 != minute {
            *entry = (minute, 0);
        }
        entry.1 += 1;
        if entry.1 > self.calls_per_minute {
            Err(No::Rate)
        } else {
            Ok(())
        }
    }

    fn open(&self, raw: &str, unix: u64) -> Result<Ticket, No> {
        let (body, seal) = raw.split_once('.').ok_or(No::BadRequest)?;
        let seal = URL_SAFE_NO_PAD.decode(seal).map_err(|_| No::BadRequest)?;
        let mut mac = Hmac::<Sha256>::new_from_slice(&self.secret).expect("qualquer tamanho");
        mac.update(body.as_bytes());
        mac.verify_slice(&seal).map_err(|_| No::Expired)?;
        let ticket: Ticket = URL_SAFE_NO_PAD
            .decode(body)
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .ok_or(No::BadRequest)?;
        if ticket.exp <= unix {
            return Err(No::Expired);
        }
        if ticket.friends.len() > MAX_FRIENDS {
            return Err(No::BadRequest);
        }
        Ok(ticket)
    }
}

fn online(person: &Person, now: Instant) -> bool {
    now.saturating_duration_since(person.seen) < ONLINE
}

fn fresh(invite: &Invite, now: Instant) -> bool {
    now.saturating_duration_since(invite.at) < INVITE
}

fn text(id: Id) -> String {
    (0..26)
        .rev()
        .map(|i| Id::DIGITS[(id.0 >> (i * 5) & 31) as usize].to_ascii_lowercase() as char)
        .collect()
}

fn valid_code(code: &str) -> bool {
    code.len() == 5
        && code
            .bytes()
            .all(|c| c.is_ascii_uppercase() || c.is_ascii_digit())
}

#[cfg(test)]
mod tests {
    use super::*;

    const ANA: &str = "01jfqk7z3v0000000000000001";
    const BIA: &str = "01jfqk7z3v0000000000000002";
    const CAIO: &str = "01jfqk7z3v0000000000000003";
    const IP: IpAddr = IpAddr::V4(std::net::Ipv4Addr::LOCALHOST);

    fn ticket(secret: &str, id: &str, friends: &[&str], exp: u64) -> String {
        let body = URL_SAFE_NO_PAD.encode(
            json!({"id": id, "handle": "Torre 1234", "friends": friends, "exp": exp}).to_string(),
        );
        let mut mac = Hmac::<Sha256>::new_from_slice(secret.as_bytes()).unwrap();
        mac.update(body.as_bytes());
        format!(
            "{body}.{}",
            URL_SAFE_NO_PAD.encode(mac.finalize().into_bytes())
        )
    }

    fn call(
        f: &Friends,
        id: &str,
        friends: &[&str],
        extra: Value,
        now: Instant,
    ) -> Result<Value, No> {
        let mut body = json!({"ticket": ticket("s", id, friends, 100)});
        body.as_object_mut()
            .unwrap()
            .extend(extra.as_object().unwrap().clone());
        f.call(body.to_string().as_bytes(), IP, now, 50)
            .map(|s| serde_json::from_str(&s).unwrap())
    }

    fn invite(to: &str) -> Value {
        json!({"invite": {"to": to, "code": "K7PQM", "game": "ludo"}})
    }

    #[test]
    fn so_aparece_quem_e_amigo_dos_dois_lados() {
        let (f, now) = (Friends::new("s", 10, 100), Instant::now());
        call(&f, ANA, &[BIA], json!({"game": "ludo"}), now).unwrap();
        let seen = call(&f, BIA, &[ANA, CAIO], json!({}), now).unwrap();
        assert_eq!(seen["online"], json!([{"id": ANA, "game": "ludo"}]));
        call(&f, CAIO, &[], json!({}), now).unwrap();
        let seen = call(&f, BIA, &[ANA, CAIO], json!({}), now).unwrap();
        assert_eq!(seen["online"].as_array().unwrap().len(), 1);
    }

    #[test]
    fn some_depois_do_prazo_ou_ao_sair() {
        let (f, now) = (Friends::new("s", 10, 100), Instant::now());
        call(&f, ANA, &[BIA], json!({}), now).unwrap();
        let seen = call(&f, BIA, &[ANA], json!({}), now + ONLINE).unwrap();
        assert_eq!(seen["online"], json!([]));
        f.sweep(now + ONLINE);
        assert_eq!(f.online(), 1);
        call(&f, BIA, &[ANA], json!({"leave": true}), now).unwrap();
        assert_eq!(f.online(), 0);
    }

    #[test]
    fn convite_chega_uma_vez_por_pessoa_e_vence() {
        let (f, now) = (Friends::new("s", 10, 100), Instant::now());
        assert_eq!(
            call(&f, ANA, &[BIA], invite(BIA), now).unwrap()["sent"],
            false
        );
        call(&f, BIA, &[ANA], json!({}), now).unwrap();
        for _ in 0..3 {
            assert_eq!(
                call(&f, ANA, &[BIA], invite(BIA), now).unwrap()["sent"],
                true
            );
        }
        let seen = call(&f, BIA, &[ANA], json!({}), now).unwrap();
        assert_eq!(
            seen["invites"],
            json!([{"from": ANA, "handle": "Torre 1234", "code": "K7PQM", "game": "ludo"}])
        );
        // Desfez a amizade: o convite que já estava na caixa some junto.
        assert_eq!(
            call(&f, BIA, &[], json!({}), now).unwrap()["invites"],
            json!([])
        );
        assert_eq!(
            call(&f, ANA, &[BIA], invite(BIA), now).unwrap()["sent"],
            false
        );
        assert_eq!(
            call(&f, BIA, &[ANA], json!({}), now + INVITE).unwrap()["invites"],
            json!([])
        );
    }

    #[test]
    fn recusa_passe_falso_vencido_e_pedido_torto() {
        let (f, now) = (Friends::new("s", 1, 100), Instant::now());
        let go = |t: String| f.call(json!({"ticket": t}).to_string().as_bytes(), IP, now, 50);
        assert_eq!(go(ticket("outro", ANA, &[], 100)), Err(No::Expired));
        assert_eq!(go(ticket("s", ANA, &[], 50)), Err(No::Expired));
        assert_eq!(go(ticket("s", "x", &[], 100)), Err(No::BadRequest));
        assert_eq!(go("sem-ponto".into()), Err(No::BadRequest));
        assert_eq!(f.call(b"{", IP, now, 50), Err(No::BadRequest));
        assert_eq!(
            call(&f, ANA, &[], json!({"game": "../x"}), now),
            Err(No::BadRequest)
        );
        call(&f, ANA, &[], json!({}), now).unwrap();
        call(&f, ANA, &[], json!({}), now).unwrap();
        assert_eq!(call(&f, BIA, &[], json!({}), now), Err(No::Full));
        assert_eq!(Friends::new("", 1, 1).call(b"{}", IP, now, 0), Err(No::Off));
    }

    #[test]
    fn limite_por_endereco_volta_no_minuto_seguinte() {
        let (f, now) = (Friends::new("s", 10, 2), Instant::now());
        for _ in 0..2 {
            call(&f, ANA, &[], json!({}), now).unwrap();
        }
        assert_eq!(call(&f, ANA, &[], json!({}), now), Err(No::Rate));
        call(&f, ANA, &[], json!({}), now + Duration::from_secs(61)).unwrap();
    }

    #[test]
    fn id_vai_e_volta() {
        assert_eq!(text(Id::parse(ANA).unwrap()), ANA);
        assert!(Id::parse("81jfqk7z3v0000000000000001").is_none());
    }

    #[test]
    fn convite_torto_nao_tira_a_pessoa_da_lista() {
        let (f, now) = (Friends::new("s", 10, 100), Instant::now());
        call(&f, ANA, &[BIA], json!({}), now).unwrap();
        call(&f, BIA, &[ANA], json!({}), now).unwrap();
        call(&f, ANA, &[BIA], invite(BIA), now).unwrap();
        for (to, code, game) in [
            ("x", "K7PQM", "ludo"),
            (ANA, "k7pqm", "ludo"),
            (ANA, "K7PQM", "../x"),
        ] {
            let bad = json!({"invite": {"to": to, "code": code, "game": game}});
            assert_eq!(call(&f, BIA, &[ANA], bad, now), Err(No::BadRequest));
        }
        let seen = call(&f, ANA, &[BIA], json!({}), now).unwrap();
        assert_eq!(seen["online"].as_array().unwrap().len(), 1);
        let seen = call(&f, BIA, &[ANA], json!({}), now).unwrap();
        assert_eq!(seen["invites"].as_array().unwrap().len(), 1);
    }

    /// Passe gerado pelo `FriendController` do RicaGames com o segredo `s`.
    /// Se o formato mudar de um lado só, este teste acusa.
    #[test]
    fn aceita_o_passe_do_ricagames() {
        const RAW: &str = "eyJpZCI6IjAxbWFmZnl0eWh4ZWM4YWV3cnB5OGg5YXF5IiwiaGFuZGxlIjoiQ2F2YWxvIDkzNzUiLCJmcmllbmRzIjpbIjAxbWFmZnl0eXZ4dGJmbmN4NDR6OWo4bTU1Il0sImV4cCI6MTc5Nzk2NDc2OX0.gzKfyMH9AJiaIXd2Mz-X39G3G6VbVO3cVTUsWNUTedk";
        let f = Friends::new("s", 10, 10);
        let ticket = f.open(RAW, 0).unwrap();
        assert_eq!(text(ticket.id), "01maffytyhxec8aewrpy8h9aqy");
        assert_eq!(ticket.handle, "Cavalo 9375");
        assert_eq!(text(ticket.friends[0]), "01maffytyvxtbfncx44z9j8m55");
        assert_eq!(f.open(RAW, ticket.exp).err(), Some(No::Expired));
    }
}
