//! Single-source-of-truth FontManager runtime state exposed to Qt 6 via `cxx`.

use crate::ffi::{
    ApiStatusDto, ApplyReportDto, DuplicateFileDto, DuplicateGroupDto, FaceSummaryDto,
    FamilyDetailMetaDto, FamilyRowDto, FilterQueryDto, ImportReportDto, LibraryStatsDto,
    OnlineFamilyDto, RasterImageDto, RunningAppsDto, SettingsDto, SnapshotSummaryDto,
    SystemDedupeReportDto, TagCountDto, TrashEntryDto, UpdateInfoDto, UpdateProgressDto,
    VariationAxisDto, VariationCoordDto, VariationInstanceDto,
};
use crate::http_api::{ApiStatus, LocalHttpApi};
use crate::i18n;
use crate::parity::{self, is_expiry_past, normalize_copyright_status, now_unix_ms};
use crate::raster::{
    clamp_finite_f32, rasterize_text, PreviewCache, RasterKey, RenderedBitmap,
    DEFAULT_CACHE_LIMIT_BYTES, IDLE_FONT_FILE_EVICT_SECS,
};
use fontmanager_core::event::{EventSink, NullEventSink};
use fontmanager_core::font_types::{Classification, FontFace, FontFormat, FontSource};
use fontmanager_core::services::scan::{scan_library, ScanSink};
use fontmanager_core::services::snapshot::ApplyMode;
use fontmanager_core::store::{self, Store};
use fontmanager_core::{
    activation, adobe, folder_export, installer, net, online, parser, scanner, services, update,
    watcher,
};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, OnceLock, RwLock};
#[cfg(not(windows))]
use sysinfo::{Pid, ProcessesToUpdate, System};

#[inline]
pub(crate) fn contains_lower(haystack: &str, needle_lower: &str) -> bool {
    if needle_lower.is_empty() { return true; }
    if haystack.len() < needle_lower.len() { return false; }
    if !haystack.bytes().any(|b| b.is_ascii_uppercase())
        && (haystack.is_ascii() || !haystack.chars().any(|c| c.is_uppercase()))
    {
        return haystack.contains(needle_lower);
    }
    if haystack.is_ascii() && needle_lower.is_ascii() {
        let nb = needle_lower.as_bytes();
        return haystack.as_bytes().windows(nb.len()).any(|w| w.eq_ignore_ascii_case(nb));
    }
    haystack.to_lowercase().contains(needle_lower)
}

struct DirtyFlagSink(Arc<AtomicBool>);
impl EventSink for DirtyFlagSink {
    fn emit_json(&self, event: &str, _payload: serde_json::Value) {
        if event == "fonts:changed" { self.0.store(true, Ordering::Release); }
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
    pub(crate) display_name_lower: String,
    pub(crate) classification: String,
    pub(crate) format: String,
    pub(crate) formats: Vec<String>,
    pub(crate) copyright_class: String,
    pub(crate) source: String,
    pub(crate) face_indices: Vec<usize>,
    pub(crate) primary_face_idx: usize,
    pub(crate) preset_count: u32,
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
    pub(crate) faces: Arc<Vec<FontFace>>,
    pub(crate) face_by_id: HashMap<String, usize>,
    pub(crate) families: Vec<FamilyRecord>,
    pub(crate) family_by_name: HashMap<String, usize>,
    pub(crate) filtered_family_indices: Vec<usize>,
    pub(crate) filtered_pos_by_name: HashMap<String, u32>,
    pub(crate) query: FilterQueryDto,
}

impl Default for IndexState {
    fn default() -> Self {
        Self {
            faces: Arc::new(Vec::new()), face_by_id: HashMap::new(), families: Vec::new(),
            family_by_name: HashMap::new(), filtered_family_indices: Vec::new(),
            filtered_pos_by_name: HashMap::new(),
            query: FilterQueryDto { nav_mode: "all".into(), sort_by: "name".into(), ..Default::default() },
        }
    }
}

pub struct FontManagerCore {
    pub(crate) store: Store,
    pub(crate) index: RwLock<IndexState>,
    index_gen: AtomicU64,
    cache: Mutex<PreviewCache>,
    trash_count: AtomicU32,
    watcher_handle: watcher::WatchHandle,
    watcher_dirty: Arc<AtomicBool>,
    http_api: LocalHttpApi,
    pub(crate) session_families: RwLock<HashSet<String>>,
    pub(crate) last_imported_families: RwLock<HashSet<String>>,
    pub(crate) activated_at: RwLock<HashMap<String, u64>>,
    char_match_cache: Mutex<Option<(u32, HashSet<String>)>>,
    charset_stats_cache: Mutex<HashMap<(String, u32), (u32, u32)>>,
    #[cfg(test)]
    pub(crate) skip_disk_save: bool,
    #[cfg(not(windows))]
    sys: Mutex<System>,
}

impl Drop for FontManagerCore { fn drop(&mut self) { let _ = self.revert_session_activations(); } }

impl FontManagerCore {
    pub fn new() -> Self {
        let initial_state = store::load();
        let watch_on = initial_state.watch_enabled;
        let store = Store(Arc::new(Mutex::new(initial_state)));
        let watcher_dirty = Arc::new(AtomicBool::new(false));
        let http_api = LocalHttpApi::new(store.clone(), Arc::clone(&watcher_dirty));
        let core = Self::with_parts(store, watcher_dirty, http_api);
        if watch_on { core.restart_watcher_if_enabled(); }
        core
    }

    fn with_parts(store: Store, watcher_dirty: Arc<AtomicBool>, http_api: LocalHttpApi) -> Self {
        Self {
            store, index: RwLock::new(IndexState::default()),
            index_gen: AtomicU64::new(0),
            cache: Mutex::new(PreviewCache::new(DEFAULT_CACHE_LIMIT_BYTES)),
            trash_count: AtomicU32::new(0), watcher_handle: watcher::WatchHandle(Mutex::new(None)),
            watcher_dirty, http_api,
            session_families: RwLock::new(HashSet::new()),
            last_imported_families: RwLock::new(HashSet::new()),
            activated_at: RwLock::new(HashMap::new()),
            char_match_cache: Mutex::new(None),
            charset_stats_cache: Mutex::new(HashMap::new()),
            #[cfg(test)] skip_disk_save: false,
            #[cfg(not(windows))] sys: Mutex::new(System::new()),
        }
    }

    #[cfg(test)]
    pub(crate) fn new_for_test(st: store::AppState) -> Self {
        let store = Store(Arc::new(Mutex::new(st)));
        let watcher_dirty = Arc::new(AtomicBool::new(false));
        let http_api = LocalHttpApi::new_offline(store.clone(), Arc::clone(&watcher_dirty));
        let mut core = Self::with_parts(store, watcher_dirty, http_api);
        core.skip_disk_save = true;
        core
    }

    pub(crate) fn save_state(&self, st: &store::AppState) -> Result<(), String> {
        #[cfg(test)]
        if self.skip_disk_save { return Ok(()); }
        store::save(st)
    }

    pub fn scan_library_sync(&self) -> Result<u32, String> {
        let faces = Arc::new(scan_library(&self.store, &NullScanSink)?);
        services::fonts::publish_shared(Arc::clone(&faces));
        let count = faces.len() as u32;
        self.rebuild_index_shared(faces);
        Ok(count)
    }

    #[cfg(test)]
    pub(crate) fn rebuild_index(&self, faces: Vec<FontFace>) {
        self.rebuild_index_shared(Arc::new(faces));
    }

    pub(crate) fn rebuild_index_shared(&self, faces: Arc<Vec<FontFace>>) {
        let mut face_by_id = HashMap::with_capacity(faces.len());
        let mut by_family: BTreeMap<String, Vec<usize>> = BTreeMap::new();
        for (i, face) in faces.iter().enumerate() {
            face_by_id.insert(face.id.clone(), i);
            by_family.entry(face.family.clone()).or_default().push(i);
        }

        let mut families = Vec::with_capacity(by_family.len());
        for (name, mut idxs) in by_family {
            idxs.sort_by_key(|&i| (faces[i].weight, faces[i].italic, faces[i].style.clone()));
            let primary_face_idx = idxs.iter().copied().find(|&i| faces[i].weight == 400 && !faces[i].italic)
                .or_else(|| idxs.iter().copied().find(|&i| faces[i].style.eq_ignore_ascii_case("regular")))
                .unwrap_or(idxs[0]);
            let primary = &faces[primary_face_idx];
            let display_name = preferred_display_name(primary);
            let display_name_lower = display_name.to_lowercase();
            let is_variable = idxs.iter().any(|&i| faces[i].is_variable);
            let preset_count: u32 = idxs.iter().map(|&i| faces[i].instances.len() as u32).sum();
            let latest_added_at = idxs.iter().filter_map(|&i| faces[i].added_at).max().unwrap_or(0);
            let mut search_blob = format!("{} {}", name.to_lowercase(), display_name_lower);
            for loc in &primary.localized_names { search_blob.push(' '); search_blob.push_str(&loc.name.to_lowercase()); }
            if let Some(ps) = &primary.postscript_name { search_blob.push(' '); search_blob.push_str(&ps.to_lowercase()); }

            let (mut formats, mut scripts, mut features) = (Vec::new(), Vec::new(), Vec::new());
            let (mut seen_paths, mut conflict_keys): (HashSet<&str>, HashMap<String, HashSet<String>>) = (HashSet::new(), HashMap::new());
            let (mut total_size, mut max_glyph_count, mut broken_faces, mut toggleable) = (0u64, 0u32, 0u32, false);

            for &fi in &idxs {
                let f = &faces[fi];
                let fs_s = format_str(f.format).to_string();
                if !formats.contains(&fs_s) { formats.push(fs_s); }
                for sc in &f.scripts { let l = sc.to_ascii_lowercase(); if !scripts.contains(&l) { scripts.push(l); } }
                for ft in &f.features { let l = ft.to_ascii_lowercase(); if !features.contains(&l) { features.push(l); } }
                if seen_paths.insert(f.path.as_str()) { total_size = total_size.saturating_add(f.file_size); }
                max_glyph_count = max_glyph_count.max(f.glyph_count as u32);
                if f.incomplete.is_some() { broken_faces += 1; }
                if f.deactivatable { toggleable = true; }
                let ck = parity::face_portable_key(f.postscript_name.as_deref(), &f.family, &f.style, f.weight);
                conflict_keys.entry(ck).or_default().insert(activation::norm_path(&f.path));
            }
            families.push(FamilyRecord {
                name, display_name, display_name_lower,
                classification: classification_str(primary.classification).into(),
                format: format_str(primary.format).into(), formats,
                copyright_class: parity::effective_face_copyright(primary),
                source: source_str(primary.source).into(), face_indices: idxs, primary_face_idx,
                preset_count, is_variable, toggleable, broken_faces,
                has_conflict: conflict_keys.values().any(|p| p.len() > 1),
                total_size, max_glyph_count, scripts, features, latest_added_at, search_blob,
            });
        }

        // Pre-sort ONCE by `display_name_lower` so default `"name"` sort is O(N) zero-alloc.
        families.sort_by(|a, b| a.display_name_lower.cmp(&b.display_name_lower).then_with(|| a.name.cmp(&b.name)));
        let family_by_name: HashMap<String, usize> = families.iter().enumerate().map(|(i, f)| (f.name.clone(), i)).collect();

        if let Ok(mut cc) = self.char_match_cache.lock() { *cc = None; }
        if let Ok(mut cs) = self.charset_stats_cache.lock() { cs.clear(); }
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            idx.faces = faces; idx.face_by_id = face_by_id; idx.families = families; idx.family_by_name = family_by_name;
        }
        self.recompute_filter();
    }

    pub fn set_filter(&self, q: &FilterQueryDto) -> u32 {
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            idx.query = FilterQueryDto {
                search: q.search.clone(), classification: q.classification.clone(),
                copyright_filter: q.copyright_filter.clone(), nav_mode: q.nav_mode.clone(),
                sort_by: q.sort_by.clone(), rating_min: q.rating_min,
                source_filter: q.source_filter.clone(), script_filter: q.script_filter.clone(),
                format_filter: q.format_filter.clone(), feature_filter: q.feature_filter.clone(),
                char_filter: q.char_filter.clone(), variable_only: q.variable_only,
                toggleable_only: q.toggleable_only, incomplete_only: q.incomplete_only,
            };
        }
        self.recompute_filter()
    }

    pub fn warm_char_filter(&self, ch: &str) -> bool {
        let Some(cp) = ch.trim().chars().next().map(|c| c as u32) else { return false; };
        let _ = self.families_containing_codepoint(cp);
        true
    }

    fn families_containing_codepoint(&self, cp: u32) -> HashSet<String> {
        if let Ok(g) = self.char_match_cache.lock() {
            if let Some((cached, ref set)) = *g { if cached == cp { return set.clone(); } }
        }
        let scan_list: Vec<(String, String, u32)> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            idx.families.iter().map(|fam| {
                let f = &idx.faces[fam.primary_face_idx];
                (fam.name.clone(), f.preview_path.clone().unwrap_or_else(|| f.path.clone()), f.face_index)
            }).collect()
        };
        let mut matched = HashSet::new();
        if let Some(ch) = char::from_u32(cp) {
            for (fam, path, fi) in scan_list {
                if let Ok(bytes) = fs::read(&path) {
                    if let Ok(face) = ttf_parser::Face::parse(&bytes, fi) {
                        if face.glyph_index(ch).is_some() { matched.insert(fam); }
                    }
                }
            }
        }
        if let Ok(mut g) = self.char_match_cache.lock() { *g = Some((cp, matched.clone())); }
        matched
    }

    pub(crate) fn recompute_filter(&self) -> u32 {
        let (search, cls, cpy, nav, sort_by, rating_min, src_flt, script_flt, format_flt, feature_flt, char_cp, variable_only, toggleable_only, incomplete_only) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let q = &idx.query;
            (
                q.search.trim().to_lowercase(), q.classification.trim().to_lowercase(),
                q.copyright_filter.trim().to_lowercase(), q.nav_mode.trim().to_string(),
                q.sort_by.trim().to_string(), q.rating_min,
                q.source_filter.trim().to_lowercase(), q.script_filter.trim().to_lowercase(),
                q.format_filter.trim().to_lowercase(), q.feature_filter.trim().to_lowercase(),
                q.char_filter.trim().chars().next().map(|c| c as u32),
                q.variable_only, q.toggleable_only, q.incomplete_only,
            )
        };

        let (need_fav, nav_tag, nav_col, nav_snap) = (
            nav == "favorites", nav.strip_prefix("tag:"), nav.strip_prefix("collection:"), nav.strip_prefix("snapshot:"),
        );
        let (need_ratings, need_cpy, need_search) = (rating_min > 0, !cpy.is_empty(), !search.is_empty());

        let (favorites_set, nav_member_set, ratings_map, cpy_overrides, search_meta_hits): (
            Option<HashSet<String>>, Option<HashSet<String>>, Option<HashMap<String, u8>>,
            Option<HashMap<String, String>>, Option<HashSet<String>>,
        ) = if need_fav || nav_tag.is_some() || nav_col.is_some() || nav_snap.is_some() || need_ratings || need_cpy || need_search {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let favs = need_fav.then(|| st.favorites.clone());
            let nav_set = if let Some(tag) = nav_tag {
                Some(st.tags.iter().filter(|(_, l)| l.iter().any(|t| t == tag)).map(|(f, _)| f.clone()).collect())
            } else if let Some(col) = nav_col {
                Some(st.collections.get(col).map(|l| l.iter().cloned().collect()).unwrap_or_default())
            } else if let Some(sname) = nav_snap {
                Some(st.snapshots.iter().find(|s| s.name == sname).map(|s| s.entries.iter().map(|e| e.family.clone()).collect()).unwrap_or_default())
            } else { None };
            let ratings = need_ratings.then(|| {
                st.prefs.get("ratings").and_then(|v| v.as_object())
                    .map(|o| o.iter().filter_map(|(k, v)| v.as_u64().map(|n| (k.clone(), n.min(5) as u8))).collect())
                    .unwrap_or_default()
            });
            let cpy_ov = need_cpy.then(|| {
                st.prefs.get("copyrightStatus").and_then(|v| v.as_object())
                    .map(|o| o.iter().filter_map(|(k, v)| v.as_str().map(|s| (k.clone(), s.to_string()))).collect())
                    .unwrap_or_default()
            });
            let meta_hits = need_search.then(|| {
                let mut hits = HashSet::new();
                // Fast O(|scope|) lookup when scoped to a small collection/snapshot/favorites!
                let scope_set = nav_set.as_ref().or(favs.as_ref());
                if let Some(sc) = scope_set.filter(|s| s.len() * 4 < st.tags.len() + st.notes.len()) {
                    for fam in sc {
                        if st.tags.get(fam).is_some_and(|l| l.iter().any(|t| contains_lower(t, &search)))
                            || st.notes.get(fam).is_some_and(|n| contains_lower(n, &search))
                        {
                            hits.insert(fam.clone());
                        }
                    }
                } else {
                    let in_scope = |f: &String| nav_set.as_ref().is_none_or(|s| s.contains(f)) && favs.as_ref().is_none_or(|s| s.contains(f));
                    for (fam, list) in &st.tags { if in_scope(fam) && list.iter().any(|t| contains_lower(t, &search)) { hits.insert(fam.clone()); } }
                    for (fam, note) in &st.notes { if in_scope(fam) && !hits.contains(fam) && contains_lower(note, &search) { hits.insert(fam.clone()); } }
                }
                hits
            });
            (favs, nav_set, ratings, cpy_ov, meta_hits)
        } else { (None, None, None, None, None) };

        let session_set = (nav == "active" || nav == "session").then(|| self.session_families.read().unwrap_or_else(|e| e.into_inner()).clone());
        let last_imported_set = (nav == "lastImported").then(|| self.last_imported_families.read().unwrap_or_else(|e| e.into_inner()).clone());
        let activated_at_map = (sort_by == "activated").then(|| self.activated_at.read().unwrap_or_else(|e| e.into_inner()).clone());
        let char_matches = char_cp.map(|cp| self.families_containing_codepoint(cp));

        let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
        let no_filters = cls.is_empty() && rating_min == 0 && (src_flt.is_empty() || src_flt == "all")
            && cpy.is_empty() && script_flt.is_empty() && format_flt.is_empty() && feature_flt.is_empty()
            && !variable_only && !toggleable_only && !incomplete_only && char_matches.is_none()
            && (nav.is_empty() || nav == "all") && search.is_empty();

        let matches_pred = |fam: &FamilyRecord, check_nav: bool| -> bool {
            if check_nav {
                if let Some(ref set) = nav_member_set { if !set.contains(&fam.name) { return false; } }
                else if let Some(ref favs) = favorites_set { if !favs.contains(&fam.name) { return false; } }
                else if let Some(ref li) = last_imported_set { if !li.contains(&fam.name) { return false; } }
                else {
                    match nav.as_str() {
                        "" | "all" => {}
                        "active" => if session_set.as_ref().is_some_and(|s| s.contains(&fam.name)) || !fam.face_indices.iter().any(|&fi| idx.faces[fi].active) { return false; },
                        "session" => if !session_set.as_ref().is_some_and(|s| s.contains(&fam.name)) { return false; },
                        "deactivated" => if !fam.face_indices.is_empty() && fam.face_indices.iter().all(|&fi| idx.faces[fi].active) { return false; },
                        "system" => if fam.source != "system" { return false; },
                        "variable" => if !fam.is_variable { return false; },
                        _ => {}
                    }
                }
            }
            if !cls.is_empty() && fam.classification != cls { return false; }
            if let Some(ref rm) = ratings_map { if rm.get(&fam.name).copied().unwrap_or(0) < rating_min { return false; } }
            if !src_flt.is_empty() && src_flt != "all" {
                let ok = match src_flt.as_str() { "system" => fam.source == "system", "user" => fam.source != "system", o => fam.source == o };
                if !ok { return false; }
            }
            if let Some(ref cpy_ov) = cpy_overrides {
                let eff = cpy_ov.get(&fam.name).map(|s| normalize_copyright_status(s)).filter(|s| *s != "auto")
                    .unwrap_or_else(|| match normalize_copyright_status(&fam.copyright_class) { "auto" => "unknown", x => x });
                if !(match cpy.as_str() { "free" => eff == "free_commercial" || eff == "free_personal", o => eff == o }) { return false; }
            }
            if !script_flt.is_empty() && !fam.scripts.iter().any(|sc| script_matches(sc, &script_flt)) { return false; }
            if !format_flt.is_empty() && !fam.formats.iter().any(|f| f == &format_flt) { return false; }
            if !feature_flt.is_empty() && !fam.features.iter().any(|f| f == &feature_flt) { return false; }
            if (variable_only && !fam.is_variable) || (toggleable_only && !fam.toggleable) || (incomplete_only && fam.broken_faces == 0) { return false; }
            if let Some(ref set) = char_matches { if !set.contains(&fam.name) { return false; } }
            if !search.is_empty() && !fam.search_blob.contains(&search) && !search_meta_hits.as_ref().is_some_and(|h| h.contains(&fam.name)) { return false; }
            true
        };

        let small_set = nav_member_set.as_ref().or(favorites_set.as_ref()).or(last_imported_set.as_ref())
            .filter(|s| s.len() * 4 < idx.families.len());

        let mut out: Vec<usize> = if no_filters {
            (0..idx.families.len()).collect()
        } else if let Some(scope) = small_set {
            let mut cand: Vec<usize> = scope.iter()
                .filter_map(|name| idx.family_by_name.get(name).copied())
                .filter(|&i| matches_pred(&idx.families[i], false))
                .collect();
            cand.sort_unstable();
            cand
        } else {
            idx.families.iter().enumerate().filter(|(_, f)| matches_pred(f, true)).map(|(i, _)| i).collect()
        };

        match sort_by.as_str() {
            "styles" => out.sort_by(|&a, &b| idx.families[b].face_indices.len().cmp(&idx.families[a].face_indices.len()).then_with(|| a.cmp(&b))),
            "size" => out.sort_by(|&a, &b| idx.families[b].total_size.cmp(&idx.families[a].total_size).then_with(|| a.cmp(&b))),
            "glyphs" => out.sort_by(|&a, &b| idx.families[b].max_glyph_count.cmp(&idx.families[a].max_glyph_count).then_with(|| a.cmp(&b))),
            "recent" | "added" => out.sort_by(|&a, &b| idx.families[b].latest_added_at.cmp(&idx.families[a].latest_added_at).then_with(|| a.cmp(&b))),
            "activated" => {
                let empty = HashMap::new();
                let act = activated_at_map.as_ref().unwrap_or(&empty);
                out.sort_by(|&a, &b| act.get(&idx.families[b].name).copied().unwrap_or(0).cmp(&act.get(&idx.families[a].name).copied().unwrap_or(0)).then_with(|| a.cmp(&b)));
            }
            _ => {}
        }

        let len = out.len() as u32;
        idx.filtered_family_indices = out;
        idx.filtered_pos_by_name.clear();
        self.index_gen.fetch_add(1, Ordering::Release);
        len
    }

    pub fn index_generation(&self) -> u64 {
        self.index_gen.load(Ordering::Acquire)
    }

    pub fn filtered_family_count(&self) -> u32 {
        self.index.read().unwrap_or_else(|e| e.into_inner()).filtered_family_indices.len() as u32
    }

    pub fn find_filtered_family_row(&self, family_name: &str) -> i32 {
        {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            if !idx.filtered_pos_by_name.is_empty() || idx.filtered_family_indices.is_empty() {
                return idx.filtered_pos_by_name.get(family_name).map(|&p| p as i32).unwrap_or(-1);
            }
        }
        let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
        if idx.filtered_pos_by_name.is_empty() && !idx.filtered_family_indices.is_empty() {
            let len = idx.filtered_family_indices.len();
            idx.filtered_pos_by_name.reserve(len);
            for pos in 0..len {
                let name = idx.families[idx.filtered_family_indices[pos]].name.clone();
                idx.filtered_pos_by_name.insert(name, pos as u32);
            }
        }
        idx.filtered_pos_by_name.get(family_name).map(|&p| p as i32).unwrap_or(-1)
    }

    pub fn filtered_family_names(&self) -> Vec<String> {
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        idx.filtered_family_indices.iter().map(|&fi| idx.families[fi].name.clone()).collect()
    }

    pub fn filtered_family_range(&self, from_family: &str, to_family: &str) -> Vec<String> {
        let a = self.find_filtered_family_row(from_family);
        let b = self.find_filtered_family_row(to_family);
        if a < 0 || b < 0 {
            return if to_family.is_empty() { Vec::new() } else { vec![to_family.to_string()] };
        }
        let (lo, hi) = (a.min(b) as usize, a.max(b) as usize);
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        if idx.filtered_family_indices.is_empty() || lo >= idx.filtered_family_indices.len() {
            return Vec::new();
        }
        let hi = hi.min(idx.filtered_family_indices.len() - 1);
        idx.filtered_family_indices[lo..=hi].iter().map(|&fi| idx.families[fi].name.clone()).collect()
    }

    pub fn get_family_rows_range(&self, start: u32, count: u32) -> Vec<FamilyRowDto> {
        if count == 0 { return Vec::new(); }
        let mut rows: Vec<FamilyRowDto> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let total = idx.filtered_family_indices.len();
            let s = (start as usize).min(total);
            let e = s.saturating_add(count as usize).min(total);
            idx.filtered_family_indices[s..e].iter().map(|&fam_idx| {
                let fam = &idx.families[fam_idx];
                let primary = &idx.faces[fam.primary_face_idx];
                let active_count = fam.face_indices.iter().filter(|&&fi| idx.faces[fi].active).count() as u32;
                let face_count = fam.face_indices.len() as u32;
                FamilyRowDto {
                    name: fam.name.clone(), display_name: fam.display_name.clone(),
                    classification: fam.classification.clone(), format: fam.format.clone(),
                    copyright_class: fam.copyright_class.clone(), source: fam.source.clone(),
                    face_count, preset_count: fam.preset_count, active_count, all_active: face_count > 0 && active_count == face_count,
                    any_active: active_count > 0, favorite: false, rating: 0, is_variable: fam.is_variable,
                    primary_face_id: primary.id.clone(), primary_path: primary.path.clone(),
                    primary_face_index: primary.face_index, tags: Vec::new(), session_active: false,
                    has_conflict: fam.has_conflict, broken_faces: fam.broken_faces,
                    total_size: fam.total_size, glyph_count: fam.max_glyph_count, copyright_expired: false,
                }
            }).collect()
        };
        if rows.is_empty() { return rows; }
        {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let (ratings, cpy, exp) = (
                st.prefs.get("ratings").and_then(|v| v.as_object()),
                st.prefs.get("copyrightStatus").and_then(|v| v.as_object()),
                st.prefs.get("copyrightExpiry").and_then(|v| v.as_object()),
            );
            for row in &mut rows {
                row.favorite = st.favorites.contains(&row.name);
                if let Some(r) = ratings.and_then(|o| o.get(&row.name)).and_then(|v| v.as_u64()) { row.rating = r.min(5) as u8; }
                if let Some(t) = st.tags.get(&row.name) { row.tags = t.clone(); }
                if let Some(ov) = cpy.and_then(|o| o.get(&row.name)).and_then(|v| v.as_str()).map(normalize_copyright_status).filter(|s| *s != "auto") {
                    row.copyright_class = ov.to_string();
                }
                if row.copyright_class == "timelimited" {
                    if let Some(e) = exp.and_then(|o| o.get(&row.name)).and_then(|v| v.as_str()) { row.copyright_expired = is_expiry_past(e); }
                }
            }
        }
        {
            let sess = self.session_families.read().unwrap_or_else(|e| e.into_inner());
            if !sess.is_empty() { for row in &mut rows { row.session_active = sess.contains(&row.name); } }
        }
        rows
    }

    pub fn get_family_row(&self, index: u32) -> FamilyRowDto {
        self.get_family_rows_range(index, 1).into_iter().next().unwrap_or_default()
    }

    pub fn get_family_faces(&self, family_name: &str) -> Vec<FaceSummaryDto> {
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        let Some(&fi_idx) = idx.family_by_name.get(family_name) else { return Vec::new(); };
        idx.families[fi_idx].face_indices.iter().map(|&fi| {
            let f = &idx.faces[fi];
            FaceSummaryDto {
                id: f.id.clone(), path: f.path.clone(), preview_path: f.preview_path.clone().unwrap_or_default(),
                face_index: f.face_index, family: f.family.clone(), style: f.style.clone(),
                postscript_name: f.postscript_name.clone().unwrap_or_default(), format: format_str(f.format).into(),
                weight: f.weight, italic: f.italic, is_variable: f.is_variable, active: f.active,
                deactivatable: f.deactivatable, source: source_str(f.source).into(),
                glyph_count: f.glyph_count, file_size: f.file_size,
                axes: f.axes.iter().map(|a| VariationAxisDto { tag: a.tag.clone(), min: a.min, default_val: a.default, max: a.max }).collect(),
                instances: f.instances.iter().map(|inst| VariationInstanceDto {
                    name: inst.name.clone(),
                    postscript_name: inst.postscript_name.clone().unwrap_or_default(),
                    coordinates: inst.coordinates.iter().map(|c| VariationCoordDto { tag: c.tag.clone(), value: c.value }).collect(),
                }).collect(),
                scripts: f.scripts.clone(), features: f.features.clone(),
            }
        }).collect()
    }

    pub fn get_family_detail_meta(&self, family_name: &str) -> FamilyDetailMetaDto {
        let (primary, total_size, conflict_paths) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            if let Some(&fi_idx) = idx.family_by_name.get(family_name) {
                let fam = &idx.families[fi_idx];
                let mut by_key: HashMap<String, Vec<String>> = HashMap::new();
                for &fi in &fam.face_indices {
                    let f = &idx.faces[fi];
                    let ck = parity::face_portable_key(f.postscript_name.as_deref(), &f.family, &f.style, f.weight);
                    let list = by_key.entry(ck).or_default();
                    if !list.iter().any(|p| activation::norm_path(p) == activation::norm_path(&f.path)) { list.push(f.path.clone()); }
                }
                let mut conflicts: Vec<String> = by_key.into_values().filter(|v| v.len() > 1).flatten().collect();
                conflicts.sort(); conflicts.dedup();
                (Some(idx.faces[fam.primary_face_idx].clone()), fam.total_size, conflicts)
            } else { (None, 0, Vec::new()) }
        };

        let (han_count, charset_total) = primary.as_ref().and_then(|f| {
            let p = f.preview_path.as_deref().unwrap_or(&f.path);
            let cache_key = (p.to_string(), f.face_index);
            if let Ok(g) = self.charset_stats_cache.lock() { if let Some(&c) = g.get(&cache_key) { return Some(c); } }
            let cached = self.cache.lock().unwrap_or_else(|e| e.into_inner()).get_font_bytes(p);
            let owned;
            let data: &[u8] = match cached { Some(ref a) => a.as_slice(), None => { owned = fs::read(p).ok()?; owned.as_slice() } };
            let face = ttf_parser::Face::parse(data, f.face_index).ok()?;
            let (mut total, mut han) = (0u32, 0u32);
            if let Some(cmap) = face.tables().cmap {
                let mut uniq = HashSet::new();
                for sub in cmap.subtables.into_iter().filter(|s| s.is_unicode()) {
                    sub.codepoints(|cp| {
                        if cp > 0x20 && cp != 0x7f && uniq.insert(cp)
                            && ((0x4E00..=0x9FFF).contains(&cp) || (0x3400..=0x4DBF).contains(&cp) || (0x20000..=0x2A6DF).contains(&cp))
                        { han += 1; }
                    });
                }
                total = uniq.len() as u32;
            }
            if let Ok(mut g) = self.charset_stats_cache.lock() { g.insert(cache_key, (han, total)); }
            Some((han, total))
        }).unwrap_or((0, 0));

        let info_files = self.collect_family_info_files(family_name);
        let session_active = self.session_families.read().unwrap_or_else(|e| e.into_inner()).contains(family_name);
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let rating = st.prefs.get("ratings").and_then(|v| v.get(family_name)).and_then(|v| v.as_u64()).map(|v| v.min(5) as u8).unwrap_or(0);
        let mut collections: Vec<String> = st.collections.iter().filter(|(_, v)| v.iter().any(|f| f == family_name)).map(|(k, _)| k.clone()).collect();
        collections.sort();
        let snapshots: Vec<String> = st.snapshots.iter().filter(|sn| sn.entries.iter().any(|e| e.family == family_name)).map(|sn| sn.name.clone()).collect();
        let copyright_override = st.prefs.get("copyrightStatus").and_then(|v| v.get(family_name)).and_then(|v| v.as_str()).map(|s| normalize_copyright_status(s).to_string()).unwrap_or_else(|| "auto".into());
        let copyright_expiry = st.prefs.get("copyrightExpiry").and_then(|v| v.get(family_name)).and_then(|v| v.as_str()).unwrap_or("").to_string();
        let auto_copyright_class = primary.as_ref().map(parity::effective_face_copyright).unwrap_or_else(|| "unknown".into());
        let eff = if copyright_override != "auto" { copyright_override.clone() } else { auto_copyright_class.clone() };
        let copyright_expired = eff == "timelimited" && is_expiry_past(&copyright_expiry);

        FamilyDetailMetaDto {
            family: family_name.to_string(), rating, favorite: st.favorites.contains(family_name),
            note: st.notes.get(family_name).cloned().unwrap_or_default(),
            copyright: primary.as_ref().and_then(|f| f.copyright.clone()).unwrap_or_default(),
            copyright_class: eff, auto_copyright_class, copyright_override, copyright_expiry, copyright_expired,
            license: primary.as_ref().and_then(|f| f.license.clone()).unwrap_or_default(),
            license_url: primary.as_ref().and_then(|f| f.license_url.clone()).unwrap_or_default(),
            license_note: primary.as_ref().and_then(|f| f.license_note.clone()).unwrap_or_default(),
            foundry: primary.as_ref().and_then(|f| f.foundry.clone()).unwrap_or_default(),
            tags: st.tags.get(family_name).cloned().unwrap_or_default(),
            collections, snapshots, info_files, conflict_paths, han_count, charset_total, session_active, total_size,
        }
    }

    pub fn set_family_active(&self, family_name: &str, active: bool) -> Result<bool, String> {
        Ok(self.set_families_active_bulk(&[family_name.to_string()], active)? > 0)
    }

    pub fn set_families_active_bulk(&self, families: &[String], active: bool) -> Result<u32, String> {
        let fam_set: HashSet<&str> = families.iter().map(|s| s.as_str()).collect();
        if fam_set.is_empty() { return Ok(0); }
        let paths: Vec<String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut seen = HashSet::new();
            idx.families.iter().filter(|f| fam_set.contains(f.name.as_str()))
                .flat_map(|f| f.face_indices.iter().map(|&fi| &idx.faces[fi]))
                .filter(|f| (f.deactivatable || active) && seen.insert(f.path.clone()))
                .map(|f| f.path.clone()).collect()
        };
        if paths.is_empty() { return Ok(0); }
        let outcome = {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            let out = activation::sync_batch_detailed(&mut st, &paths, active, true);
            self.save_state(&st)?;
            out
        };
        let succeeded_set: HashSet<&str> = outcome.succeeded.iter().map(|s| s.as_str()).collect();
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            let any_change = idx.faces.iter().any(|f| {
                succeeded_set.contains(f.path.as_str()) && f.active != active
            });
            if any_change {
                for f in Arc::make_mut(&mut idx.faces) {
                    if succeeded_set.contains(f.path.as_str()) { f.active = active; }
                }
                services::fonts::publish_shared(Arc::clone(&idx.faces));
            }
        }
        if active && !outcome.succeeded.is_empty() {
            let now = now_unix_ms();
            if let Ok(mut act) = self.activated_at.write() { for f in families { act.insert(f.clone(), now); } }
        }
        if let Ok(mut sess) = self.session_families.write() { for f in families { sess.remove(f); } }
        activation::batch_error(&outcome.failed, paths.len())?;
        Ok(outcome.succeeded.len() as u32)
    }

    pub fn set_face_active(&self, face_id: &str, active: bool) -> Result<bool, String> {
        let path = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let Some(&fi) = idx.face_by_id.get(face_id) else { return Ok(false); };
            let f = &idx.faces[fi];
            if !f.deactivatable && !active { return Ok(false); }
            f.path.clone()
        };
        { let mut st = self.store.0.lock().map_err(|e| e.to_string())?; activation::sync(&mut st, &path, active, true)?; self.save_state(&st)?; }
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            if idx.faces.iter().any(|f| f.path == path && f.active != active) {
                for f in Arc::make_mut(&mut idx.faces) { if f.path == path { f.active = active; } }
                services::fonts::publish_shared(Arc::clone(&idx.faces));
            }
        }
        Ok(true)
    }

    pub fn set_favorite(&self, family_name: &str, favorite: bool) -> Result<bool, String> { services::curation::set_favorite(&self.store, family_name, favorite)?; Ok(favorite) }
    pub fn set_rating(&self, family_name: &str, stars: u8) -> Result<u8, String> { services::curation::set_rating(&self.store, family_name, stars) }
    pub fn set_family_tags(&self, family_name: &str, tags: &[String]) -> Result<(), String> { services::curation::set_tags(&self.store, family_name, tags) }
    pub fn set_family_note(&self, family_name: &str, note: &str) -> Result<(), String> { services::curation::set_note(&self.store, family_name, note) }

    pub fn add_tag_to_families(&self, families: &[String], tag: &str) -> Result<u32, String> {
        let clean = tag.trim().to_lowercase();
        if clean.is_empty() { return Err("标签名不能为空".into()); }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let mut changed = 0u32;
        for fam in families.iter().map(|s| s.trim()).filter(|s| !s.is_empty()) {
            let entry = st.tags.entry(fam.to_string()).or_default();
            if !entry.iter().any(|t| t == &clean) { entry.push(clean.clone()); changed += 1; }
        }
        self.save_state(&st)?;
        Ok(changed)
    }

    pub fn list_tags(&self) -> Vec<TagCountDto> {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let mut counts: BTreeMap<String, u32> = BTreeMap::new();
        for list in st.tags.values() { for t in list { *counts.entry(t.clone()).or_insert(0) += 1; } }
        counts.into_iter().map(|(name, count)| {
            let meta = st.tag_meta.get(&name);
            TagCountDto { name, count, color: meta.and_then(|m| m.color.clone()).unwrap_or_default(), group: meta.and_then(|m| m.group.clone()).unwrap_or_default() }
        }).collect()
    }

    pub fn list_collections(&self) -> Vec<TagCountDto> {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let mut out: Vec<_> = st.collections.iter().map(|(n, l)| TagCountDto { name: n.clone(), count: l.len() as u32, color: String::new(), group: String::new() }).collect();
        out.sort_by(|a, b| a.name.cmp(&b.name));
        out
    }

    pub fn create_collection(&self, name: &str, families: &[String]) -> Result<(), String> {
        let clean = name.trim();
        if clean.is_empty() { return Err("分组名不能为空".into()); }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let mut seen = HashSet::new();
        let list: Vec<String> = families.iter().map(|f| f.trim()).filter(|f| !f.is_empty() && seen.insert((*f).to_string())).map(str::to_string).collect();
        st.collections.insert(clean.to_string(), list);
        self.save_state(&st)
    }

    pub fn add_families_to_collection(&self, name: &str, families: &[String]) -> Result<u32, String> {
        let clean = name.trim();
        if clean.is_empty() { return Err("分组名不能为空".into()); }
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let entry = st.collections.entry(clean.to_string()).or_default();
        let mut added = 0u32;
        for f in families.iter().map(|s| s.trim()).filter(|s| !s.is_empty()) {
            if !entry.iter().any(|x| x == f) { entry.push(f.to_string()); added += 1; }
        }
        self.save_state(&st)?;
        Ok(added)
    }

    pub fn delete_collection(&self, name: &str) -> Result<(), String> { services::curation::delete_collection(&self.store, name) }
    pub fn apply_collection(&self, name: &str, merge: bool) -> Result<ApplyReportDto, String> {
        let rep = services::snapshot::apply_collection(&self.store, name, if merge { ApplyMode::Merge } else { ApplyMode::Switch })?;
        self.sync_active_flags_from_probe();
        Ok(apply_report_to_dto(rep))
    }

    pub fn list_snapshots(&self) -> Vec<SnapshotSummaryDto> {
        self.store.0.lock().unwrap_or_else(|e| e.into_inner()).snapshots.iter()
            .map(|s| SnapshotSummaryDto { name: s.name.clone(), created_at: s.created_at, entry_count: s.entries.len() as u32 }).collect()
    }
    pub fn create_snapshot(&self, name: &str) -> Result<u32, String> {
        let clean = name.trim();
        let snaps = services::snapshot::create(&self.store, clean, None)?;
        Ok(snaps.iter().find(|s| s.name == clean).map(|s| s.entries.len() as u32).unwrap_or(0))
    }
    pub fn delete_snapshot(&self, name: &str) -> Result<(), String> { services::snapshot::remove(&self.store, name) }
    pub fn apply_snapshot(&self, name: &str, merge: bool) -> Result<ApplyReportDto, String> {
        let rep = services::snapshot::apply_with(&self.store, name, if merge { ApplyMode::Merge } else { ApplyMode::Switch })?;
        self.sync_active_flags_from_probe();
        Ok(apply_report_to_dto(rep))
    }

    pub(crate) fn sync_active_flags_from_probe(&self) {
        let probe = activation::probe();
        let faces_snap = Arc::clone(&self.index.read().unwrap_or_else(|e| e.into_inner()).faces);
        let flags: Vec<bool> = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            faces_snap.iter().map(|f| activation::is_active(&probe, &st, f)).collect()
        };
        drop(faces_snap);
        let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
        if idx.faces.len() == flags.len() && idx.faces.iter().zip(&flags).any(|(f, &a)| f.active != a) {
            for (f, a) in Arc::make_mut(&mut idx.faces).iter_mut().zip(flags) { f.active = a; }
            services::fonts::publish_shared(Arc::clone(&idx.faces));
        }
    }

    pub fn list_trash(&self) -> Vec<TrashEntryDto> {
        let entries: Vec<_> = installer::list_trash().into_iter().map(|e| TrashEntryDto {
            id: e.id, original_path: e.original_path, trashed_path: e.trashed_path, family: e.family, trashed_at: e.trashed_at,
        }).collect();
        self.trash_count.store(entries.len() as u32, Ordering::Relaxed);
        entries
    }

    pub fn trash_families(&self, families: &[String]) -> Result<u32, String> {
        let fam_set: HashSet<&str> = families.iter().map(|s| s.as_str()).collect();
        if fam_set.is_empty() { return Ok(0); }
        let targets: Vec<(String, String)> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut seen = HashSet::new();
            idx.families.iter().filter(|f| fam_set.contains(f.name.as_str()))
                .flat_map(|f| f.face_indices.iter().map(|&fi| &idx.faces[fi]))
                .filter(|f| f.source != FontSource::System && seen.insert(f.path.clone()))
                .map(|f| (f.path.clone(), f.family.clone())).collect()
        };
        if targets.is_empty() { return Ok(0); }
        let (mut moved, mut first_err) = (HashSet::new(), None);
        let all_paths: Vec<String> = targets.iter().map(|(p, _)| p.clone()).collect();
        let linked_snapshot: HashSet<String> = {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            let _ = activation::sync_batch(&mut st, &all_paths, false, true);
            st.linked.clone()
        };
        let mut unlinked_ok: Vec<String> = Vec::new();
        for (path, family) in &targets {
            let was_linked = linked_snapshot.contains(path);
            let res = if was_linked { installer::unlink_quiet(path, family) } else { installer::uninstall_quiet(path, family) };
            match res {
                Ok(_) => {
                    moved.insert(path.clone());
                    if was_linked { unlinked_ok.push(path.clone()); }
                }
                Err(e) => if first_err.is_none() { first_err = Some(e); },
            }
        }
        {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            for p in &unlinked_ok { st.linked.remove(p); }
            let _ = self.save_state(&st);
        }
        if !moved.is_empty() {
            installer::refresh_system_font_cache();
            self.trash_count.store(installer::list_trash().len() as u32, Ordering::Relaxed);
            let remaining = Arc::new(
                self.index.read().unwrap_or_else(|e| e.into_inner())
                    .faces.iter().filter(|f| !moved.contains(&f.path)).cloned().collect::<Vec<_>>()
            );
            services::fonts::publish_shared(Arc::clone(&remaining));
            self.rebuild_index_shared(remaining);
        } else if let Some(e) = first_err { return Err(e); }
        Ok(moved.len() as u32)
    }

    pub fn restore_trash_entry(&self, entry_id: &str) -> Result<bool, String> {
        if let installer::RestoreOutcome::Relinked(path) = installer::restore(entry_id)? {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            st.linked.insert(path);
            self.save_state(&st)?;
        }
        Ok(true)
    }
    pub fn delete_trash_entry(&self, entry_id: &str) -> Result<(), String> { installer::delete_trash_entry(entry_id) }
    pub fn empty_trash(&self) -> Result<(), String> { installer::empty_trash() }

    pub fn import_font_paths(&self, paths: &[String], mode: &str) -> Result<ImportReportDto, String> {
        if paths.is_empty() { return Ok(ImportReportDto::default()); }
        let install_mode = installer::InstallMode::parse(mode)?;
        let library = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            scanner::effective_managed_dir(st.active_library_dir())
        };
        let known: HashSet<String> = self.index.read().unwrap_or_else(|e| e.into_inner()).faces.iter().map(installer::dup_key).collect();
        let result = installer::install(&NullEventSink, paths.to_vec(), &known, install_mode, &library);
        let now = services::now_secs();
        if let Ok(mut st) = self.store.0.lock() {
            if install_mode == installer::InstallMode::Link {
                for face in &result.installed { if !Path::new(&face.path).starts_with(&library) { st.linked.insert(face.path.clone()); } }
            }
            let auto = st.auto_activate_imports && result.installed.len() < 64;
            for face in &result.installed { let _ = activation::sync(&mut st, &face.path, auto, true); st.added.insert(face.path.clone(), now); }
            let _ = self.save_state(&st);
        }
        if !result.installed.is_empty() {
            if let Ok(mut li) = self.last_imported_families.write() {
                li.clear();
                for face in &result.installed { li.insert(face.family.clone()); }
            }
        }
        let (ic, dc, ec) = (result.installed.len() as u32, result.duplicates.len() as u32, result.errors.len() as u32);
        Ok(ImportReportDto { installed_count: ic, duplicate_count: dc, error_count: ec, summary: format!("导入完成：新增 {ic}，跳过重复 {dc}，失败 {ec}") })
    }

    pub fn library_stats(&self) -> LibraryStatsDto {
        let (favorites, snapshot_count) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let favs = (!st.favorites.is_empty()).then(|| st.favorites.clone());
            (favs, st.snapshots.len() as u32)
        };
        let session_set = {
            let s = self.session_families.read().unwrap_or_else(|e| e.into_inner());
            (!s.is_empty()).then(|| s.clone())
        };
        let last_imported_set = {
            let l = self.last_imported_families.read().unwrap_or_else(|e| e.into_inner());
            (!l.is_empty()).then(|| l.clone())
        };
        let (mut active, mut session, mut deact, mut sys, mut last_imp, mut var, mut fav) = (0u32, 0u32, 0u32, 0u32, 0u32, 0u32, 0u32);
        let (total_families, filtered_families, total_faces) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            for fam in &idx.families {
                let any_act = fam.face_indices.iter().any(|&fi| idx.faces[fi].active);
                let all_act = !fam.face_indices.is_empty() && fam.face_indices.iter().all(|&fi| idx.faces[fi].active);
                if session_set.as_ref().is_some_and(|s| s.contains(&fam.name)) { session += 1; } else if any_act { active += 1; }
                if !all_act { deact += 1; }
                if fam.source == "system" { sys += 1; }
                if last_imported_set.as_ref().is_some_and(|l| l.contains(&fam.name)) { last_imp += 1; }
                if fam.is_variable { var += 1; }
                if favorites.as_ref().is_some_and(|f| f.contains(&fam.name)) { fav += 1; }
            }
            (idx.families.len() as u32, idx.filtered_family_indices.len() as u32, idx.faces.len() as u32)
        };
        let (cache_bytes, cache_limit_bytes) = {
            let c = self.cache.lock().unwrap_or_else(|e| e.into_inner());
            (c.total_bytes() as u64, c.total_limit_bytes() as u64)
        };
        LibraryStatsDto {
            total_families, filtered_families, total_faces, active_families: active, session_families: session,
            deactivated_families: deact, system_families: sys, last_imported_families: last_imp,
            variable_families: var, favorite_families: fav, trash_count: self.trash_count.load(Ordering::Relaxed),
            snapshot_count, cache_bytes, cache_limit_bytes, process_rss_bytes: self.current_rss_bytes(),
        }
    }

    #[cfg(windows)]
    fn current_rss_bytes(&self) -> u64 {
        #[repr(C)]
        #[derive(Default)]
        struct Pmc { cb: u32, _pf: u32, _pws: usize, ws: usize, _q1: usize, _q2: usize, _q3: usize, _q4: usize, _pf1: usize, _pf2: usize }
        extern "system" {
            fn GetCurrentProcess() -> *mut core::ffi::c_void;
            fn K32GetProcessMemoryInfo(p: *mut core::ffi::c_void, c: *mut Pmc, cb: u32) -> i32;
        }
        let mut pmc = Pmc { cb: std::mem::size_of::<Pmc>() as u32, ..Default::default() };
        if unsafe { K32GetProcessMemoryInfo(GetCurrentProcess(), &mut pmc, pmc.cb) } != 0 { pmc.ws as u64 } else { 0 }
    }

    #[cfg(not(windows))]
    fn current_rss_bytes(&self) -> u64 {
        let pid = Pid::from_u32(std::process::id());
        let mut sys = self.sys.lock().unwrap_or_else(|e| e.into_inner());
        sys.refresh_processes(ProcessesToUpdate::Some(&[pid]), true);
        sys.process(pid).map(|p| p.memory()).unwrap_or(0)
    }

    #[allow(clippy::too_many_arguments)]
    pub(crate) fn build_raster_key(
        face_id: &str, text: &str, size_px: f32, dpr: f32, max_width_px: u32,
        color_rgba: u32, variation_spec: &str, features_spec: &str,
    ) -> RasterKey {
        RasterKey {
            face_id: face_id.to_string(), text: text.to_string(),
            size_tenth_px: (clamp_finite_f32(size_px, 8.0, 144.0, 32.0) * 10.0).round() as u32,
            dpr_hundredths: (clamp_finite_f32(dpr, 1.0, 4.0, 1.0) * 100.0).round() as u32,
            max_width_px: max_width_px.clamp(24, 4096), color_rgba,
            variation_spec: variation_spec.to_string(), features_spec: features_spec.to_string(),
        }
    }

    #[allow(clippy::too_many_arguments)]
    pub fn try_cached_preview_rgba(
        &self, face_id: &str, text: &str, size_px: f32, dpr: f32, max_width_px: u32,
        color_rgba: u32, variation_spec: &str, features_spec: &str,
    ) -> RasterImageDto {
        let key = Self::build_raster_key(face_id, text, size_px, dpr, max_width_px, color_rgba, variation_spec, features_spec);
        self.cache.lock().unwrap_or_else(|e| e.into_inner()).get(&key).map(bitmap_to_dto).unwrap_or_default()
    }

    #[allow(clippy::too_many_arguments)]
    pub fn render_preview_rgba(
        &self, face_id: &str, text: &str, size_px: f32, dpr: f32, max_width_px: u32,
        color_rgba: u32, variation_spec: &str, features_spec: &str,
    ) -> RasterImageDto {
        let key = Self::build_raster_key(face_id, text, size_px, dpr, max_width_px, color_rgba, variation_spec, features_spec);
        if let Some(hit) = self.cache.lock().unwrap_or_else(|e| e.into_inner()).get(&key) { return bitmap_to_dto(hit); }
        let Some((path, face_index)) = self.face_preview_loc(face_id) else { return RasterImageDto::default(); };
        // Disk I/O strictly OUTSIDE `self.cache.lock()` (I-8).
        let cached = self.cache.lock().unwrap_or_else(|e| e.into_inner()).get_font_bytes(&path);
        let bytes = match cached {
            Some(arc) => arc,
            None => {
                let Ok(raw) = fs::read(&path) else { return RasterImageDto::default(); };
                self.cache.lock().unwrap_or_else(|e| e.into_inner()).insert_font_bytes(path, Arc::new(raw))
            }
        };
        let Some(bmp) = rasterize_text(&bytes, face_index, text, size_px, dpr, max_width_px, color_rgba, variation_spec, features_spec) else {
            return RasterImageDto::default();
        };
        bitmap_to_dto(self.cache.lock().unwrap_or_else(|e| e.into_inner()).insert(key, bmp))
    }

    fn face_preview_loc(&self, face_id: &str) -> Option<(String, u32)> {
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        idx.face_by_id.get(face_id).map(|&fi| {
            let f = &idx.faces[fi];
            (f.preview_path.clone().unwrap_or_else(|| f.path.clone()), f.face_index)
        })
    }

    pub fn set_raster_cache_limit_mb(&self, mb: u32) {
        self.cache.lock().unwrap_or_else(|e| e.into_inner()).set_limit_bytes((mb.clamp(8, 512) as usize) * 1024 * 1024);
    }
    pub fn clear_raster_cache(&self) { self.cache.lock().unwrap_or_else(|e| e.into_inner()).clear(); }
    pub fn trim_idle_cache(&self) -> bool {
        self.cache.lock().unwrap_or_else(|e| e.into_inner())
            .evict_idle_font_files(std::time::Duration::from_secs(IDLE_FONT_FILE_EVICT_SECS))
    }

    pub fn get_charset_codepoints(&self, face_id: &str, max_count: u32) -> Vec<u32> {
        let Some((path, face_index)) = self.face_preview_loc(face_id) else { return Vec::new(); };
        let Ok(data) = fs::read(&path) else { return Vec::new(); };
        let Ok(face) = ttf_parser::Face::parse(&data, face_index) else { return Vec::new(); };
        let mut cps = Vec::new();
        if let Some(cmap) = face.tables().cmap {
            for sub in cmap.subtables.into_iter().filter(|s| s.is_unicode()) {
                sub.codepoints(|cp| if cp > 0x20 && cp != 0x7f { cps.push(cp); });
            }
        }
        cps.sort_unstable(); cps.dedup(); cps.truncate(max_count.clamp(1, 4096) as usize);
        cps
    }

    fn set_pref_val(&self, key: &str, val: serde_json::Value) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if !st.prefs.is_object() { st.prefs = serde_json::Value::Object(serde_json::Map::new()); }
        if let Some(map) = st.prefs.as_object_mut() { map.insert(key.to_string(), val); }
        #[cfg(test)]
        if self.skip_disk_save { return Ok(()); }
        store::save_prefs(&st)
    }

    fn block_on_rt<F: std::future::Future>(fut: F) -> Result<F::Output, String> {
        tokio::runtime::Builder::new_current_thread().enable_all().build().map_err(|e| e.to_string()).map(|rt| rt.block_on(fut))
    }

    pub fn get_ui_scale_pref(&self) -> f64 {
        self.store.0.lock().unwrap_or_else(|e| e.into_inner()).prefs.get("uiScale").and_then(|v| v.as_f64()).unwrap_or(0.0)
    }
    pub fn set_ui_scale_pref(&self, scale: f64) -> Result<(), String> {
        let val = if !scale.is_finite() || scale <= 0.1 { serde_json::Value::Null } else { serde_json::json!(scale.clamp(0.5, 2.0)) };
        self.set_pref_val("uiScale", val)
    }
    pub fn get_theme_pref(&self) -> String { self.get_string_pref("themePref", "system") }
    pub fn set_theme_pref(&self, theme: &str) -> Result<(), String> { self.set_pref_val("themePref", serde_json::json!(theme)) }
    pub fn get_locale_pref(&self) -> String { i18n::normalize_locale(&self.get_string_pref("locale", "zh-CN")).into() }
    pub fn set_locale_pref(&self, locale: &str) -> Result<(), String> { self.set_pref_val("locale", serde_json::json!(i18n::normalize_locale(locale))) }

    pub fn get_settings(&self) -> SettingsDto {
        let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let p = &st.prefs;
        let ps = |k: &str, d: &str| p.get(k).and_then(|v| v.as_str()).unwrap_or(d).to_string();
        let pb = |k: &str, d: bool| p.get(k).and_then(|v| v.as_bool()).unwrap_or(d);
        let pu = |k: &str, lo: u32, hi: u32, d: u32| p.get(k).and_then(|v| v.as_u64()).map(|w| (w as u32).clamp(lo, hi)).unwrap_or(d);
        let import_mode = p.get("importMode").and_then(|v| v.as_str()).filter(|m| matches!(*m, "copy" | "move" | "link")).unwrap_or("copy").to_string();
        SettingsDto {
            library_dir: scanner::effective_managed_dir(st.active_library_dir()).to_string_lossy().into_owned(),
            default_library_dir: scanner::managed_font_dir().to_string_lossy().into_owned(),
            library_dir_enabled: st.library_dir_enabled, library_dirs: st.library_dirs.clone(),
            data_root: store::data_root().to_string_lossy().into_owned(), extra_dirs: st.extra_dirs.clone(),
            auto_activate_imports: st.auto_activate_imports, watch_enabled: st.watch_enabled,
            online_fonts_enabled: st.online_fonts_enabled, affinity_enabled: st.affinity_enabled,
            affinity_deactivate_on_quit: st.affinity_deactivate_on_quit,
            close_to_tray: pb("closeToTray", false), start_minimized: pb("startMinimized", false),
            restore_on_launch: pb("restoreOnLaunch", true),
            focus_app_after_apply: pb("focusAppAfterApply", false),
            reduce_motion: ps("motionPref", "") == "reduced",
            sound_level: ps("soundPref", "subtle"), quickbar_hotkey: ps("quickbarHotkeyLabel", "Alt+`"),
            quickbar_hotkey_opens: pb("quickbarHotkeyOpens", true), text_render_mode: ps("textRenderMode", "freetype"),
            frame_glow: ps("frameGlowMain", "subtle"), frame_glow_quick: ps("frameGlowQuick", "subtle"),
            reduce_transparency: ps("transparencyPref", "") == "reduced", auto_tag_enabled: pb("autoTagEnabled", true),
            update_check_auto: pb("updateCheck", true),
            update_mode: match ps("updateMode", "manual").as_str() { "auto" => "auto".into(), _ => "manual".into() },
            last_update_check: ps("lastUpdateCheck", ""),
            export_fonts: pb("exportFonts", false),
            last_pack_at: ps("lastExportPackAt", ""), detail_panel_width: pu("panelWidth", 280, 680, 348),
            sidebar_width: pu("sidebarWidth", 176, 420, 236), autostart: parity::get_autostart(), import_mode,
        }
    }

    pub fn add_extra_dir(&self, dir: &str) -> Result<bool, String> {
        let clean = dir.trim();
        if clean.is_empty() || !Path::new(clean).is_dir() { return Err(format!("目录不存在：{clean}")); }
        let added = {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            if st.extra_dirs.iter().any(|d| d.eq_ignore_ascii_case(clean)) { false }
            else { st.extra_dirs.push(clean.to_string()); self.save_state(&st)?; true }
        };
        if added { self.restart_watcher_if_enabled(); }
        Ok(added)
    }

    pub fn remove_extra_dir(&self, dir: &str) -> Result<bool, String> {
        let clean = dir.trim();
        let removed = {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            let before = st.extra_dirs.len();
            st.extra_dirs.retain(|d| !d.eq_ignore_ascii_case(clean));
            let changed = st.extra_dirs.len() != before;
            if changed { self.save_state(&st)?; }
            changed
        };
        if removed { self.restart_watcher_if_enabled(); }
        Ok(removed)
    }

    pub fn set_auto_activate_imports(&self, on: bool) -> Result<(), String> { let mut s = self.store.0.lock().map_err(|e| e.to_string())?; s.auto_activate_imports = on; self.save_state(&s) }
    pub fn set_watch_enabled(&self, on: bool) -> Result<(), String> { { let mut s = self.store.0.lock().map_err(|e| e.to_string())?; s.watch_enabled = on; self.save_state(&s)?; } self.restart_watcher_if_enabled(); Ok(()) }
    pub fn set_online_fonts_enabled(&self, on: bool) -> Result<(), String> { let mut s = self.store.0.lock().map_err(|e| e.to_string())?; s.online_fonts_enabled = on; self.save_state(&s) }
    pub fn set_affinity_enabled(&self, on: bool) -> Result<(), String> { let mut s = self.store.0.lock().map_err(|e| e.to_string())?; s.affinity_enabled = on; self.save_state(&s) }
    pub fn set_close_to_tray(&self, on: bool) -> Result<(), String> { self.set_pref_val("closeToTray", serde_json::json!(on)) }
    pub fn set_detail_panel_width(&self, w: u32) -> Result<(), String> { self.set_pref_val("panelWidth", serde_json::json!(w.clamp(280, 680))) }
    pub fn set_sidebar_width(&self, w: u32) -> Result<(), String> { self.set_pref_val("sidebarWidth", serde_json::json!(w.clamp(176, 420))) }

    pub fn check_for_update(force: bool) -> Result<UpdateInfoDto, String> {
        let i = Self::block_on_rt(update::check(force))??;
        Ok(UpdateInfoDto {
            current: i.current,
            latest: i.latest,
            has_update: i.has_update,
            url: i.url,
            notes: i.notes,
            published_at: i.published_at,
            source: i.source,
            setup_url: i.setup_url,
            setup_name: i.setup_name,
            sha256: i.sha256,
            setup_asset_id: i.setup_asset_id,
            can_auto_install: i.can_auto_install,
            install_kind: i.install_kind,
            auto_install_blocked: i.auto_install_blocked,
        })
    }

    pub fn get_update_progress() -> UpdateProgressDto {
        let state = update_progress_store().lock().unwrap_or_else(|e| e.into_inner());
        UpdateProgressDto {
            phase: state.phase.clone(),
            received: state.received,
            total: state.total,
            percent: state.percent,
            error: state.error.clone(),
        }
    }

    pub fn download_update_setup(
        url: &str,
        name: &str,
        sha256: &str,
        asset_id: u64,
    ) -> Result<String, String> {
        {
            let mut st = update_progress_store().lock().unwrap_or_else(|e| e.into_inner());
            st.phase = "download".into();
            st.received = 0;
            st.total = 0;
            st.percent = 0;
            st.error.clear();
        }
        let sink = UpdateProgressSink;
        match update::download_setup(&sink, url, name, sha256, asset_id) {
            Ok(path) => {
                let mut st = update_progress_store().lock().unwrap_or_else(|e| e.into_inner());
                st.phase = "ready".into();
                st.percent = 100;
                st.error.clear();
                Ok(path)
            }
            Err(e) => {
                let mut st = update_progress_store().lock().unwrap_or_else(|e| e.into_inner());
                st.phase = "error".into();
                st.error = e.clone();
                Err(e)
            }
        }
    }

    pub fn install_update_setup(
        path: &str,
        sha256: &str,
        want_version: &str,
        relaunch: bool,
    ) -> Result<(), String> {
        {
            let mut st = update_progress_store().lock().unwrap_or_else(|e| e.into_inner());
            st.phase = "installing".into();
            st.error.clear();
        }
        match update::spawn_silent_install(path, sha256, want_version, relaunch) {
            Ok(()) => Ok(()),
            Err(e) => {
                let mut st = update_progress_store().lock().unwrap_or_else(|e| e.into_inner());
                st.phase = "error".into();
                st.error = e.clone();
                Err(e)
            }
        }
    }

    pub fn launch_manual_update_setup(path: &str, sha256: &str) -> Result<(), String> {
        update::launch_manual_setup(path, sha256)
    }

    pub fn set_import_mode(&self, mode: &str) -> Result<(), String> {
        let norm = match mode.trim().to_ascii_lowercase().as_str() { "copy" => "copy", "move" => "move", "link" => "link", o => return Err(format!("不支持的导入模式：{o}")) };
        self.set_pref_val("importMode", serde_json::json!(norm))
    }

    pub(crate) fn restart_watcher_if_enabled(&self) {
        let (enabled, dirs) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let mut dirs = vec![scanner::effective_managed_dir(st.active_library_dir())];
            dirs.extend(st.extra_dirs.iter().map(PathBuf::from));
            (st.watch_enabled, dirs)
        };
        let mut guard = self.watcher_handle.0.lock().unwrap_or_else(|e| e.into_inner());
        *guard = None;
        if enabled {
            let sink: Arc<dyn EventSink> = Arc::new(DirtyFlagSink(Arc::clone(&self.watcher_dirty)));
            if let Ok(w) = watcher::start(sink, dirs) { *guard = Some(w); }
        }
    }

    pub fn poll_watcher_dirty(&self) -> bool { self.watcher_dirty.swap(false, Ordering::AcqRel) }

    pub fn export_family_zip(&self, family_name: &str, dest_zip: &str) -> Result<String, String> {
        let (primary_path, family_paths) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let fam = &idx.families[*idx.family_by_name.get(family_name).ok_or_else(|| format!("找不到字族：{family_name}"))?];
            (idx.faces[fam.primary_face_idx].path.clone(), fam.face_indices.iter().map(|&fi| idx.faces[fi].path.clone()).collect::<Vec<_>>())
        };
        let r = folder_export::export_folder(Path::new(&primary_path), Path::new(dest_zip), &family_paths)?;
        Ok(format!("已导出 {} 个文件（{:.1} MB）到 {}", r.files, r.zip_bytes as f64 / (1024.0 * 1024.0), r.dest))
    }

    pub fn export_library_pack(&self, dest_path: &str) -> Result<String, String> {
        let (curation, _, _, _) = self.build_curation_json()?;
        let rep = services::pack::export(&self.store, Path::new(dest_path), &curation, &services::now_secs().to_string(), &|_| {})?;
        Ok(format!("字库整包导出完成：{} 个文件，{} 个分卷，总大小 {:.1} MB", rep.files, rep.parts, rep.bytes as f64 / (1024.0 * 1024.0)))
    }

    pub fn import_library_pack(&self, src_path: &str) -> Result<String, String> {
        let rep = services::pack::import(&self.store, Path::new(src_path), &|_| {})?;
        let mut curation_note = "";
        if let Some(ref raw_cur) = rep.curation {
            if !raw_cur.trim().is_empty() {
                self.merge_curation_json_str(raw_cur)?;
                curation_note = "，已合并整理数据";
            }
        }
        let mut extras = Vec::new();
        if !rep.missing_parts.is_empty() {
            let list: Vec<String> = rep.missing_parts.iter().map(|n| format!("part{n}")).collect();
            extras.push(format!("缺少分卷：{}", list.join(", ")));
        }
        if rep.failed > 0 {
            extras.push(format!("{} 个文件失败", rep.failed));
        }
        let suffix = if extras.is_empty() { String::new() } else { format!("（{}）", extras.join("；")) };
        Ok(format!("字库整包导入完成：新增 {} 个文件，跳过 {} 个重复{curation_note}{suffix}", rep.added, rep.skipped))
    }

    pub fn running_design_apps() -> RunningAppsDto {
        #[cfg(target_os = "windows")]
        { let (photoshop, illustrator, coreldraw) = fontmanager_core::procs::targets_running(); RunningAppsDto { photoshop, illustrator, coreldraw } }
        #[cfg(not(target_os = "windows"))]
        { RunningAppsDto::default() }
    }

    pub fn apply_face_to_app(&self, face_id: &str, target_app: &str) -> Result<String, String> {
        self.apply_face_instance_to_app(face_id, target_app, "", "")
    }

    pub fn apply_face_instance_to_app(
        &self,
        face_id: &str,
        target_app: &str,
        instance_name: &str,
        instance_postscript: &str,
    ) -> Result<String, String> {
        let target = adobe::Target::parse(target_app)?;
        let inst_name = instance_name.trim();
        let inst_ps = instance_postscript.trim();
        let (active, path, face_index, base_ps, family, base_label, mut aliases) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let f = &idx.faces[*idx.face_by_id.get(face_id).ok_or("找不到指定的字面")?];
            let aliases: Vec<String> = f
                .localized_names
                .iter()
                .map(|n| n.name.clone())
                .filter(|n| !n.trim().is_empty())
                .collect();
            (
                f.active,
                f.path.clone(),
                f.face_index,
                f.postscript_name.clone().unwrap_or_default(),
                f.family.clone(),
                preferred_display_name(f),
                aliases,
            )
        };
        if !active {
            let _ = self.set_face_active(face_id, true);
        }
        let label = if inst_name.is_empty() {
            base_label
        } else {
            format!("{base_label} {inst_name}")
        };
        let outcome = if inst_name.is_empty() {
            adobe::apply(target, &base_ps, &label, &family, &aliases)?
        } else {
            let hints = parser::fvar_instance_apply_hints(Path::new(&path), face_index, inst_name);
            for fa in &hints.family_aliases {
                if !aliases.iter().any(|x| x.eq_ignore_ascii_case(fa)) {
                    aliases.push(fa.clone());
                }
            }
            let effective_ps = if !inst_ps.is_empty() {
                inst_ps.to_string()
            } else {
                hints.postscript_name.clone().unwrap_or_default()
            };
            let mut extra_ps: Vec<String> = Vec::new();
            let push_extra = |vec: &mut Vec<String>, s: String| {
                if !s.is_empty() && !vec.iter().any(|x| x.eq_ignore_ascii_case(&s)) {
                    vec.push(s);
                }
            };
            if let Some(prefix) = hints.ps_prefix.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
                for st in &hints.style_aliases {
                    let compact: String = st.chars().filter(|c| !c.is_whitespace()).collect();
                    if !compact.is_empty() {
                        push_extra(&mut extra_ps, format!("{prefix}-{compact}"));
                        push_extra(&mut extra_ps, format!("{prefix}{compact}"));
                    }
                }
                if !hints.coordinates.is_empty() {
                    let fmt_coord = |v: f32| -> String {
                        if (v - v.round()).abs() < 0.01 {
                            format!("{}", v.round() as i32)
                        } else {
                            format!("{v:.1}")
                        }
                    };
                    let all_axes: String = hints
                        .coordinates
                        .iter()
                        .map(|c| format!("{}{}", fmt_coord(c.value), c.tag))
                        .collect::<Vec<_>>()
                        .join("_");
                    if !all_axes.is_empty() {
                        push_extra(&mut extra_ps, format!("{prefix}_{all_axes}"));
                    }
                    if let Some(wght) = hints.coordinates.iter().find(|c| c.tag == "wght") {
                        push_extra(&mut extra_ps, format!("{prefix}_{}wght", fmt_coord(wght.value)));
                    }
                }
            }
            adobe::apply_with_style(
                target,
                &effective_ps,
                &label,
                &family,
                &aliases,
                &hints.style_aliases,
                &extra_ps,
            )?
        };
        let applied_ok = outcome == "created" || outcome.starts_with("applied");
        if applied_ok {
            let focus_after = self
                .store
                .0
                .lock()
                .ok()
                .and_then(|st| st.prefs.get("focusAppAfterApply").and_then(|v| v.as_bool()))
                .unwrap_or(false);
            if focus_after {
                let _ = adobe::focus_app(target);
            }
        }
        Ok(match outcome.as_str() {
            "not-running" => format!("目标软件 {target_app} 当前未运行"),
            "no-document" => format!("{target_app} 中没有打开的文档"),
            "font-not-found" => format!("{target_app} 尚未识别到字体「{label}」（如刚启用，请稍候或重启软件）"),
            "app-no-response" => format!("{target_app} 暂时无响应（可能正处于模态弹窗中）"),
            "created" => format!("已在 {target_app} 新建文字图层并应用「{label}」"),
            o if o.starts_with("applied") => format!("已将「{label}」应用到 {target_app} 选中文字（{o}）"),
            o => format!("{target_app} 返回：{o}"),
        })
    }

    pub fn fetch_online_catalogue(&self, force: bool) -> Result<Vec<OnlineFamilyDto>, String> {
        let client = net::client(&*self.store.0.lock().map_err(|e| e.to_string())?)?;
        let resp = Self::block_on_rt(online::fontsource::catalogue(&client, force))??;
        let installed_names: HashSet<String> = self.index.read().unwrap_or_else(|e| e.into_inner()).families.iter().map(|f| f.name.to_ascii_lowercase()).collect();
        Ok(resp.families.into_iter().map(|f| {
            let installed = installed_names.contains(&f.family.to_ascii_lowercase());
            OnlineFamilyDto { id: f.id, family: f.family, category: f.category, license: f.license, variable: f.variable, weight_count: f.weights.len() as u32, subsets: f.subsets.join(", "), installed }
        }).collect())
    }

    pub fn install_online_family(&self, id: &str) -> Result<String, String> {
        let (client, library, auto_activate) = {
            let st = self.store.0.lock().map_err(|e| e.to_string())?;
            (net::client(&st)?, scanner::effective_managed_dir(st.active_library_dir()), st.auto_activate_imports)
        };
        let dl = Self::block_on_rt(online::github::download(&NullEventSink, &client, id, None, true))??;
        let (existing, license_dirs): (HashSet<String>, Vec<String>) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let ex: HashSet<String> = idx.faces.iter().map(|f| f.id.clone()).collect();
            let mut dirs: Vec<String> = idx.faces.iter()
                .filter(|f| f.source != FontSource::System && f.family.eq_ignore_ascii_case(&dl.family))
                .filter_map(|f| Path::new(&f.path).parent().map(|p| p.to_string_lossy().into_owned()))
                .collect();
            dirs.sort(); dirs.dedup();
            (ex, dirs)
        };
        let res = installer::install_online(
            &NullEventSink,
            dl.paths.clone(),
            &existing,
            &dl.family,
            dl.license_path.as_deref(),
            "google-fonts",
            &library,
            &license_dirs,
        );
        online::github::clear_staging(id);
        if !res.installed.is_empty() {
            let now = services::now_secs();
            if let Ok(mut st) = self.store.0.lock() {
                for face in &res.installed { st.added.insert(face.path.clone(), now); }
                if auto_activate && res.installed.len() <= 64 {
                    let paths: Vec<String> = res.installed.iter().map(|f| f.path.clone()).collect();
                    let _ = activation::sync_batch(&mut st, &paths, true, true);
                }
                let _ = self.save_state(&st);
            }
            if let Ok(mut li) = self.last_imported_families.write() {
                li.clear();
                li.insert(dl.family.clone());
            }
        }
        let skipped = res.duplicates.len() + res.system_duplicates;
        if res.installed.is_empty() && skipped == 0 && !res.errors.is_empty() {
            return Err(format!("安装「{}」失败：{}", dl.family, res.errors.join("；")));
        }
        let summary = if res.errors.is_empty() {
            format!("安装 {} 个文件，跳过 {} 个重复", res.installed.len(), skipped)
        } else {
            format!("安装 {} 个文件，跳过 {} 个，{} 个错误", res.installed.len(), skipped, res.errors.len())
        };
        Ok(format!("已下载并导入「{}」（{summary}）", dl.family))
    }

    // ── Local HTTP API & Duplicate Detection ────────────────────────────────

    pub fn get_api_status(&self) -> ApiStatusDto { api_status_to_dto(self.http_api.status()) }
    pub fn set_api_enabled(&self, on: bool) -> Result<ApiStatusDto, String> { self.http_api.set_enabled(on).map(api_status_to_dto) }
    pub fn set_api_port(&self, port: u16) -> Result<ApiStatusDto, String> { self.http_api.set_port(port).map(api_status_to_dto) }
    pub fn set_api_dangerous(&self, on: bool) -> Result<ApiStatusDto, String> { self.http_api.set_dangerous(on).map(api_status_to_dto) }
    pub fn reset_api_token(&self) -> Result<ApiStatusDto, String> { self.http_api.reset_token().map(api_status_to_dto) }

    pub fn scan_library_duplicates(&self) -> Vec<DuplicateGroupDto> {
        let managed_lower = scanner::effective_managed_dir(self.store.0.lock().unwrap_or_else(|e| e.into_inner()).active_library_dir()).to_string_lossy().to_ascii_lowercase();
        struct FE { path: String, file_name: String, family: String, style: String, ps: String, format: String, size: u64, active: bool, managed: bool }
        let mut files: Vec<FE> = Vec::new();
        {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let mut by_path: HashMap<String, usize> = HashMap::new();
            for f in idx.faces.iter().filter(|f| f.source != FontSource::System) {
                let key = f.path.to_ascii_lowercase();
                if let Some(&pos) = by_path.get(&key) { if f.active { files[pos].active = true; } continue; }
                let size = fs::metadata(&f.path).map(|m| m.len()).unwrap_or(f.file_size);
                if size == 0 { continue; }
                by_path.insert(key.clone(), files.len());
                files.push(FE {
                    file_name: Path::new(&f.path).file_name().and_then(|s| s.to_str()).unwrap_or(&f.path).to_string(),
                    path: f.path.clone(), family: preferred_display_name(f), style: f.style.clone(),
                    ps: f.postscript_name.as_deref().unwrap_or("").trim().to_string(),
                    format: format_str(f.format).to_string(), size, active: f.active,
                    managed: f.source == FontSource::Managed || key.starts_with(&managed_lower),
                });
            }
        }
        let make_group = |idxs: &[usize], group_id: String, kind: &str, subtitle: String, reclaim: u64| DuplicateGroupDto {
            group_id, kind: kind.into(), reclaimable_bytes: reclaim, subtitle,
            title: if files[idxs[0]].style.is_empty() { files[idxs[0]].family.clone() } else { format!("{} · {}", files[idxs[0]].family, files[idxs[0]].style) },
            items: idxs.iter().enumerate().map(|(r, &i)| {
                let f = &files[i];
                DuplicateFileDto { path: f.path.clone(), file_name: f.file_name.clone(), family: f.family.clone(), style: f.style.clone(), format: f.format.clone(), file_size: f.size, active: f.active, in_managed: f.managed, recommended_keep: r == 0 }
            }).collect(),
        };

        let (mut groups, mut exact_paths) = (Vec::new(), HashSet::new());
        let mut by_size: HashMap<u64, Vec<usize>> = HashMap::new();
        for (i, f) in files.iter().enumerate() { by_size.entry(f.size).or_default().push(i); }
        let mut by_hash: HashMap<[u8; 32], Vec<usize>> = HashMap::new();
        for idxs in by_size.into_values().filter(|v| v.len() >= 2) {
            for i in idxs { if let Ok(d) = sha256_file(Path::new(&files[i].path)) { by_hash.entry(d).or_default().push(i); } }
        }
        for (d, mut idxs) in by_hash.into_iter().filter(|(_, v)| v.len() >= 2) {
            idxs.sort_by(|&a, &b| files[b].active.cmp(&files[a].active).then_with(|| files[b].managed.cmp(&files[a].managed)).then_with(|| files[a].path.len().cmp(&files[b].path.len())).then_with(|| files[a].path.cmp(&files[b].path)));
            for &i in &idxs { exact_paths.insert(files[i].path.to_ascii_lowercase()); }
            let reclaim = files[idxs[0]].size * (idxs.len() as u64 - 1);
            groups.push(make_group(&idxs, format!("exact:{:02x}{:02x}{:02x}{:02x}", d[0], d[1], d[2], d[3]), "exact", format!("{} 份逐字节完全相同 · 可释放 {}", idxs.len(), format_bytes(reclaim)), reclaim));
        }

        let mut by_face: HashMap<String, Vec<usize>> = HashMap::new();
        for (i, f) in files.iter().enumerate() {
            if exact_paths.contains(&f.path.to_ascii_lowercase()) { continue; }
            let key = if !f.ps.is_empty() { format!("ps:{}", f.ps.to_ascii_lowercase()) } else { format!("fam:{}::{}", f.family.to_ascii_lowercase(), f.style.to_ascii_lowercase()) };
            by_face.entry(key).or_default().push(i);
        }
        for (key, mut idxs) in by_face.into_iter().filter(|(_, v)| v.len() >= 2) {
            idxs.sort_by(|&a, &b| files[b].active.cmp(&files[a].active).then_with(|| files[b].managed.cmp(&files[a].managed)).then_with(|| files[b].size.cmp(&files[a].size)).then_with(|| files[a].path.cmp(&files[b].path)));
            let reclaim: u64 = idxs.iter().skip(1).map(|&i| files[i].size).sum();
            groups.push(make_group(&idxs, format!("face:{key}"), "same_face", format!("{} 份同名同字重（可能为不同版本/格式）· 预计可释放 {}", idxs.len(), format_bytes(reclaim)), reclaim));
        }

        groups.sort_by(|a, b| (a.kind != "exact").cmp(&(b.kind != "exact")).then_with(|| b.reclaimable_bytes.cmp(&a.reclaimable_bytes)).then_with(|| a.title.cmp(&b.title)));
        groups
    }

    pub fn trash_duplicate_files(&self, paths: &[String]) -> Result<u32, String> {
        let mut seen = HashSet::new();
        let (path_to_meta, unique): (HashMap<String, (String, bool)>, Vec<String>) = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let map: HashMap<String, (String, bool)> = idx.faces.iter()
                .map(|f| (activation::norm_path(&f.path), (f.family.clone(), f.source == FontSource::System)))
                .collect();
            let list: Vec<String> = paths.iter().map(|p| p.trim()).filter(|p| {
                if p.is_empty() || activation::is_system_font(p) { return false; }
                let norm = activation::norm_path(p);
                if map.get(&norm).is_some_and(|(_, is_sys)| *is_sys) { return false; }
                seen.insert(norm)
            }).map(str::to_string).collect();
            (map, list)
        };
        if unique.is_empty() { return Ok(0); }
        let linked_snapshot: HashSet<String> = {
            let mut st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let _ = activation::sync_batch(&mut st, &unique, false, true);
            st.linked.clone()
        };
        let mut moved_norms: HashSet<String> = HashSet::new();
        let mut unlinked_ok: Vec<String> = Vec::new();
        for path in &unique {
            let norm = activation::norm_path(path);
            let fam = path_to_meta.get(&norm).map(|(f, _)| f.clone()).unwrap_or_else(|| "Duplicate".into());
            let was_linked = linked_snapshot.contains(path);
            let res = if was_linked { installer::unlink_quiet(path, &fam) } else { installer::uninstall_quiet(path, &fam) };
            if res.is_ok() {
                moved_norms.insert(norm);
                if was_linked { unlinked_ok.push(path.clone()); }
            }
        }
        if !moved_norms.is_empty() {
            installer::refresh_system_font_cache();
            if let Ok(mut st) = self.store.0.lock() {
                for p in &unlinked_ok { st.linked.remove(p); }
                let _ = self.save_state(&st);
            }
            self.trash_count.store(installer::list_trash().len() as u32, Ordering::Relaxed);
            let remaining = Arc::new(
                self.index.read().unwrap_or_else(|e| e.into_inner())
                    .faces.iter().filter(|f| !moved_norms.contains(&activation::norm_path(&f.path))).cloned().collect::<Vec<_>>()
            );
            services::fonts::publish_shared(Arc::clone(&remaining));
            self.rebuild_index_shared(remaining);
        }
        Ok(moved_norms.len() as u32)
    }

    pub fn dedupe_against_system(&self, dry_run: bool) -> Result<SystemDedupeReportDto, String> {
        let lib = scanner::effective_managed_dir(self.store.0.lock().map_err(|e| e.to_string())?.active_library_dir());
        Ok(dedupe_report_to_dto(scanner::dedupe_library(&lib, dry_run)))
    }
    pub fn restore_system_deduped(&self) -> Result<SystemDedupeReportDto, String> {
        let lib = scanner::effective_managed_dir(self.store.0.lock().map_err(|e| e.to_string())?.active_library_dir());
        Ok(dedupe_report_to_dto(scanner::restore_deduped(&lib)))
    }
}

fn script_matches(sc: &str, flt: &str) -> bool {
    sc == flt || match flt {
        "latin" => sc.starts_with("latn"),
        "han" => matches!(sc, "han" | "hani" | "cjk"),
        "kana" => matches!(sc, "kana" | "hira" | "jpan"),
        "korean" => matches!(sc, "korean" | "hang" | "kore"),
        "cyrillic" => sc.starts_with("cyrl"),
        "greek" => sc.starts_with("grek"),
        "arabic" => sc.starts_with("arab"),
        _ => false,
    }
}

fn bitmap_to_dto(b: Arc<RenderedBitmap>) -> RasterImageDto {
    RasterImageDto { width: b.width, height: b.height, baseline_y: b.baseline_y, rgba: b.rgba.clone(), ok: true }
}

fn apply_report_to_dto(r: services::snapshot::ApplyReport) -> ApplyReportDto {
    ApplyReportDto { name: r.snapshot, activated: r.activated as u32, deactivated: r.deactivated as u32, missing: r.missing as u32 }
}

fn dedupe_report_to_dto(r: scanner::DedupeReport) -> SystemDedupeReportDto {
    SystemDedupeReportDto {
        moved: r.moved as u32, failed: r.failed as u32, bytes: r.bytes, dest: r.dest,
        dry_run: r.dry_run, skipped_different: r.skipped_different as u32,
        skipped_partial: r.skipped_partial as u32, samples: r.samples,
    }
}

#[derive(Default)]
struct UpdateProgressState {
    phase: String,
    received: u64,
    total: u64,
    percent: u32,
    error: String,
}

fn update_progress_store() -> &'static Mutex<UpdateProgressState> {
    static STORE: OnceLock<Mutex<UpdateProgressState>> = OnceLock::new();
    STORE.get_or_init(|| {
        Mutex::new(UpdateProgressState {
            phase: "idle".into(),
            ..Default::default()
        })
    })
}

struct UpdateProgressSink;

impl EventSink for UpdateProgressSink {
    fn emit_json(&self, event: &str, payload: serde_json::Value) {
        if event != update::PROGRESS_EVENT {
            return;
        }
        let mut st = update_progress_store().lock().unwrap_or_else(|e| e.into_inner());
        if let Some(p) = payload.get("phase").and_then(|v| v.as_str()) {
            st.phase = p.to_string();
        }
        if let Some(r) = payload.get("received").and_then(|v| v.as_u64()) {
            st.received = r;
        }
        if let Some(t) = payload.get("total").and_then(|v| v.as_u64()) {
            st.total = t;
        }
        if let Some(pct) = payload.get("percent").and_then(|v| v.as_u64()) {
            st.percent = (pct.min(100)) as u32;
        }
        if let Some(err) = payload.get("error").and_then(|v| v.as_str()) {
            st.error = err.to_string();
        } else {
            st.error.clear();
        }
    }
}

fn api_status_to_dto(s: ApiStatus) -> ApiStatusDto {
    ApiStatusDto { enabled: s.enabled, running: s.running, port: s.port, requested_port: s.requested_port, token: s.token, base_url: s.base_url, api_json_path: s.api_json_path, dangerous: s.dangerous }
}

fn sha256_file(path: &Path) -> Result<[u8; 32], std::io::Error> {
    use sha2::{Digest, Sha256};
    use std::io::Read;
    let (mut f, mut h, mut buf) = (fs::File::open(path)?, Sha256::new(), [0u8; 64 * 1024]);
    loop { let n = f.read(&mut buf)?; if n == 0 { break; } h.update(&buf[..n]); }
    let mut out = [0u8; 32]; out.copy_from_slice(&h.finalize()); Ok(out)
}

fn format_bytes(b: u64) -> String {
    if b >= 1024 * 1024 { format!("{:.1} MB", b as f64 / (1024.0 * 1024.0)) }
    else if b >= 1024 { format!("{:.0} KB", b as f64 / 1024.0) }
    else { format!("{b} B") }
}

pub(crate) fn preferred_display_name(face: &FontFace) -> String {
    face.localized_names.iter().find(|n| n.lang.starts_with("zh") && !n.name.trim().is_empty())
        .map(|z| z.name.clone()).unwrap_or_else(|| face.family.clone())
}

pub(crate) fn format_str(fmt: FontFormat) -> &'static str {
    match fmt { FontFormat::Otf => "otf", FontFormat::Ttf => "ttf", FontFormat::Woff => "woff", FontFormat::Woff2 => "woff2", FontFormat::Unknown => "unknown" }
}
pub(crate) fn source_str(src: FontSource) -> &'static str {
    match src { FontSource::System => "system", FontSource::User => "user", FontSource::Managed => "managed" }
}
fn classification_str(cls: Classification) -> &'static str {
    match cls { Classification::Serif => "serif", Classification::Sans => "sans", Classification::Mono => "mono", Classification::Display => "display", Classification::Script => "script", Classification::Unknown => "unknown" }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_face(id: &str, family: &str, style: &str, weight: u16, active: bool, cpy: &str) -> FontFace {
        FontFace {
            id: id.into(), path: format!("C:/Fonts/{id}.ttf"), preview_path: None, face_index: 0,
            family: family.into(), style: style.into(), postscript_name: Some(format!("{family}-{style}")),
            localized_names: Vec::new(), foundry: Some("Test Foundry".into()), license: Some("OFL-1.1".into()),
            license_url: None, copyright: Some("Copyright Test".into()), copyright_class: Some(cpy.into()),
            license_note: Some("Commercial OK".into()), format: FontFormat::Ttf,
            is_variable: weight == 400 && family == "Inter", axes: Vec::new(), instances: Vec::new(), weight, italic: false,
            monospaced: family == "JetBrains Mono",
            classification: if family == "JetBrains Mono" { Classification::Mono } else { Classification::Sans },
            panose: None, s_family_class: None, scripts: Vec::new(), features: Vec::new(), glyph_count: 512,
            incomplete: None, name_fallback: false, file_size: 120_000, source: FontSource::Managed,
            deactivatable: true, active, added_at: Some(1_700_000_000),
        }
    }

    #[test]
    fn groups_and_filters_families_including_copyright_and_meta() {
        let mut st = store::AppState::default();
        st.tags.insert("Inter".into(), vec!["ui".into(), "clean".into()]);
        st.collections.insert("Web".into(), vec!["Inter".into()]);
        let core = FontManagerCore::new_for_test(st);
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
        assert_eq!(core.set_filter(&FilterQueryDto { copyright_filter: "free".into(), nav_mode: "all".into(), sort_by: "name".into(), ..Default::default() }), 1);
        assert_eq!(core.get_family_row(0).name, "Inter");
        assert_eq!(core.set_filter(&FilterQueryDto { nav_mode: "collection:Web".into(), sort_by: "name".into(), ..Default::default() }), 1);
    }

    #[test]
    fn settings_and_watcher_dirty_flag_behave_cleanly() {
        let mut st = store::AppState::default();
        st.auto_activate_imports = true; st.watch_enabled = false; st.online_fonts_enabled = true;
        let core = FontManagerCore::new_for_test(st);
        let s = core.get_settings();
        assert!(s.auto_activate_imports && s.online_fonts_enabled && s.import_mode == "copy" && s.update_mode == "manual");
        assert!(!core.poll_watcher_dirty());
        DirtyFlagSink(Arc::clone(&core.watcher_dirty)).emit_json("fonts:changed", serde_json::Value::Null);
        assert!(core.poll_watcher_dirty());
        assert!(!core.poll_watcher_dirty());
    }

    #[test]
    fn duplicate_scanner_detects_exact_and_same_face_duplicates() {
        let tmp = std::env::temp_dir().join(format!("zfm_dup_test_{}", std::process::id()));
        let _ = fs::remove_dir_all(&tmp); fs::create_dir_all(&tmp).unwrap();
        let (f1, f2, f3, f4) = (tmp.join("alpha_1.ttf"), tmp.join("alpha_2.ttf"), tmp.join("beta_v1.ttf"), tmp.join("beta_v2.ttf"));
        fs::write(&f1, b"IDENTICAL_FONT_BYTES_1234567890").unwrap();
        fs::write(&f2, b"IDENTICAL_FONT_BYTES_1234567890").unwrap();
        fs::write(&f3, b"BETA_VERSION_ONE_SHORT").unwrap();
        fs::write(&f4, b"BETA_VERSION_TWO_LONGER_GLYPH_SET").unwrap();
        let core = FontManagerCore::new_for_test(store::AppState::default());
        let mut a1 = sample_face("a1", "Alpha", "Regular", 400, true, "free"); a1.path = f1.to_string_lossy().into_owned();
        let mut a2 = sample_face("a2", "Alpha", "Regular", 400, false, "free"); a2.path = f2.to_string_lossy().into_owned();
        let mut b1 = sample_face("b1", "Beta", "Bold", 700, false, "free"); b1.path = f3.to_string_lossy().into_owned();
        let mut b2 = sample_face("b2", "Beta", "Bold", 700, false, "free"); b2.path = f4.to_string_lossy().into_owned();
        core.rebuild_index(vec![a1, a2, b1, b2]);
        let groups = core.scan_library_duplicates();
        assert_eq!(groups.len(), 2);
        assert_eq!(groups[0].kind, "exact");
        assert!(groups[0].items[0].recommended_keep && groups[0].items[0].active && !groups[0].items[1].recommended_keep);
        assert_eq!(groups[1].kind, "same_face");
        assert!(groups[1].items[0].recommended_keep && groups[1].items[0].file_size >= groups[1].items[1].file_size);
        let _ = fs::remove_dir_all(&tmp);
    }
}
