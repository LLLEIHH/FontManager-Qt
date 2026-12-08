//! Single-source-of-truth FontManager runtime state exposed to Qt 6 via `cxx`.

use crate::ffi::{
    ApiStatusDto, ApplyReportDto, DuplicateFileDto, DuplicateGroupDto, FaceSummaryDto,
    FamilyDetailMetaDto, FamilyRowDto, FilterQueryDto, ImportReportDto, LibraryStatsDto,
    OnlineFamilyDto, RasterImageDto, RunningAppsDto, SettingsDto, SnapshotSummaryDto,
    SystemDedupeReportDto, TagCountDto, TrashEntryDto, UpdateInfoDto, VariationAxisDto,
};
use crate::http_api::{ApiStatus, LocalHttpApi};
use crate::i18n;
use crate::parity::{self, is_expiry_past, normalize_copyright_status, now_unix_ms};
use crate::raster::{rasterize_text, PreviewCache, RasterKey, DEFAULT_CACHE_LIMIT_BYTES};
use fontmanager_core::event::{EventSink, NullEventSink};
use fontmanager_core::font_types::{Classification, FontFace, FontFormat, FontSource};
use fontmanager_core::services::scan::{scan_library, ScanSink};
use fontmanager_core::services::snapshot::ApplyMode;
use fontmanager_core::store::{self, Store};
use fontmanager_core::{
    activation, adobe, folder_export, installer, net, online, scanner, services, update, watcher,
};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::{Arc, Mutex, RwLock};
#[cfg(not(windows))]
use sysinfo::{Pid, ProcessesToUpdate, System};

struct DirtyFlagSink(Arc<AtomicBool>);
impl EventSink for DirtyFlagSink {
    fn emit_json(&self, event: &str, _payload: serde_json::Value) {
        if event == "fonts:changed" {
            self.0.store(true, Ordering::Release);
        }
    }
}

struct NullScanSink;
impl ScanSink for NullScanSink {
    fn progress(&self, _done: usize, _total: usize) {}
    fn batch(&self, _faces: &[FontFace]) {}
}

#[derive(Clone)]
pub(crate) struct FamilyRecord {
    pub(crate) name: String,
    pub(crate) display_name: String,
    pub(crate) classification: String,
    pub(crate) format: String,
    pub(crate) formats: Vec<String>,
    pub(crate) copyright_class: String,
    pub(crate) source: String,
    pub(crate) face_indices: Vec<usize>,
    pub(crate) primary_face_idx: usize,
    pub(crate) is_variable: bool,
    pub(crate) toggleable: bool,
    pub(crate) broken_faces: u32,
    pub(crate) has_conflict: bool,
    pub(crate) total_size: u64,
    pub(crate) max_glyph_count: u32,
    pub(crate) scripts: Vec<String>,
    pub(crate) features: Vec<String>,
    pub(crate) latest_added_at: u64,
    pub(crate) search_blob: String,
}

pub(crate) struct IndexState {
    pub(crate) faces: Vec<FontFace>,
    pub(crate) face_by_id: HashMap<String, usize>,
    pub(crate) families: Vec<FamilyRecord>,
    pub(crate) filtered_family_indices: Vec<usize>,
    pub(crate) query: FilterQueryDto,
}

impl Default for IndexState {
    fn default() -> Self {
        Self {
            faces: Vec::new(),
            face_by_id: HashMap::new(),
            families: Vec::new(),
            filtered_family_indices: Vec::new(),
            query: FilterQueryDto {
                nav_mode: "all".into(),
                sort_by: "name".into(),
                ..Default::default()
            },
        }
    }
}

pub struct FontManagerCore {
    pub(crate) store: Store,
    pub(crate) index: RwLock<IndexState>,
    cache: Mutex<PreviewCache>,
    trash_count: AtomicU32,
    watcher_handle: watcher::WatchHandle,
    watcher_dirty: Arc<AtomicBool>,
    http_api: LocalHttpApi,
    pub(crate) session_families: RwLock<HashSet<String>>,
    pub(crate) last_imported_families: RwLock<HashSet<String>>,
    pub(crate) activated_at: RwLock<HashMap<String, u64>>,
    char_match_cache: Mutex<Option<(u32, HashSet<String>)>>,
    #[cfg(not(windows))]
    sys: Mutex<System>,
}

impl Drop for FontManagerCore {
    fn drop(&mut self) {
        let _ = self.revert_session_activations();
    }
}

impl FontManagerCore {
    pub fn new() -> Self {
        let initial_state = store::load();
        let watch_on = initial_state.watch_enabled;
        let store = Store(Arc::new(Mutex::new(initial_state)));
        let watcher_dirty = Arc::new(AtomicBool::new(false));
        let http_api = LocalHttpApi::new(store.clone(), Arc::clone(&watcher_dirty));
        let core = Self {
            store,
            index: RwLock::new(IndexState::default()),
            cache: Mutex::new(PreviewCache::new(DEFAULT_CACHE_LIMIT_BYTES)),
            trash_count: AtomicU32::new(0),
            watcher_handle: watcher::WatchHandle(Mutex::new(None)),
            watcher_dirty,
            http_api,
            session_families: RwLock::new(HashSet::new()),
            last_imported_families: RwLock::new(HashSet::new()),
            activated_at: RwLock::new(HashMap::new()),
            char_match_cache: Mutex::new(None),
            #[cfg(not(windows))]
            sys: Mutex::new(System::new()),
        };
        if watch_on {
            core.restart_watcher_if_enabled();
        }
        core
    }

    pub fn scan_library_sync(&self) -> Result<u32, String> {
        let sink = NullScanSink;
        let faces = scan_library(&self.store, &sink)?;
        services::fonts::publish(faces.clone());
        let count = faces.len() as u32;
        self.rebuild_index(faces);
        Ok(count)
    }

    fn rebuild_index(&self, faces: Vec<FontFace>) {
        let mut face_by_id = HashMap::with_capacity(faces.len());
        let mut by_family: BTreeMap<String, Vec<usize>> = BTreeMap::new();
        for (i, face) in faces.iter().enumerate() {
            face_by_id.insert(face.id.clone(), i);
            by_family.entry(face.family.clone()).or_default().push(i);
        }

        let mut families = Vec::with_capacity(by_family.len());
        for (name, mut idxs) in by_family {
            idxs.sort_by_key(|&i| (faces[i].weight, faces[i].italic, faces[i].style.clone()));
            let primary_face_idx = idxs
                .iter()
                .copied()
                .find(|&i| faces[i].weight == 400 && !faces[i].italic)
                .or_else(|| {
                    idxs.iter()
                        .copied()
                        .find(|&i| faces[i].style.eq_ignore_ascii_case("regular"))
                })
                .unwrap_or(idxs[0]);
            let primary = &faces[primary_face_idx];
            let display_name = preferred_display_name(primary);
            let is_variable = idxs.iter().any(|&i| faces[i].is_variable);
            let latest_added_at = idxs
                .iter()
                .filter_map(|&i| faces[i].added_at)
                .max()
                .unwrap_or(0);
            let mut search_blob = format!("{} {}", name.to_lowercase(), display_name.to_lowercase());
            for loc in &primary.localized_names {
                search_blob.push(' ');
                search_blob.push_str(&loc.name.to_lowercase());
            }
            if let Some(ps) = &primary.postscript_name {
                search_blob.push(' ');
                search_blob.push_str(&ps.to_lowercase());
            }

            let mut formats: Vec<String> = Vec::new();
            let mut scripts: Vec<String> = Vec::new();
            let mut features: Vec<String> = Vec::new();
            let mut seen_paths: HashSet<&str> = HashSet::new();
            let mut total_size: u64 = 0;
            let mut max_glyph_count: u32 = 0;
            let mut broken_faces: u32 = 0;
            let mut toggleable = false;
            let mut conflict_keys: HashMap<String, HashSet<String>> = HashMap::new();

            for &fi in &idxs {
                let f = &faces[fi];
                let fs_str = format_str(f.format).to_string();
                if !formats.contains(&fs_str) {
                    formats.push(fs_str);
                }
                for sc in &f.scripts {
                    let low = sc.to_ascii_lowercase();
                    if !scripts.contains(&low) {
                        scripts.push(low);
                    }
                }
                for ft in &f.features {
                    let low = ft.to_ascii_lowercase();
                    if !features.contains(&low) {
                        features.push(low);
                    }
                }
                if seen_paths.insert(f.path.as_str()) {
                    total_size = total_size.saturating_add(f.file_size);
                }
                max_glyph_count = max_glyph_count.max(f.glyph_count as u32);
                if f.incomplete.is_some() {
                    broken_faces += 1;
                }
                if f.deactivatable {
                    toggleable = true;
                }
                let ck = parity::face_portable_key(
                    f.postscript_name.as_deref(),
                    &f.family,
                    &f.style,
                    f.weight,
                );
                conflict_keys
                    .entry(ck)
                    .or_default()
                    .insert(activation::norm_path(&f.path));
            }
            let has_conflict = conflict_keys.values().any(|p| p.len() > 1);

            families.push(FamilyRecord {
                name,
                display_name,
                classification: classification_str(primary.classification).into(),
                format: format_str(primary.format).into(),
                formats,
                copyright_class: parity::effective_face_copyright(primary),
                source: source_str(primary.source).into(),
                face_indices: idxs,
                primary_face_idx,
                is_variable,
                toggleable,
                broken_faces,
                has_conflict,
                total_size,
                max_glyph_count,
                scripts,
                features,
                latest_added_at,
                search_blob,
            });
        }

        if let Ok(mut cc) = self.char_match_cache.lock() {
            *cc = None;
        }
        let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
        idx.faces = faces;
        idx.face_by_id = face_by_id;
        idx.families = families;
        drop(idx);

        self.recompute_filter();
    }

    pub fn set_filter(&self, query: &FilterQueryDto) -> u32 {
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            idx.query = FilterQueryDto {
                search: query.search.clone(),
                classification: query.classification.clone(),
                copyright_filter: query.copyright_filter.clone(),
                nav_mode: query.nav_mode.clone(),
                sort_by: query.sort_by.clone(),
                rating_min: query.rating_min,
                source_filter: query.source_filter.clone(),
                script_filter: query.script_filter.clone(),
                format_filter: query.format_filter.clone(),
                feature_filter: query.feature_filter.clone(),
                char_filter: query.char_filter.clone(),
                variable_only: query.variable_only,
                toggleable_only: query.toggleable_only,
                incomplete_only: query.incomplete_only,
            };
        }
        self.recompute_filter()
    }

    fn families_containing_codepoint(&self, cp: u32) -> HashSet<String> {
        if let Ok(guard) = self.char_match_cache.lock() {
            if let Some((cached_cp, ref set)) = *guard {
                if cached_cp == cp {
                    return set.clone();
                }
            }
        }
        let scan_list: Vec<(String, String, u32)> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.families
                .iter()
                .map(|fam| {
                    let f = &idx.faces[fam.primary_face_idx];
                    (
                        fam.name.clone(),
                        f.preview_path.clone().unwrap_or_else(|| f.path.clone()),
                        f.face_index,
                    )
                })
                .collect()
        };
        let mut matched = HashSet::new();
        if let Some(ch) = char::from_u32(cp) {
            for (fam_name, path, face_index) in scan_list {
                let Ok(bytes) = fs::read(&path) else {
                    continue;
                };
                let Ok(face) = ttf_parser::Face::parse(&bytes, face_index) else {
                    continue;
                };
                if face.glyph_index(ch).is_some() {
                    matched.insert(fam_name);
                }
            }
        }
        if let Ok(mut guard) = self.char_match_cache.lock() {
            *guard = Some((cp, matched.clone()));
        }
        matched
    }

    pub(crate) fn recompute_filter(&self) -> u32 {
        let (favorites, tags, collections, snapshots, ratings_map, cpy_overrides, notes_map) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let ratings: HashMap<String, u8> = st
                .prefs
                .get("ratings")
                .and_then(|v| v.as_object())
                .map(|obj| {
                    obj.iter()
                        .filter_map(|(k, v)| v.as_u64().map(|n| (k.clone(), n.min(5) as u8)))
                        .collect()
                })
                .unwrap_or_default();
            let cpy_ov: HashMap<String, String> = st
                .prefs
                .get("copyrightStatus")
                .and_then(|v| v.as_object())
                .map(|obj| {
                    obj.iter()
                        .filter_map(|(k, v)| v.as_str().map(|s| (k.clone(), s.to_string())))
                        .collect()
                })
                .unwrap_or_default();
            (
                st.favorites.clone(),
                st.tags.clone(),
                st.collections.clone(),
                st.snapshots.clone(),
                ratings,
                cpy_ov,
                st.notes.clone(),
            )
        };
        let session_set = self
            .session_families
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let last_imported_set = self
            .last_imported_families
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();
        let activated_at_map = self
            .activated_at
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .clone();

        let char_cp: Option<u32> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.query.char_filter.trim().chars().next().map(|c| c as u32)
        };
        let char_matches = char_cp.map(|cp| self.families_containing_codepoint(cp));

        let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
        let search = idx.query.search.trim().to_lowercase();
        let cls = idx.query.classification.trim().to_lowercase();
        let cpy = idx.query.copyright_filter.trim().to_lowercase();
        let nav = idx.query.nav_mode.trim().to_string();
        let sort_by = idx.query.sort_by.trim().to_string();
        let rating_min = idx.query.rating_min;
        let src_flt = idx.query.source_filter.trim().to_lowercase();
        let script_flt = idx.query.script_filter.trim().to_lowercase();
        let format_flt = idx.query.format_filter.trim().to_lowercase();
        let feature_flt = idx.query.feature_filter.trim().to_lowercase();
        let variable_only = idx.query.variable_only;
        let toggleable_only = idx.query.toggleable_only;
        let incomplete_only = idx.query.incomplete_only;

        let snap_families: Option<HashSet<String>> = nav
            .strip_prefix("snapshot:")
            .and_then(|name| snapshots.iter().find(|s| s.name == name))
            .map(|s| s.entries.iter().map(|e| e.family.clone()).collect());

        let mut out: Vec<usize> = idx
            .families
            .iter()
            .enumerate()
            .filter(|(_, fam)| {
                if !cls.is_empty() && fam.classification != cls {
                    return false;
                }
                if rating_min > 0 && ratings_map.get(&fam.name).copied().unwrap_or(0) < rating_min {
                    return false;
                }
                if !src_flt.is_empty() && src_flt != "all" {
                    let match_src = match src_flt.as_str() {
                        "system" => fam.source == "system",
                        "user" => fam.source != "system",
                        other => fam.source == other,
                    };
                    if !match_src {
                        return false;
                    }
                }
                if !cpy.is_empty() {
                    let effective = cpy_overrides
                        .get(&fam.name)
                        .map(|s| normalize_copyright_status(s))
                        .filter(|s| *s != "auto")
                        .unwrap_or_else(|| {
                            let norm = normalize_copyright_status(&fam.copyright_class);
                            if norm == "auto" { "unknown" } else { norm }
                        });
                    let cpy_ok = match cpy.as_str() {
                        "free" => effective == "free_commercial" || effective == "free_personal",
                        other => effective == other,
                    };
                    if !cpy_ok {
                        return false;
                    }
                }
                if !script_flt.is_empty() {
                    let ok = fam.scripts.iter().any(|sc| {
                        sc == &script_flt
                            || (script_flt == "latin" && sc.starts_with("latn"))
                            || (script_flt == "han" && (sc == "han" || sc == "hani" || sc == "cjk"))
                            || (script_flt == "kana" && (sc == "kana" || sc == "hira" || sc == "jpan"))
                            || (script_flt == "korean" && (sc == "korean" || sc == "hang" || sc == "kore"))
                            || (script_flt == "cyrillic" && sc.starts_with("cyrl"))
                            || (script_flt == "greek" && sc.starts_with("grek"))
                            || (script_flt == "arabic" && sc.starts_with("arab"))
                    });
                    if !ok {
                        return false;
                    }
                }
                if !format_flt.is_empty() && !fam.formats.iter().any(|f| f == &format_flt) {
                    return false;
                }
                if !feature_flt.is_empty() && !fam.features.iter().any(|f| f == &feature_flt) {
                    return false;
                }
                if variable_only && !fam.is_variable {
                    return false;
                }
                if toggleable_only && !fam.toggleable {
                    return false;
                }
                if incomplete_only && fam.broken_faces == 0 {
                    return false;
                }
                if let Some(ref set) = char_matches {
                    if !set.contains(&fam.name) {
                        return false;
                    }
                }
                let any_active = fam.face_indices.iter().any(|&fi| idx.faces[fi].active);
                let all_active = !fam.face_indices.is_empty()
                    && fam.face_indices.iter().all(|&fi| idx.faces[fi].active);
                let nav_ok = match nav.as_str() {
                    "" | "all" => true,
                    "active" => any_active && !session_set.contains(&fam.name),
                    "session" => session_set.contains(&fam.name),
                    "deactivated" => !all_active,
                    "favorites" => favorites.contains(&fam.name),
                    "lastImported" => last_imported_set.contains(&fam.name),
                    "system" => fam.source == "system",
                    "variable" => fam.is_variable,
                    other => {
                        if let Some(tag) = other.strip_prefix("tag:") {
                            tags.get(&fam.name)
                                .is_some_and(|list| list.iter().any(|t| t == tag))
                        } else if let Some(col) = other.strip_prefix("collection:") {
                            collections
                                .get(col)
                                .is_some_and(|list| list.iter().any(|f| f == &fam.name))
                        } else if other.starts_with("snapshot:") {
                            snap_families
                                .as_ref()
                                .is_some_and(|set| set.contains(&fam.name))
                        } else {
                            true
                        }
                    }
                };
                if !nav_ok {
                    return false;
                }
                if !search.is_empty() {
                    let in_name = fam.search_blob.contains(&search);
                    let in_tag = tags
                        .get(&fam.name)
                        .is_some_and(|list| list.iter().any(|t| t.to_lowercase().contains(&search)));
                    let in_note = notes_map
                        .get(&fam.name)
                        .is_some_and(|n| n.to_lowercase().contains(&search));
                    if !in_name && !in_tag && !in_note {
                        return false;
                    }
                }
                true
            })
            .map(|(i, _)| i)
            .collect();

        match sort_by.as_str() {
            "styles" => out.sort_by(|&a, &b| {
                idx.families[b]
                    .face_indices
                    .len()
                    .cmp(&idx.families[a].face_indices.len())
                    .then_with(|| idx.families[a].display_name.cmp(&idx.families[b].display_name))
            }),
            "size" => out.sort_by(|&a, &b| {
                idx.families[b]
                    .total_size
                    .cmp(&idx.families[a].total_size)
                    .then_with(|| idx.families[a].display_name.cmp(&idx.families[b].display_name))
            }),
            "glyphs" => out.sort_by(|&a, &b| {
                idx.families[b]
                    .max_glyph_count
                    .cmp(&idx.families[a].max_glyph_count)
                    .then_with(|| idx.families[a].display_name.cmp(&idx.families[b].display_name))
            }),
            "recent" | "added" => out.sort_by(|&a, &b| {
                idx.families[b]
                    .latest_added_at
                    .cmp(&idx.families[a].latest_added_at)
                    .then_with(|| idx.families[a].display_name.cmp(&idx.families[b].display_name))
            }),
            "activated" => out.sort_by(|&a, &b| {
                let ta = activated_at_map
                    .get(&idx.families[a].name)
                    .copied()
                    .unwrap_or(0);
                let tb = activated_at_map
                    .get(&idx.families[b].name)
                    .copied()
                    .unwrap_or(0);
                tb.cmp(&ta)
                    .then_with(|| idx.families[a].display_name.cmp(&idx.families[b].display_name))
            }),
            _ => out.sort_by(|&a, &b| {
                idx.families[a]
                    .display_name
                    .to_lowercase()
                    .cmp(&idx.families[b].display_name.to_lowercase())
            }),
        }

        let len = out.len() as u32;
        idx.filtered_family_indices = out;
        len
    }

    pub fn filtered_family_count(&self) -> u32 {
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        idx.filtered_family_indices.len() as u32
    }

    pub fn get_family_row(&self, index: u32) -> FamilyRowDto {
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        let Some(&fam_idx) = idx.filtered_family_indices.get(index as usize) else {
            return FamilyRowDto::default();
        };
        let fam = &idx.families[fam_idx];
        let primary = &idx.faces[fam.primary_face_idx];
        let active_count = fam
            .face_indices
            .iter()
            .filter(|&&fi| idx.faces[fi].active)
            .count() as u32;
        let face_count = fam.face_indices.len() as u32;

        let (favorite, rating, tags, cpy_override, cpy_expiry) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let r = st
                .prefs
                .get("ratings")
                .and_then(|v| v.get(&fam.name))
                .and_then(|v| v.as_u64())
                .map(|v| v.min(5) as u8)
                .unwrap_or(0);
            let ov = st
                .prefs
                .get("copyrightStatus")
                .and_then(|v| v.get(&fam.name))
                .and_then(|v| v.as_str())
                .map(normalize_copyright_status)
                .filter(|s| *s != "auto")
                .map(str::to_string);
            let exp = st
                .prefs
                .get("copyrightExpiry")
                .and_then(|v| v.get(&fam.name))
                .and_then(|v| v.as_str())
                .unwrap_or("")
                .to_string();
            (
                st.favorites.contains(&fam.name),
                r,
                st.tags.get(&fam.name).cloned().unwrap_or_default(),
                ov,
                exp,
            )
        };
        let session_active = self
            .session_families
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .contains(&fam.name);
        let eff_copyright = cpy_override.unwrap_or_else(|| fam.copyright_class.clone());
        let copyright_expired = eff_copyright == "timelimited" && is_expiry_past(&cpy_expiry);

        FamilyRowDto {
            name: fam.name.clone(),
            display_name: fam.display_name.clone(),
            classification: fam.classification.clone(),
            format: fam.format.clone(),
            copyright_class: eff_copyright,
            source: fam.source.clone(),
            face_count,
            active_count,
            all_active: face_count > 0 && active_count == face_count,
            any_active: active_count > 0,
            favorite,
            rating,
            is_variable: fam.is_variable,
            primary_face_id: primary.id.clone(),
            primary_path: primary.path.clone(),
            primary_face_index: primary.face_index,
            tags,
            session_active,
            has_conflict: fam.has_conflict,
            broken_faces: fam.broken_faces,
            total_size: fam.total_size,
            glyph_count: fam.max_glyph_count,
            copyright_expired,
        }
    }

    pub fn get_family_faces(&self, family_name: &str) -> Vec<FaceSummaryDto> {
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        let Some(fam) = idx.families.iter().find(|f| f.name == family_name) else {
            return Vec::new();
        };
        fam.face_indices
            .iter()
            .map(|&fi| {
                let f = &idx.faces[fi];
                FaceSummaryDto {
                    id: f.id.clone(),
                    path: f.path.clone(),
                    preview_path: f.preview_path.clone().unwrap_or_default(),
                    face_index: f.face_index,
                    family: f.family.clone(),
                    style: f.style.clone(),
                    postscript_name: f.postscript_name.clone().unwrap_or_default(),
                    format: format_str(f.format).into(),
                    weight: f.weight,
                    italic: f.italic,
                    is_variable: f.is_variable,
                    active: f.active,
                    deactivatable: f.deactivatable,
                    source: source_str(f.source).into(),
                    glyph_count: f.glyph_count,
                    file_size: f.file_size,
                    axes: f
                        .axes
                        .iter()
                        .map(|a| VariationAxisDto {
                            tag: a.tag.clone(),
                            min: a.min,
                            default_val: a.default,
                            max: a.max,
                        })
                        .collect(),
                    scripts: f.scripts.clone(),
                    features: f.features.clone(),
                }
            })
            .collect()
    }

    pub fn get_family_detail_meta(&self, family_name: &str) -> FamilyDetailMetaDto {
        let (primary, total_size, conflict_paths) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            if let Some(fam) = idx.families.iter().find(|f| f.name == family_name) {
                let mut by_key: HashMap<String, Vec<String>> = HashMap::new();
                for &fi in &fam.face_indices {
                    let f = &idx.faces[fi];
                    let ck = parity::face_portable_key(
                        f.postscript_name.as_deref(),
                        &f.family,
                        &f.style,
                        f.weight,
                    );
                    let list = by_key.entry(ck).or_default();
                    if !list.iter().any(|p| activation::norm_path(p) == activation::norm_path(&f.path)) {
                        list.push(f.path.clone());
                    }
                }
                let mut conflicts: Vec<String> = by_key
                    .into_values()
                    .filter(|v| v.len() > 1)
                    .flatten()
                    .collect();
                conflicts.sort();
                conflicts.dedup();
                (
                    Some(idx.faces[fam.primary_face_idx].clone()),
                    fam.total_size,
                    conflicts,
                )
            } else {
                (None, 0, Vec::new())
            }
        };

        let (han_count, charset_total) = primary
            .as_ref()
            .and_then(|f| {
                let p = f.preview_path.as_deref().unwrap_or(&f.path);
                let data = fs::read(p).ok()?;
                let face = ttf_parser::Face::parse(&data, f.face_index).ok()?;
                let mut total_cps = 0u32;
                let mut han_cps = 0u32;
                if let Some(cmap) = face.tables().cmap {
                    let mut uniq: HashSet<u32> = HashSet::new();
                    for sub in cmap.subtables {
                        if sub.is_unicode() {
                            sub.codepoints(|cp| {
                                if cp > 0x20 && cp != 0x7f && uniq.insert(cp) {
                                    if (0x4E00..=0x9FFF).contains(&cp)
                                        || (0x3400..=0x4DBF).contains(&cp)
                                        || (0x20000..=0x2A6DF).contains(&cp)
                                    {
                                        han_cps += 1;
                                    }
                                }
                            });
                        }
                    }
                    total_cps = uniq.len() as u32;
                }
                Some((han_cps, total_cps))
            })
            .unwrap_or((0, 0));

        let info_files = self.collect_family_info_files(family_name);
        let session_active = self
            .session_families
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .contains(family_name);

        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let rating = st
            .prefs
            .get("ratings")
            .and_then(|v| v.get(family_name))
            .and_then(|v| v.as_u64())
            .map(|v| v.min(5) as u8)
            .unwrap_or(0);
        let favorite = st.favorites.contains(family_name);
        let note = st.notes.get(family_name).cloned().unwrap_or_default();
        let tags = st.tags.get(family_name).cloned().unwrap_or_default();
        let mut collections: Vec<String> = st
            .collections
            .iter()
            .filter_map(|(k, v)| {
                if v.iter().any(|f| f == family_name) {
                    Some(k.clone())
                } else {
                    None
                }
            })
            .collect();
        collections.sort();
        let snapshots: Vec<String> = st
            .snapshots
            .iter()
            .filter(|sn| sn.entries.iter().any(|e| e.family == family_name))
            .map(|sn| sn.name.clone())
            .collect();

        let copyright_override = st
            .prefs
            .get("copyrightStatus")
            .and_then(|v| v.get(family_name))
            .and_then(|v| v.as_str())
            .map(|s| normalize_copyright_status(s).to_string())
            .unwrap_or_else(|| "auto".into());
        let copyright_expiry = st
            .prefs
            .get("copyrightExpiry")
            .and_then(|v| v.get(family_name))
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
        let auto_copyright_class = primary
            .as_ref()
            .map(parity::effective_face_copyright)
            .unwrap_or_else(|| "unknown".into());
        let eff_copyright_class = if copyright_override != "auto" {
            copyright_override.clone()
        } else {
            auto_copyright_class.clone()
        };
        let copyright_expired =
            eff_copyright_class == "timelimited" && is_expiry_past(&copyright_expiry);

        FamilyDetailMetaDto {
            family: family_name.to_string(),
            rating,
            favorite,
            note,
            copyright: primary
                .as_ref()
                .and_then(|f| f.copyright.clone())
                .unwrap_or_default(),
            copyright_class: eff_copyright_class,
            auto_copyright_class,
            copyright_override,
            copyright_expiry,
            copyright_expired,
            license: primary
                .as_ref()
                .and_then(|f| f.license.clone())
                .unwrap_or_default(),
            license_url: primary
                .as_ref()
                .and_then(|f| f.license_url.clone())
                .unwrap_or_default(),
            license_note: primary
                .as_ref()
                .and_then(|f| f.license_note.clone())
                .unwrap_or_default(),
            foundry: primary
                .as_ref()
                .and_then(|f| f.foundry.clone())
                .unwrap_or_default(),
            tags,
            collections,
            snapshots,
            info_files,
            conflict_paths,
            han_count,
            charset_total,
            session_active,
            total_size,
        }
    }

    pub fn set_family_active(&self, family_name: &str, active: bool) -> Result<bool, String> {
        let count = self.set_families_active_bulk(&[family_name.to_string()], active)?;
        Ok(count > 0)
    }

    pub fn set_families_active_bulk(
        &self,
        families: &[String],
        active: bool,
    ) -> Result<u32, String> {
        let fam_set: HashSet<&str> = families.iter().map(|s| s.as_str()).collect();
        if fam_set.is_empty() {
            return Ok(0);
        }
        let mut seen = HashSet::new();
        let paths: Vec<String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut out = Vec::new();
            for fam in &idx.families {
                if !fam_set.contains(fam.name.as_str()) {
                    continue;
                }
                for &fi in &fam.face_indices {
                    let f = &idx.faces[fi];
                    if (f.deactivatable || active) && seen.insert(f.path.clone()) {
                        out.push(f.path.clone());
                    }
                }
            }
            out
        };
        if paths.is_empty() {
            return Ok(0);
        }

        let failed = {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            let failed = activation::sync_batch(&mut st, &paths, active, true);
            store::save(&st)?;
            failed
        };

        let failed_set: HashSet<&str> = failed.iter().map(|s| s.as_str()).collect();
        let path_set: HashSet<&str> = paths.iter().map(|s| s.as_str()).collect();
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            for f in &mut idx.faces {
                if path_set.contains(f.path.as_str()) && !failed_set.contains(f.path.as_str()) {
                    f.active = active;
                }
            }
            services::fonts::publish(idx.faces.clone());
        }
        let succeeded = paths.len().saturating_sub(failed.len()) as u32;
        if active {
            let now = now_unix_ms();
            if let Ok(mut act) = self.activated_at.write() {
                for fam in families {
                    act.insert(fam.clone(), now);
                }
            }
            if let Ok(mut sess) = self.session_families.write() {
                for fam in families {
                    sess.remove(fam);
                }
            }
        } else if let Ok(mut sess) = self.session_families.write() {
            for fam in families {
                sess.remove(fam);
            }
        }
        activation::batch_error(&failed, paths.len())?;
        Ok(succeeded)
    }

    pub fn set_face_active(&self, face_id: &str, active: bool) -> Result<bool, String> {
        let path = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let Some(&fi) = idx.face_by_id.get(face_id) else {
                return Ok(false);
            };
            let f = &idx.faces[fi];
            if !f.deactivatable && !active {
                return Ok(false);
            }
            f.path.clone()
        };

        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            activation::sync(&mut st, &path, active, true)?;
            store::save(&st)?;
        }
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            for f in &mut idx.faces {
                if f.path == path {
                    f.active = active;
                }
            }
            services::fonts::publish(idx.faces.clone());
        }
        Ok(true)
    }

    pub fn set_favorite(&self, family_name: &str, favorite: bool) -> Result<bool, String> {
        services::curation::set_favorite(&self.store, family_name, favorite)?;
        Ok(favorite)
    }

    pub fn set_rating(&self, family_name: &str, stars: u8) -> Result<u8, String> {
        services::curation::set_rating(&self.store, family_name, stars)
    }

    pub fn set_family_tags(&self, family_name: &str, tags: &[String]) -> Result<(), String> {
        services::curation::set_tags(&self.store, family_name, tags)
    }

    pub fn add_tag_to_families(&self, families: &[String], tag: &str) -> Result<u32, String> {
        let clean = tag.trim().to_lowercase();
        if clean.is_empty() {
            return Err("标签名不能为空".into());
        }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let mut changed = 0u32;
        for fam in families {
            let fam = fam.trim();
            if fam.is_empty() {
                continue;
            }
            let entry = st.tags.entry(fam.to_string()).or_default();
            if !entry.iter().any(|t| t == &clean) {
                entry.push(clean.clone());
                changed += 1;
            }
        }
        store::save(&st)?;
        Ok(changed)
    }

    pub fn set_family_note(&self, family_name: &str, note: &str) -> Result<(), String> {
        services::curation::set_note(&self.store, family_name, note)
    }

    pub fn list_tags(&self) -> Vec<TagCountDto> {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let mut counts: BTreeMap<String, u32> = BTreeMap::new();
        for list in st.tags.values() {
            for t in list {
                *counts.entry(t.clone()).or_insert(0) += 1;
            }
        }
        counts
            .into_iter()
            .map(|(name, count)| {
                let meta = st.tag_meta.get(&name);
                TagCountDto {
                    name,
                    count,
                    color: meta.and_then(|m| m.color.clone()).unwrap_or_default(),
                    group: meta.and_then(|m| m.group.clone()).unwrap_or_default(),
                }
            })
            .collect()
    }

    pub fn list_collections(&self) -> Vec<TagCountDto> {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let mut out: Vec<TagCountDto> = st
            .collections
            .iter()
            .map(|(name, list)| TagCountDto {
                name: name.clone(),
                count: list.len() as u32,
                color: String::new(),
                group: String::new(),
            })
            .collect();
        out.sort_by(|a, b| a.name.cmp(&b.name));
        out
    }

    pub fn create_collection(&self, name: &str, families: &[String]) -> Result<(), String> {
        let clean = name.trim();
        if clean.is_empty() {
            return Err("分组名不能为空".into());
        }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let list: Vec<String> = families
            .iter()
            .map(|f| f.trim().to_string())
            .filter(|f| !f.is_empty())
            .collect();
        st.collections.insert(clean.to_string(), list);
        store::save(&st)
    }

    pub fn add_families_to_collection(
        &self,
        name: &str,
        families: &[String],
    ) -> Result<u32, String> {
        let clean = name.trim();
        if clean.is_empty() {
            return Err("分组名不能为空".into());
        }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let entry = st.collections.entry(clean.to_string()).or_default();
        let mut added = 0u32;
        for f in families {
            let f = f.trim();
            if !f.is_empty() && !entry.iter().any(|x| x == f) {
                entry.push(f.to_string());
                added += 1;
            }
        }
        store::save(&st)?;
        Ok(added)
    }

    pub fn delete_collection(&self, name: &str) -> Result<(), String> {
        services::curation::delete_collection(&self.store, name)
    }

    pub fn apply_collection(&self, name: &str, merge: bool) -> Result<ApplyReportDto, String> {
        let mode = if merge {
            ApplyMode::Merge
        } else {
            ApplyMode::Switch
        };
        let report = services::snapshot::apply_collection(&self.store, name, mode)?;
        self.sync_active_flags_from_probe();
        Ok(ApplyReportDto {
            name: report.snapshot,
            activated: report.activated as u32,
            deactivated: report.deactivated as u32,
            missing: report.missing as u32,
        })
    }

    pub fn list_snapshots(&self) -> Vec<SnapshotSummaryDto> {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        st.snapshots
            .iter()
            .map(|s| SnapshotSummaryDto {
                name: s.name.clone(),
                created_at: s.created_at,
                entry_count: s.entries.len() as u32,
            })
            .collect()
    }

    pub fn create_snapshot(&self, name: &str) -> Result<u32, String> {
        let list = services::snapshot::create(&self.store, name, None)?;
        Ok(list.len() as u32)
    }

    pub fn delete_snapshot(&self, name: &str) -> Result<(), String> {
        services::snapshot::remove(&self.store, name)
    }

    pub fn apply_snapshot(&self, name: &str, merge: bool) -> Result<ApplyReportDto, String> {
        let mode = if merge {
            ApplyMode::Merge
        } else {
            ApplyMode::Switch
        };
        let report = services::snapshot::apply_with(&self.store, name, mode)?;
        self.sync_active_flags_from_probe();
        Ok(ApplyReportDto {
            name: report.snapshot,
            activated: report.activated as u32,
            deactivated: report.deactivated as u32,
            missing: report.missing as u32,
        })
    }

    pub(crate) fn sync_active_flags_from_probe(&self) {
        let probe = activation::probe();
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
        for f in &mut idx.faces {
            f.active = activation::is_active(&probe, &st, f);
        }
        services::fonts::publish(idx.faces.clone());
    }

    pub fn list_trash(&self) -> Vec<TrashEntryDto> {
        let entries: Vec<TrashEntryDto> = installer::list_trash()
            .into_iter()
            .map(|e| TrashEntryDto {
                id: e.id,
                original_path: e.original_path,
                trashed_path: e.trashed_path,
                family: e.family,
                trashed_at: e.trashed_at,
            })
            .collect();
        self.trash_count
            .store(entries.len() as u32, Ordering::Relaxed);
        entries
    }

    pub fn trash_families(&self, families: &[String]) -> Result<u32, String> {
        let fam_set: HashSet<&str> = families.iter().map(|s| s.as_str()).collect();
        if fam_set.is_empty() {
            return Ok(0);
        }
        let targets: Vec<(String, String)> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut seen = HashSet::new();
            let mut out = Vec::new();
            for fam in &idx.families {
                if !fam_set.contains(fam.name.as_str()) {
                    continue;
                }
                for &fi in &fam.face_indices {
                    let f = &idx.faces[fi];
                    if f.source != FontSource::System && seen.insert(f.path.clone()) {
                        out.push((f.path.clone(), f.family.clone()));
                    }
                }
            }
            out
        };
        if targets.is_empty() {
            return Ok(0);
        }

        let mut moved_paths = HashSet::new();
        let mut first_err: Option<String> = None;
        for (path, family) in &targets {
            {
                let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
                let _ = activation::sync(&mut st, path, false, true);
                let is_linked = st.linked.remove(path);
                let res = if is_linked {
                    installer::unlink_quiet(path, family)
                } else {
                    installer::uninstall_quiet(path, family)
                };
                match res {
                    Ok(_) => {
                        moved_paths.insert(path.clone());
                    }
                    Err(e) => {
                        if first_err.is_none() {
                            first_err = Some(e);
                        }
                    }
                }
                let _ = store::save(&st);
            }
        }
        if !moved_paths.is_empty() {
            installer::refresh_system_font_cache();
            let remaining: Vec<FontFace> = {
                let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
                idx.faces
                    .iter()
                    .filter(|f| !moved_paths.contains(&f.path))
                    .cloned()
                    .collect()
            };
            services::fonts::publish(remaining.clone());
            self.rebuild_index(remaining);
        }
        if moved_paths.is_empty() {
            if let Some(e) = first_err {
                return Err(e);
            }
        }
        Ok(moved_paths.len() as u32)
    }

    pub fn restore_trash_entry(&self, entry_id: &str) -> Result<bool, String> {
        match installer::restore(entry_id)? {
            installer::RestoreOutcome::Moved => Ok(true),
            installer::RestoreOutcome::Relinked(path) => {
                let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
                st.linked.insert(path);
                store::save(&st)?;
                Ok(true)
            }
        }
    }

    pub fn delete_trash_entry(&self, entry_id: &str) -> Result<(), String> {
        installer::delete_trash_entry(entry_id)
    }

    pub fn empty_trash(&self) -> Result<(), String> {
        installer::empty_trash()
    }

    pub fn import_font_paths(
        &self,
        paths: &[String],
        mode: &str,
    ) -> Result<ImportReportDto, String> {
        if paths.is_empty() {
            return Ok(ImportReportDto::default());
        }
        let install_mode = installer::InstallMode::parse(mode)?;
        let library_dir = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            st.active_library_dir().map(|s| s.to_owned())
        };
        let library = scanner::effective_managed_dir(library_dir.as_deref());
        let known: HashSet<String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.faces.iter().map(installer::dup_key).collect()
        };

        let sink = NullEventSink;
        let result = installer::install(&sink, paths.to_vec(), &known, install_mode, &library);
        let now = services::now_secs();
        if let Ok(mut st) = self.store.0.lock() {
            if install_mode == installer::InstallMode::Link {
                for face in &result.installed {
                    if !std::path::Path::new(&face.path).starts_with(&library) {
                        st.linked.insert(face.path.clone());
                    }
                }
            }
            let auto = st.auto_activate_imports && result.installed.len() < 64;
            for face in &result.installed {
                let _ = activation::sync(&mut st, &face.path, auto, true);
                st.added.insert(face.path.clone(), now);
            }
            let _ = store::save(&st);
        }

        if !result.installed.is_empty() {
            if let Ok(mut li) = self.last_imported_families.write() {
                li.clear();
                for face in &result.installed {
                    li.insert(face.family.clone());
                }
            }
        }
        let installed_count = result.installed.len() as u32;
        let duplicate_count = result.duplicates.len() as u32;
        let error_count = result.errors.len() as u32;
        let summary = format!(
            "导入完成：新增 {}，跳过重复 {}，失败 {}",
            installed_count, duplicate_count, error_count
        );
        Ok(ImportReportDto {
            installed_count,
            duplicate_count,
            error_count,
            summary,
        })
    }

    pub fn library_stats(&self) -> LibraryStatsDto {
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        let session_set = self
            .session_families
            .read()
            .unwrap_or_else(|e| e.into_inner());
        let last_imported_families = self
            .last_imported_families
            .read()
            .unwrap_or_else(|e| e.into_inner())
            .len() as u32;
        let mut active_families = 0u32;
        let mut session_families = 0u32;
        let mut deactivated_families = 0u32;
        let mut system_families = 0u32;
        let mut variable_families = 0u32;
        for fam in &idx.families {
            let any_act = fam.face_indices.iter().any(|&fi| idx.faces[fi].active);
            let all_act = !fam.face_indices.is_empty()
                && fam.face_indices.iter().all(|&fi| idx.faces[fi].active);
            if session_set.contains(&fam.name) {
                session_families += 1;
            } else if any_act {
                active_families += 1;
            }
            if !all_act {
                deactivated_families += 1;
            }
            if fam.source == "system" {
                system_families += 1;
            }
            if fam.is_variable {
                variable_families += 1;
            }
        }
        let (favorite_families, snapshot_count) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            (st.favorites.len() as u32, st.snapshots.len() as u32)
        };
        let trash_count = self.trash_count.load(Ordering::Relaxed);
        let (cache_bytes, cache_limit_bytes) = {
            let c = self.cache.lock().unwrap_or_else(|e| e.into_inner());
            (c.bytes() as u64, c.limit_bytes() as u64)
        };
        let process_rss_bytes = self.current_rss_bytes();

        LibraryStatsDto {
            total_families: idx.families.len() as u32,
            filtered_families: idx.filtered_family_indices.len() as u32,
            total_faces: idx.faces.len() as u32,
            active_families,
            session_families,
            deactivated_families,
            system_families,
            last_imported_families,
            variable_families,
            favorite_families,
            trash_count,
            snapshot_count,
            cache_bytes,
            cache_limit_bytes,
            process_rss_bytes,
        }
    }

    #[cfg(windows)]
    fn current_rss_bytes(&self) -> u64 {
        #[repr(C)]
        struct ProcessMemoryCounters {
            cb: u32,
            page_fault_count: u32,
            peak_working_set_size: usize,
            working_set_size: usize,
            quota_peak_paged_pool_usage: usize,
            quota_paged_pool_usage: usize,
            quota_peak_non_paged_pool_usage: usize,
            quota_non_paged_pool_usage: usize,
            pagefile_usage: usize,
            peak_pagefile_usage: usize,
        }
        extern "system" {
            fn GetCurrentProcess() -> *mut core::ffi::c_void;
            fn K32GetProcessMemoryInfo(
                process: *mut core::ffi::c_void,
                ppsmem_counters: *mut ProcessMemoryCounters,
                cb: u32,
            ) -> i32;
        }
        let mut pmc = ProcessMemoryCounters {
            cb: std::mem::size_of::<ProcessMemoryCounters>() as u32,
            page_fault_count: 0,
            peak_working_set_size: 0,
            working_set_size: 0,
            quota_peak_paged_pool_usage: 0,
            quota_paged_pool_usage: 0,
            quota_peak_non_paged_pool_usage: 0,
            quota_non_paged_pool_usage: 0,
            pagefile_usage: 0,
            peak_pagefile_usage: 0,
        };
        let ok = unsafe { K32GetProcessMemoryInfo(GetCurrentProcess(), &mut pmc, pmc.cb) };
        if ok != 0 {
            pmc.working_set_size as u64
        } else {
            0
        }
    }

    #[cfg(not(windows))]
    fn current_rss_bytes(&self) -> u64 {
        let pid = Pid::from_u32(std::process::id());
        let mut sys = self.sys.lock().unwrap_or_else(|e| e.into_inner());
        sys.refresh_processes(ProcessesToUpdate::Some(&[pid]), true);
        sys.process(pid).map(|p| p.memory()).unwrap_or(0)
    }

    #[allow(clippy::too_many_arguments)]
    fn build_raster_key(
        face_id: &str,
        text: &str,
        size_px: f32,
        dpr: f32,
        max_width_px: u32,
        color_rgba: u32,
        variation_spec: &str,
        features_spec: &str,
    ) -> RasterKey {
        RasterKey {
            face_id: face_id.to_string(),
            text: text.to_string(),
            size_tenth_px: (size_px.clamp(8.0, 144.0) * 10.0).round() as u32,
            dpr_hundredths: (dpr.clamp(1.0, 4.0) * 100.0).round() as u32,
            max_width_px: max_width_px.clamp(24, 4096),
            color_rgba,
            variation_spec: variation_spec.to_string(),
            features_spec: features_spec.to_string(),
        }
    }

    #[allow(clippy::too_many_arguments)]
    pub fn try_cached_preview_rgba(
        &self,
        face_id: &str,
        text: &str,
        size_px: f32,
        dpr: f32,
        max_width_px: u32,
        color_rgba: u32,
        variation_spec: &str,
        features_spec: &str,
    ) -> RasterImageDto {
        let key = Self::build_raster_key(
            face_id,
            text,
            size_px,
            dpr,
            max_width_px,
            color_rgba,
            variation_spec,
            features_spec,
        );
        if let Some(hit) = self
            .cache
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(&key)
        {
            return RasterImageDto {
                width: hit.width,
                height: hit.height,
                baseline_y: hit.baseline_y,
                rgba: hit.rgba.clone(),
                ok: true,
            };
        }
        RasterImageDto::default()
    }

    #[allow(clippy::too_many_arguments)]
    pub fn render_preview_rgba(
        &self,
        face_id: &str,
        text: &str,
        size_px: f32,
        dpr: f32,
        max_width_px: u32,
        color_rgba: u32,
        variation_spec: &str,
        features_spec: &str,
    ) -> RasterImageDto {
        let key = Self::build_raster_key(
            face_id,
            text,
            size_px,
            dpr,
            max_width_px,
            color_rgba,
            variation_spec,
            features_spec,
        );

        if let Some(hit) = self
            .cache
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(&key)
        {
            return RasterImageDto {
                width: hit.width,
                height: hit.height,
                baseline_y: hit.baseline_y,
                rgba: hit.rgba.clone(),
                ok: true,
            };
        }

        let face_loc = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.face_by_id.get(face_id).map(|&fi| {
                let f = &idx.faces[fi];
                (
                    f.preview_path.clone().unwrap_or_else(|| f.path.clone()),
                    f.face_index,
                )
            })
        };
        let Some((path, face_index)) = face_loc else {
            return RasterImageDto::default();
        };

        let bytes = self
            .cache
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .load_font_bytes(&path);
        let Some(bytes) = bytes else {
            return RasterImageDto::default();
        };

        let Some(bitmap) = rasterize_text(
            &bytes,
            face_index,
            text,
            size_px,
            dpr,
            max_width_px,
            color_rgba,
            variation_spec,
            features_spec,
        ) else {
            return RasterImageDto::default();
        };

        let stored = self
            .cache
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .insert(key, bitmap);

        RasterImageDto {
            width: stored.width,
            height: stored.height,
            baseline_y: stored.baseline_y,
            rgba: stored.rgba.clone(),
            ok: true,
        }
    }

    pub fn set_raster_cache_limit_mb(&self, mb: u32) {
        let bytes = (mb.clamp(8, 512) as usize) * 1024 * 1024;
        self.cache
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .set_limit_bytes(bytes);
    }

    pub fn clear_raster_cache(&self) {
        self.cache.lock().unwrap_or_else(|e| e.into_inner()).clear();
    }

    pub fn get_charset_codepoints(&self, face_id: &str, max_count: u32) -> Vec<u32> {
        let face_loc = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.face_by_id.get(face_id).map(|&fi| {
                let f = &idx.faces[fi];
                (
                    f.preview_path.clone().unwrap_or_else(|| f.path.clone()),
                    f.face_index,
                )
            })
        };
        let Some((path, face_index)) = face_loc else {
            return Vec::new();
        };
        let Ok(data) = fs::read(&path) else {
            return Vec::new();
        };
        let Ok(face) = ttf_parser::Face::parse(&data, face_index) else {
            return Vec::new();
        };
        let mut cps = Vec::new();
        if let Some(cmap) = face.tables().cmap {
            for sub in cmap.subtables {
                if !sub.is_unicode() {
                    continue;
                }
                sub.codepoints(|cp| {
                    if cp > 0x20 && cp != 0x7f {
                        cps.push(cp);
                    }
                });
            }
        }
        cps.sort_unstable();
        cps.dedup();
        cps.truncate(max_count.clamp(1, 4096) as usize);
        cps
    }

    pub fn get_ui_scale_pref(&self) -> f64 {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        st.prefs
            .get("uiScale")
            .and_then(|v| v.as_f64())
            .unwrap_or(0.0)
    }

    pub fn set_ui_scale_pref(&self, scale: f64) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !st.prefs.is_object() {
            st.prefs = serde_json::Value::Object(serde_json::Map::new());
        }
        if let Some(map) = st.prefs.as_object_mut() {
            if scale <= 0.1 {
                map.insert("uiScale".into(), serde_json::Value::Null);
            } else {
                map.insert(
                    "uiScale".into(),
                    serde_json::json!(scale.clamp(0.5, 2.0)),
                );
            }
        }
        store::save(&st)
    }

    pub fn get_theme_pref(&self) -> String {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        st.prefs
            .get("themePref")
            .and_then(|v| v.as_str())
            .unwrap_or("dark")
            .to_string()
    }

    pub fn set_theme_pref(&self, theme: &str) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !st.prefs.is_object() {
            st.prefs = serde_json::Value::Object(serde_json::Map::new());
        }
        if let Some(map) = st.prefs.as_object_mut() {
            map.insert("themePref".into(), serde_json::json!(theme));
        }
        store::save(&st)
    }

    pub fn get_locale_pref(&self) -> String {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let raw = st
            .prefs
            .get("locale")
            .and_then(|v| v.as_str())
            .unwrap_or("zh-CN");
        i18n::normalize_locale(raw).to_string()
    }

    pub fn set_locale_pref(&self, locale: &str) -> Result<(), String> {
        let norm = i18n::normalize_locale(locale);
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !st.prefs.is_object() {
            st.prefs = serde_json::Value::Object(serde_json::Map::new());
        }
        if let Some(map) = st.prefs.as_object_mut() {
            map.insert("locale".into(), serde_json::json!(norm));
        }
        store::save(&st)
    }

    // ── Phase 3: Settings, Watcher, Export/Pack, Design Apps & Online Fonts ──

    pub fn get_settings(&self) -> SettingsDto {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let managed = scanner::effective_managed_dir(st.active_library_dir());
        let default_lib = scanner::managed_font_dir();
        let data_root = store::data_root();
        let import_mode = st
            .prefs
            .get("importMode")
            .and_then(|v| v.as_str())
            .filter(|m| matches!(*m, "copy" | "move" | "link"))
            .unwrap_or("copy")
            .to_string();
        let close_to_tray = st
            .prefs
            .get("closeToTray")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let start_minimized = st
            .prefs
            .get("startMinimized")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let restore_on_launch = st
            .prefs
            .get("restoreOnLaunch")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);
        let reduce_motion = st
            .prefs
            .get("motionPref")
            .and_then(|v| v.as_str())
            .is_some_and(|s| s == "reduced");
        let sound_level = st
            .prefs
            .get("soundPref")
            .and_then(|v| v.as_str())
            .unwrap_or("subtle")
            .to_string();
        let quickbar_hotkey = st
            .prefs
            .get("quickbarHotkeyLabel")
            .and_then(|v| v.as_str())
            .unwrap_or("Alt+`")
            .to_string();
        let quickbar_hotkey_opens = st
            .prefs
            .get("quickbarHotkeyOpens")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);
        let text_render_mode = st
            .prefs
            .get("textRenderMode")
            .and_then(|v| v.as_str())
            .unwrap_or("freetype")
            .to_string();
        let frame_glow = st
            .prefs
            .get("frameGlowMain")
            .and_then(|v| v.as_str())
            .unwrap_or("accent")
            .to_string();
        let frame_glow_quick = st
            .prefs
            .get("frameGlowQuick")
            .and_then(|v| v.as_str())
            .unwrap_or("accent")
            .to_string();
        let reduce_transparency = st
            .prefs
            .get("transparencyPref")
            .and_then(|v| v.as_str())
            .is_some_and(|s| s == "reduced");
        let auto_tag_enabled = st
            .prefs
            .get("autoTagEnabled")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);
        let update_check_auto = st
            .prefs
            .get("updateCheck")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);
        let export_fonts = st
            .prefs
            .get("exportFonts")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        let last_pack_at = st
            .prefs
            .get("lastExportPackAt")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
        let detail_panel_width = st
            .prefs
            .get("panelWidth")
            .and_then(|v| v.as_u64())
            .map(|w| (w as u32).clamp(280, 680))
            .unwrap_or(348);
        let sidebar_width = st
            .prefs
            .get("sidebarWidth")
            .and_then(|v| v.as_u64())
            .map(|w| (w as u32).clamp(176, 420))
            .unwrap_or(236);
        SettingsDto {
            library_dir: managed.to_string_lossy().into_owned(),
            default_library_dir: default_lib.to_string_lossy().into_owned(),
            library_dir_enabled: st.library_dir_enabled,
            library_dirs: st.library_dirs.clone(),
            data_root: data_root.to_string_lossy().into_owned(),
            extra_dirs: st.extra_dirs.clone(),
            auto_activate_imports: st.auto_activate_imports,
            watch_enabled: st.watch_enabled,
            online_fonts_enabled: st.online_fonts_enabled,
            affinity_enabled: st.affinity_enabled,
            affinity_deactivate_on_quit: st.affinity_deactivate_on_quit,
            close_to_tray,
            start_minimized,
            restore_on_launch,
            reduce_motion,
            sound_level,
            quickbar_hotkey,
            quickbar_hotkey_opens,
            text_render_mode,
            frame_glow,
            frame_glow_quick,
            reduce_transparency,
            auto_tag_enabled,
            update_check_auto,
            export_fonts,
            last_pack_at,
            detail_panel_width,
            sidebar_width,
            autostart: parity::get_autostart(),
            import_mode,
        }
    }

    pub fn add_extra_dir(&self, dir: &str) -> Result<bool, String> {
        let clean = dir.trim();
        if clean.is_empty() || !Path::new(clean).is_dir() {
            return Err(format!("目录不存在：{clean}"));
        }
        let added = {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            let exists = st
                .extra_dirs
                .iter()
                .any(|d| d.eq_ignore_ascii_case(clean));
            if exists {
                false
            } else {
                st.extra_dirs.push(clean.to_string());
                store::save(&st)?;
                true
            }
        };
        if added {
            self.restart_watcher_if_enabled();
        }
        Ok(added)
    }

    pub fn remove_extra_dir(&self, dir: &str) -> Result<bool, String> {
        let clean = dir.trim();
        let removed = {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            let before = st.extra_dirs.len();
            st.extra_dirs.retain(|d| !d.eq_ignore_ascii_case(clean));
            if st.extra_dirs.len() != before {
                store::save(&st)?;
                true
            } else {
                false
            }
        };
        if removed {
            self.restart_watcher_if_enabled();
        }
        Ok(removed)
    }

    pub fn set_auto_activate_imports(&self, on: bool) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        st.auto_activate_imports = on;
        store::save(&st)
    }

    pub fn set_watch_enabled(&self, on: bool) -> Result<(), String> {
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            st.watch_enabled = on;
            store::save(&st)?;
        }
        self.restart_watcher_if_enabled();
        Ok(())
    }

    pub fn set_online_fonts_enabled(&self, on: bool) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        st.online_fonts_enabled = on;
        store::save(&st)
    }

    pub fn set_affinity_enabled(&self, on: bool) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        st.affinity_enabled = on;
        store::save(&st)
    }

    pub fn set_close_to_tray(&self, on: bool) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !st.prefs.is_object() {
            st.prefs = serde_json::Value::Object(serde_json::Map::new());
        }
        if let Some(map) = st.prefs.as_object_mut() {
            map.insert("closeToTray".into(), serde_json::json!(on));
        }
        store::save(&st)
    }

    pub fn set_detail_panel_width(&self, width: u32) -> Result<(), String> {
        let clamped = width.clamp(280, 680);
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !st.prefs.is_object() {
            st.prefs = serde_json::Value::Object(serde_json::Map::new());
        }
        if let Some(map) = st.prefs.as_object_mut() {
            map.insert("panelWidth".into(), serde_json::json!(clamped));
        }
        store::save(&st)
    }

    pub fn set_sidebar_width(&self, width: u32) -> Result<(), String> {
        let clamped = width.clamp(176, 420);
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !st.prefs.is_object() {
            st.prefs = serde_json::Value::Object(serde_json::Map::new());
        }
        if let Some(map) = st.prefs.as_object_mut() {
            map.insert("sidebarWidth".into(), serde_json::json!(clamped));
        }
        store::save(&st)
    }

    pub fn check_for_update(force: bool) -> Result<UpdateInfoDto, String> {
        let rt = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .map_err(|e| e.to_string())?;
        let info = rt.block_on(update::check(force))?;
        Ok(UpdateInfoDto {
            current: info.current,
            latest: info.latest,
            has_update: info.has_update,
            url: info.url,
            notes: info.notes,
            published_at: info.published_at,
        })
    }

    pub fn set_import_mode(&self, mode: &str) -> Result<(), String> {
        let norm = match mode.trim().to_ascii_lowercase().as_str() {
            "copy" => "copy",
            "move" => "move",
            "link" => "link",
            other => return Err(format!("不支持的导入模式：{other}")),
        };
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !st.prefs.is_object() {
            st.prefs = serde_json::Value::Object(serde_json::Map::new());
        }
        if let Some(map) = st.prefs.as_object_mut() {
            map.insert("importMode".into(), serde_json::json!(norm));
        }
        store::save(&st)
    }

    pub(crate) fn restart_watcher_if_enabled(&self) {
        let (enabled, dirs) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let mut dirs = vec![scanner::effective_managed_dir(st.active_library_dir())];
            for d in &st.extra_dirs {
                dirs.push(PathBuf::from(d));
            }
            (st.watch_enabled, dirs)
        };
        let mut guard = self
            .watcher_handle
            .0
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        *guard = None;
        if enabled {
            let sink: Arc<dyn EventSink> = Arc::new(DirtyFlagSink(Arc::clone(&self.watcher_dirty)));
            if let Ok(w) = watcher::start(sink, dirs) {
                *guard = Some(w);
            }
        }
    }

    pub fn poll_watcher_dirty(&self) -> bool {
        self.watcher_dirty.swap(false, Ordering::AcqRel)
    }

    pub fn export_family_zip(&self, family_name: &str, dest_zip: &str) -> Result<String, String> {
        let (primary_path, family_paths) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let fam = idx
                .families
                .iter()
                .find(|f| f.name == family_name)
                .ok_or_else(|| format!("找不到字族：{family_name}"))?;
            let primary = idx.faces[fam.primary_face_idx].path.clone();
            let all: Vec<String> = fam
                .face_indices
                .iter()
                .map(|&fi| idx.faces[fi].path.clone())
                .collect();
            (primary, all)
        };
        let report =
            folder_export::export_folder(Path::new(&primary_path), Path::new(dest_zip), &family_paths)?;
        Ok(format!(
            "已导出 {} 个文件（{:.1} MB）到 {}",
            report.files,
            report.zip_bytes as f64 / (1024.0 * 1024.0),
            report.dest
        ))
    }

    pub fn export_library_pack(&self, dest_path: &str) -> Result<String, String> {
        let curation = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            serde_json::to_string_pretty(&serde_json::json!({
                "favorites": st.favorites,
                "tags": st.tags,
                "collections": st.collections,
                "notes": st.notes,
                "snapshots": st.snapshots,
            }))
            .map_err(|e| e.to_string())?
        };
        let created_at = format!("{}", services::now_secs());
        let rep = services::pack::export(
            &self.store,
            Path::new(dest_path),
            &curation,
            &created_at,
            &|_| {},
        )?;
        Ok(format!(
            "字库整包导出完成：{} 个文件，{} 个分卷，总大小 {:.1} MB",
            rep.files,
            rep.parts,
            rep.bytes as f64 / (1024.0 * 1024.0)
        ))
    }

    pub fn import_library_pack(&self, src_path: &str) -> Result<String, String> {
        let rep = services::pack::import(&self.store, Path::new(src_path), &|_| {})?;
        Ok(format!(
            "字库整包导入完成：新增 {} 个文件，跳过 {} 个重复",
            rep.added, rep.skipped
        ))
    }

    pub fn running_design_apps() -> RunningAppsDto {
        #[cfg(target_os = "windows")]
        {
            let (ps, ai, cdr) = fontmanager_core::procs::targets_running();
            RunningAppsDto {
                photoshop: ps,
                illustrator: ai,
                coreldraw: cdr,
            }
        }
        #[cfg(not(target_os = "windows"))]
        {
            RunningAppsDto::default()
        }
    }

    pub fn apply_face_to_app(&self, face_id: &str, target_app: &str) -> Result<String, String> {
        let target = adobe::Target::parse(target_app)?;
        let (path, active, postscript, family, label, aliases) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let &fi = idx
                .face_by_id
                .get(face_id)
                .ok_or_else(|| "找不到指定的字面".to_string())?;
            let f = &idx.faces[fi];
            let ps = f.postscript_name.clone().unwrap_or_default();
            let disp = preferred_display_name(f);
            let aliases: Vec<String> = f
                .localized_names
                .iter()
                .map(|n| n.name.clone())
                .filter(|n| !n.trim().is_empty())
                .collect();
            (f.path.clone(), f.active, ps, f.family.clone(), disp, aliases)
        };
        if !active {
            let _ = self.set_face_active(face_id, true);
        }
        let outcome = adobe::apply(target, &postscript, &label, &family, &aliases)?;
        let msg = match outcome.as_str() {
            "not-running" => format!("目标软件 {target_app} 当前未运行"),
            "no-document" => format!("{target_app} 中没有打开的文档"),
            "font-not-found" => format!("{target_app} 尚未识别到字体「{label}」（如刚启用，请稍候或重启软件）"),
            "app-no-response" => format!("{target_app} 暂时无响应（可能正处于模态弹窗中）"),
            "created" => format!("已在 {target_app} 新建文字图层并应用「{label}」"),
            other if other.starts_with("applied") => {
                format!("已将「{label}」应用到 {target_app} 选中文字（{other}）")
            }
            other => format!("{target_app} 返回：{other}"),
        };
        let _ = path;
        Ok(msg)
    }

    pub fn fetch_online_catalogue(&self, force: bool) -> Result<Vec<OnlineFamilyDto>, String> {
        let client = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            net::client(&st)?
        };
        let rt = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .map_err(|e| e.to_string())?;
        let resp = rt.block_on(online::fontsource::catalogue(&client, force))?;
        let installed_names: HashSet<String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.families
                .iter()
                .map(|f| f.name.to_ascii_lowercase())
                .collect()
        };
        Ok(resp
            .families
            .into_iter()
            .map(|f| {
                let installed = installed_names.contains(&f.family.to_ascii_lowercase());
                OnlineFamilyDto {
                    id: f.id,
                    family: f.family,
                    category: f.category,
                    license: f.license,
                    variable: f.variable,
                    weight_count: f.weights.len() as u32,
                    subsets: f.subsets.join(", "),
                    installed,
                }
            })
            .collect())
    }

    pub fn install_online_family(&self, id: &str) -> Result<String, String> {
        let client = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            net::client(&st)?
        };
        let rt = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .map_err(|e| e.to_string())?;
        let sink = NullEventSink;
        let dl = rt.block_on(online::github::download(&sink, &client, id, None, true))?;
        let mut import_paths = dl.paths.clone();
        if let Some(lic) = dl.license_path {
            import_paths.push(lic);
        }
        let rep = self.import_font_paths(&import_paths, "copy")?;
        online::github::clear_staging(id);
        Ok(format!("已下载并导入「{}」（{}）", dl.family, rep.summary))
    }

    // ── Phase 5: Local HTTP API & Duplicate Detection / Cleanup ──

    pub fn get_api_status(&self) -> ApiStatusDto {
        api_status_to_dto(self.http_api.status())
    }

    pub fn set_api_enabled(&self, enabled: bool) -> Result<ApiStatusDto, String> {
        self.http_api.set_enabled(enabled).map(api_status_to_dto)
    }

    pub fn set_api_port(&self, port: u16) -> Result<ApiStatusDto, String> {
        self.http_api.set_port(port).map(api_status_to_dto)
    }

    pub fn set_api_dangerous(&self, dangerous: bool) -> Result<ApiStatusDto, String> {
        self.http_api.set_dangerous(dangerous).map(api_status_to_dto)
    }

    pub fn reset_api_token(&self) -> Result<ApiStatusDto, String> {
        self.http_api.reset_token().map(api_status_to_dto)
    }

    /// Scan all non-system font files in the library for:
    /// 1) Exact byte-identical duplicates (grouped by file size + SHA-256).
    /// 2) Same PostScript name / Family+Style duplicates across distinct files.
    pub fn scan_library_duplicates(&self) -> Vec<DuplicateGroupDto> {
        let managed_root = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            scanner::effective_managed_dir(st.active_library_dir())
        };
        let managed_lower = managed_root.to_string_lossy().to_ascii_lowercase();

        struct FileEntry {
            path: String,
            file_name: String,
            family: String,
            style: String,
            postscript: String,
            format: String,
            file_size: u64,
            active: bool,
            in_managed: bool,
        }

        let mut files: Vec<FileEntry> = Vec::new();
        {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut by_path: HashMap<String, usize> = HashMap::new();
            for f in &idx.faces {
                if f.source == FontSource::System {
                    continue;
                }
                let key = f.path.to_ascii_lowercase();
                if let Some(&pos) = by_path.get(&key) {
                    if f.active {
                        files[pos].active = true;
                    }
                    continue;
                }
                let size = fs::metadata(&f.path).map(|m| m.len()).unwrap_or(f.file_size);
                if size == 0 {
                    continue;
                }
                let file_name = Path::new(&f.path)
                    .file_name()
                    .and_then(|s| s.to_str())
                    .unwrap_or(&f.path)
                    .to_string();
                let in_managed = f.source == FontSource::Managed
                    || key.starts_with(&managed_lower);
                let ps = f
                    .postscript_name
                    .as_deref()
                    .unwrap_or("")
                    .trim()
                    .to_string();
                by_path.insert(key, files.len());
                files.push(FileEntry {
                    path: f.path.clone(),
                    file_name,
                    family: preferred_display_name(f),
                    style: f.style.clone(),
                    postscript: ps,
                    format: format_str(f.format).to_string(),
                    file_size: size,
                    active: f.active,
                    in_managed,
                });
            }
        }

        let mut groups: Vec<DuplicateGroupDto> = Vec::new();
        let mut exact_paths: HashSet<String> = HashSet::new();

        // Phase A: Exact byte duplicates (pre-bucket by file_size, hash only buckets with >=2 files)
        let mut by_size: HashMap<u64, Vec<usize>> = HashMap::new();
        for (i, f) in files.iter().enumerate() {
            by_size.entry(f.file_size).or_default().push(i);
        }

        let mut by_hash: HashMap<[u8; 32], Vec<usize>> = HashMap::new();
        for (_sz, idxs) in by_size {
            if idxs.len() < 2 {
                continue;
            }
            for i in idxs {
                if let Ok(digest) = sha256_file(Path::new(&files[i].path)) {
                    by_hash.entry(digest).or_default().push(i);
                }
            }
        }

        for (digest, mut idxs) in by_hash {
            if idxs.len() < 2 {
                continue;
            }
            idxs.sort_by(|&a, &b| {
                let fa = &files[a];
                let fb = &files[b];
                fb.active
                    .cmp(&fa.active)
                    .then_with(|| fb.in_managed.cmp(&fa.in_managed))
                    .then_with(|| fa.path.len().cmp(&fb.path.len()))
                    .then_with(|| fa.path.cmp(&fb.path))
            });
            let reclaimable = files[idxs[0]].file_size * (idxs.len() as u64 - 1);
            let title = if files[idxs[0]].style.is_empty() {
                files[idxs[0]].family.clone()
            } else {
                format!("{} · {}", files[idxs[0]].family, files[idxs[0]].style)
            };
            let subtitle = format!(
                "{} 份逐字节完全相同 · 可释放 {}",
                idxs.len(),
                format_bytes(reclaimable)
            );
            let mut items = Vec::with_capacity(idxs.len());
            for (rank, &i) in idxs.iter().enumerate() {
                let f = &files[i];
                exact_paths.insert(f.path.to_ascii_lowercase());
                items.push(DuplicateFileDto {
                    path: f.path.clone(),
                    file_name: f.file_name.clone(),
                    family: f.family.clone(),
                    style: f.style.clone(),
                    format: f.format.clone(),
                    file_size: f.file_size,
                    active: f.active,
                    in_managed: f.in_managed,
                    recommended_keep: rank == 0,
                });
            }
            let hash_tag = format!(
                "exact:{:02x}{:02x}{:02x}{:02x}",
                digest[0], digest[1], digest[2], digest[3]
            );
            groups.push(DuplicateGroupDto {
                group_id: hash_tag,
                kind: "exact".into(),
                title,
                subtitle,
                reclaimable_bytes: reclaimable,
                items,
            });
        }

        // Phase B: Same PostScript name / Family+Style across different files
        let mut by_face_key: HashMap<String, Vec<usize>> = HashMap::new();
        for (i, f) in files.iter().enumerate() {
            if exact_paths.contains(&f.path.to_ascii_lowercase()) {
                continue;
            }
            let key = if !f.postscript.is_empty() {
                format!("ps:{}", f.postscript.to_ascii_lowercase())
            } else {
                format!(
                    "fam:{}::{}",
                    f.family.to_ascii_lowercase(),
                    f.style.to_ascii_lowercase()
                )
            };
            by_face_key.entry(key).or_default().push(i);
        }

        for (key, mut idxs) in by_face_key {
            if idxs.len() < 2 {
                continue;
            }
            idxs.sort_by(|&a, &b| {
                let fa = &files[a];
                let fb = &files[b];
                fb.active
                    .cmp(&fa.active)
                    .then_with(|| fb.in_managed.cmp(&fa.in_managed))
                    .then_with(|| fb.file_size.cmp(&fa.file_size))
                    .then_with(|| fa.path.cmp(&fb.path))
            });
            let reclaimable: u64 = idxs.iter().skip(1).map(|&i| files[i].file_size).sum();
            let title = if files[idxs[0]].style.is_empty() {
                files[idxs[0]].family.clone()
            } else {
                format!("{} · {}", files[idxs[0]].family, files[idxs[0]].style)
            };
            let subtitle = format!(
                "{} 份同名同字重（可能为不同版本/格式）· 预计可释放 {}",
                idxs.len(),
                format_bytes(reclaimable)
            );
            let mut items = Vec::with_capacity(idxs.len());
            for (rank, &i) in idxs.iter().enumerate() {
                let f = &files[i];
                items.push(DuplicateFileDto {
                    path: f.path.clone(),
                    file_name: f.file_name.clone(),
                    family: f.family.clone(),
                    style: f.style.clone(),
                    format: f.format.clone(),
                    file_size: f.file_size,
                    active: f.active,
                    in_managed: f.in_managed,
                    recommended_keep: rank == 0,
                });
            }
            groups.push(DuplicateGroupDto {
                group_id: format!("face:{key}"),
                kind: "same_face".into(),
                title,
                subtitle,
                reclaimable_bytes: reclaimable,
                items,
            });
        }

        groups.sort_by(|a, b| {
            let ka = if a.kind == "exact" { 0 } else { 1 };
            let kb = if b.kind == "exact" { 0 } else { 1 };
            ka.cmp(&kb)
                .then_with(|| b.reclaimable_bytes.cmp(&a.reclaimable_bytes))
                .then_with(|| a.title.cmp(&b.title))
        });
        groups
    }

    pub fn trash_duplicate_files(&self, paths: &[String]) -> Result<u32, String> {
        let mut unique: Vec<String> = Vec::new();
        let mut seen: HashSet<String> = HashSet::new();
        for p in paths {
            let trimmed = p.trim();
            if !trimmed.is_empty() && seen.insert(trimmed.to_ascii_lowercase()) {
                unique.push(trimmed.to_string());
            }
        }
        if unique.is_empty() {
            return Ok(0);
        }

        let path_to_family: HashMap<String, String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.faces
                .iter()
                .map(|f| (f.path.to_ascii_lowercase(), f.family.clone()))
                .collect()
        };

        let mut moved = 0u32;
        for path in &unique {
            let fam = path_to_family
                .get(&path.to_ascii_lowercase())
                .cloned()
                .unwrap_or_else(|| "Duplicate".to_string());
            {
                let mut st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
                let _ = activation::sync(&mut st, path, false, true);
            }
            if installer::uninstall_quiet(path, &fam).is_ok() {
                moved += 1;
            }
        }
        if moved > 0 {
            installer::refresh_system_font_cache();
            if let Ok(st) = self.store.0.lock() {
                let _ = store::save(&st);
            }
            self.trash_count
                .store(installer::list_trash().len() as u32, Ordering::Relaxed);
        }
        Ok(moved)
    }

    pub fn dedupe_against_system(&self, dry_run: bool) -> Result<SystemDedupeReportDto, String> {
        let lib = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            scanner::effective_managed_dir(st.active_library_dir())
        };
        let rep = scanner::dedupe_library(&lib, dry_run);
        Ok(SystemDedupeReportDto {
            moved: rep.moved as u32,
            failed: rep.failed as u32,
            bytes: rep.bytes,
            dest: rep.dest,
            dry_run: rep.dry_run,
            skipped_different: rep.skipped_different as u32,
            skipped_partial: rep.skipped_partial as u32,
            samples: rep.samples,
        })
    }

    pub fn restore_system_deduped(&self) -> Result<SystemDedupeReportDto, String> {
        let lib = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            scanner::effective_managed_dir(st.active_library_dir())
        };
        let rep = scanner::restore_deduped(&lib);
        Ok(SystemDedupeReportDto {
            moved: rep.moved as u32,
            failed: rep.failed as u32,
            bytes: rep.bytes,
            dest: rep.dest,
            dry_run: rep.dry_run,
            skipped_different: rep.skipped_different as u32,
            skipped_partial: rep.skipped_partial as u32,
            samples: rep.samples,
        })
    }
}

fn api_status_to_dto(st: ApiStatus) -> ApiStatusDto {
    ApiStatusDto {
        enabled: st.enabled,
        running: st.running,
        port: st.port,
        requested_port: st.requested_port,
        token: st.token,
        base_url: st.base_url,
        api_json_path: st.api_json_path,
        dangerous: st.dangerous,
    }
}

fn sha256_file(path: &Path) -> Result<[u8; 32], std::io::Error> {
    use sha2::{Digest, Sha256};
    use std::io::Read;
    let mut f = fs::File::open(path)?;
    let mut hasher = Sha256::new();
    let mut buf = [0u8; 64 * 1024];
    loop {
        let n = f.read(&mut buf)?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    let res = hasher.finalize();
    let mut out = [0u8; 32];
    out.copy_from_slice(&res);
    Ok(out)
}

fn format_bytes(bytes: u64) -> String {
    if bytes >= 1024 * 1024 {
        format!("{:.1} MB", bytes as f64 / (1024.0 * 1024.0))
    } else if bytes >= 1024 {
        format!("{:.0} KB", bytes as f64 / 1024.0)
    } else {
        format!("{bytes} B")
    }
}

fn preferred_display_name(face: &FontFace) -> String {
    if let Some(zh) = face
        .localized_names
        .iter()
        .find(|n| n.lang.starts_with("zh") && !n.name.trim().is_empty())
    {
        return zh.name.clone();
    }
    face.family.clone()
}

pub(crate) fn format_str(fmt: FontFormat) -> &'static str {
    match fmt {
        FontFormat::Otf => "otf",
        FontFormat::Ttf => "ttf",
        FontFormat::Woff => "woff",
        FontFormat::Woff2 => "woff2",
        FontFormat::Unknown => "unknown",
    }
}

fn source_str(src: FontSource) -> &'static str {
    match src {
        FontSource::System => "system",
        FontSource::User => "user",
        FontSource::Managed => "managed",
    }
}

fn classification_str(cls: Classification) -> &'static str {
    match cls {
        Classification::Serif => "serif",
        Classification::Sans => "sans",
        Classification::Mono => "mono",
        Classification::Display => "display",
        Classification::Script => "script",
        Classification::Unknown => "unknown",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_face(
        id: &str,
        family: &str,
        style: &str,
        weight: u16,
        active: bool,
        copyright_class: &str,
    ) -> FontFace {
        FontFace {
            id: id.into(),
            path: format!("C:/Fonts/{id}.ttf"),
            preview_path: None,
            face_index: 0,
            family: family.into(),
            style: style.into(),
            postscript_name: Some(format!("{family}-{style}")),
            localized_names: Vec::new(),
            foundry: Some("Test Foundry".into()),
            license: Some("OFL-1.1".into()),
            license_url: None,
            copyright: Some("Copyright Test".into()),
            copyright_class: Some(copyright_class.into()),
            license_note: Some("Commercial OK".into()),
            format: FontFormat::Ttf,
            is_variable: weight == 400 && family == "Inter",
            axes: Vec::new(),
            weight,
            italic: false,
            monospaced: family == "JetBrains Mono",
            classification: if family == "JetBrains Mono" {
                Classification::Mono
            } else {
                Classification::Sans
            },
            panose: None,
            s_family_class: None,
            scripts: Vec::new(),
            features: Vec::new(),
            glyph_count: 512,
            incomplete: None,
            name_fallback: false,
            file_size: 120_000,
            source: FontSource::Managed,
            deactivatable: true,
            active,
            added_at: Some(1_700_000_000),
        }
    }

    #[test]
    fn groups_and_filters_families_including_copyright_and_meta() {
        let mut st = store::AppState::default();
        st.tags.insert("Inter".into(), vec!["ui".into(), "clean".into()]);
        st.collections.insert("Web".into(), vec!["Inter".into()]);
        let store = Store(Arc::new(Mutex::new(st)));
        let watcher_dirty = Arc::new(AtomicBool::new(false));
        let core = FontManagerCore {
            http_api: LocalHttpApi::new(store.clone(), Arc::clone(&watcher_dirty)),
            store,
            index: RwLock::new(IndexState::default()),
            cache: Mutex::new(PreviewCache::new(DEFAULT_CACHE_LIMIT_BYTES)),
            trash_count: AtomicU32::new(0),
            watcher_handle: watcher::WatchHandle(Mutex::new(None)),
            watcher_dirty,
            session_families: RwLock::new(HashSet::new()),
            last_imported_families: RwLock::new(HashSet::new()),
            activated_at: RwLock::new(HashMap::new()),
            char_match_cache: Mutex::new(None),
            #[cfg(not(windows))]
            sys: Mutex::new(System::new()),
        };
        core.rebuild_index(vec![
            sample_face("f1", "Inter", "Regular", 400, true, "free"),
            sample_face("f2", "Inter", "Bold", 700, true, "free"),
            sample_face("f3", "JetBrains Mono", "Regular", 400, false, "paid"),
        ]);

        assert_eq!(core.filtered_family_count(), 2);
        let meta = core.get_family_detail_meta("Inter");
        assert_eq!(meta.foundry, "Test Foundry");
        assert_eq!(meta.tags, vec!["ui".to_string(), "clean".to_string()]);
        assert_eq!(meta.collections, vec!["Web".to_string()]);

        let free_only = core.set_filter(&FilterQueryDto {
            copyright_filter: "free".into(),
            nav_mode: "all".into(),
            sort_by: "name".into(),
            ..Default::default()
        });
        assert_eq!(free_only, 1);
        assert_eq!(core.get_family_row(0).name, "Inter");

        let by_collection = core.set_filter(&FilterQueryDto {
            nav_mode: "collection:Web".into(),
            sort_by: "name".into(),
            ..Default::default()
        });
        assert_eq!(by_collection, 1);
    }

    #[test]
    fn settings_and_watcher_dirty_flag_behave_cleanly() {
        let mut st = store::AppState::default();
        st.auto_activate_imports = true;
        st.watch_enabled = false;
        st.online_fonts_enabled = true;
        let store = Store(Arc::new(Mutex::new(st)));
        let watcher_dirty = Arc::new(AtomicBool::new(false));
        let core = FontManagerCore {
            http_api: LocalHttpApi::new(store.clone(), Arc::clone(&watcher_dirty)),
            store,
            index: RwLock::new(IndexState::default()),
            cache: Mutex::new(PreviewCache::new(DEFAULT_CACHE_LIMIT_BYTES)),
            trash_count: AtomicU32::new(0),
            watcher_handle: watcher::WatchHandle(Mutex::new(None)),
            watcher_dirty,
            session_families: RwLock::new(HashSet::new()),
            last_imported_families: RwLock::new(HashSet::new()),
            activated_at: RwLock::new(HashMap::new()),
            char_match_cache: Mutex::new(None),
            #[cfg(not(windows))]
            sys: Mutex::new(System::new()),
        };

        let s = core.get_settings();
        assert!(s.auto_activate_imports);
        assert!(s.online_fonts_enabled);
        assert_eq!(s.import_mode, "copy");

        assert!(!core.poll_watcher_dirty());
        let sink = DirtyFlagSink(Arc::clone(&core.watcher_dirty));
        sink.emit_json("fonts:changed", serde_json::Value::Null);
        assert!(core.poll_watcher_dirty());
        assert!(!core.poll_watcher_dirty());
    }

    #[test]
    fn duplicate_scanner_detects_exact_and_same_face_duplicates() {
        let tmp = std::env::temp_dir().join(format!("zfm_dup_test_{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp);
        fs::create_dir_all(&tmp).unwrap();

        let f1 = tmp.join("alpha_1.ttf");
        let f2 = tmp.join("alpha_2.ttf");
        let f3 = tmp.join("beta_v1.ttf");
        let f4 = tmp.join("beta_v2.ttf");
        fs::write(&f1, b"IDENTICAL_FONT_BYTES_1234567890").unwrap();
        fs::write(&f2, b"IDENTICAL_FONT_BYTES_1234567890").unwrap();
        fs::write(&f3, b"BETA_VERSION_ONE_SHORT").unwrap();
        fs::write(&f4, b"BETA_VERSION_TWO_LONGER_GLYPH_SET").unwrap();

        let st = store::AppState::default();
        let store = Store(Arc::new(Mutex::new(st)));
        let watcher_dirty = Arc::new(AtomicBool::new(false));
        let core = FontManagerCore {
            http_api: LocalHttpApi::new(store.clone(), Arc::clone(&watcher_dirty)),
            store,
            index: RwLock::new(IndexState::default()),
            cache: Mutex::new(PreviewCache::new(DEFAULT_CACHE_LIMIT_BYTES)),
            trash_count: AtomicU32::new(0),
            watcher_handle: watcher::WatchHandle(Mutex::new(None)),
            watcher_dirty,
            session_families: RwLock::new(HashSet::new()),
            last_imported_families: RwLock::new(HashSet::new()),
            activated_at: RwLock::new(HashMap::new()),
            char_match_cache: Mutex::new(None),
            #[cfg(not(windows))]
            sys: Mutex::new(System::new()),
        };

        let mut a1 = sample_face("a1", "Alpha", "Regular", 400, true, "free");
        a1.path = f1.to_string_lossy().into_owned();
        let mut a2 = sample_face("a2", "Alpha", "Regular", 400, false, "free");
        a2.path = f2.to_string_lossy().into_owned();
        let mut b1 = sample_face("b1", "Beta", "Bold", 700, false, "free");
        b1.path = f3.to_string_lossy().into_owned();
        let mut b2 = sample_face("b2", "Beta", "Bold", 700, false, "free");
        b2.path = f4.to_string_lossy().into_owned();

        core.rebuild_index(vec![a1, a2, b1, b2]);
        let groups = core.scan_library_duplicates();
        assert_eq!(groups.len(), 2);
        assert_eq!(groups[0].kind, "exact");
        assert_eq!(groups[0].items.len(), 2);
        assert!(groups[0].items[0].recommended_keep);
        assert!(groups[0].items[0].active);
        assert!(!groups[0].items[1].recommended_keep);

        assert_eq!(groups[1].kind, "same_face");
        assert_eq!(groups[1].items.len(), 2);
        assert!(groups[1].items[0].recommended_keep);
        // Larger file is recommended to keep when neither is active
        assert!(groups[1].items[0].file_size >= groups[1].items[1].file_size);

        let _ = fs::remove_dir_all(&tmp);
    }
}
