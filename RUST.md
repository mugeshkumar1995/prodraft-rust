# Native processing in ProDraft

The Flutter app still owns the editor, database connection, project storage and PDF layout. The Rust engine is a local dynamic library. It requires no backend service or new database schema.

| Operation | Where it runs |
| --- | --- |
| Spelling suggestions | Rust indexes the bundled English words by length and reuses edit-distance buffers. Dart handles word membership, personal words, case and highlighting. |
| Script breakdown | Rust extracts cast, locations and props from editor blocks or extracted text. Syncfusion still reads PDF text. |
| Painting | Flutter rasterizes the canvas. Rust encodes straight-alpha pixels as PNG for saved images and editable layers. |
| PDF images | Rust fits shot images to 720 pixels and storyboard images to 1024 pixels on the longest side. Originals stay intact. Flutter separately limits gallery decode size. |
| Backup export | Rust writes the existing ZIP format to a temporary file beside the chosen destination. It streams attachments, compresses JSON and replaces the destination after a successful write. Import continues to use the Dart reader. |
| Autosave | Dart compares snapshots inside a SQLite transaction. Changed rows and the document timestamp are written. A change to the database invalidates the cached snapshot. |

Windows CMake invokes Cargo and installs `prodraft_engine.dll` next to the executable. Each isolate loads it once. A missing library falls back to Dart and logs a diagnostic. The explicit test override below treats load errors as failures. Android uses Dart. A Linux desktop shell is not included.

## Build on Windows

Use Flutter 3.44.0, Visual Studio with the desktop C++ workload and a Windows SDK, and the Rust MSVC toolchain. Run these commands in PowerShell from the repository root.

```powershell
flutter doctor -v
rustup target add x86_64-pc-windows-msvc
flutter pub get --enforce-lockfile
dart run build_runner build
flutter build windows --release
Get-Item build/windows/x64/runner/Release/prodraft_engine.dll
flutter run -d windows
```

For ARM64, install the corresponding Rust target and Visual Studio tools. Windows builds use the same Documents/ProDraft folder as the original app. Use a test account or back up that folder before opening live projects.

## Verify the native library

Use the repository root. For the tests, first install the locked Flutter packages and run the model generator as shown above.

```sh
cargo fmt --manifest-path rust/Cargo.toml --check
cargo clippy --manifest-path rust/Cargo.toml --release --locked --all-targets -- -D warnings
cargo test --manifest-path rust/Cargo.toml --release --locked
cargo build --manifest-path rust/Cargo.toml --release --locked
```

On Linux, the release library can be tested independently of a desktop runner.

```sh
engine="$PWD/rust/target/release/libprodraft_engine.so"
flutter test --no-pub --dart-define=PRODRAFT_ENGINE="$engine" test/core/native/engine_test.dart test/features/screenplay/screenplay_incremental_save_test.dart
flutter test --no-pub test/core/native/engine_test.dart
dart compile exe tool/benchmark_suggestions.dart -o build/benchmark_suggestions
build/benchmark_suggestions "$engine"
```

On Windows, use the host release library built by Cargo.

```powershell
$engine = (Resolve-Path rust/target/release/prodraft_engine.dll).Path
flutter test --no-pub "--dart-define=PRODRAFT_ENGINE=$engine" test/core/native/engine_test.dart test/features/screenplay/screenplay_incremental_save_test.dart
dart compile exe tool/benchmark_suggestions.dart -o build/benchmark_suggestions.exe
build/benchmark_suggestions.exe $engine
```

The benchmark compares compiled Dart and release Rust through the generated bridge. It verifies the ranked results for 44 queries, warms each implementation once, alternates execution order and measures seven rounds. A Linux x64 run measured 14.79 ms median for Dart and 2.21 ms for Rust across 308 calls per implementation. This covers only suggestion lookup. Index construction, rendering, disk access and other workflows are outside the measurement.

## Regenerate bindings

Generated files in `lib/src/rust/` and `rust/src/frb_generated.rs` are committed. After changing `rust/src/api.rs`, use matching codegen and runtime versions.

```sh
cargo install cargo-expand --version 1.0.127 --locked
cargo install flutter_rust_bridge_codegen --version 2.13.0 --locked
flutter_rust_bridge_codegen generate
cargo build --manifest-path rust/Cargo.toml --release --locked
```
