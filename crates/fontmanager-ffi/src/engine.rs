//! Single-source-of-truth FontManager runtime state exposed to Qt 6 via `cxx`.

use crate::ffi::{
    FaceSummaryDto, FamilyRowDto, FilterQueryDto, LibraryStatsDto, RasterImageDto, TagCountDto,
    VariationAxisDto,
};
use crate::raster::{rasterize_text, PreviewCache, RasterKey, DEFAULT_CACHE_LIMIT_BYTES};
use fontmanager_core::font_types::{Classification, FontFace, FontFormat, FontSource};
use fontmanager_core::services::scan::{scan_library, ScanSink};
use fontmanager_core::store::{self, Store};
use fontmanager_core::{activation, services};
use std::collections::{BTreeMap, HashMap};
use std::fs;
use std::sync::{Arc, Mutex, RwLock};
use sysinfo::{Pid, ProcessesToUpdate, System};

struct NullScanSink;
impl ScanSink for NullScanSink {
    fn progress(&self, _done: usize, _total: usize) {}
    fn batch(&self, _faces: &[FontFace]) {}
}

#[derive(Clone)]
struct FamilyRecord {
    name: String,
    display_name: String,
    classification: String,
    format: String,
    copyright_class: String,
    source: String,
    face_indices: Vec<usize>,
    primary_face_idx: usize,
    is_variable: bool,
    latest_added_at: u64,
    search_blob: String,
}

struct IndexState {
    faces: Vec<FontFace>,
    face_by_id: HashMap<String, usize>,
    families: Vec<FamilyRecord>,
    filtered_family_indices: Vec<usize>,
    query: FilterQueryDto,
}

impl Default for IndexState {
    fn default() -> Self {
        Self {
            faces: Vec::new(),
            face_by_id: HashMap::new(),
            families: Vec::new(),
            filtered_family_indices: Vec::new(),
            query: FilterQueryDto {
                search: String::new(),
                classification: String::new(),
                nav_mode: "all".into(),
                sort_by: "name".into(),
            },
        }
    }
}

pub struct FontManagerCore {
    store: Store,
    index: RwLock<IndexState>,
    cache: Mutex<PreviewCache>,
    sys: Mutex<System>,
}

impl FontManagerCore {
    pub fn new() -> Self {
        let initial_state = store::load();
        let store = Store(Arc::new(Mutex::new(initial_state)));
        Self {
            store,
            index: RwLock::new(IndexState::default()),
            cache: Mutex::new(PreviewCache::new(DEFAULT_CACHE_LIMIT_BYTES)),
            sys: Mutex::new(System::new()),
        }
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

            families.push(FamilyRecord {
                name,
                display_name,
                classification: classification_str(primary.classification).into(),
                format: format_str(primary.format).into(),
                copyright_class: primary
                    .copyright_class
                    .clone()
                    .unwrap_or_else(|| "unknown".into()),
                source: source_str(primary.source).into(),
                face_indices: idxs,
                primary_face_idx,
                is_variable,
                latest_added_at,
                search_blob,
            });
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
                nav_mode: query.nav_mode.clone(),
                sort_by: query.sort_by.clone(),
            };
        }
        self.recompute_filter()
    }

    fn recompute_filter(&self) -> u32 {
        let (favorites, tags, collections) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            (
                st.favorites.clone(),
                st.tags.clone(),
                st.collections.clone(),
            )
        };

        let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
        let search = idx.query.search.trim().to_lowercase();
        let cls = idx.query.classification.trim().to_lowercase();
        let nav = idx.query.nav_mode.trim().to_string();
        let sort_by = idx.query.sort_by.trim().to_string();

        let mut out: Vec<usize> = idx
            .families
            .iter()
            .enumerate()
            .filter(|(_, fam)| {
                if !cls.is_empty() && fam.classification != cls {
                    return false;
                }
                let nav_ok = match nav.as_str() {
                    "" | "all" => true,
                    "active" => fam.face_indices.iter().any(|&fi| idx.faces[fi].active),
                    "favorites" => favorites.contains(&fam.name),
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
                    if !in_name && !in_tag {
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
            "recent" => out.sort_by(|&a, &b| {
                idx.families[b]
                    .latest_added_at
                    .cmp(&idx.families[a].latest_added_at)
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

        let (favorite, tags) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            (
                st.favorites.contains(&fam.name),
                st.tags.get(&fam.name).cloned().unwrap_or_default(),
            )
        };

        FamilyRowDto {
            name: fam.name.clone(),
            display_name: fam.display_name.clone(),
            classification: fam.classification.clone(),
            format: fam.format.clone(),
            copyright_class: fam.copyright_class.clone(),
            source: fam.source.clone(),
            face_count,
            active_count,
            all_active: face_count > 0 && active_count == face_count,
            any_active: active_count > 0,
            favorite,
            is_variable: fam.is_variable,
            primary_face_id: primary.id.clone(),
            primary_path: primary.path.clone(),
            primary_face_index: primary.face_index,
            tags,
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
                }
            })
            .collect()
    }

    pub fn set_family_active(&self, family_name: &str, active: bool) -> Result<bool, String> {
        let paths: Vec<String> = {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            let Some(fam) = idx.families.iter().find(|f| f.name == family_name) else {
                return Ok(false);
            };
            fam.face_indices
                .iter()
                .filter_map(|&fi| {
                    let f = &idx.faces[fi];
                    if f.deactivatable || active {
                        Some(f.path.clone())
                    } else {
                        None
                    }
                })
                .collect()
        };
        if paths.is_empty() {
            return Ok(false);
        }

        let failed = {
            let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
            let failed = activation::sync_batch(&mut st, &paths, active, true);
            store::save(&st)?;
            failed
        };

        let failed_set: std::collections::HashSet<&str> =
            failed.iter().map(|s| s.as_str()).collect();
        {
            let mut idx = self.index.write().unwrap_or_else(|e| e.into_inner());
            for f in &mut idx.faces {
                if f.family == family_name && !failed_set.contains(f.path.as_str()) {
                    f.active = active;
                }
            }
        }
        activation::batch_error(&failed, paths.len())?;
        Ok(true)
    }

    pub fn set_favorite(&self, family_name: &str, favorite: bool) -> Result<bool, String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        if favorite {
            st.favorites.insert(family_name.to_string());
        } else {
            st.favorites.remove(family_name);
        }
        store::save(&st)?;
        Ok(favorite)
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
            .map(|(name, count)| TagCountDto { name, count })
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
            })
            .collect();
        out.sort_by(|a, b| a.name.cmp(&b.name));
        out
    }

    pub fn library_stats(&self) -> LibraryStatsDto {
        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        let active_families = idx
            .families
            .iter()
            .filter(|fam| fam.face_indices.iter().any(|&fi| idx.faces[fi].active))
            .count() as u32;
        let favorite_families = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            st.favorites.len() as u32
        };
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
            favorite_families,
            cache_bytes,
            cache_limit_bytes,
            process_rss_bytes,
        }
    }

    fn current_rss_bytes(&self) -> u64 {
        let pid = Pid::from_u32(std::process::id());
        let mut sys = self.sys.lock().unwrap_or_else(|e| e.into_inner());
        sys.refresh_processes(ProcessesToUpdate::Some(&[pid]), true);
        sys.process(pid).map(|p| p.memory()).unwrap_or(0)
    }

    pub fn render_preview_rgba(
        &self,
        face_id: &str,
        text: &str,
        size_px: f32,
        dpr: f32,
        max_width_px: u32,
        color_rgba: u32,
        variation_spec: &str,
    ) -> RasterImageDto {
        let key = RasterKey {
            face_id: face_id.to_string(),
            text: text.to_string(),
            size_tenth_px: (size_px.clamp(8.0, 144.0) * 10.0).round() as u32,
            dpr_hundredths: (dpr.clamp(1.0, 4.0) * 100.0).round() as u32,
            max_width_px: max_width_px.clamp(64, 4096),
            color_rgba,
            variation_spec: variation_spec.to_string(),
        };

        if let Some(hit) = self
            .cache
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(&key)
        {
            return RasterImageDto {
                width: hit.width,
                height: hit.height,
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

fn format_str(fmt: FontFormat) -> &'static str {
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

    fn sample_face(id: &str, family: &str, style: &str, weight: u16, active: bool) -> FontFace {
        FontFace {
            id: id.into(),
            path: format!("C:/Fonts/{id}.ttf"),
            preview_path: None,
            face_index: 0,
            family: family.into(),
            style: style.into(),
            postscript_name: Some(format!("{family}-{style}")),
            localized_names: Vec::new(),
            foundry: None,
            license: None,
            license_url: None,
            copyright: None,
            copyright_class: Some("free".into()),
            license_note: None,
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
    fn groups_and_filters_families_without_copying_store() {
        let core = FontManagerCore {
            store: Store(Arc::new(Mutex::new(store::AppState::default()))),
            index: RwLock::new(IndexState::default()),
            cache: Mutex::new(PreviewCache::new(DEFAULT_CACHE_LIMIT_BYTES)),
            sys: Mutex::new(System::new()),
        };
        core.rebuild_index(vec![
            sample_face("f1", "Inter", "Regular", 400, true),
            sample_face("f2", "Inter", "Bold", 700, true),
            sample_face("f3", "JetBrains Mono", "Regular", 400, false),
        ]);

        assert_eq!(core.filtered_family_count(), 2);
        let row0 = core.get_family_row(0);
        assert_eq!(row0.name, "Inter");
        assert_eq!(row0.face_count, 2);
        assert!(row0.all_active);
        assert!(row0.is_variable);

        let mono_count = core.set_filter(&FilterQueryDto {
            search: String::new(),
            classification: "mono".into(),
            nav_mode: "all".into(),
            sort_by: "name".into(),
        });
        assert_eq!(mono_count, 1);
        assert_eq!(core.get_family_row(0).name, "JetBrains Mono");

        let active_count = core.set_filter(&FilterQueryDto {
            search: String::new(),
            classification: String::new(),
            nav_mode: "active".into(),
            sort_by: "name".into(),
        });
        assert_eq!(active_count, 1);
        assert_eq!(core.get_family_row(0).name, "Inter");
    }
}
