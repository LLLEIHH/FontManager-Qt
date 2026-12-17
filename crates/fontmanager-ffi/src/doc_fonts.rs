//! 设计软件文档字体诊断、本地字库联动匹配、替换字体检索与常用映射记忆。
//!
//! 首期接入 Photoshop（`fontmanager_core::ps_doc_fonts`），数据结构与接口按多软件扩展设计，
//! 后续可直接接入 Illustrator 等目标软件。

use crate::engine::{contains_lower, preferred_display_name, source_str, FontManagerCore, IndexState};
use crate::parity::{is_expiry_past, normalize_copyright_status, now_unix_ms};
use fontmanager_core::adobe::{self, Target};
use fontmanager_core::font_types::FontFace;
use fontmanager_core::parser;
use fontmanager_core::ps_doc_fonts::{
    self, normalize_font_key, DocLayerRef, RawDocFontUsage, RawDocScanResult, ReplaceMappingSpec,
    ReplaceTargetSpec,
};
use fontmanager_core::store;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};
use std::path::Path;
use std::time::Duration;

const PREF_DOC_FONT_REPLACEMENTS: &str = "docFontReplacements";
const MAX_SAVED_REPLACEMENTS: usize = 200;

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ReplacementChoiceDto {
    pub face_id: String,
    pub family: String,
    pub display_name: String,
    pub style: String,
    pub postscript_name: String,
    pub instance_name: String,
    pub instance_postscript: String,
    pub variation: String,
    pub weight: u16,
    pub italic: bool,
    pub is_variable: bool,
    pub active: bool,
    pub copyright_class: String,
    pub copyright_expired: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ReplacementFamilyDto {
    pub family: String,
    pub display_name: String,
    pub copyright_class: String,
    pub copyright_expired: bool,
    pub active: bool,
    pub is_variable: bool,
    pub styles: Vec<ReplacementChoiceDto>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LocalMatchDto {
    pub face_id: String,
    pub family: String,
    pub display_name: String,
    pub style: String,
    pub postscript_name: String,
    pub instance_name: String,
    pub instance_postscript: String,
    pub variation: String,
    pub active: bool,
    pub deactivatable: bool,
    pub source: String,
    pub is_variable: bool,
    pub copyright_class: String,
    pub copyright_expired: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct EnrichedDocFontDto {
    pub key: String,
    pub norm_key: String,
    pub postscript_name: String,
    pub font_name: String,
    pub style_name: String,
    pub missing: bool,
    pub layer_count: u32,
    pub range_count: u32,
    pub layers: Vec<DocLayerRef>,
    /// `"inactive_in_library"` | `"active_in_library"` | `"not_in_library"`
    pub local_status: String,
    pub local_match: Option<LocalMatchDto>,
    pub copyright_class: String,
    pub copyright_expired: bool,
    pub remembered_target: Option<ReplacementChoiceDto>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DocFontScanReportDto {
    pub ok: bool,
    pub app: String,
    pub code: String,
    pub error: String,
    pub doc_name: String,
    pub text_layer_count: u32,
    pub smart_object_count: u32,
    pub missing_count: u32,
    pub total_font_count: u32,
    pub activatable_missing_face_ids: Vec<String>,
    pub fonts: Vec<EnrichedDocFontDto>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
struct SavedReplacementEntry {
    pub face_id: String,
    pub family: String,
    #[serde(default)]
    pub style: String,
    #[serde(default)]
    pub postscript_name: String,
    #[serde(default)]
    pub instance_name: String,
    #[serde(default)]
    pub instance_postscript: String,
    #[serde(default)]
    pub updated_at: u64,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ReplaceMappingRequestItem {
    pub from_key: String,
    #[serde(default)]
    pub from_ps: String,
    #[serde(default)]
    pub from_family: String,
    #[serde(default)]
    pub from_style: String,
    pub face_id: String,
    #[serde(default)]
    pub instance_name: String,
    #[serde(default)]
    pub instance_postscript: String,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ReplaceRequestDto {
    #[serde(default = "default_true")]
    pub include_hidden: bool,
    #[serde(default = "default_true")]
    pub unlock_locked: bool,
    #[serde(default = "default_true")]
    pub remember: bool,
    #[serde(default)]
    pub mappings: Vec<ReplaceMappingRequestItem>,
}

fn default_true() -> bool {
    true
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct DocFontReplaceReportDto {
    pub ok: bool,
    pub app: String,
    pub code: String,
    pub error: String,
    pub doc_name: String,
    pub replaced_layers: u32,
    pub replaced_ranges: u32,
    pub skipped_hidden: u32,
    pub skipped_locked: u32,
    pub failed_layers: u32,
    pub activated_targets: u32,
    pub unresolved_targets: Vec<String>,
}

fn format_variation(coords: &[fontmanager_core::font_types::VariationCoordinate]) -> String {
    coords
        .iter()
        .map(|c| {
            if (c.value - c.value.round()).abs() < 0.01 {
                format!("{}={}", c.tag, c.value.round() as i32)
            } else {
                format!("{}={:.1}", c.tag, c.value)
            }
        })
        .collect::<Vec<_>>()
        .join(",")
}

fn infer_weight_from_name(name: &str, fallback: u16) -> u16 {
    let low = name.to_ascii_lowercase();
    if low.contains("thin") || low.contains("hairline") || name.contains("极细") || name.contains("纤细") {
        return 100;
    }
    if low.contains("extralight") || low.contains("extra light") || low.contains("ultralight") || name.contains("特细") {
        return 200;
    }
    if low.contains("light") || name.contains("细体") || name.contains("细") {
        return 300;
    }
    if low.contains("demilight") || low.contains("semilight") {
        return 350;
    }
    if low.contains("medium") || name.contains("中等") || name.contains("中黑") {
        return 500;
    }
    if low.contains("semibold") || low.contains("semi bold") || low.contains("demibold") || name.contains("半粗") || name.contains("中粗") {
        return 600;
    }
    if low.contains("extrabold") || low.contains("extra bold") || low.contains("ultrabold") || name.contains("特粗") {
        return 800;
    }
    if low.contains("black") || low.contains("heavy") || name.contains("极粗") || name.contains("超粗") || name.contains("特黑") {
        return 900;
    }
    if low.contains("bold") || name.contains("粗体") || name.contains("粗") {
        return 700;
    }
    if low.contains("regular") || low.contains("normal") || low.contains("book") || name.contains("常规") || name.contains("标准") {
        return 400;
    }
    fallback
}

fn infer_italic_from_name(name: &str, fallback: bool) -> bool {
    let low = name.to_ascii_lowercase();
    fallback || low.contains("italic") || low.contains("oblique") || name.contains("斜体")
}

fn effective_copyright(
    family_name: &str,
    auto_class: &str,
    cpy_ov: &HashMap<String, String>,
    cpy_exp: &HashMap<String, String>,
) -> (String, bool) {
    let eff = cpy_ov
        .get(family_name)
        .map(|s| normalize_copyright_status(s))
        .filter(|s| *s != "auto")
        .unwrap_or(auto_class)
        .to_string();
    let expired = eff == "timelimited"
        && cpy_exp
            .get(family_name)
            .map(|e| is_expiry_past(e))
            .unwrap_or(false);
    (eff, expired)
}

fn build_family_choices(
    idx: &IndexState,
    fam_idx: usize,
    cpy_ov: &HashMap<String, String>,
    cpy_exp: &HashMap<String, String>,
) -> Vec<ReplacementChoiceDto> {
    let fam = &idx.families[fam_idx];
    let (cpy_class, cpy_expired) = effective_copyright(&fam.name, &fam.copyright_class, cpy_ov, cpy_exp);
    let mut out: Vec<ReplacementChoiceDto> = Vec::new();
    let mut seen_keys: HashSet<String> = HashSet::new();

    for &fi in &fam.face_indices {
        let f = &idx.faces[fi];
        let disp = preferred_display_name(f);
        if f.is_variable && !f.instances.is_empty() {
            for inst in &f.instances {
                let wght = inst
                    .coordinates
                    .iter()
                    .find(|c| c.tag == "wght")
                    .map(|c| c.value.round().clamp(1.0, 1000.0) as u16)
                    .unwrap_or_else(|| infer_weight_from_name(&inst.name, f.weight));
                let ital = inst
                    .coordinates
                    .iter()
                    .find(|c| c.tag == "ital" || c.tag == "slnt")
                    .map(|c| c.value.abs() > 0.01)
                    .unwrap_or_else(|| infer_italic_from_name(&inst.name, f.italic));
                let dedup_key = format!(
                    "vf|{}|{}",
                    f.id,
                    normalize_font_key(&inst.name)
                );
                if !seen_keys.insert(dedup_key) {
                    continue;
                }
                let inst_ps = inst.postscript_name.clone().unwrap_or_default();
                out.push(ReplacementChoiceDto {
                    face_id: f.id.clone(),
                    family: fam.name.clone(),
                    display_name: disp.clone(),
                    style: inst.name.clone(),
                    postscript_name: if !inst_ps.is_empty() {
                        inst_ps.clone()
                    } else {
                        f.postscript_name.clone().unwrap_or_default()
                    },
                    instance_name: inst.name.clone(),
                    instance_postscript: inst_ps,
                    variation: format_variation(&inst.coordinates),
                    weight: wght,
                    italic: ital,
                    is_variable: true,
                    active: f.active,
                    copyright_class: cpy_class.clone(),
                    copyright_expired: cpy_expired,
                });
            }
        } else {
            let dedup_key = format!(
                "st|{}|{}",
                normalize_font_key(&f.style),
                normalize_font_key(f.postscript_name.as_deref().unwrap_or(""))
            );
            if !seen_keys.insert(dedup_key) {
                continue;
            }
            out.push(ReplacementChoiceDto {
                face_id: f.id.clone(),
                family: fam.name.clone(),
                display_name: disp,
                style: f.style.clone(),
                postscript_name: f.postscript_name.clone().unwrap_or_default(),
                instance_name: String::new(),
                instance_postscript: String::new(),
                variation: String::new(),
                weight: f.weight,
                italic: f.italic,
                is_variable: f.is_variable,
                active: f.active,
                copyright_class: cpy_class.clone(),
                copyright_expired: cpy_expired,
            });
        }
    }

    out.sort_by(|a, b| {
        a.weight
            .cmp(&b.weight)
            .then_with(|| a.italic.cmp(&b.italic))
            .then_with(|| a.style.to_lowercase().cmp(&b.style.to_lowercase()))
    });
    out
}

fn match_local_face(
    raw: &RawDocFontUsage,
    idx: &IndexState,
    cpy_ov: &HashMap<String, String>,
    cpy_exp: &HashMap<String, String>,
) -> Option<LocalMatchDto> {
    let want_ps = normalize_font_key(&raw.postscript_name);
    let want_fam = normalize_font_key(&raw.font_name);
    let want_sty = normalize_font_key(&raw.style_name);
    let want_combo = if !want_fam.is_empty() && !want_sty.is_empty() {
        format!("{want_fam}{want_sty}")
    } else {
        String::new()
    };

    let mut best: Option<(u8, LocalMatchDto)> = None;

    let mut consider = |score: u8, cand: LocalMatchDto| {
        let replace = match &best {
            None => true,
            Some((prev_score, prev)) => {
                score > *prev_score || (score == *prev_score && cand.active && !prev.active)
            }
        };
        if replace {
            best = Some((score, cand));
        }
    };

    for (fam_idx, fam) in idx.families.iter().enumerate() {
        let (cpy_class, cpy_expired) =
            effective_copyright(&fam.name, &fam.copyright_class, cpy_ov, cpy_exp);
        let fam_norm = normalize_font_key(&fam.name);
        let disp_norm = normalize_font_key(&fam.display_name);

        for &fi in &fam.face_indices {
            let f = &idx.faces[fi];
            let f_ps = normalize_font_key(f.postscript_name.as_deref().unwrap_or(""));
            let f_sty = normalize_font_key(&f.style);

            let fam_matches = !want_fam.is_empty()
                && (fam_norm == want_fam
                    || disp_norm == want_fam
                    || f.localized_names
                        .iter()
                        .any(|ln| normalize_font_key(&ln.name) == want_fam));

            let make_static = || LocalMatchDto {
                face_id: f.id.clone(),
                family: fam.name.clone(),
                display_name: preferred_display_name(f),
                style: f.style.clone(),
                postscript_name: f.postscript_name.clone().unwrap_or_default(),
                instance_name: String::new(),
                instance_postscript: String::new(),
                variation: String::new(),
                active: f.active,
                deactivatable: f.deactivatable,
                source: source_str(f.source).into(),
                is_variable: f.is_variable,
                copyright_class: cpy_class.clone(),
                copyright_expired: cpy_expired,
            };

            // 1) 精确 PostScript 匹配（静态字面）
            if !want_ps.is_empty() && !f_ps.is_empty() && f_ps == want_ps {
                if !f.is_variable || f.instances.is_empty() || want_sty.is_empty() || f_sty == want_sty {
                    consider(100, make_static());
                }
            }

            // 2) 可变字体预设字重匹配
            if f.is_variable && !f.instances.is_empty() {
                for inst in &f.instances {
                    let inst_ps = inst.postscript_name.as_deref().unwrap_or("");
                    let inst_ps_norm = normalize_font_key(inst_ps);
                    let inst_sty_norm = normalize_font_key(&inst.name);
                    let make_vf = || LocalMatchDto {
                        face_id: f.id.clone(),
                        family: fam.name.clone(),
                        display_name: preferred_display_name(f),
                        style: inst.name.clone(),
                        postscript_name: if !inst_ps.is_empty() {
                            inst_ps.to_string()
                        } else {
                            f.postscript_name.clone().unwrap_or_default()
                        },
                        instance_name: inst.name.clone(),
                        instance_postscript: inst_ps.to_string(),
                        variation: format_variation(&inst.coordinates),
                        active: f.active,
                        deactivatable: f.deactivatable,
                        source: source_str(f.source).into(),
                        is_variable: true,
                        copyright_class: cpy_class.clone(),
                        copyright_expired: cpy_expired,
                    };
                    if !want_ps.is_empty() && !inst_ps_norm.is_empty() && inst_ps_norm == want_ps {
                        consider(98, make_vf());
                    } else if fam_matches && !want_sty.is_empty() && inst_sty_norm == want_sty {
                        consider(92, make_vf());
                    } else if !want_ps.is_empty()
                        && !fam_norm.is_empty()
                        && format!("{fam_norm}{inst_sty_norm}") == want_ps
                    {
                        consider(88, make_vf());
                    }
                }
            }

            // 3) 字族名 + 字重名匹配
            if fam_matches && !want_sty.is_empty() && f_sty == want_sty {
                consider(90, make_static());
            } else if !want_combo.is_empty() && !f_ps.is_empty() && f_ps == want_combo {
                consider(84, make_static());
            } else if fam_matches
                && want_sty.is_empty()
                && (f_sty == "regular" || f.weight == 400 || fam.face_indices.len() == 1)
            {
                consider(70, make_static());
            }
        }
        let _ = fam_idx;
    }

    best.map(|(_, m)| m)
}

fn resolve_remembered_choice(
    entry: &SavedReplacementEntry,
    idx: &IndexState,
    cpy_ov: &HashMap<String, String>,
    cpy_exp: &HashMap<String, String>,
) -> Option<ReplacementChoiceDto> {
    // 优先按 face_id 找，若字库重扫过则按 family + style / instance_name 兜底
    let face_opt: Option<&FontFace> = idx
        .face_by_id
        .get(&entry.face_id)
        .and_then(|&i| idx.faces.get(i))
        .or_else(|| {
            let fam_idx = idx.family_by_name.get(&entry.family)?;
            let want_sty = normalize_font_key(if !entry.instance_name.is_empty() {
                &entry.instance_name
            } else {
                &entry.style
            });
            idx.families[*fam_idx]
                .face_indices
                .iter()
                .map(|&i| &idx.faces[i])
                .find(|f| {
                    if !entry.instance_name.is_empty() {
                        f.is_variable
                            && f.instances
                                .iter()
                                .any(|ins| normalize_font_key(&ins.name) == want_sty)
                    } else {
                        normalize_font_key(&f.style) == want_sty
                            || normalize_font_key(f.postscript_name.as_deref().unwrap_or(""))
                                == normalize_font_key(&entry.postscript_name)
                    }
                })
        });
    let f = face_opt?;
    let fam_idx = *idx.family_by_name.get(&f.family)?;
    let choices = build_family_choices(idx, fam_idx, cpy_ov, cpy_exp);
    if !entry.instance_name.is_empty() {
        let want_inst = normalize_font_key(&entry.instance_name);
        choices
            .into_iter()
            .find(|c| c.face_id == f.id && normalize_font_key(&c.instance_name) == want_inst)
    } else {
        choices.into_iter().find(|c| c.face_id == f.id && c.instance_name.is_empty())
    }
}

fn load_saved_replacements(prefs: &serde_json::Value) -> HashMap<String, SavedReplacementEntry> {
    prefs
        .get(PREF_DOC_FONT_REPLACEMENTS)
        .and_then(|v| serde_json::from_value::<HashMap<String, SavedReplacementEntry>>(v.clone()).ok())
        .unwrap_or_default()
}

fn pref_string_map(prefs: &serde_json::Value, key: &str) -> HashMap<String, String> {
    prefs
        .get(key)
        .and_then(|v| v.as_object())
        .map(|obj| {
            obj.iter()
                .filter_map(|(k, v)| v.as_str().map(|s| (k.clone(), s.to_string())))
                .collect()
        })
        .unwrap_or_default()
}

fn build_replace_target_spec(
    f: &FontFace,
    inst_name: &str,
    inst_ps: &str,
) -> ReplaceTargetSpec {
    let base_label = preferred_display_name(f);
    let mut aliases: Vec<String> = f
        .localized_names
        .iter()
        .map(|n| n.name.clone())
        .filter(|n| !n.trim().is_empty())
        .collect();
    let base_ps = f.postscript_name.clone().unwrap_or_default();

    if inst_name.is_empty() {
        return ReplaceTargetSpec {
            postscript: base_ps,
            label: if f.style.is_empty() {
                base_label
            } else {
                format!("{base_label} {}", f.style)
            },
            family: f.family.clone(),
            aliases,
            style_aliases: Vec::new(),
            extra_postscripts: Vec::new(),
        };
    }

    let hints = parser::fvar_instance_apply_hints(Path::new(&f.path), f.face_index, inst_name);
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
    ReplaceTargetSpec {
        postscript: effective_ps,
        label: format!("{base_label} {inst_name}"),
        family: f.family.clone(),
        aliases,
        style_aliases: hints.style_aliases,
        extra_postscripts: extra_ps,
    }
}

impl FontManagerCore {
    /// 扫描目标设计软件活动文档中使用的全部字体，结合本地字库补充「本地已有未启用」「版权状态」与「上次替换记忆」。
    pub fn scan_app_document_fonts(&self, target_app: &str) -> Result<String, String> {
        let app = target_app.trim().to_ascii_lowercase();
        let raw = match app.as_str() {
            "photoshop" => ps_doc_fonts::scan_photoshop_document_fonts()?,
            "illustrator" => {
                let rep = DocFontScanReportDto {
                    ok: false,
                    app,
                    code: "unsupported-app".into(),
                    error: "Illustrator 文档字体检测将在后续版本支持".into(),
                    doc_name: String::new(),
                    text_layer_count: 0,
                    smart_object_count: 0,
                    missing_count: 0,
                    total_font_count: 0,
                    activatable_missing_face_ids: Vec::new(),
                    fonts: Vec::new(),
                };
                return serde_json::to_string(&rep).map_err(|e| e.to_string());
            }
            other => return Err(format!("不支持的设计软件：{other}")),
        };
        let report = self.enrich_doc_scan_report(&app, raw);
        serde_json::to_string(&report).map_err(|e| e.to_string())
    }

    pub(crate) fn enrich_doc_scan_report(&self, app: &str, raw: RawDocScanResult) -> DocFontScanReportDto {
        if !raw.ok {
            return DocFontScanReportDto {
                ok: false,
                app: app.to_string(),
                code: raw.code,
                error: raw.error,
                doc_name: raw.doc_name,
                text_layer_count: 0,
                smart_object_count: 0,
                missing_count: 0,
                total_font_count: 0,
                activatable_missing_face_ids: Vec::new(),
                fonts: Vec::new(),
            };
        }

        let (cpy_ov, cpy_exp, saved_map) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            (
                pref_string_map(&st.prefs, "copyrightStatus"),
                pref_string_map(&st.prefs, "copyrightExpiry"),
                load_saved_replacements(&st.prefs),
            )
        };

        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        let mut missing_count = 0u32;
        let mut activatable_ids: Vec<String> = Vec::new();
        let mut seen_act: HashSet<String> = HashSet::new();
        let mut enriched: Vec<EnrichedDocFontDto> = Vec::with_capacity(raw.fonts.len());

        for f in raw.fonts {
            if f.missing {
                missing_count += 1;
            }
            let local_match = match_local_face(&f, &idx, &cpy_ov, &cpy_exp);
            let local_status = match &local_match {
                Some(m) if !m.active => {
                    if f.missing && seen_act.insert(m.face_id.clone()) {
                        activatable_ids.push(m.face_id.clone());
                    }
                    "inactive_in_library".to_string()
                }
                Some(_) => "active_in_library".to_string(),
                None => "not_in_library".to_string(),
            };
            let (copyright_class, copyright_expired) = match &local_match {
                Some(m) => (m.copyright_class.clone(), m.copyright_expired),
                None => ("unknown".to_string(), false),
            };
            let norm_key = {
                let k = normalize_font_key(&f.key);
                if !k.is_empty() {
                    k
                } else {
                    normalize_font_key(&format!("{}::{}", f.font_name, f.style_name))
                }
            };
            let remembered_target = saved_map
                .get(&norm_key)
                .or_else(|| {
                    let alt = normalize_font_key(&f.postscript_name);
                    if !alt.is_empty() { saved_map.get(&alt) } else { None }
                })
                .and_then(|entry| resolve_remembered_choice(entry, &idx, &cpy_ov, &cpy_exp));

            enriched.push(EnrichedDocFontDto {
                key: f.key,
                norm_key,
                postscript_name: f.postscript_name,
                font_name: f.font_name,
                style_name: f.style_name,
                missing: f.missing,
                layer_count: f.layer_count,
                range_count: f.range_count,
                layers: f.layers,
                local_status,
                local_match,
                copyright_class,
                copyright_expired,
                remembered_target,
            });
        }

        let total_font_count = enriched.len() as u32;
        DocFontScanReportDto {
            ok: true,
            app: app.to_string(),
            code: "ok".into(),
            error: String::new(),
            doc_name: raw.doc_name,
            text_layer_count: raw.text_layer_count,
            smart_object_count: raw.smart_object_count,
            missing_count,
            total_font_count,
            activatable_missing_face_ids: activatable_ids,
            fonts: enriched,
        }
    }

    /// 在目标设计软件中选中定位指定图层（并按需切至前台）。
    pub fn locate_app_document_layer(&self, target_app: &str, layer_id: i32) -> Result<String, String> {
        let app = target_app.trim().to_ascii_lowercase();
        if app != "photoshop" {
            return Err(format!("暂不支持在 {app} 中定位图层"));
        }
        let res = ps_doc_fonts::locate_photoshop_layer(layer_id)?;
        if res.ok {
            let _ = adobe::focus_app(Target::Photoshop);
        }
        serde_json::to_string(&res).map_err(|e| e.to_string())
    }

    /// 一键启用本地字库中匹配到的缺失字体（按 face_id 列表），并短暂等待系统字体广播生效。
    pub fn activate_doc_missing_fonts(&self, face_ids: &[String]) -> Result<u32, String> {
        let mut activated = 0u32;
        let mut seen: HashSet<&str> = HashSet::new();
        for fid in face_ids {
            let id = fid.trim();
            if id.is_empty() || !seen.insert(id) {
                continue;
            }
            if self.set_face_active(id, true)? {
                activated += 1;
            }
        }
        if activated > 0 {
            std::thread::sleep(Duration::from_millis(500));
        }
        Ok(activated)
    }

    /// 批量替换设计文档中的字体：自动启用未激活的目标替换字，支持新启字体的短暂重试与常用替换记忆。
    pub fn replace_app_document_fonts(
        &self,
        target_app: &str,
        request_json: &str,
    ) -> Result<String, String> {
        let app = target_app.trim().to_ascii_lowercase();
        if app != "photoshop" {
            return Err(format!("暂不支持在 {app} 中批量替换字体"));
        }
        let req: ReplaceRequestDto =
            serde_json::from_str(request_json).map_err(|e| format!("无效的替换请求: {e}"))?;
        if req.mappings.is_empty() {
            let empty = DocFontReplaceReportDto {
                ok: true,
                app,
                code: "ok".into(),
                error: String::new(),
                doc_name: String::new(),
                replaced_layers: 0,
                replaced_ranges: 0,
                skipped_hidden: 0,
                skipped_locked: 0,
                failed_layers: 0,
                activated_targets: 0,
                unresolved_targets: Vec::new(),
            };
            return serde_json::to_string(&empty).map_err(|e| e.to_string());
        }

        // 1) 构造每个映射的 ReplaceMappingSpec，并找出需要自动启用的目标字面
        let mut specs: Vec<ReplaceMappingSpec> = Vec::with_capacity(req.mappings.len());
        let mut to_activate: Vec<String> = Vec::new();
        let mut seen_act: HashSet<String> = HashSet::new();
        let mut to_remember: Vec<(String, SavedReplacementEntry)> = Vec::new();
        let now_ms = now_unix_ms();

        {
            let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
            for m in &req.mappings {
                let &fi = idx
                    .face_by_id
                    .get(&m.face_id)
                    .ok_or_else(|| format!("找不到目标替换字体（id={}）", m.face_id))?;
                let f = &idx.faces[fi];
                if !f.active && seen_act.insert(f.id.clone()) {
                    to_activate.push(f.id.clone());
                }
                let inst_name = m.instance_name.trim();
                let inst_ps = m.instance_postscript.trim();
                let target_spec = build_replace_target_spec(f, inst_name, inst_ps);
                specs.push(ReplaceMappingSpec {
                    from_key: m.from_key.clone(),
                    from_ps: m.from_ps.clone(),
                    from_family: m.from_family.clone(),
                    from_style: m.from_style.clone(),
                    target: target_spec,
                });

                let norm_from = {
                    let k = normalize_font_key(&m.from_key);
                    if !k.is_empty() {
                        k
                    } else {
                        normalize_font_key(&format!("{}::{}", m.from_family, m.from_style))
                    }
                };
                if !norm_from.is_empty() {
                    to_remember.push((
                        norm_from,
                        SavedReplacementEntry {
                            face_id: f.id.clone(),
                            family: f.family.clone(),
                            style: if !inst_name.is_empty() {
                                inst_name.to_string()
                            } else {
                                f.style.clone()
                            },
                            postscript_name: if !inst_ps.is_empty() {
                                inst_ps.to_string()
                            } else {
                                f.postscript_name.clone().unwrap_or_default()
                            },
                            instance_name: inst_name.to_string(),
                            instance_postscript: inst_ps.to_string(),
                            updated_at: now_ms,
                        },
                    ));
                }
            }
        }

        // 2) 若有目标字未启用，自动先激活并短暂等待 Photoshop 刷入系统字体列表
        let mut activated_targets = 0u32;
        for fid in &to_activate {
            if self.set_face_active(fid, true)? {
                activated_targets += 1;
            }
        }
        if activated_targets > 0 {
            std::thread::sleep(Duration::from_millis(500));
        }

        let history_label = if specs.len() == 1 {
            format!("替换字体: {} → {}", specs[0].from_key, specs[0].target.label)
        } else {
            format!("FontManager 批量替换 {} 项字体", specs.len())
        };

        // 3) 执行批量替换；若刚激活了字体且 PS 尚未识别部分目标，重试最多 3 次
        let mut pending_specs = specs;
        let mut total_layers = 0u32;
        let mut total_ranges = 0u32;
        let mut total_skipped_hidden = 0u32;
        let mut total_skipped_locked = 0u32;
        let mut total_failed = 0u32;
        let mut last_doc_name = String::new();
        let mut final_ok = true;
        let mut final_code = "ok".to_string();
        let mut final_error = String::new();
        let mut final_unresolved: Vec<String> = Vec::new();

        let max_attempts = if activated_targets > 0 { 4 } else { 1 };
        for attempt in 0..max_attempts {
            let res = ps_doc_fonts::replace_photoshop_document_fonts(
                &pending_specs,
                req.include_hidden,
                req.unlock_locked,
                &history_label,
            )?;
            if !res.doc_name.is_empty() {
                last_doc_name = res.doc_name.clone();
            }
            if !res.ok && res.code != "target-font-not-found" {
                final_ok = false;
                final_code = res.code;
                final_error = res.error;
                final_unresolved = res.unresolved_targets;
                break;
            }
            total_layers += res.replaced_layers;
            total_ranges += res.replaced_ranges;
            total_skipped_hidden += res.skipped_hidden;
            total_skipped_locked += res.skipped_locked;
            total_failed += res.failed_layers;
            final_unresolved = res.unresolved_targets;

            if final_unresolved.is_empty() {
                final_ok = true;
                final_code = "ok".into();
                break;
            }
            if attempt + 1 < max_attempts {
                let unres_set: HashSet<&str> = final_unresolved.iter().map(String::as_str).collect();
                pending_specs.retain(|s| unres_set.contains(s.from_key.as_str()));
                if pending_specs.is_empty() {
                    break;
                }
                std::thread::sleep(Duration::from_millis(750));
            } else if total_layers == 0 {
                final_ok = false;
                final_code = "target-font-not-found".into();
            }
        }

        // 4) 记住本次成功解析的替换映射，便于下次自动预填
        if req.remember && final_ok && !to_remember.is_empty() {
            let unres_norm: HashSet<String> = final_unresolved
                .iter()
                .map(|k| normalize_font_key(k))
                .collect();
            let filtered: Vec<(String, SavedReplacementEntry)> = to_remember
                .into_iter()
                .filter(|(k, _)| !unres_norm.contains(k))
                .collect();
            if !filtered.is_empty() {
                let _ = self.save_replacement_history(&filtered);
            }
        }

        // 5) 遵循设置「应用字体后自动切换至目标软件」
        if final_ok && total_layers > 0 {
            let focus_after = self
                .store
                .0
                .lock()
                .ok()
                .and_then(|st| st.prefs.get("focusAppAfterApply").and_then(|v| v.as_bool()))
                .unwrap_or(false);
            if focus_after {
                let _ = adobe::focus_app(Target::Photoshop);
            }
        }

        let report = DocFontReplaceReportDto {
            ok: final_ok,
            app,
            code: final_code,
            error: final_error,
            doc_name: last_doc_name,
            replaced_layers: total_layers,
            replaced_ranges: total_ranges,
            skipped_hidden: total_skipped_hidden,
            skipped_locked: total_skipped_locked,
            failed_layers: total_failed,
            activated_targets,
            unresolved_targets: final_unresolved,
        };
        serde_json::to_string(&report).map_err(|e| e.to_string())
    }

    fn save_replacement_history(&self, items: &[(String, SavedReplacementEntry)]) -> Result<(), String> {
        let mut st = self.store.0.lock().map_err(|e| e.to_string())?;
        let mut map = load_saved_replacements(&st.prefs);
        for (k, v) in items {
            map.insert(k.clone(), v.clone());
        }
        if map.len() > MAX_SAVED_REPLACEMENTS {
            let mut entries: Vec<(String, SavedReplacementEntry)> = map.into_iter().collect();
            entries.sort_by(|a, b| b.1.updated_at.cmp(&a.1.updated_at));
            entries.truncate(MAX_SAVED_REPLACEMENTS);
            map = entries.into_iter().collect();
        }
        if !st.prefs.is_object() {
            st.prefs = serde_json::json!({});
        }
        if let Some(obj) = st.prefs.as_object_mut() {
            obj.insert(
                PREF_DOC_FONT_REPLACEMENTS.to_string(),
                serde_json::to_value(&map).map_err(|e| e.to_string())?,
            );
        }
        #[cfg(test)]
        if self.skip_disk_save {
            return Ok(());
        }
        store::save_prefs(&st)
    }

    /// 供文档替换弹窗行内选字器使用的极速本地字体检索（支持中文名 / 字族 / PostScript / 分组与标签筛选 / 展开全部静与可变字重）。
    pub fn search_replacement_fonts(&self, query: &str, scope: &str, limit: u32) -> String {
        let q = query.trim().to_lowercase();
        let sc = scope.trim();
        let cap = (limit as usize).clamp(1, 100);

        let (favs, col_members, tag_map, cpy_ov, cpy_exp) = {
            let st = self.store.0.lock().unwrap_or_else(|e| e.into_inner());
            let col_set: Option<HashSet<String>> = sc
                .strip_prefix("collection:")
                .map(|cname| {
                    st.collections
                        .get(cname)
                        .map(|v| v.iter().cloned().collect())
                        .unwrap_or_default()
                });
            (
                st.favorites.clone(),
                col_set,
                if sc.starts_with("tag:") {
                    Some(st.tags.clone())
                } else {
                    None
                },
                pref_string_map(&st.prefs, "copyrightStatus"),
                pref_string_map(&st.prefs, "copyrightExpiry"),
            )
        };
        let want_tag = sc.strip_prefix("tag:");

        let idx = self.index.read().unwrap_or_else(|e| e.into_inner());
        let mut scored: Vec<(i32, usize)> = Vec::new();

        for (fi_idx, fam) in idx.families.iter().enumerate() {
            let any_active = fam.face_indices.iter().any(|&i| idx.faces[i].active);
            let is_fav = favs.contains(&fam.name);

            // 按左侧分组 / 标签 / 收藏 / 已启用过滤
            if sc == "favorites" && !is_fav {
                continue;
            }
            if sc == "active" && !any_active {
                continue;
            }
            if let Some(ref members) = col_members {
                if !members.contains(&fam.name) {
                    continue;
                }
            }
            if let (Some(tag_name), Some(ref tmap)) = (want_tag, &tag_map) {
                let has_tag = tmap
                    .get(&fam.name)
                    .map(|tags| tags.iter().any(|t| t == tag_name))
                    .unwrap_or(false);
                if !has_tag {
                    continue;
                }
            }

            if q.is_empty() {
                let mut score = 0i32;
                if any_active { score += 40; }
                if is_fav { score += 30; }
                let (eff_cpy, _) = effective_copyright(&fam.name, &fam.copyright_class, &cpy_ov, &cpy_exp);
                if eff_cpy == "free_commercial" { score += 20; }
                if fam.face_indices.len() > 1 || fam.preset_count > 1 { score += 10; }
                scored.push((score, fi_idx));
                continue;
            }

            let name_lo = fam.name.to_lowercase();
            let disp_lo = &fam.display_name_lower;
            let mut score = -1i32;
            if *disp_lo == q || name_lo == q {
                score = 200;
            } else if disp_lo.starts_with(&q) || name_lo.starts_with(&q) {
                score = 150;
            } else if contains_lower(disp_lo, &q) || contains_lower(&name_lo, &q) {
                score = 110;
            } else if contains_lower(&fam.search_blob, &q) {
                score = 70;
            } else if fam.face_indices.iter().any(|&i| {
                idx.faces[i]
                    .postscript_name
                    .as_deref()
                    .map(|p| contains_lower(p, &q))
                    .unwrap_or(false)
            }) {
                score = 80;
            }

            if score >= 0 {
                if any_active { score += 15; }
                if is_fav { score += 8; }
                scored.push((score, fi_idx));
            }
        }

        scored.sort_by(|a, b| {
            b.0.cmp(&a.0)
                .then_with(|| idx.families[a.1].display_name_lower.cmp(&idx.families[b.1].display_name_lower))
        });
        scored.truncate(cap);

        let rows: Vec<ReplacementFamilyDto> = scored
            .into_iter()
            .filter_map(|(_, fam_idx)| {
                let styles = build_family_choices(&idx, fam_idx, &cpy_ov, &cpy_exp);
                if styles.is_empty() {
                    return None;
                }
                let fam = &idx.families[fam_idx];
                let (cpy_class, cpy_expired) =
                    effective_copyright(&fam.name, &fam.copyright_class, &cpy_ov, &cpy_exp);
                let any_active = styles.iter().any(|s| s.active);
                Some(ReplacementFamilyDto {
                    family: fam.name.clone(),
                    display_name: fam.display_name.clone(),
                    copyright_class: cpy_class,
                    copyright_expired: cpy_expired,
                    active: any_active,
                    is_variable: fam.is_variable,
                    styles,
                })
            })
            .collect();

        serde_json::to_string(&rows).unwrap_or_else(|_| "[]".into())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use fontmanager_core::font_types::{
        Classification, FontFormat, FontSource, LocalizedName, VariationAxis, VariationCoordinate,
        VariationInstance,
    };

    fn make_test_core() -> FontManagerCore {
        let mut st = store::AppState::default();
        st.prefs = serde_json::json!({
            "copyrightStatus": {
                "MiSans": "free_commercial"
            }
        });
        st.collections.insert("电商主图".into(), vec!["Source Han Sans SC".into()]);
        st.tags.insert("MiSans".into(), vec!["无衬线".into()]);
        let core = FontManagerCore::new_for_test(st);
        let faces = vec![
            FontFace {
                id: "misans-reg".into(),
                path: "C:/Fonts/MiSans-Regular.ttf".into(),
                preview_path: None,
                face_index: 0,
                family: "MiSans".into(),
                style: "Regular".into(),
                postscript_name: Some("MiSans-Regular".into()),
                localized_names: vec![],
                foundry: Some("Xiaomi".into()),
                license: Some("Free".into()),
                license_url: None,
                copyright: None,
                copyright_class: Some("free_commercial".into()),
                license_note: None,
                format: FontFormat::Ttf,
                is_variable: false,
                axes: vec![],
                instances: vec![],
                weight: 400,
                italic: false,
                monospaced: false,
                classification: Classification::Sans,
                panose: None,
                s_family_class: None,
                scripts: vec!["Hans".into()],
                features: vec![],
                glyph_count: 8000,
                incomplete: None,
                name_fallback: false,
                file_size: 4_000_000,
                source: FontSource::Managed,
                deactivatable: true,
                active: false, // 本地已有但未启用
                added_at: Some(1_700_000_000),
            },
            FontFace {
                id: "shs-vf".into(),
                path: "C:/Fonts/SourceHanSansSC-VF.ttf".into(),
                preview_path: None,
                face_index: 0,
                family: "Source Han Sans SC".into(),
                style: "Regular".into(),
                postscript_name: Some("SourceHanSansSC-Regular".into()),
                localized_names: vec![LocalizedName {
                    lang: "zh-CN".into(),
                    name: "思源黑体 CN".into(),
                }],
                foundry: Some("Adobe".into()),
                license: Some("OFL-1.1".into()),
                license_url: None,
                copyright: None,
                copyright_class: Some("free_commercial".into()),
                license_note: None,
                format: FontFormat::Ttf,
                is_variable: true,
                axes: vec![VariationAxis {
                    tag: "wght".into(),
                    min: 250.0,
                    default: 400.0,
                    max: 900.0,
                }],
                instances: vec![
                    VariationInstance {
                        name: "Regular".into(),
                        postscript_name: Some("SourceHanSansSC-Regular".into()),
                        coordinates: vec![VariationCoordinate { tag: "wght".into(), value: 400.0 }],
                    },
                    VariationInstance {
                        name: "Bold".into(),
                        postscript_name: Some("SourceHanSansSC-Bold".into()),
                        coordinates: vec![VariationCoordinate { tag: "wght".into(), value: 700.0 }],
                    },
                ],
                weight: 400,
                italic: false,
                monospaced: false,
                classification: Classification::Sans,
                panose: None,
                s_family_class: None,
                scripts: vec!["Hans".into()],
                features: vec![],
                glyph_count: 15000,
                incomplete: None,
                name_fallback: false,
                file_size: 16_000_000,
                source: FontSource::Managed,
                deactivatable: true,
                active: true,
                added_at: Some(1_700_000_000),
            },
        ];
        core.rebuild_index(faces);
        core
    }

    #[test]
    fn enrich_matches_inactive_local_font_and_remembered_replacement() {
        let core = make_test_core();
        core.save_replacement_history(&[(
            normalize_font_key("MiSans-Regular"),
            SavedReplacementEntry {
                face_id: "shs-vf".into(),
                family: "Source Han Sans SC".into(),
                style: "Regular".into(),
                postscript_name: "SourceHanSansSC-Regular".into(),
                instance_name: "Regular".into(),
                instance_postscript: "SourceHanSansSC-Regular".into(),
                updated_at: 123456,
            },
        )])
        .unwrap();

        let raw = RawDocScanResult {
            ok: true,
            code: "ok".into(),
            error: String::new(),
            doc_name: "poster.psd".into(),
            text_layer_count: 3,
            smart_object_count: 1,
            fonts: vec![
                RawDocFontUsage {
                    key: "MiSans-Regular".into(),
                    postscript_name: "MiSans-Regular".into(),
                    font_name: "MiSans".into(),
                    style_name: "Regular".into(),
                    missing: true,
                    layer_count: 2,
                    range_count: 3,
                    layers: vec![],
                },
                RawDocFontUsage {
                    key: "SourceHanSansSC-Bold".into(),
                    postscript_name: "SourceHanSansSC-Bold".into(),
                    font_name: "Source Han Sans SC".into(),
                    style_name: "Bold".into(),
                    missing: false,
                    layer_count: 1,
                    range_count: 1,
                    layers: vec![],
                },
            ],
        };

        let rep = core.enrich_doc_scan_report("photoshop", raw);
        assert!(rep.ok);
        assert_eq!(rep.missing_count, 1);
        assert_eq!(rep.activatable_missing_face_ids, vec!["misans-reg"]);

        let misans = &rep.fonts[0];
        assert_eq!(misans.local_status, "inactive_in_library");
        assert_eq!(misans.copyright_class, "free_commercial");
        let rem = misans.remembered_target.as_ref().expect("remembered target");
        assert_eq!(rem.face_id, "shs-vf");
        assert_eq!(rem.instance_name, "Regular");
        assert_eq!(rem.variation, "wght=400");

        let shs = &rep.fonts[1];
        assert_eq!(shs.local_status, "active_in_library");
        assert_eq!(shs.copyright_class, "free_commercial");
        assert_eq!(shs.local_match.as_ref().unwrap().instance_name, "Bold");
    }

    #[test]
    fn search_replacement_fonts_expands_vf_presets_and_matches_chinese_name() {
        let core = make_test_core();
        let raw = core.search_replacement_fonts("思源黑体", "", 20);
        let fams: Vec<ReplacementFamilyDto> = serde_json::from_str(&raw).unwrap();
        assert_eq!(fams.len(), 1);
        assert_eq!(fams[0].display_name, "思源黑体 CN");
        assert_eq!(fams[0].styles.len(), 2);
        assert_eq!(fams[0].styles[0].style, "Regular");
        assert_eq!(fams[0].styles[0].weight, 400);
        assert_eq!(fams[0].styles[1].style, "Bold");
        assert_eq!(fams[0].styles[1].weight, 700);

        // 分组筛选
        let by_col: Vec<ReplacementFamilyDto> =
            serde_json::from_str(&core.search_replacement_fonts("", "collection:电商主图", 20)).unwrap();
        assert_eq!(by_col.len(), 1);
        assert_eq!(by_col[0].family, "Source Han Sans SC");

        // 标签筛选
        let by_tag: Vec<ReplacementFamilyDto> =
            serde_json::from_str(&core.search_replacement_fonts("", "tag:无衬线", 20)).unwrap();
        assert_eq!(by_tag.len(), 1);
        assert_eq!(by_tag[0].family, "MiSans");
    }
}
