//! Original FontManager feature parity helpers implemented on `FontManagerCore`.
//!
//! Covers session activation ("activate until close"), manual copyright status & expiry,
//! tag colors & tag groups, full collection/snapshot lifecycle (rename, clear, export/import
//! `.S-FontManager`), curation-only JSON backup, single-face / folder / Markdown export,
//! multi-library directory management, library copyright label resync, Affinity status,
//! Windows autostart, interface sound feedback, API allowlist, and plugin directory listing.

use crate::engine::{format_str, FontManagerCore};
use crate::ffi::{
    AffinityStatusDto, InstalledPluginDto, LabelResyncReportDto, TagGroupDto,
};
use fontmanager_core::font_types::FontSource;
use fontmanager_core::store::{self, Snapshot, SnapshotEntry, TagGroup};
use fontmanager_core::{
    activation, affinity, copyright, installer, parser, scanner, services, sound,
};
use std::collections::{HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

pub(crate) fn now_unix_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

/// Returns `true` when `expiry` is a valid `YYYY-MM-DD` date strictly earlier than today (UTC/local approx).
pub(crate) fn is_expiry_past(expiry: &str) -> bool {
    let trimmed = expiry.trim();
    let parts: Vec<&str> = trimmed.split('-').collect();
    if parts.len() != 3 {
        return false;
    }
    let (Ok(y), Ok(m), Ok(d)) = (
        parts[0].parse::<i32>(),
        parts[1].parse::<u32>(),
        parts[2].parse::<u32>(),
    ) else {
        return false;
    };
    if !(1..=12).contains(&m) || !(1..=31).contains(&d) {
        return false;
    }
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|dur| dur.as_secs() as i64)
        .unwrap_or(0);
    // Civil date from Unix days (Howard Hinnant algorithm)
    let z = secs.div_euclid(86_400) + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u32;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365;
    let cur_y = yoe as i32 + (era as i32) * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let cur_d = doy - (153 * mp + 2) / 5 + 1;
    let cur_m = if mp < 10 { mp + 3 } else { mp - 9 };
    let cur_y = if cur_m <= 2 { cur_y + 1 } else { cur_y };
    (y, m, d) < (cur_y, cur_m, cur_d)
}

/// Normalize legacy `"free"` and camelCase/alias copyright statuses to canonical keys.
pub(crate) fn normalize_copyright_status(raw: &str) -> &'static str {
    match raw.trim().to_ascii_lowercase().as_str() {
        "free" | "commercial" | "free_commercial" | "freecommercial" => "free_commercial",
        "personal" | "free_personal" | "freepersonal" => "free_personal",
        "paid" => "paid",
        "timelimited" | "time_limited" => "timelimited",
        "unknown" => "unknown",
        _ => "auto",
    }
}

/// Effective automatic copyright class for a representative font face (matching original `license.ts`):
/// 1. Trust scanner's `copyright_class` when present and not legacy `"free"` / `"unknown"`.
/// 2. Otherwise inspect embedded `license` / `license_url` / `copyright` metadata via `copyright::inspect_face`.
pub(crate) fn effective_face_copyright(face: &fontmanager_core::font_types::FontFace) -> String {
    if let Some(raw) = face.copyright_class.as_deref() {
        let trimmed = raw.trim();
        if !trimmed.is_empty() && !trimmed.eq_ignore_ascii_case("free") {
            let norm = normalize_copyright_status(trimmed);
            if norm != "auto" && norm != "unknown" {
                return norm.to_string();
            }
        }
    }
    let (cls, _) = copyright::inspect_face(
        face.license.as_deref(),
        face.license_url.as_deref(),
        face.copyright.as_deref(),
    );
    cls.as_str().to_string()
}

pub(crate) fn face_portable_key(
    ps: Option<&str>,
    family: &str,
    style: &str,
    weight: u16,
) -> String {
    if let Some(p) = ps {
        let p = p.trim();
        if !p.is_empty() {
            return format!("ps:{}", p.to_ascii_lowercase());
        }
    }
    format!(
        "fs:{}|{}|{}",
        family.trim().to_ascii_lowercase(),
        style.trim().to_ascii_lowercase(),
        weight
    )
}

fn ensure_prefs_object(st: &mut store::AppState) -> &mut serde_json::Map<String, serde_json::Value> {
    if !st.prefs.is_object() {
        st.prefs = serde_json::Value::Object(serde_json::Map::new());
    }
    st.prefs.as_object_mut().expect("prefs object")
}

fn rename_family_dir_state(
    state: &mut store::AppState,
    from: &Path,
    to: &Path,
) -> Result<(), String> {
    if from == to {
        return Ok(());
    }
    if to.exists() {
        return Err(format!("目标目录已存在：{}", to.display()));
    }
    let from_prefix = activation::norm_path(&from.to_string_lossy());
    let mut was_active = Vec::new();
    for p in state.activated.iter() {
        if activation::norm_path(p).starts_with(&from_prefix) {
            was_active.push(p.clone());
        }
    }
    for p in &was_active {
        let _ = activation::sync(state, p, false, false);
    }

    fs::rename(from, to).map_err(|e| {
        for p in &was_active {
            let _ = activation::sync(state, p, true, false);
        }
        format!("重命名失败：{e}")
    })?;

    let from_s = from.to_string_lossy().to_string();
    let to_s = to.to_string_lossy().to_string();
    let rewrite = |old: &str| -> String {
        if let Some(rest) = old.strip_prefix(&from_s) {
            format!("{to_s}{rest}")
        } else {
            let low = activation::norm_path(old);
            if low.starts_with(&from_prefix) {
                let tail = &old[from_s.len().min(old.len())..];
                format!("{to_s}{tail}")
            } else {
                old.to_string()
            }
        }
    };

    for p in &was_active {
        state.activated.remove(p);
        let new_p = rewrite(p);
        let _ = activation::sync(state, &new_p, true, true);
    }
    Ok(())
}

fn collect_family_dirs(root: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    let mut stack: Vec<(PathBuf, usize)> = vec![(root.to_path_buf(), 0)];
    while let Some((d, depth)) = stack.pop() {
        let Ok(entries) = fs::read_dir(&d) else {
            continue;
        };
        let mut has_font = false;
        let mut subs = Vec::new();
        for e in entries.filter_map(|e| e.ok()) {
            let p = e.path();
            if p.is_dir() {
                if depth < 2 {
                    subs.push(p);
                }
            } else if parser::is_font_file(&p) {
                has_font = true;
            }
        }
        if has_font && depth > 0 {
            out.push(d);
        }
        for s in subs {
            stack.push((s, depth + 1));
        }
    }
    out.sort();
    out
}

impl FontManagerCore {
    // ── Session Activation ("启用直到关闭") ──────────────────────────────────

    pub fn activate_families_session(&self, families: &[String]) -> Result<u32, String> {
        let fam_set: HashSet<&str> = families.iter().map(|s| s.as_str()).collect();
        if fam_set.is_empty() {
            return Ok(0);
        }
        let mut seen = HashSet::new();
        let mut paths = Vec::new();
        let mut touched_fams = Vec::new();
        {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            for fam in &idx.families {
                if !fam_set.contains(fam.name.as_str()) {
                    continue;
                }
                let mut added_any = false;
                for &fi in &fam.face_indices {
                    let f = &idx.faces[fi];
                    if f.source != FontSource::System && seen.insert(f.path.clone()) {
                        paths.push(f.path.clone());
                        added_any = true;
                    }
                }
                if added_any {
                    touched_fams.push(fam.name.clone());
                }
            }
        }
        if paths.is_empty() {
            return Ok(0);
        }

        let rep = services::fonts::activate_session(&self.store, &paths)?;
        let path_set: HashSet<&str> = paths.iter().map(|s| s.as_str()).collect();
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            for f in &mut idx.faces {
                if path_set.contains(f.path.as_str()) {
                    f.active = true;
                }
            }
            services::fonts::publish(idx.faces.clone());
        }
        {
            let mut sess = self
                .session_families
                .write()
                .unwrap_or_else(|e| e.into_inner());
            let now = now_unix_ms();
            let mut act = self.activated_at.write().unwrap_or_else(|e| e.into_inner());
            for f in touched_fams {
                sess.insert(f.clone());
                act.insert(f, now);
            }
        }
        self.recompute_filter();
        Ok(rep.faces as u32)
    }

    pub fn revert_session_activations(&self) -> u32 {
        let n = services::fonts::revert_session(&self.store);
        let aff_n = {
            let mut st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            if st.affinity_deactivate_on_quit {
                affinity::revert_session(&mut st)
            } else {
                0
            }
        };
        if let Ok(mut sess) = self.session_families.write() {
            sess.clear();
        }
        (n + aff_n) as u32
    }

    // ── Manual Copyright Override & Expiry ──────────────────────────────────

    pub fn set_copyright_status(&self, family: &str, status: &str) -> Result<String, String> {
        let fam = family.trim();
        if fam.is_empty() {
            return Err("字族名不能为空".into());
        }
        let norm = normalize_copyright_status(status);
        let mut renamed = 0usize;
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            {
                let prefs = ensure_prefs_object(&mut st);
                let map = prefs
                    .entry("copyrightStatus".to_string())
                    .or_insert_with(|| serde_json::json!({}));
                if !map.is_object() {
                    *map = serde_json::json!({});
                }
                if let Some(obj) = map.as_object_mut() {
                    if norm == "auto" {
                        obj.remove(fam);
                    } else {
                        obj.insert(fam.to_string(), serde_json::json!(norm));
                    }
                }
            }

            // Mirror original sync_family_copyright: update managed folder copyright suffix if applicable.
            let library = scanner::effective_managed_dir(st.active_library_dir());
            let dirs = copyright::family_dirs_for(&library, fam);
            for dir in dirs {
                let class = copyright::class_from_status(norm)
                    .unwrap_or_else(|| copyright::classify_dir(&dir));
                let target = dir
                    .parent()
                    .unwrap_or(library.as_path())
                    .join(copyright::family_dir_name(fam, class));
                if target != dir && rename_family_dir_state(&mut st, &dir, &target).is_ok() {
                    renamed += 1;
                }
            }
            if renamed > 0 {
                installer::refresh_system_font_cache();
            }
            store::save(&st)?;
        }
        if renamed > 0 {
            let _ = self.scan_library_sync();
        } else {
            self.recompute_filter();
        }
        Ok(norm.to_string())
    }

    pub fn set_copyright_expiry(&self, family: &str, expiry: &str) -> Result<(), String> {
        let fam = family.trim();
        if fam.is_empty() {
            return Err("字族名不能为空".into());
        }
        let clean = expiry.trim();
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let prefs = ensure_prefs_object(&mut st);
        let map = prefs
            .entry("copyrightExpiry".to_string())
            .or_insert_with(|| serde_json::json!({}));
        if !map.is_object() {
            *map = serde_json::json!({});
        }
        if let Some(obj) = map.as_object_mut() {
            if clean.is_empty() {
                obj.remove(fam);
            } else {
                obj.insert(fam.to_string(), serde_json::json!(clean));
            }
        }
        store::save(&st)?;
        drop(st);
        self.recompute_filter();
        Ok(())
    }

    // ── Tag Metadata (Colors, Groups, Rename, Global Delete) ────────────────

    pub fn list_tag_groups(&self) -> Vec<TagGroupDto> {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        st.tag_groups
            .iter()
            .map(|g| TagGroupDto {
                name: g.name.clone(),
                color: g.color.clone().unwrap_or_default(),
            })
            .collect()
    }

    pub fn set_tag_color(&self, tag: &str, color: &str) -> Result<(), String> {
        let t = tag.trim().to_string();
        if t.is_empty() {
            return Err("标签名不能为空".into());
        }
        let opt = if color.trim().is_empty() {
            None
        } else {
            Some(color.trim().to_ascii_lowercase())
        };
        store::validate_tag_color(&opt)?;
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let meta = st.tag_meta.entry(t).or_default();
        meta.color = opt;
        store::normalize_tags(&mut st);
        store::save(&st)
    }

    pub fn set_tag_group(&self, tag: &str, group: &str) -> Result<(), String> {
        let t = tag.trim().to_string();
        if t.is_empty() {
            return Err("标签名不能为空".into());
        }
        let g = group.trim().to_string();
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !g.is_empty() && !st.tag_groups.iter().any(|x| x.name == g) {
            st.tag_groups.push(TagGroup {
                name: g.clone(),
                color: None,
            });
        }
        let meta = st.tag_meta.entry(t).or_default();
        meta.group = if g.is_empty() { None } else { Some(g) };
        store::normalize_tags(&mut st);
        store::save(&st)
    }

    pub fn rename_tag(&self, old_name: &str, new_name: &str) -> Result<u32, String> {
        let old = old_name.trim();
        let new_clean = store::validate_tag_name(new_name)?;
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let touched = store::rename_tag_in_state(&mut st, old, &new_clean);
        store::save(&st)?;
        drop(st);
        self.recompute_filter();
        Ok(touched as u32)
    }

    pub fn delete_tag(&self, tag: &str) -> Result<u32, String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let touched = store::delete_tag_in_state(&mut st, tag.trim());
        store::save(&st)?;
        drop(st);
        self.recompute_filter();
        Ok(touched as u32)
    }

    pub fn create_tag_group(&self, name: &str, color: &str) -> Result<(), String> {
        let clean = store::validate_group_name(name)?;
        let opt = if color.trim().is_empty() {
            None
        } else {
            Some(color.trim().to_ascii_lowercase())
        };
        store::validate_tag_color(&opt)?;
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if st.tag_groups.iter().any(|g| g.name == clean) {
            return Err(format!("标签分组「{clean}」已存在"));
        }
        st.tag_groups.push(TagGroup {
            name: clean,
            color: opt,
        });
        store::save(&st)
    }

    pub fn rename_tag_group(&self, old_name: &str, new_name: &str) -> Result<(), String> {
        let old = old_name.trim();
        let clean = store::validate_group_name(new_name)?;
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if let Some(g) = st.tag_groups.iter_mut().find(|g| g.name == old) {
            g.name = clean.clone();
        } else {
            return Err(format!("找不到标签分组：{old}"));
        }
        for meta in st.tag_meta.values_mut() {
            if meta.group.as_deref() == Some(old) {
                meta.group = Some(clean.clone());
            }
        }
        store::save(&st)
    }

    pub fn delete_tag_group(&self, name: &str) -> Result<(), String> {
        let clean = name.trim();
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        store::ungroup_in_state(&mut st, clean);
        st.tag_groups.retain(|g| g.name != clean);
        store::save(&st)
    }

    // ── Collection & Snapshot Full Lifecycle ────────────────────────────────

    pub fn rename_collection(&self, old_name: &str, new_name: &str) -> Result<(), String> {
        let old = old_name.trim();
        let next = new_name.trim();
        if next.is_empty() {
            return Err("分组名不能为空".into());
        }
        if old == next {
            return Ok(());
        }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if st.collections.contains_key(next) {
            return Err(format!("分组「{next}」已存在"));
        }
        let Some(members) = st.collections.remove(old) else {
            return Err(format!("找不到分组：{old}"));
        };
        st.collections.insert(next.to_string(), members);
        store::save(&st)
    }

    pub fn remove_families_from_collection(
        &self,
        name: &str,
        families: &[String],
    ) -> Result<u32, String> {
        let remove_set: HashSet<&str> = families.iter().map(|s| s.as_str()).collect();
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let Some(list) = st.collections.get_mut(name.trim()) else {
            return Ok(0);
        };
        let before = list.len();
        list.retain(|f| !remove_set.contains(f.as_str()));
        let removed = before.saturating_sub(list.len()) as u32;
        store::save(&st)?;
        drop(st);
        self.recompute_filter();
        Ok(removed)
    }

    pub fn create_snapshot_from_collection(
        &self,
        col_name: &str,
        snap_name: &str,
    ) -> Result<u32, String> {
        let target_name = if snap_name.trim().is_empty() {
            col_name.trim()
        } else {
            snap_name.trim()
        };
        if target_name.is_empty() {
            return Err("快照名不能为空".into());
        }
        let members: HashSet<String> = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            st.collections
                .get(col_name.trim())
                .cloned()
                .unwrap_or_default()
                .into_iter()
                .collect()
        };
        let entries: Vec<SnapshotEntry> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut seen = HashSet::new();
            let mut out = Vec::new();
            for f in &idx.faces {
                if !members.contains(&f.family) {
                    continue;
                }
                let key = face_portable_key(
                    f.postscript_name.as_deref(),
                    &f.family,
                    &f.style,
                    f.weight,
                );
                if seen.insert(key.clone()) {
                    out.push(SnapshotEntry {
                        key,
                        path: None,
                        family: f.family.clone(),
                        style: f.style.clone(),
                        system: f.source == FontSource::System,
                    });
                }
            }
            out
        };
        let count = entries.len() as u32;
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        st.save_snapshot(Snapshot {
            name: target_name.to_string(),
            created_at: now_unix_ms(),
            entries,
        })?;
        store::save(&st)?;
        Ok(count)
    }

    pub fn rename_snapshot(&self, old_name: &str, new_name: &str) -> Result<(), String> {
        let old = old_name.trim();
        let next = new_name.trim();
        if next.is_empty() {
            return Err("快照名不能为空".into());
        }
        if old == next {
            return Ok(());
        }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if st.snapshots.iter().any(|s| s.name == next) {
            return Err(format!("快照「{next}」已存在"));
        }
        let Some(sn) = st.snapshots.iter_mut().find(|s| s.name == old) else {
            return Err(format!("找不到快照：{old}"));
        };
        sn.name = next.to_string();
        store::save(&st)
    }

    pub fn clear_snapshot(&self, name: &str) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let Some(sn) = st.snapshots.iter_mut().find(|s| s.name == name.trim()) else {
            return Err(format!("找不到快照：{name}"));
        };
        sn.entries.clear();
        store::save(&st)?;
        drop(st);
        self.recompute_filter();
        Ok(())
    }

    pub fn add_active_to_snapshot(&self, name: &str) -> Result<u32, String> {
        let active_entries: Vec<SnapshotEntry> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.faces
                .iter()
                .filter(|f| f.active)
                .map(|f| SnapshotEntry {
                    key: face_portable_key(
                        f.postscript_name.as_deref(),
                        &f.family,
                        &f.style,
                        f.weight,
                    ),
                    path: None,
                    family: f.family.clone(),
                    style: f.style.clone(),
                    system: f.source == FontSource::System,
                })
                .collect()
        };
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let Some(sn) = st.snapshots.iter_mut().find(|s| s.name == name.trim()) else {
            return Err(format!("找不到快照：{name}"));
        };
        let mut existing: HashSet<String> = sn.entries.iter().map(|e| e.key.clone()).collect();
        let mut added = 0u32;
        for entry in active_entries {
            if existing.insert(entry.key.clone()) {
                sn.entries.push(entry);
                added += 1;
            }
        }
        store::save(&st)?;
        drop(st);
        self.recompute_filter();
        Ok(added)
    }

    pub fn toggle_family_in_snapshot(
        &self,
        snap_name: &str,
        family_name: &str,
    ) -> Result<bool, String> {
        let fam_entries: Vec<SnapshotEntry> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut seen = HashSet::new();
            idx.faces
                .iter()
                .filter(|f| f.family == family_name)
                .filter_map(|f| {
                    let key = face_portable_key(
                        f.postscript_name.as_deref(),
                        &f.family,
                        &f.style,
                        f.weight,
                    );
                    if seen.insert(key.clone()) {
                        Some(SnapshotEntry {
                            key,
                            path: None,
                            family: f.family.clone(),
                            style: f.style.clone(),
                            system: f.source == FontSource::System,
                        })
                    } else {
                        None
                    }
                })
                .collect()
        };
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let Some(sn) = st.snapshots.iter_mut().find(|s| s.name == snap_name.trim()) else {
            return Err(format!("找不到快照：{snap_name}"));
        };
        let has_any = sn.entries.iter().any(|e| e.family == family_name);
        if has_any {
            sn.entries.retain(|e| e.family != family_name);
            store::save(&st)?;
            drop(st);
            self.recompute_filter();
            Ok(false)
        } else {
            let mut keys: HashSet<String> = sn.entries.iter().map(|e| e.key.clone()).collect();
            for e in fam_entries {
                if keys.insert(e.key.clone()) {
                    sn.entries.push(e);
                }
            }
            store::save(&st)?;
            drop(st);
            self.recompute_filter();
            Ok(true)
        }
    }

    pub fn remove_missing_from_snapshot(&self, name: &str) -> Result<u32, String> {
        let alive_keys: HashSet<String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.faces
                .iter()
                .map(|f| {
                    face_portable_key(
                        f.postscript_name.as_deref(),
                        &f.family,
                        &f.style,
                        f.weight,
                    )
                })
                .collect()
        };
        let alive_families: HashSet<String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.families.iter().map(|f| f.name.clone()).collect()
        };
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let Some(sn) = st.snapshots.iter_mut().find(|s| s.name == name.trim()) else {
            return Err(format!("找不到快照：{name}"));
        };
        let before = sn.entries.len();
        sn.entries
            .retain(|e| alive_keys.contains(&e.key) || alive_families.contains(&e.family));
        let removed = before.saturating_sub(sn.entries.len()) as u32;
        store::save(&st)?;
        drop(st);
        self.recompute_filter();
        Ok(removed)
    }

    pub fn export_snapshot_file(&self, name: &str, dest_path: &str) -> Result<String, String> {
        let sn = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            st.snapshot(name.trim())
                .cloned()
                .ok_or_else(|| format!("找不到快照：{name}"))?
        };
        let payload = serde_json::json!({
            "format": "fontmanager-snapshots",
            "version": 1,
            "snapshots": [sn],
        });
        let text = serde_json::to_string_pretty(&payload).map_err(|e| e.to_string())?;
        fs::write(dest_path, text).map_err(|e| format!("写入快照文件失败：{e}"))?;
        Ok(format!("已导出快照「{}」（{} 条）", name.trim(), payload["snapshots"][0]["entries"].as_array().map(|a| a.len()).unwrap_or(0)))
    }

    pub fn import_snapshot_file(&self, src_path: &str, mode: &str) -> Result<String, String> {
        let raw = fs::read_to_string(src_path).map_err(|e| format!("读取快照文件失败：{e}"))?;
        let val: serde_json::Value =
            serde_json::from_str(&raw).map_err(|e| format!("快照 JSON 格式无效：{e}"))?;

        let imported: Vec<Snapshot> = if let Some(arr) = val.get("snapshots") {
            serde_json::from_value(arr.clone()).map_err(|e| format!("解析快照列表失败：{e}"))?
        } else if val.is_array() {
            serde_json::from_value(val).map_err(|e| format!("解析快照数组失败：{e}"))?
        } else {
            let one: Snapshot =
                serde_json::from_value(val).map_err(|e| format!("解析快照失败：{e}"))?;
            vec![one]
        };
        if imported.is_empty() {
            return Err("快照文件中没有有效快照".into());
        }
        let first_name = imported[0].name.clone();
        let count = imported.len();
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            for sn in imported {
                st.save_snapshot(sn)?;
            }
            store::save(&st)?;
        }

        match mode.trim().to_ascii_lowercase().as_str() {
            "switch" => {
                let rep = self.apply_snapshot(&first_name, false)?;
                Ok(format!(
                    "已导入 {count} 个快照并切换到「{first_name}」（启用 {} / 停用 {}）",
                    rep.activated, rep.deactivated
                ))
            }
            "merge" => {
                let rep = self.apply_snapshot(&first_name, true)?;
                Ok(format!(
                    "已导入 {count} 个快照并合并启用「{first_name}」（新增启用 {}）",
                    rep.activated
                ))
            }
            _ => Ok(format!("已导入 {count} 个快照（{first_name}）")),
        }
    }

    // ── Single-Face, Multi-Family Folder, Markdown List & Curation JSON Export/Import ──

    pub fn export_single_face(&self, face_id: &str, dest_path: &str) -> Result<String, String> {
        let src = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let &fi = idx
                .face_by_id
                .get(face_id)
                .ok_or_else(|| "找不到该字面".to_string())?;
            idx.faces[fi].path.clone()
        };
        fs::copy(&src, dest_path).map_err(|e| format!("导出字面文件失败：{e}"))?;
        Ok(dest_path.to_string())
    }

    pub fn export_families_to_dir(
        &self,
        families: &[String],
        dest_dir: &str,
    ) -> Result<u32, String> {
        let fam_set: HashSet<&str> = families.iter().map(|s| s.as_str()).collect();
        let dest = Path::new(dest_dir);
        fs::create_dir_all(dest).map_err(|e| format!("创建目标目录失败：{e}"))?;
        let paths: Vec<String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut seen = HashSet::new();
            let mut out = Vec::new();
            for fam in &idx.families {
                if !fam_set.contains(fam.name.as_str()) {
                    continue;
                }
                for &fi in &fam.face_indices {
                    let p = &idx.faces[fi].path;
                    if seen.insert(p.clone()) {
                        out.push(p.clone());
                    }
                }
            }
            out
        };
        let mut copied = 0u32;
        for src in paths {
            let p = Path::new(&src);
            let Some(name) = p.file_name() else {
                continue;
            };
            let target = dest.join(name);
            if fs::copy(p, &target).is_ok() {
                copied += 1;
            }
        }
        Ok(copied)
    }

    pub fn export_font_list_md(
        &self,
        families: &[String],
        title: &str,
        dest_path: &str,
    ) -> Result<String, String> {
        let fam_set: HashSet<&str> = families.iter().map(|s| s.as_str()).collect();
        let mut lines = vec![
            format!("# {}", if title.trim().is_empty() { "FontManager 字体清单" } else { title.trim() }),
            String::new(),
        ];
        let count;
        {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let matched: Vec<_> = idx
                .families
                .iter()
                .filter(|f| fam_set.is_empty() || fam_set.contains(f.name.as_str()))
                .collect();
            count = matched.len();
            lines.push(format!("共 {count} 个字族"));
            lines.push(String::new());
            for fam in matched {
                let styles: Vec<&str> = fam
                    .face_indices
                    .iter()
                    .map(|&fi| idx.faces[fi].style.as_str())
                    .collect();
                let mut fmts: Vec<&str> = fam
                    .face_indices
                    .iter()
                    .map(|&fi| format_str(idx.faces[fi].format))
                    .collect();
                fmts.sort_unstable();
                fmts.dedup();
                lines.push(format!("## {} ({})", fam.display_name, fam.name));
                lines.push(format!("- 样式: {}", styles.join(", ")));
                lines.push(format!(
                    "- 格式: {}{}",
                    fmts.join(", ").to_uppercase(),
                    if fam.is_variable { " (可变字体)" } else { "" }
                ));
                if let Some(foundry) = &idx.faces[fam.primary_face_idx].foundry {
                    lines.push(format!("- 厂商: {foundry}"));
                }
                lines.push(String::new());
            }
        }
        fs::write(dest_path, lines.join("\n")).map_err(|e| format!("写入清单失败：{e}"))?;
        Ok(format!("已导出 {count} 个字族到 {dest_path}"))
    }

    pub fn export_curation_json(&self, dest_path: &str) -> Result<String, String> {
        let st = self.store.0.lock().map_err(|e| e.to_string())?;
        let payload = serde_json::json!({
            "format": "fontmanager-curation",
            "version": 1,
            "tags": st.tags,
            "tagMeta": st.tag_meta,
            "tagGroups": st.tag_groups,
            "collections": st.collections,
            "snapshots": st.snapshots,
            "favorites": st.favorites,
            "notes": st.notes,
            "ratings": st.prefs.get("ratings").cloned().unwrap_or_else(|| serde_json::json!({})),
            "copyrightStatus": st.prefs.get("copyrightStatus").cloned().unwrap_or_else(|| serde_json::json!({})),
            "copyrightExpiry": st.prefs.get("copyrightExpiry").cloned().unwrap_or_else(|| serde_json::json!({})),
        });
        let text = serde_json::to_string_pretty(&payload).map_err(|e| e.to_string())?;
        fs::write(dest_path, text).map_err(|e| format!("导出整理数据失败：{e}"))?;
        Ok(format!(
            "已导出整理数据（{} 收藏 · {} 分组 · {} 快照）",
            st.favorites.len(),
            st.collections.len(),
            st.snapshots.len()
        ))
    }

    pub fn import_curation_json(&self, src_path: &str) -> Result<String, String> {
        let raw = fs::read_to_string(src_path).map_err(|e| format!("读取整理数据失败：{e}"))?;
        let val: serde_json::Value =
            serde_json::from_str(&raw).map_err(|e| format!("JSON 解析失败：{e}"))?;
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if let Some(tags) = val.get("tags").and_then(|v| serde_json::from_value::<HashMap<String, Vec<String>>>(v.clone()).ok()) {
            for (fam, list) in tags {
                let entry = st.tags.entry(fam).or_default();
                for t in list {
                    if !entry.contains(&t) {
                        entry.push(t);
                    }
                }
            }
        }
        if let Some(meta) = val.get("tagMeta").and_then(|v| serde_json::from_value::<HashMap<String, store::TagMeta>>(v.clone()).ok()) {
            for (k, m) in meta {
                st.tag_meta.entry(k).or_insert(m);
            }
        }
        if let Some(groups) = val.get("tagGroups").and_then(|v| serde_json::from_value::<Vec<TagGroup>>(v.clone()).ok()) {
            for g in groups {
                if !st.tag_groups.iter().any(|x| x.name == g.name) {
                    st.tag_groups.push(g);
                }
            }
        }
        if let Some(cols) = val.get("collections").and_then(|v| serde_json::from_value::<HashMap<String, Vec<String>>>(v.clone()).ok()) {
            for (name, list) in cols {
                let entry = st.collections.entry(name).or_default();
                for f in list {
                    if !entry.contains(&f) {
                        entry.push(f);
                    }
                }
            }
        }
        if let Some(snaps) = val.get("snapshots").and_then(|v| serde_json::from_value::<Vec<Snapshot>>(v.clone()).ok()) {
            for sn in snaps {
                let _ = st.save_snapshot(sn);
            }
        }
        if let Some(favs) = val.get("favorites").and_then(|v| serde_json::from_value::<Vec<String>>(v.clone()).ok()) {
            for f in favs {
                st.favorites.insert(f);
            }
        }
        if let Some(notes) = val.get("notes").and_then(|v| serde_json::from_value::<HashMap<String, String>>(v.clone()).ok()) {
            for (k, v) in notes {
                if !v.trim().is_empty() {
                    st.notes.entry(k).or_insert(v);
                }
            }
        }
        for pref_key in ["ratings", "copyrightStatus", "copyrightExpiry"] {
            if let Some(src_obj) = val.get(pref_key).and_then(|v| v.as_object()) {
                let prefs = ensure_prefs_object(&mut st);
                let dst = prefs
                    .entry(pref_key.to_string())
                    .or_insert_with(|| serde_json::json!({}));
                if let Some(dst_obj) = dst.as_object_mut() {
                    for (k, v) in src_obj {
                        dst_obj.entry(k.clone()).or_insert_with(|| v.clone());
                    }
                }
            }
        }
        store::normalize_tags(&mut st);
        store::save(&st)?;
        drop(st);
        self.recompute_filter();
        Ok("已合并导入整理数据（标签 / 分组 / 快照 / 收藏 / 备注 / 评分 / 版权）".into())
    }

    // ── Multi-Library Directories & Label Resync ────────────────────────────

    pub fn set_library_dir_enabled(&self, enabled: bool) -> Result<(), String> {
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            st.library_dir_enabled = enabled;
            if enabled && st.library_dir.is_none() {
                if let Some(first) = st.library_dirs.first().cloned() {
                    st.library_dir = Some(first);
                }
            }
            store::save(&st)?;
        }
        self.restart_watcher_if_enabled();
        Ok(())
    }

    pub fn add_library_dir(&self, dir: &str) -> Result<(), String> {
        let clean = dir.trim();
        if clean.is_empty() || !Path::new(clean).is_dir() {
            return Err(format!("字体库目录不存在：{clean}"));
        }
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            let exists = st
                .library_dirs
                .iter()
                .any(|d| d.eq_ignore_ascii_case(clean));
            if !exists {
                if st.library_dirs.len() >= store::MAX_LIBRARY_DIRS {
                    return Err(format!("最多保存 {} 个自定义字体库目录", store::MAX_LIBRARY_DIRS));
                }
                st.library_dirs.push(clean.to_string());
            }
            st.library_dir = Some(clean.to_string());
            st.library_dir_enabled = true;
            store::save(&st)?;
        }
        self.restart_watcher_if_enabled();
        Ok(())
    }

    pub fn switch_library_dir(&self, dir: &str) -> Result<(), String> {
        let clean = dir.trim();
        if clean.is_empty() {
            return Err("字体库路径不能为空".into());
        }
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            if !st
                .library_dirs
                .iter()
                .any(|d| d.eq_ignore_ascii_case(clean))
            {
                if st.library_dirs.len() >= store::MAX_LIBRARY_DIRS {
                    return Err(format!("最多保存 {} 个自定义字体库目录", store::MAX_LIBRARY_DIRS));
                }
                st.library_dirs.push(clean.to_string());
            }
            st.library_dir = Some(clean.to_string());
            st.library_dir_enabled = true;
            store::save(&st)?;
        }
        self.restart_watcher_if_enabled();
        Ok(())
    }

    pub fn change_library_dir(&self, old_dir: &str, new_dir: &str) -> Result<(), String> {
        let old_clean = old_dir.trim();
        let new_clean = new_dir.trim();
        if new_clean.is_empty() || old_clean.eq_ignore_ascii_case(new_clean) {
            return Ok(());
        }
        if !Path::new(new_clean).is_dir() {
            return Err(format!("目录不存在：{new_clean}"));
        }
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            if st
                .library_dirs
                .iter()
                .any(|d| d.eq_ignore_ascii_case(new_clean))
            {
                st.library_dir = Some(new_clean.to_string());
                st.library_dir_enabled = true;
            } else {
                for item in &mut st.library_dirs {
                    if item.eq_ignore_ascii_case(old_clean) {
                        *item = new_clean.to_string();
                    }
                }
                if st
                    .library_dir
                    .as_deref()
                    .is_some_and(|cur| cur.eq_ignore_ascii_case(old_clean))
                {
                    st.library_dir = Some(new_clean.to_string());
                }
            }
            store::save(&st)?;
        }
        self.restart_watcher_if_enabled();
        Ok(())
    }

    pub fn remove_library_dir(&self, dir: &str) -> Result<(), String> {
        let clean = dir.trim();
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            st.library_dirs.retain(|d| !d.eq_ignore_ascii_case(clean));
            if st
                .library_dir
                .as_deref()
                .is_some_and(|cur| cur.eq_ignore_ascii_case(clean))
            {
                st.library_dir = st.library_dirs.first().cloned();
                if st.library_dir.is_none() {
                    st.library_dir_enabled = false;
                }
            }
            store::save(&st)?;
        }
        self.restart_watcher_if_enabled();
        Ok(())
    }

    pub fn resync_library_labels(&self, dry_run: bool) -> Result<LabelResyncReportDto, String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let library = scanner::effective_managed_dir(st.active_library_dir());
        let mut rep = LabelResyncReportDto {
            dry_run,
            ..Default::default()
        };
        for dir in collect_family_dirs(&library) {
            let Some(name) = dir.file_name().and_then(|n| n.to_str()).map(String::from) else {
                continue;
            };
            let family = copyright::family_of_dir_name(&name).to_string();
            if family.is_empty() {
                continue;
            }
            rep.checked += 1;
            let found = copyright::inspect_dir(&dir);
            if found.class == copyright::CopyrightClass::Unknown {
                rep.no_evidence += 1;
                continue;
            }
            if copyright::suffix_class(&name) == Some(found.class) {
                rep.unchanged += 1;
                continue;
            }
            let Some(parent) = dir.parent() else {
                continue;
            };
            let target = parent.join(copyright::family_dir_name(&family, found.class));
            if target == dir {
                rep.unchanged += 1;
                continue;
            }
            let to_name = target
                .file_name()
                .and_then(|n| n.to_str())
                .unwrap_or("")
                .to_string();
            if dry_run {
                rep.changed += 1;
                if rep.samples.len() < 40 {
                    rep.samples.push(format!("{name}  →  {to_name}"));
                }
                continue;
            }
            match rename_family_dir_state(&mut st, &dir, &target) {
                Ok(()) => {
                    rep.changed += 1;
                    if rep.samples.len() < 40 {
                        rep.samples.push(format!("{name}  →  {to_name}"));
                    }
                }
                Err(e) => rep.errors.push(format!("{name}: {e}")),
            }
        }
        if !dry_run && rep.changed > 0 {
            installer::refresh_system_font_cache();
            store::save(&st)?;
        }
        drop(st);
        if !dry_run && rep.changed > 0 {
            let _ = self.scan_library_sync();
        }
        Ok(rep)
    }

    // ── Affinity, Preferences, Sound & API Allowlist ────────────────────────

    pub fn set_affinity_deactivate_on_quit(&self, on: bool) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        st.affinity_deactivate_on_quit = on;
        store::save(&st)
    }

    pub fn get_affinity_status(&self) -> AffinityStatusDto {
        let enabled = self
            .store
            .0
            .lock()
            .map(|s| s.affinity_enabled)
            .unwrap_or(false);
        if !enabled {
            return AffinityStatusDto {
                enabled: false,
                reachable: false,
                version: String::new(),
                doc_count: 0,
                error: String::new(),
            };
        }
        match affinity::last_link() {
            Some(conn) => AffinityStatusDto {
                enabled: true,
                reachable: conn.reachable,
                version: conn.version.unwrap_or_default(),
                doc_count: conn.doc_count as u32,
                error: conn.error.unwrap_or_default(),
            },
            None => AffinityStatusDto {
                enabled: true,
                reachable: false,
                version: String::new(),
                doc_count: 0,
                error: String::new(),
            },
        }
    }

    pub fn set_bool_pref(&self, key: &str, val: bool) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        ensure_prefs_object(&mut st).insert(key.to_string(), serde_json::json!(val));
        store::save(&st)
    }

    pub fn set_string_pref(&self, key: &str, val: &str) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        ensure_prefs_object(&mut st).insert(key.to_string(), serde_json::json!(val));
        store::save(&st)
    }

    pub fn get_string_pref(&self, key: &str, default: &str) -> String {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        st.prefs
            .get(key)
            .and_then(|v| v.as_str())
            .unwrap_or(default)
            .to_string()
    }

    pub fn play_ui_sound(&self, kind: &str) {
        let level = self.get_string_pref("soundPref", "subtle");
        if level != "off" {
            sound::play(kind, &level);
        }
    }

    pub fn get_api_dangerous_allow(&self) -> Vec<String> {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        st.prefs
            .get("apiDangerousAllow")
            .and_then(|v| v.as_array())
            .map(|arr| {
                arr.iter()
                    .filter_map(|x| x.as_str().map(str::to_string))
                    .collect()
            })
            .unwrap_or_default()
    }

    pub fn set_api_dangerous_allow(
        &self,
        client_id: &str,
        allowed: bool,
    ) -> Result<Vec<String>, String> {
        let clean = client_id.trim().to_ascii_lowercase();
        if clean.is_empty() {
            return Err("客户端标识不能为空".into());
        }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let mut cur: Vec<String> = st
            .prefs
            .get("apiDangerousAllow")
            .and_then(|v| v.as_array())
            .map(|arr| {
                arr.iter()
                    .filter_map(|x| x.as_str().map(|s| s.trim().to_ascii_lowercase()))
                    .filter(|s| !s.is_empty())
                    .collect()
            })
            .unwrap_or_default();
        if allowed {
            if !cur.iter().any(|x| x == &clean) {
                cur.push(clean);
            }
        } else {
            cur.retain(|x| x != &clean);
        }
        ensure_prefs_object(&mut st).insert("apiDangerousAllow".into(), serde_json::json!(cur));
        store::save(&st)?;
        Ok(cur)
    }

    /// Info/license text/PDF files inside the directories of a family's faces.
    pub(crate) fn collect_family_info_files(&self, family_name: &str) -> Vec<String> {
        let dirs: Vec<PathBuf> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut seen = HashSet::new();
            let mut out = Vec::new();
            if let Some(fam) = idx.families.iter().find(|f| f.name == family_name) {
                for &fi in &fam.face_indices {
                    let f = &idx.faces[fi];
                    if f.source == FontSource::System {
                        continue;
                    }
                    if let Some(parent) = Path::new(&f.path).parent() {
                        if seen.insert(parent.to_path_buf()) {
                            out.push(parent.to_path_buf());
                        }
                    }
                }
            }
            out
        };
        let mut files = Vec::new();
        for dir in dirs {
            let Ok(entries) = fs::read_dir(&dir) else {
                continue;
            };
            for e in entries.filter_map(|e| e.ok()) {
                let p = e.path();
                if p.is_file() && installer::is_info_file(&p) {
                    files.push(p.to_string_lossy().into_owned());
                }
            }
        }
        files.sort();
        files.dedup();
        files
    }
}

// ── Windows Autostart (HKCU\Software\Microsoft\Windows\CurrentVersion\Run) ──

#[cfg(windows)]
fn to_wide_null(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

#[cfg(windows)]
pub fn get_autostart() -> bool {
    use windows_sys::Win32::Foundation::ERROR_SUCCESS;
    use windows_sys::Win32::System::Registry::{
        RegCloseKey, RegOpenKeyExW, RegQueryValueExW, HKEY, HKEY_CURRENT_USER, KEY_READ,
    };
    let subkey = to_wide_null(r"Software\Microsoft\Windows\CurrentVersion\Run");
    let value_name = to_wide_null("FontManagerQt");
    let mut hkey: HKEY = std::ptr::null_mut();
    unsafe {
        if RegOpenKeyExW(HKEY_CURRENT_USER, subkey.as_ptr(), 0, KEY_READ, &mut hkey) != ERROR_SUCCESS
        {
            return false;
        }
        let mut kind: u32 = 0;
        let mut cb: u32 = 0;
        let ok = RegQueryValueExW(
            hkey,
            value_name.as_ptr(),
            std::ptr::null_mut(),
            &mut kind,
            std::ptr::null_mut(),
            &mut cb,
        ) == ERROR_SUCCESS;
        RegCloseKey(hkey);
        ok
    }
}

#[cfg(not(windows))]
pub fn get_autostart() -> bool {
    false
}

#[cfg(windows)]
pub fn set_autostart(enabled: bool) -> Result<(), String> {
    use windows_sys::Win32::Foundation::ERROR_SUCCESS;
    use windows_sys::Win32::System::Registry::{
        RegCloseKey, RegCreateKeyExW, RegDeleteValueW, RegSetValueExW, HKEY, HKEY_CURRENT_USER,
        KEY_WRITE, REG_OPTION_NON_VOLATILE, REG_SZ,
    };
    let subkey = to_wide_null(r"Software\Microsoft\Windows\CurrentVersion\Run");
    let value_name = to_wide_null("FontManagerQt");
    let mut hkey: HKEY = std::ptr::null_mut();
    unsafe {
        let rc = RegCreateKeyExW(
            HKEY_CURRENT_USER,
            subkey.as_ptr(),
            0,
            std::ptr::null_mut(),
            REG_OPTION_NON_VOLATILE,
            KEY_WRITE,
            std::ptr::null(),
            &mut hkey,
            std::ptr::null_mut(),
        );
        if rc != ERROR_SUCCESS {
            return Err(format!("无法访问开机自启注册表 (err={rc})"));
        }
        let res = if enabled {
            let exe = std::env::current_exe().map_err(|e| e.to_string())?;
            let val = format!("\"{}\"", exe.to_string_lossy());
            let wval = to_wide_null(&val);
            let set_rc = RegSetValueExW(
                hkey,
                value_name.as_ptr(),
                0,
                REG_SZ,
                wval.as_ptr() as *const u8,
                (wval.len() * 2) as u32,
            );
            if set_rc == ERROR_SUCCESS {
                Ok(())
            } else {
                Err(format!("写入开机自启失败 (err={set_rc})"))
            }
        } else {
            let _ = RegDeleteValueW(hkey, value_name.as_ptr());
            Ok(())
        };
        RegCloseKey(hkey);
        res
    }
}

#[cfg(not(windows))]
pub fn set_autostart(_enabled: bool) -> Result<(), String> {
    Err("当前平台暂不支持开机自启设置".into())
}

// ── Plugins Directory Inspection ────────────────────────────────────────────

pub fn plugins_dir_path() -> String {
    store::data_root()
        .join("plugins")
        .to_string_lossy()
        .into_owned()
}

pub fn list_installed_plugins() -> Vec<InstalledPluginDto> {
    let root = store::data_root().join("plugins");
    let Ok(entries) = fs::read_dir(&root) else {
        return Vec::new();
    };
    let mut out = Vec::new();
    for entry in entries.filter_map(|e| e.ok()) {
        let dir = entry.path();
        if !dir.is_dir() {
            continue;
        }
        let manifest_path = dir.join("plugin.json");
        let Ok(raw) = fs::read_to_string(&manifest_path) else {
            continue;
        };
        let Ok(v) = serde_json::from_str::<serde_json::Value>(&raw) else {
            continue;
        };
        let id = v
            .get("id")
            .and_then(|x| x.as_str())
            .unwrap_or_else(|| dir.file_name().and_then(|n| n.to_str()).unwrap_or("unknown"))
            .to_string();
        let name = v
            .get("name")
            .and_then(|x| x.as_str())
            .unwrap_or(&id)
            .to_string();
        let version = v
            .get("version")
            .and_then(|x| x.as_str())
            .unwrap_or("0.0.0")
            .to_string();
        let description = v
            .get("summary")
            .or_else(|| v.get("description"))
            .and_then(|x| x.as_str())
            .unwrap_or("")
            .to_string();
        out.push(InstalledPluginDto {
            id,
            name,
            version,
            description,
            dir: dir.to_string_lossy().into_owned(),
            enabled: false,
        });
    }
    out.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
    out
}
