# ICU4X collation for HE Music

This package replaces the full `icu_kit` C API with a single UTF-16 comparison
function. It uses ICU4X 2.2.0 with compiled collation data, matching the version
used by `icu_kit` 0.2.0. The locales intentionally remain `zh-CN` for song and
SQLite sorting, and `zh-CN-u-kn-true` for natural chapter sorting. ICU's base
collation still handles Latin and other Unicode characters in mixed text.

Flutter's native assets hook builds the Rust library per target platform. The
Rust toolchain and Cargo dependencies are pinned in `rust/`; build machines need
`rustup` on `PATH`. If ICU4X or the locale settings change, compare both sort
modes against the previous library before updating them.
