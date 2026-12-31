//! Known HP OMEN / Victus laptops and what each one has.
//!
//! `boards.json` is built by `tools/import-boards.py` from OMEN Space's board
//! database (GPL-3.0), plus OMEN Control's own support level. Look a board up
//! by the id in `/sys/class/dmi/id/board_name` (e.g. "8A44").

use serde::{Deserialize, Serialize};
use std::sync::OnceLock;

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "kebab-case")]
pub enum KeyboardRgb {
    FourZone,
    PerKey,
    Single,
    None,
}

impl KeyboardRgb {
    pub fn label(self) -> &'static str {
        match self {
            Self::FourZone => "4-zone RGB",
            Self::PerKey => "per-key RGB",
            Self::Single => "single-colour backlight",
            Self::None => "no backlight",
        }
    }
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, PartialOrd, Ord)]
#[serde(rename_all = "kebab-case")]
pub enum BoardStatus {
    /// Confirmed working with OMEN Control.
    Tested,
    /// On OMEN Space's supported list; OMEN Control's driver is based on theirs.
    Supported,
    /// In the database, not confirmed.
    Listed,
}

impl BoardStatus {
    pub fn label(self) -> &'static str {
        match self {
            Self::Tested => "tested with OMEN Control",
            Self::Supported => "supported (OMEN Space's list)",
            Self::Listed => "listed, not yet confirmed",
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct Board {
    pub id: String,
    pub model: String,
    pub year: Option<u16>,
    pub family: String,
    pub fans: u8,
    pub independent_fans: bool,
    pub mux: bool,
    pub advanced_optimus: bool,
    pub gpu_power_boost: bool,
    pub rgb: KeyboardRgb,
    pub lightbar: bool,
    pub battery_care: bool,
    pub status: BoardStatus,
    pub tested_note: Option<String>,
}

#[derive(Deserialize)]
struct Database {
    boards: Vec<Board>,
}

/// Every known board, in family/year order.
pub fn boards() -> &'static [Board] {
    static BOARDS: OnceLock<Vec<Board>> = OnceLock::new();
    BOARDS.get_or_init(|| {
        serde_json::from_str::<Database>(include_str!("boards.json"))
            .map(|d| d.boards)
            .unwrap_or_default()
    })
}

/// The board with this DMI board name, if it's known.
pub fn board(id: &str) -> Option<&'static Board> {
    let id = id.trim();
    boards().iter().find(|b| b.id.eq_ignore_ascii_case(id))
}

/// This laptop's DMI board name, e.g. "8A44".
pub fn this_board_id() -> Option<String> {
    std::fs::read_to_string("/sys/class/dmi/id/board_name")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn database_loads_and_finds_the_omen_16() {
        assert!(boards().len() > 50, "boards.json didn't load");
        let b = board("8a44").expect("8A44 is listed");
        assert_eq!(b.status, BoardStatus::Tested);
        assert_eq!(b.fans, 2);
        assert!(b.mux && b.independent_fans);
        assert_eq!(b.rgb, KeyboardRgb::FourZone);
        assert!(board("0000").is_none());
    }

    #[test]
    fn ids_are_unique() {
        let mut ids: Vec<&str> = boards().iter().map(|b| b.id.as_str()).collect();
        let n = ids.len();
        ids.sort_unstable();
        ids.dedup();
        assert_eq!(ids.len(), n);
    }
}
