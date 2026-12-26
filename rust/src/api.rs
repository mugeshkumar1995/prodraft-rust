//! The small, typed surface shared with Flutter. File I/O and large jobs use
//! the bridge's worker pool. Only the editor's popup lookup is synchronous.
use anyhow::Result;
use flutter_rust_bridge::frb;

use crate::{backup, images, screenplay, spelling};

#[frb(opaque)]
pub struct SuggestionIndex(spelling::Index);

impl SuggestionIndex {
    pub fn build(words: String, common: String) -> Self {
        Self(spelling::Index::new(words, &common))
    }

    #[frb(sync)]
    pub fn suggest(&self, word: String, limit: u32) -> Vec<String> {
        self.0.suggest(&word, limit as usize)
    }
}

#[derive(Debug, Default, PartialEq)]
pub struct Breakdown {
    pub locations: Vec<String>,
    pub characters: Vec<String>,
    pub props: Vec<String>,
}

pub fn parse_screenplay(text: String) -> Breakdown {
    screenplay::parse(&text)
}

pub fn parse_blocks(headings: Vec<String>, cues: Vec<String>, actions: Vec<String>) -> Breakdown {
    screenplay::blocks(headings, cues, actions)
}

pub fn pdf_thumbnail(path: String, max_edge: u32) -> Result<Option<Vec<u8>>> {
    images::thumbnail(&path, max_edge)
}

pub fn paint_png(rgba: Vec<u8>, width: u32, height: u32) -> Result<Vec<u8>> {
    images::png(&rgba, width, height)
}

pub fn export_backup(
    root: String,
    project_id: String,
    manifest: String,
    data: String,
    destination: String,
) -> Result<u32> {
    backup::export(
        root.as_ref(),
        &project_id,
        &manifest,
        &data,
        destination.as_ref(),
    )
}
