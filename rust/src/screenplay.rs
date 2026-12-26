//! Keep the PDF heuristics separate from the editor, where the user has
//! already identified each block's type. First occurrence determines order.
use crate::api::Breakdown;
use regex::Regex;
use std::{collections::HashSet, sync::LazyLock};

const TRANSITIONS: &[&str] = &[
    "CUT TO",
    "FADE IN",
    "FADE OUT",
    "FADE TO BLACK",
    "DISSOLVE TO",
    "SMASH CUT TO",
    "MATCH CUT TO",
    "THE END",
    "END OF",
    "CONTINUED",
];
const EXCLUDED_PROPS: &[&str] = &[
    "OK",
    "TV",
    "ID",
    "ATM",
    "DVD",
    "CD",
    "PHD",
    "FBI",
    "CIA",
    "US",
    "UK",
    "CEO",
    "INT",
    "EXT",
    "V.O",
    "O.S",
    "CONT'D",
    "INSERT",
    "INTERCUT",
    "BEAT",
    "SUPER",
    "TITLE",
    "MONTAGE",
    "FLASHBACK",
];

static HEADING: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
    r"(?i)^(?:INT|EXT|INT\.?/EXT|I/E)\.?\s*[./]?\s*([A-Z0-9 ,\x27&-]+?)\s*[-–]\s*(?:DAY|NIGHT|DAWN|DUSK|CONTINUOUS|LATER|MORNING|EVENING|SUNSET|SUNRISE)(?-u:\b)"
).unwrap()
});
static PREFIX: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?i)^(?:INT|EXT|EST|I/E|INT/EXT)\.?\s*[./]?\s*").unwrap());
static SUFFIX: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(
    r"(?i)\s*[-–]\s*(?:DAY|NIGHT|DAWN|DUSK|CONTINUOUS|LATER|MORNING|EVENING|SUNSET|SUNRISE)(?-u:\b).*$"
).unwrap()
});
static EXTENSION: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"\s*\([^)]*\)\s*$").unwrap());
static CUE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^[A-Z0-9 .'&-]+$").unwrap());
static SLUG: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)^(INT|EXT|I/E)(?-u:\b)").unwrap());
static CAPS: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"(?-u:\b)[A-Z][A-Z0-9]+(?:[ -][A-Z][A-Z0-9]+){0,2}(?-u:\b)").unwrap()
});

#[derive(Default)]
struct Names {
    seen: HashSet<String>,
    result: Vec<String>,
}

impl Names {
    fn add(&mut self, value: &str) {
        if !value.is_empty() && !self.seen.contains(value) {
            self.seen.insert(value.to_owned());
            self.result.push(value.to_owned());
        }
    }

    fn collect_props(&mut self, action: &str) {
        for m in CAPS.find_iter(action) {
            let name = m.as_str();
            if !EXCLUDED_PROPS.contains(&name) && !transition(name) {
                self.add(name);
            }
        }
    }
}

fn transition(line: &str) -> bool {
    TRANSITIONS.iter().any(|kw| line.contains(kw))
}

fn strip_extension(line: &str) -> &str {
    EXTENSION
        .find(line)
        .map_or(line, |m| line[..m.start()].trim())
}

fn pdf_cue(line: &str) -> Option<&str> {
    if line.encode_utf16().take(36).count() > 35 {
        return None;
    }
    let name = strip_extension(line);
    (CUE.is_match(name)
        && name.bytes().any(|b| b.is_ascii_uppercase())
        && !transition(name)
        && !SLUG.is_match(line))
    .then_some(name)
}

pub(crate) fn parse(text: &str) -> Breakdown {
    let mut locations = Names::default();
    let mut characters = Names::default();
    let mut props = Names::default();
    for line in text.lines().map(str::trim).filter(|s| !s.is_empty()) {
        if let Some(m) = HEADING.captures(line) {
            locations.add(&m[1].trim().to_uppercase());
        } else if let Some(cue) = pdf_cue(line) {
            characters.add(cue);
        } else if line.to_uppercase() != line {
            props.collect_props(line);
        }
    }
    Breakdown {
        locations: locations.result,
        characters: characters.result,
        props: props.result,
    }
}

pub(crate) fn blocks(headings: Vec<String>, cues: Vec<String>, actions: Vec<String>) -> Breakdown {
    let mut locations = Names::default();
    let mut characters = Names::default();
    let mut props = Names::default();
    for heading in headings {
        let location = PREFIX.replace(heading.trim(), "");
        locations.add(&SUFFIX.replace(&location, "").trim().to_uppercase());
    }
    for cue in cues {
        let mut name = cue.trim();
        loop {
            let next = strip_extension(name);
            if next == name {
                break;
            }
            name = next;
        }
        characters.add(&name.to_uppercase());
    }
    for action in actions {
        props.collect_props(action.trim());
    }
    Breakdown {
        locations: locations.result,
        characters: characters.result,
        props: props.result,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pdf_dedupes_and_keeps_order() {
        let b = parse("INT. CABIN - DAY\r\nSAM (V.O.)\nShe grabs a RED KEY.\nCUT TO\nEXT. lake – NIGHT\nSAM\nINT. Cabin - DAY\nFAY\nShe watches TV.");
        assert_eq!(b.locations, ["CABIN", "LAKE"]);
        assert_eq!(b.characters, ["SAM", "FAY"]);
        assert_eq!(b.props, ["RED KEY"]);
    }

    #[test]
    fn editor_respects_types_and_stacked_extensions() {
        let b = blocks(
            vec!["EST. woods - sunset".into()],
            vec!["Jo (V.O.) (CONT'D)".into()],
            vec!["BLUE CAR".into(), "She starts the BLUE CAR.".into()],
        );
        assert_eq!(b.locations, ["WOODS"]);
        assert_eq!(b.characters, ["JO"]);
        assert_eq!(b.props, ["BLUE CAR"]);
    }
}
