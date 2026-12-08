//! UI-agnostic event sink abstraction.
//!
//! Replaces direct `tauri::AppHandle::emit(...)` calls inside backend modules so
//! that `fontmanager-core` can drive both the existing Tauri 2 shell and the new
//! Qt 6 / C++ shell (via `QMetaObject::invokeMethod(..., Qt::QueuedConnection)`)
//! or headless CLI / tests without depending on any UI framework.

use serde::Serialize;

/// Receives structured backend progress/state events emitted by core services.
pub trait EventSink: Send + Sync {
    fn emit_json(&self, event: &str, payload: serde_json::Value);
}

/// Extension helpers for emitting strongly-typed serializable payloads.
pub trait EventSinkExt {
    fn emit<T: Serialize>(&self, event: &str, payload: &T);
}

impl<S: EventSink + ?Sized> EventSinkExt for S {
    fn emit<T: Serialize>(&self, event: &str, payload: &T) {
        if let Ok(value) = serde_json::to_value(payload) {
            self.emit_json(event, value);
        }
    }
}

/// No-op event sink used by headless callers, HTTP jobs, and unit tests.
#[derive(Debug, Default, Clone, Copy)]
pub struct NullEventSink;

impl EventSink for NullEventSink {
    fn emit_json(&self, _event: &str, _payload: serde_json::Value) {}
}
