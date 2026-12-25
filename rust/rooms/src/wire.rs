//! O que viaja no socket.
//!
//! Controle é texto (JSON) e jogada é binário. O servidor nunca abre a jogada:
//! lê só os cinco bytes da frente, que têm o mesmo tamanho nos dois sentidos,
//! e por isso reaproveita o próprio quadro recebido.
//!
//! ```text
//! sobe:  [para: u8] [n: u32 LE]   [carga]
//!        para = 0 é "todos os outros"; 255 é "todos, inclusive eu"
//! desce: [de:   u8] [seq: u32 LE] [carga]
//!        de = 0 é a própria sala, e a carga é um controle em JSON
//! ```
//!
//! O fim definitivo vem no quadro de fechamento, com código 1008 e o motivo:
//! o cliente do Godot descarta o que ainda não leu quando o fechamento chega,
//! e um aviso em texto se perderia. Qualquer outro fechamento é uma queda, da
//! qual se volta com `resume`.
//!
//! O 255 existe para jogos em que várias pessoas agem ao mesmo tempo: cada
//! aparelho aplica as ações só quando voltam, e todos na mesma ordem.
//!
//! `n` conta o que o aparelho mandou e `seq` o que a sala entregou. Os dois
//! números são o que permite voltar de uma queda sem perder nem repetir jogada.
use axum::extract::ws::{Message, Utf8Bytes};
use bytes::{Bytes, BytesMut};
use serde::{Deserialize, Serialize};

/// A versão atual do contrato e das regras. Durante uma atualização das lojas o
/// servidor atende também a anterior, e cada sala só recebe quem tem a dela.
pub const PROTOCOL: u32 = 3;
pub const OLDEST_PROTOCOL: u32 = 2;
pub const MAX_SEATS: usize = 8;
pub const HEADER: usize = 5;
pub const EVERYONE: u8 = 255;
/// A maior mensagem do aplicativo é a visão de uma mesa de Buraco, perto de
/// 6 KiB. O limite deixa folga sem permitir que uma conexão ocupe a memória.
pub const MAX_FRAME: usize = 16 * 1024;

#[derive(Debug, Deserialize)]
#[serde(tag = "op", rename_all = "lowercase")]
pub enum Hello {
    Create {
        v: u32,
        game: String,
        name: String,
        seats: usize,
        #[serde(default = "two")]
        min: usize,
        #[serde(default)]
        public: bool,
    },
    Quick {
        v: u32,
        game: String,
        name: String,
        seats: usize,
        #[serde(default = "two")]
        min: usize,
    },
    Join {
        v: u32,
        code: String,
        name: String,
    },
    Resume {
        v: u32,
        code: String,
        token: String,
        #[serde(default)]
        seen: u32,
    },
}

fn two() -> usize {
    2
}

impl Hello {
    pub fn version(&self) -> u32 {
        match self {
            Self::Create { v, .. }
            | Self::Quick { v, .. }
            | Self::Join { v, .. }
            | Self::Resume { v, .. } => *v,
        }
    }
}

#[derive(Debug, Deserialize)]
#[serde(tag = "op", rename_all = "lowercase")]
pub enum Control {
    Start,
    Leave,
}

/// Fechamento definitivo.
pub const FINAL: u16 = 1008;

/// Recusas. O nome é estável: o aplicativo o compara.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    BadRequest,
    Version,
    NotFound,
    Full,
    Started,
    /// A queda durou mais do que o histórico guardado.
    Desync,
    Busy,
    Rate,
}

impl Refusal {
    pub fn code(self) -> &'static str {
        match self {
            Self::BadRequest => "bad_request",
            Self::Version => "version",
            Self::NotFound => "room_not_found",
            Self::Full => "room_full",
            Self::Started => "room_started",
            Self::Desync => "desync",
            Self::Busy => "busy",
            Self::Rate => "rate",
        }
    }
}

pub fn text<T: Serialize>(value: &T) -> Message {
    let json = serde_json::to_string(value).expect("controle serializável");
    Message::Text(Utf8Bytes::from(json))
}

/// Destino e número de uma jogada que subiu.
pub fn header(frame: &[u8]) -> Option<(u8, u32)> {
    let head = frame.get(..HEADER)?;
    Some((head[0], u32::from_le_bytes(head[1..].try_into().ok()?)))
}

/// Troca "para quem" por "de quem" no próprio quadro. Só há cópia se alguém
/// ainda segurar o buffer recebido, o que não acontece no caminho normal.
pub fn stamp(frame: Bytes, from: u8, seq: u32) -> Bytes {
    let mut out = BytesMut::from(frame);
    out[0] = from;
    out[1..HEADER].copy_from_slice(&seq.to_le_bytes());
    out.freeze()
}

/// Nome curto, sem controle nem caracteres que invertem o texto da tela.
pub fn clean_name(raw: &str) -> String {
    let kept: String = raw
        .chars()
        .filter(|c| {
            !c.is_control()
                && !matches!(*c, '\u{200b}'..='\u{200f}' | '\u{202a}'..='\u{202e}' | '\u{2066}'..='\u{2069}' | '\u{feff}')
        })
        .take(24)
        .collect();
    kept.trim().to_owned()
}

/// Id do jogo é o nome da pasta em `games/`. O servidor não guarda lista: jogo
/// novo não pede servidor novo.
pub fn valid_game(id: &str) -> bool {
    (1..=32).contains(&id.len())
        && id
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_')
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stamping_reuses_the_received_buffer() {
        let frame = Bytes::from(vec![3, 9, 0, 0, 0, 42, 43]);
        let address = frame.as_ptr();
        assert_eq!(header(&frame), Some((3, 9)));
        let out = stamp(frame, 1, 0x0102_0304);
        assert_eq!(&out[..], [1, 4, 3, 2, 1, 42, 43]);
        assert_eq!(out.as_ptr(), address);
        assert_eq!(header(&[0, 1, 2, 3]), None);
    }

    #[test]
    fn names_lose_control_and_bidi_marks() {
        assert_eq!(clean_name("  Rico\n\u{202e}  "), "Rico");
        assert_eq!(clean_name(&"á".repeat(80)).chars().count(), 24);
        assert!(valid_game("truco_paulista") && valid_game("sete_e_meio"));
        for bad in ["", "../x", "Ludo", "a b", &"x".repeat(33)] {
            assert!(!valid_game(bad), "{bad}");
        }
    }

    #[test]
    fn hello_accepts_only_known_operations() {
        let ok = r#"{"op":"create","v":2,"game":"ludo","name":"A","seats":4}"#;
        let Ok(Hello::Create { min, public, .. }) = serde_json::from_str(ok) else {
            panic!("criação recusada");
        };
        assert_eq!((min, public), (2, false));
        assert!(serde_json::from_str::<Hello>(r#"{"op":"drop","v":2}"#).is_err());
        assert!(serde_json::from_str::<Hello>(r#"{"op":"join","v":-1}"#).is_err());
    }
}
