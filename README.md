# ProDraft with Rust

A Flutter desktop app to help manage pre-production and on-set workflow for short film projects. Plan the script breakdown, shot list, storyboard, schedule, call sheets, budget, continuity, and crew logistics for a production in one local workspace.

This edition keeps the Flutter interface and SQLite schema. On Windows, it uses Rust for spelling suggestions, screenplay breakdowns, PDF thumbnails, painting PNGs and streaming project backups. See the [native build and benchmark guide](RUST.md).

**Windows data is shared with the original app.** Close the other version before switching and back up your projects before testing this build.

## Features

Each project is a workspace with dedicated tabs:

- **Overview**: Production summary — shot counts, estimated duration, locations, shoot days, budget totals, and workflow status, plus one-tap navigation to every tab and an alerts panel (expiring permits, booking conflicts, upcoming shoot days, custom reminders)
- **Script**: Write the screenplay in-app — a block editor with industry-standard element formatting, autocomplete for scene headings/characters/transitions, page and scene navigation, offline spell check (see below), and PDF export. Or import an existing script PDF, view it in-app, and auto-fill the breakdown (cast, locations, scenes) from its text
- **Shots**: Create and organize shots by scene with shot size, camera angle, movement, cast, gear, timing, priority, and status; filter, sort, customize columns, attach reference images (with a reusable per-project image library), and switch to a gallery view
- **Storyboard**: 2D storyboard panels per scene, linkable to shots, with a built-in paint editor (layers, stickers, text labels, undo/redo) for drawing panels or annotating reference images
- **Schedule**: Stripboard-style shooting schedule — scene strips organized into shoot days with call times and locations
- **Call Sheet**: Per-day call sheets with scenes, cast, crew, meals, sunrise/sunset, weather, and safety info
- **Lists**: Manage the master lists behind every dropdown — statuses, shot sizes, shot types, movements, and custom tag categories (props, wardrobe, ...)
- **Budget**: Budget categories and line items with budgeted vs. actual tracking, expense dates, and a burn-rate report charting cumulative spend against the total budget
- **Contacts**: Cast and crew contact sheet with roles, emergency contacts, and per-person unavailable dates — double-bookings and unavailable-day conflicts are flagged on the Schedule and Call Sheet tabs
- **Locations**: Scouted locations with photos, addresses, an interactive map picker for coordinates, and permit status with expiry tracking
- **Equipment**: Gear checklists, optionally scoped to a shoot day
- **Continuity**: Per-item sighting log for props, wardrobe, and set dressing — where each item was last seen (scene/day), its state, and reference photos across shooting days

Cross-cutting:

- **Export**: Every tab exports to PDF; the shot list also exports CSV/Excel
- **Project Backup**: Export a whole project (data + images + script PDF) as a single `.prodraft` file and restore it from the project list's Import button
- **Local-first**: All data lives in a local SQLite database — no account, no network required
- **Desktop UX**: Keyboard shortcuts (see below), find & replace, light/dark theme, fullscreen (F11)

## Keyboard Shortcuts

| Context | Keys | Action |
| --- | --- | --- |
| Anywhere | `F11` / `Esc` | Toggle fullscreen / leave it |
| Anywhere | `Ctrl+N` | New project |
| Script editor | `Enter` | Split the current element |
| Script editor | `Tab` / `Shift+Tab` | Cycle element type forward / backward |
| Script editor | `Ctrl+1`…`Ctrl+6` | Set element type directly |
| Script editor | `Ctrl+Z` / `Ctrl+Y` / `Ctrl+Shift+Z` | Undo / redo (document-level) |
| Script editor | `Ctrl+G` | Go to page |
| Script editor | `Ctrl+=` / `Ctrl+-` / `Ctrl+0` | Zoom in / out / reset |
| Script autocomplete | `↑` `↓` / `Enter` `Tab` / `Esc` | Move / accept / dismiss |
| Script editor | Right-click a red-underlined word | Spelling suggestions |
| Paint Editor | `B` `E` `L` `A` `R` `O` `S` `G` `T` `I` `C` `P` | Select tool |
| Paint Editor | `Ctrl+Z` / `Ctrl+Y` / `Ctrl+S` / `Ctrl+V` | Undo / redo / save / paste image |
| Shot List | `Ctrl+S` / `Ctrl+P` | Save open row / download PDF |
| Story | `Ctrl+S` | Force save |
| Pitch deck (presenting) | `→` `↓` `Space` `PgDn` / `←` `↑` `PgUp` | Next / previous slide |
| Pitch deck (presenting) | `Home` `End` / `S` / `Esc` | First-last slide / notes / exit |

Paint Editor, Shot List and Story bindings are remappable from **Keyboard Shortcuts**
in the sidebar; the rest are fixed. A binding is one key plus an optional `Ctrl`.

**Known limitation:** `Tab` traversal only reaches the menu bar and the fields and
buttons inside dialogs and forms. The sidebar rows, workspace dock tabs, destination
bar and project cards are built on `GestureDetector` and own no focus node, so `Tab`
skips them and no focus indicator is drawn.

## Screenplay Spell Check

The script editor underlines misspellings as you write and offers corrections on
right-click, along with **Add to dictionary** (permanent, shared by every project)
and **Ignore in this script** (this editing session only). The toolbar's
spellcheck button toggles the feature — the setting persists — and badges the
number of misspellings in the whole script. Nothing is sent anywhere: the word
list ships with the app, so this works with no network.

Because screenplays are full of invented names, three rules keep it quiet:
character cues and transitions are never checked; a capitalised word that isn't
starting a sentence is treated as a name; and the project's Cast and Location
lists, every character cue, and every capitalised word in the script are all
accepted as known words.

The dictionary lives in `assets/dictionaries/` — about 64k words, built from
OpenSubtitles word frequencies (MIT) filtered against the public-domain
`words_alpha` list. Regenerate it with:

```bash
python tool/build_spell_dictionary.py
```

Note this deliberately drops archaic words that are indistinguishable from common
typos (`wich`, `untill`, `calender`), so those still get flagged; see the header
comment in `tool/build_spell_dictionary.py` for the reasoning and the sources.

## Tech Stack

- **Framework**: Flutter (Dart)
- **State Management**: Riverpod
- **Storage**: SQLite (`sqflite`, with `sqflite_common_ffi` on desktop); images and PDFs on the local filesystem
- **Models**: Freezed + json_serializable (code generation)
- **Export**: `pdf`/`printing` for PDF, `excel` and `csv` for spreadsheets, `archive` for `.prodraft` backups
- **Maps**: `flutter_map` (OpenStreetMap tiles) + `latlong2` for the location picker, with free Nominatim geocoding
- **Testing**: flutter_test + Mockito, with FFI SQLite for repository/migration tests
- **UI**: Material 3

## Platforms

Windows is the primary desktop target. Android uses the Dart implementations. Linux can run the engine and Flutter tests. This repository has no Linux or macOS app runner.

## Getting Started

### Prerequisites

- Flutter 3.44.0 with Dart 3.12.0
- For Windows, install Visual Studio with Desktop development with C++, a Windows SDK and Rust via rustup (MSVC toolchain). The engine was developed using Rust 1.94.0.

### Setup

1. **Clone the repository**
   ```bash
   git clone <repository-url> prodraft-rust
   cd prodraft-rust
   ```

2. **Install dependencies**
   ```bash
   flutter pub get --enforce-lockfile
   ```

3. **Generate code** (Freezed/JSON models)
   ```bash
   dart run build_runner build
   ```

4. **Run the app**
   ```bash
   flutter run -d windows
   ```

## Data Storage & Backup

All app data lives under a single `ProDraft` folder in the user's documents directory:

```
Documents/ProDraft/
  ├── prodraft.db              # SQLite database (all projects)
  ├── prodraft.backup.vN.db    # automatic copy made before schema migrations
  ├── images/<projectId>/      # reference images, paint output, image library
  └── scripts/<projectId>/     # imported script PDFs
```

The database stores file paths *relative* to that root, so the folder can move between installs.

### `.prodraft` backup files

The project Overview tab's **Export Backup** button bundles one project into a single `.prodraft` file — a ZIP containing `manifest.json` (format/schema versions), `data.json` (every database row for the project), and `files/` (its images and script PDF). The project list's **Import** button restores one as a new project; all row ids are remapped on import, so a backup can be restored alongside the original without conflicts.

## Development

- **Code generation** (models):
  ```bash
  dart run build_runner watch
  ```

- **Run tests**:
  ```bash
  flutter test
  ```

- **Analyze code**:
  ```bash
  flutter analyze
  ```

## Project Structure

```
lib/
├── config/              # Theme, constants
├── core/                # Shared infrastructure
│   ├── database/        # SQLite schema, migrations, connection
│   ├── backup/          # .prodraft project export/import
│   ├── pdf/             # Shared PDF export/preview plumbing
│   └── services/        # Image & script-PDF file storage
├── features/            # Feature-first architecture
│   ├── project/         # Project list + workspace + overview
│   ├── shell/           # App shell, sidebar, help, shortcuts
│   ├── screenplay/      # In-app screenplay editor, autocomplete, spell check
│   ├── script_viewer/   # Script PDF import & viewing
│   ├── story/           # Long-form story/treatment notes
│   ├── pitch_deck/      # Pitch deck builder & presenter
│   ├── shot_list/       # Shot list management
│   ├── storyboard/      # 2D storyboard panels
│   ├── paint_editor/    # Drawing/annotation editor
│   ├── schedule/        # Stripboard shooting schedule
│   ├── call_sheet/      # Per-day call sheets
│   ├── tags/            # Breakdown tag categories & values
│   ├── budget/          # Budget categories, line items & burn-rate report
│   ├── contacts/        # Cast & crew contacts with availability
│   ├── locations/       # Location scouting & permit tracking
│   ├── equipment/       # Equipment checklists
│   ├── continuity/      # Per-item continuity log
│   └── alerts/          # Alerts panel, reminders & booking conflicts
│       ├── data/        # Models, repository (per feature)
│       ├── presentation/# Providers, screens, widgets
│       └── services/    # PDF/data exporters
└── shared/              # Shared utilities, widgets, extensions

assets/
├── branding/            # App icon and marks
├── fonts/               # Courier Prime (screenplay page)
└── dictionaries/        # Spell-check word list (generated, see tool/)

test/
├── core/                # Database migration tests
└── features/            # Feature-specific tests

tool/                    # Build-time scripts (spell dictionary generation)
```

## Contributing

1. Follow the existing code style (see `analysis_options.yaml`)
2. Keep files under 300 lines; split large components
3. Write tests for repository and filter logic
4. Use feature-first architecture for new features

## License

[Your License Here]

## Support

For issues or questions, please create an issue on the repository.
