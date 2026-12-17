//! Framework-agnostic Rust core for FontManager.
//!
//! All modules in this crate are free of Tauri / WebView dependencies and power
//! the native Qt 6 desktop shell (`qt-ui` + `fontmanager-ffi`) and automated tests.

pub mod activation;
pub mod adobe;
pub mod affinity;
pub mod aim;
#[cfg(target_os = "windows")]
pub mod comhost;
pub mod copyright;
pub mod diag;
pub mod event;
#[cfg(target_os = "windows")]
pub mod file_assoc;
pub mod file_kind;
pub mod folder_export;
pub mod font_types;
pub mod fontcache;
pub mod installer;
pub mod library_marker;
pub mod library_pack;
pub mod library_scope;
pub mod net;
pub mod online;
pub mod parser;
pub mod preview_font;
pub mod ps_doc_fonts;
#[cfg(target_os = "windows")]
pub mod procs;
pub mod registry;
pub mod scanner;
pub mod services;
pub mod shape_class;
pub mod sound;
pub mod store;
pub mod thumb;
pub mod update;
#[cfg(target_os = "windows")]
pub mod warm;
pub mod watcher;
pub mod webfonts;
