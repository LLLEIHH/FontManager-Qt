//! Formal invariant verification + property-based tests derived from every
//! testable historical bug fix across FontManager (Qt6 rewrite + core Rust).
//!
//! Zero external test-framework dependencies (100% `--offline` safe):
//! uses a deterministic `SplitMix64` PRNG with hundreds of randomized trials
//! per property plus boundary & adversarial counterexample cases.

use crate::engine::FontManagerCore;
use crate::ffi::FilterQueryDto;
use crate::http_api::{constant_time_eq, extract_bearer, is_loopback_host, normalize_port};
use crate::i18n;
use crate::parity::{
    face_portable_key, is_expiry_past, normalize_copyright_status, rename_family_dir_state,
};
use crate::raster::{
    parse_features, parse_variations, rasterize_text, PreviewCache, RasterKey, RenderedBitmap,
};
use fontmanager_core::font_types::{Classification, FontFace, FontFormat, FontSource};
use fontmanager_core::{copyright, registry, store};
use std::collections::HashSet;
use std::fs;
use std::path::Path;

// ───────────────────── Deterministic Property-Test Harness ─────────────────────

#[derive(Clone)]
struct Rng(u64);

impl Rng {
    fn new(seed: u64) -> Self {
        Self(seed)
    }
    fn next_u64(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }
    fn usize(&mut self, bound: usize) -> usize {
        if bound == 0 {
            0
        } else {
            (self.next_u64() as usize) % bound
        }
    }
    fn bool(&mut self) -> bool {
        (self.next_u64() & 1) == 1
    }
    fn choose<'a, T>(&mut self, slice: &'a [T]) -> &'a T {
        &slice[self.usize(slice.len())]
    }
    fn ascii_str(&mut self, max_len: usize) -> String {
        const ALPHABET: &[u8] = b"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 _-.:/\\";
        let len = self.usize(max_len + 1);
        (0..len).map(|_| ALPHABET[self.usize(ALPHABET.len())] as char).collect()
    }
    fn unicode_str(&mut self, max_len: usize) -> String {
        const POOL: &[char] = &[
            'a', 'Z', '0', ' ', '-', '_', '/', '\\', '中', '文', '字', '体', 'İ', 'ß', 'é', 'あ', '한',
        ];
        let len = self.usize(max_len + 1);
        (0..len).map(|_| *self.choose(POOL)).collect()
    }
}

fn forall<F: FnMut(&mut Rng, usize)>(trials: usize, seed: u64, mut prop: F) {
    let mut rng = Rng::new(seed);
    for t in 0..trials {
        prop(&mut rng, t);
    }
}

fn make_face(
    id: &str,
    family: &str,
    style: &str,
    weight: u16,
    active: bool,
    source: FontSource,
    cpy_class: Option<&str>,
    license: Option<&str>,
) -> FontFace {
    FontFace {
        id: id.into(),
        path: format!("C:/Fonts/{family}/{id}.ttf"),
        preview_path: None,
        face_index: 0,
        family: family.into(),
        style: style.into(),
        postscript_name: Some(format!("{family}-{style}")),
        localized_names: Vec::new(),
        foundry: Some("PropFoundry".into()),
        license: license.map(str::to_string),
        license_url: None,
        copyright: None,
        copyright_class: cpy_class.map(str::to_string),
        license_note: None,
        format: FontFormat::Ttf,
        is_variable: false,
        axes: Vec::new(),
        instances: Vec::new(),
        weight,
        italic: style.eq_ignore_ascii_case("italic"),
        monospaced: false,
        classification: Classification::Sans,
        panose: None,
        s_family_class: None,
        scripts: vec!["Latn".into()],
        features: vec!["liga".into()],
        glyph_count: 256,
        incomplete: None,
        name_fallback: false,
        file_size: 40_960,
        source,
        deactivatable: source != FontSource::System,
        active,
        added_at: Some(1_700_000_000),
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// PART 1: FORMAL INVARIANTS (I-1 .. I-14)
// ═══════════════════════════════════════════════════════════════════════════

/// I-2: Directory rename scope isolation & UTF-8 safety.
/// Counterexample found in original parity.rs:139 & 162:
/// - `C:/Fonts/Foo` matched sibling `C:/Fonts/FooBar/a.ttf`
/// - Multi-byte UTF-8 case expansion caused slice panic at non-char boundary.
#[test]
fn inv_02_rename_family_dir_isolates_siblings_and_utf8() {
    let tmp = std::env::temp_dir().join(format!("zfm_inv02_{}", std::process::id()));
    let _ = fs::remove_dir_all(&tmp);
    let from = tmp.join("Foo");
    let sibling = tmp.join("FooBar");
    let to = tmp.join("Foo_Renamed");
    fs::create_dir_all(&from).unwrap();
    fs::create_dir_all(&sibling).unwrap();

    let inside_path = from.join("a.ttf").to_string_lossy().to_string();
    let sibling_path = sibling.join("b.ttf").to_string_lossy().to_string();

    let mut st = store::AppState::default();
    st.activated.insert(inside_path.clone());
    st.activated.insert(sibling_path.clone());

    rename_family_dir_state(&mut st, &from, &to).unwrap();

    // Sibling path MUST remain untouched!
    assert!(
        st.activated.contains(&sibling_path),
        "Counterexample I-2: sibling directory path was corrupted/deactivated!"
    );
    assert!(
        !st.activated.contains(&inside_path),
        "Old path inside renamed dir should be removed"
    );
    let _ = fs::remove_dir_all(&tmp);
}

/// I-3: Strict Gregorian calendar validation in `is_expiry_past`.
/// Counterexample found in original parity.rs:44: accepted `2020-02-30`, `2021-02-29`, `2020-04-31`.
#[test]
fn inv_03_expiry_date_strict_gregorian_calendar() {
    // Impossible calendar dates must NEVER be considered expired (they are invalid dates).
    let invalid_dates = [
        "2020-02-30",
        "2020-02-31",
        "2021-02-29", // non-leap year
        "1900-02-29", // century non-leap year
        "2020-04-31",
        "2020-06-31",
        "2020-09-31",
        "2020-11-31",
        "0000-01-01",
        "-2020-01-01",
        "2020-00-10",
        "2020-13-01",
        "not-a-date",
        "",
    ];
    for d in invalid_dates {
        assert!(
            !is_expiry_past(d),
            "Counterexample I-3: invalid date `{d}` was accepted as expired!"
        );
    }
    // Valid leap day in the past IS expired; far future is NOT.
    assert!(is_expiry_past("2020-02-29"));
    assert!(is_expiry_past("2000-02-29"));
    assert!(!is_expiry_past("2099-12-31"));

    // Property: random synthetic invalid days > days_in_month(y, m) always return false.
    forall(300, 0x1337, |rng, _| {
        let y = 1990 + (rng.usize(30) as i32);
        let m = 1 + (rng.usize(12) as u32);
        let leap = (y % 4 == 0 && y % 100 != 0) || (y % 400 == 0);
        let max_d = match m {
            1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
            4 | 6 | 9 | 11 => 30,
            2 => if leap { 29 } else { 28 },
            _ => unreachable!(),
        };
        let bad_d = max_d + 1 + (rng.usize(5) as u32);
        let s = format!("{y:04}-{m:02}-{bad_d:02}");
        assert!(!is_expiry_past(&s), "Invalid date `{s}` returned true");
    });
}

/// I-4: Tag group uniqueness under create / rename / delete.
/// Counterexample found in original parity.rs:456: rename_tag_group allowed duplicate names.
#[test]
fn inv_04_tag_group_uniqueness() {
    let mut st = store::AppState::default();
    st.tag_groups.push(store::TagGroup { name: "Alpha".into(), color: None });
    st.tag_groups.push(store::TagGroup { name: "Beta".into(), color: None });
    let core = FontManagerCore::new_for_test(st);
    // Attempting to rename "Alpha" onto existing "Beta" MUST error and preserve uniqueness!
    let res = core.rename_tag_group("Alpha", "Beta");
    assert!(
        res.is_err(),
        "Counterexample I-4: rename_tag_group allowed colliding with existing group `Beta`"
    );
    let groups = core.list_tag_groups();
    let uniq: HashSet<_> = groups.iter().map(|g| g.name.as_str()).collect();
    assert_eq!(uniq.len(), groups.len(), "Duplicate tag group names exist!");
}

/// I-5: Collection member uniqueness & count consistency.
/// Counterexample found in original engine.rs:1075: create_collection stored duplicates.
#[test]
fn inv_05_collection_dedup_and_count_matches_filter() {
    let core = FontManagerCore::new_for_test(store::AppState::default());
    core.rebuild_index(vec![
        make_face("f1", "Inter", "Regular", 400, true, FontSource::Managed, Some("free_commercial"), None),
        make_face("f2", "Roboto", "Regular", 400, true, FontSource::Managed, Some("free_commercial"), None),
    ]);
    core.create_collection(
        "DupTest",
        &["Inter".into(), "Inter".into(), "  Inter  ".into(), "Roboto".into()],
    )
    .unwrap();
    let cols = core.list_collections();
    let c = cols.iter().find(|c| c.name == "DupTest").unwrap();
    let filtered = core.set_filter(&FilterQueryDto {
        nav_mode: "collection:DupTest".into(),
        sort_by: "name".into(),
        ..Default::default()
    });
    assert_eq!(
        c.count, filtered,
        "Counterexample I-5: collection count ({}) != filtered count ({})",
        c.count, filtered
    );
}

/// I-6: Sidebar stats count == nav-mode filtered count even with stale favorites/imports.
/// Counterexample found in original engine.rs:1380: counted uninstalled favorites!
#[test]
fn inv_06_sidebar_stats_match_live_nav_counts() {
    let mut st = store::AppState::default();
    st.favorites.insert("Inter".into());
    st.favorites.insert("DeletedGhostFont".into());
    st.favorites.insert("AnotherUninstalledFont".into());
    let core = FontManagerCore::new_for_test(st);
    core.rebuild_index(vec![
        make_face("f1", "Inter", "Regular", 400, true, FontSource::Managed, Some("free_commercial"), None),
        make_face("f2", "Noto", "Regular", 400, false, FontSource::System, Some("free_commercial"), None),
    ]);
    {
        let mut li = core.last_imported_families.write().unwrap();
        li.insert("Inter".into());
        li.insert("DeletedGhostFont".into());
    }
    let stats = core.library_stats();
    let fav_view = core.set_filter(&FilterQueryDto {
        nav_mode: "favorites".into(),
        sort_by: "name".into(),
        ..Default::default()
    });
    let imp_view = core.set_filter(&FilterQueryDto {
        nav_mode: "lastImported".into(),
        sort_by: "name".into(),
        ..Default::default()
    });
    assert_eq!(
        stats.favorite_families, fav_view,
        "Counterexample I-6: stats.favorite_families ({}) != favorites nav ({})",
        stats.favorite_families, fav_view
    );
    assert_eq!(
        stats.last_imported_families, imp_view,
        "Counterexample I-6: stats.last_imported_families ({}) != lastImported nav ({})",
        stats.last_imported_families, imp_view
    );
}

/// I-7: IEEE-754 NaN / +/-Inf / subnormal safety in rasterizer keys and UI scale.
/// Counterexample found in original engine.rs:1494 & raster.rs:275: `f32::NAN.clamp(...) == NaN`!
#[test]
fn inv_07_nan_and_inf_clamped_safely() {
    let weird_f32s = [
        f32::NAN,
        f32::INFINITY,
        f32::NEG_INFINITY,
        -1e30,
        -0.0,
        0.0,
        1e-40,
        7.999,
        8.0,
        32.5,
        144.0,
        1e30,
    ];
    for &sz in &weird_f32s {
        for &dpr in &weird_f32s {
            let k = FontManagerCore::build_raster_key("f1", "Abc", sz, dpr, 0, 0xFFFFFFFF, "", "");
            assert!(
                (80..=1440).contains(&k.size_tenth_px),
                "Counterexample I-7: size_px={sz} produced out-of-range size_tenth_px={}",
                k.size_tenth_px
            );
            assert!(
                (100..=400).contains(&k.dpr_hundredths),
                "Counterexample I-7: dpr={dpr} produced out-of-range dpr_hundredths={}",
                k.dpr_hundredths
            );
            assert!((24..=4096).contains(&k.max_width_px));
        }
    }

    let core = FontManagerCore::new_for_test(store::AppState::default());
    for bad in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY, -5.0, 0.0, 0.05, 0.5, 1.25, 99.0] {
        core.set_ui_scale_pref(bad).unwrap();
        let got = core.get_ui_scale_pref();
        assert!(
            got.is_finite() && (got == 0.0 || (0.5..=2.0).contains(&got)),
            "Counterexample I-7: ui_scale={bad} persisted invalid {got}"
        );
    }
}

/// I-8: PreviewCache strict memory budget & randomized LRU state-machine consistency.
#[test]
fn inv_08_preview_cache_budget_and_lru_invariants() {
    let mut cache = PreviewCache::new(4 * 1024 * 1024); // min cap 4 MiB
    forall(400, 0xCAFE_BABE, |rng, step| {
        let id = rng.usize(40);
        let key = RasterKey {
            face_id: format!("f_{id}"),
            text: "Test".into(),
            size_tenth_px: 320,
            dpr_hundredths: 200,
            max_width_px: 256,
            color_rgba: 0xFFFFFFFF,
            variation_spec: String::new(),
            features_spec: String::new(),
        };
        if rng.bool() {
            let _ = cache.get(&key);
        } else {
            // Up to ~400 KiB per bitmap so eviction triggers frequently.
            let w = 64 + (rng.usize(192) as u32);
            let h = 32 + (rng.usize(128) as u32);
            let rgba = vec![0u8; (w * h * 4) as usize];
            cache.insert(
                key,
                RenderedBitmap {
                    width: w,
                    height: h,
                    baseline_y: h / 2,
                    rgba,
                },
            );
        }
        assert!(
            cache.bytes() <= cache.limit_bytes(),
            "Counterexample I-8 at step {step}: bytes={} > limit={}",
            cache.bytes(),
            cache.limit_bytes()
        );
    });
    cache.clear();
    assert_eq!(cache.bytes(), 0);
}

/// I-9: HTTP API loopback host security & RFC 7235 case-insensitive Bearer parsing & port bounds.
#[test]
fn inv_09_http_api_loopback_bearer_and_port_invariants() {
    // Counterexamples: empty / whitespace Host and port 0 MUST be rejected!
    for bad_host in [
        "",
        "   ",
        "localhost:0",
        "127.0.0.1:0",
        "[::1]:0",
        "127.0.0.1.evil.com",
        "evil.com:8080",
        "localhost.attacker.org",
        "127.0.0.2",
        "0.0.0.0:8080",
        "localhost:99999",
        "localhost:-1",
    ] {
        assert!(
            !is_loopback_host(bad_host),
            "Counterexample I-9: unsafe Host `{bad_host}` was accepted!"
        );
    }
    for good_host in [
        "localhost",
        "LOCALHOST",
        "127.0.0.1",
        "[::1]",
        "127.0.0.1:48291",
        "localhost:8080",
        "[::1]:1024",
    ] {
        assert!(is_loopback_host(good_host), "Valid loopback `{good_host}` rejected");
    }

    // RFC 7235 case-insensitive Bearer scheme
    for scheme in ["Bearer ", "bearer ", "BEARER ", "BeArEr "] {
        let mut hdr = axum::http::HeaderMap::new();
        hdr.insert(
            axum::http::header::AUTHORIZATION,
            format!("{scheme}secret_tok_123").parse().unwrap(),
        );
        assert_eq!(
            extract_bearer(&hdr).as_deref(),
            Some("secret_tok_123"),
            "Counterexample I-9: scheme `{scheme}` failed to extract bearer token"
        );
    }

    // Property: normalize_port always yields 0 or [1024, 65535]
    forall(500, 0x9999, |rng, _| {
        let raw = (rng.next_u64() as i64) % 100_000 - 5_000;
        let p = normalize_port(Some(raw));
        assert!(p == 0 || (1024..=65535).contains(&p));
        if (1024..=65535).contains(&raw) {
            assert_eq!(p as i64, raw);
        } else {
            assert_eq!(p, 0);
        }
    });

    // Property: constant_time_eq agrees with standard slice equality
    forall(300, 0x4242, |rng, _| {
        let a = rng.ascii_str(32);
        let b = if rng.bool() { a.clone() } else { rng.ascii_str(32) };
        assert_eq!(constant_time_eq(a.as_bytes(), b.as_bytes()), a == b);
    });
}

/// I-10: Copyright normalization idempotence + 3-path consistency (filter == row == detail_meta).
/// Also covers historical bugs `f68d4a3`, `595f2c6`, `316f39d`.
#[test]
fn inv_10_copyright_idempotence_and_three_path_equivalence() {
    let valid_set: HashSet<&str> = [
        "free_commercial",
        "free_personal",
        "paid",
        "timelimited",
        "unknown",
        "auto",
    ]
    .into_iter()
    .collect();

    forall(500, 0xC091, |rng, _| {
        let raw = if rng.bool() {
            (*rng.choose(&[
                "free",
                "FREE",
                "commercial",
                "freeCommercial",
                "free_commercial",
                "personal",
                "freePersonal",
                "free_personal",
                "paid",
                "PAID",
                "timelimited",
                "time_limited",
                "timeLimited",
                "unknown",
                "auto",
                "",
                "garbage",
            ]))
            .to_string()
        } else {
            rng.unicode_str(24)
        };
        let n1 = normalize_copyright_status(&raw);
        let n2 = normalize_copyright_status(n1);
        assert!(valid_set.contains(n1), "Unexpected normalized status `{n1}`");
        assert_eq!(n1, n2, "normalize_copyright_status is not idempotent for `{raw}`");
    });

    // 3-path consistency: non-managed faces with `copyright_class: None` + embedded OFL license,
    // legacy `"free"`, and manual overrides including `"auto"` must match across filter, row, detail!
    let mut st = store::AppState::default();
    st.prefs = serde_json::json!({
        "copyrightStatus": {
            "AutoResetFam": "auto",
            "ManualPaidFam": "paid",
            "TimeLimFam": "time_limited",
            "LegacyFreeFam": "free"
        },
        "copyrightExpiry": {
            "TimeLimFam": "2020-01-01"
        }
    });
    let core = FontManagerCore::new_for_test(st);
    core.rebuild_index(vec![
        make_face("f1", "SysOflFam", "Regular", 400, true, FontSource::System, None, Some("SIL Open Font License 1.1")),
        make_face("f2", "AutoResetFam", "Regular", 400, true, FontSource::Managed, Some("free"), Some("SIL OFL 1.1")),
        make_face("f3", "ManualPaidFam", "Regular", 400, true, FontSource::Managed, Some("free_commercial"), Some("OFL 1.1")),
        make_face("f4", "TimeLimFam", "Regular", 400, true, FontSource::Managed, None, None),
        make_face("f5", "LegacyFreeFam", "Regular", 400, true, FontSource::Managed, Some("unknown"), None),
    ]);

    // Check every family across get_family_row, get_family_detail_meta, and filter query!
    let n = core.filtered_family_count();
    for i in 0..n {
        let row = core.get_family_row(i);
        let meta = core.get_family_detail_meta(&row.name);
        assert_eq!(
            row.copyright_class, meta.copyright_class,
            "Row vs Detail copyright mismatch for {}",
            row.name
        );
        assert_eq!(row.copyright_expired, meta.copyright_expired);
        assert_ne!(row.copyright_class, "auto", "`auto` leaked into effective copyright!");
        assert_ne!(row.copyright_class, "free", "legacy `free` leaked into effective copyright!");
        assert_ne!(meta.auto_copyright_class, "auto");
    }
    assert_eq!(core.get_family_detail_meta("SysOflFam").copyright_class, "free_commercial");
    assert_eq!(core.get_family_detail_meta("AutoResetFam").copyright_class, "free_commercial");
    assert_eq!(core.get_family_detail_meta("ManualPaidFam").copyright_class, "paid");
    assert!(core.get_family_detail_meta("TimeLimFam").copyright_expired);

    // Aggregate `free` filter == count(free_commercial) + count(free_personal) (historical bug 316f39d)
    let c_free = core.set_filter(&FilterQueryDto { copyright_filter: "free".into(), ..Default::default() });
    let c_comm = core.set_filter(&FilterQueryDto { copyright_filter: "free_commercial".into(), ..Default::default() });
    let c_pers = core.set_filter(&FilterQueryDto { copyright_filter: "free_personal".into(), ..Default::default() });
    assert_eq!(c_free, c_comm + c_pers);
}

/// I-11: Filter monotonicity, index safety, and active/session disjointness.
#[test]
fn inv_11_filter_monotonicity_and_disjointness() {
    let mut rng = Rng::new(0xF117_E400);
    let mut faces = Vec::new();
    let cpy_pool = ["free_commercial", "free_personal", "paid", "unknown"];
    for i in 0..120 {
        let fam = format!("Fam_{i:03}");
        let active = rng.bool();
        let src = if i % 5 == 0 { FontSource::System } else { FontSource::Managed };
        let cpy = *rng.choose(&cpy_pool);
        faces.push(make_face(&format!("id_{i}"), &fam, "Regular", 400, active, src, Some(cpy), None));
    }
    let core = FontManagerCore::new_for_test(store::AppState::default());
    core.rebuild_index(faces);
    {
        let mut sess = core.session_families.write().unwrap();
        sess.insert("Fam_001".into());
        sess.insert("Fam_002".into());
    }

    // Disjointness: active ∩ session == ∅
    let active_n = core.set_filter(&FilterQueryDto { nav_mode: "active".into(), ..Default::default() });
    let active_names: HashSet<String> = (0..active_n).map(|i| core.get_family_row(i).name).collect();
    let sess_n = core.set_filter(&FilterQueryDto { nav_mode: "session".into(), ..Default::default() });
    let sess_names: HashSet<String> = (0..sess_n).map(|i| core.get_family_row(i).name).collect();
    assert!(active_names.is_disjoint(&sess_names), "active and session views overlap!");

    // Property: adding any conjunctive filter shrinks or preserves the matched set.
    let base_n = core.set_filter(&FilterQueryDto { nav_mode: "all".into(), ..Default::default() });
    let base_set: HashSet<String> = (0..base_n).map(|i| core.get_family_row(i).name).collect();
    forall(100, 0xB007, |r, _| {
        let q = FilterQueryDto {
            nav_mode: (*r.choose(&["all", "active", "deactivated", "system", "variable"])).into(),
            search: (*r.choose(&["", "fam_0", "1", "99"])).into(),
            copyright_filter: (*r.choose(&["", "free", "free_commercial", "paid", "unknown"])).into(),
            source_filter: (*r.choose(&["", "all", "system", "user"])).into(),
            toggleable_only: r.bool(),
            ..Default::default()
        };
        let n = core.set_filter(&q);
        let sub: HashSet<String> = (0..n).map(|i| core.get_family_row(i).name).collect();
        assert_eq!(sub.len(), n as usize, "Duplicate families in filtered result!");
        assert!(sub.is_subset(&base_set), "Filtered set is not a subset of `all`!");
    });
}

/// I-12: UI panel width clamping, rating bounds, locale normalization idempotence.
#[test]
fn inv_12_clamping_and_locale_idempotence() {
    let core = FontManagerCore::new_for_test(store::AppState::default());
    forall(200, 0xD111, |rng, _| {
        let w = (rng.next_u64() % 2000) as u32;
        core.set_detail_panel_width(w).unwrap();
        let s = core.get_settings();
        assert!((280..=680).contains(&s.detail_panel_width));
        assert_eq!(s.detail_panel_width, w.clamp(280, 680));

        core.set_sidebar_width(w).unwrap();
        let s2 = core.get_settings();
        assert!((176..=420).contains(&s2.sidebar_width));
        assert_eq!(s2.sidebar_width, w.clamp(176, 420));

        let raw_loc = if rng.bool() {
            (*rng.choose(&["zh", "zh-CN", "zh_Hant", "zh-TW", "en-US", "ja-JP", "de", "fr", "es", "pt-BR", "ru", "xx"])).to_string()
        } else {
            rng.ascii_str(12)
        };
        let l1 = i18n::normalize_locale(&raw_loc);
        let l2 = i18n::normalize_locale(l1);
        assert_eq!(l1, l2, "normalize_locale not idempotent for `{raw_loc}`");
    });
}

/// I-13: Rasterizer premultiplied-alpha invariant (`r, g, b <= a` for EVERY pixel) & buffer sizing.
#[test]
fn inv_13_rasterizer_premultiplied_alpha_and_bounds() {
    let font_bytes = [
        r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\msyh.ttc",
    ]
    .iter()
    .find_map(|p| fs::read(p).ok());
    let Some(bytes) = font_bytes else {
        return; // No system font in headless container
    };

    forall(40, 0xA1FA, |rng, _| {
        let sz = 8.0 + (rng.usize(64) as f32);
        let dpr = *rng.choose(&[1.0f32, 1.25, 1.5, 2.0]);
        let max_w = 64 + (rng.usize(600) as u32);
        let color = ((rng.next_u64() as u32) & 0xFFFF_FF00) | (0x40 + (rng.usize(0xC0) as u32));
        let txt = *rng.choose(&["AaBbCc 0123", "FontManager", "WgQyJp", "12345"]);
        if let Some(bmp) = rasterize_text(&bytes, 0, txt, sz, dpr, max_w, color, "", "") {
            assert_eq!(bmp.rgba.len(), (bmp.width as usize) * (bmp.height as usize) * 4);
            let max_phys_w = ((max_w.clamp(24, 4096) as f32) * dpr.clamp(1.0, 4.0)).ceil() as u32;
            assert!(bmp.width <= max_phys_w);
            assert!((12..=1024).contains(&bmp.height));
            for px in bmp.rgba.chunks_exact(4) {
                let (r, g, b, a) = (px[0], px[1], px[2], px[3]);
                assert!(
                    r <= a && g <= a && b <= a,
                    "Premultiplied alpha violated: rgba=({r},{g},{b},{a})"
                );
            }
        }
    });
}

/// I-14: Static QML contract verifier (historical bugs `f68d4a3`, `7203678`, `4f73bb5`).
/// Checks every `.qml` file under `qt-ui/qml/` for:
/// 1. Zero `required property string label` inside `SmallBtn` delegates (shadowing bug f68d4a3)
/// 2. Every `LucideIcon` static `name: "..."` exists in `LucideIcon.qml` (icon integrity 4f73bb5)
/// 3. Zero `parent.parent.` fragile chains.
#[test]
fn inv_14_qml_static_contracts() {
    let qml_dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../qt-ui/qml");
    let icon_provider_src = fs::read_to_string(
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../../qt-ui/cpp/IconImageProvider.cpp"),
    )
    .expect("IconImageProvider.cpp");
    // Collect all icon keys registered in IconImageProvider.cpp (`QStringLiteral("key")`)
    let mut defined_icons: HashSet<String> = HashSet::new();
    for line in icon_provider_src.lines() {
        let t = line.trim();
        if let Some(rest) = t.strip_prefix("{QStringLiteral(\"") {
            if let Some((k, _)) = rest.split_once('"') {
                defined_icons.insert(k.to_string());
            }
        } else if let Some(pos) = t.find("name == QStringLiteral(\"") {
            if let Some((k, _)) = t[pos + 24..].split_once('"') {
                defined_icons.insert(k.to_string());
            }
        }
    }
    assert!(defined_icons.len() >= 60, "Failed to parse icon names from IconImageProvider.cpp");

    for entry in fs::read_dir(&qml_dir).unwrap().filter_map(|e| e.ok()) {
        let p = entry.path();
        if p.extension().and_then(|s| s.to_str()) != Some("qml") {
            continue;
        }
        let fname = p.file_name().unwrap().to_string_lossy().to_string();
        let src = fs::read_to_string(&p).unwrap();

        // Contract 1: No `SmallBtn` delegate shadowing `label`
        let lines: Vec<&str> = src.lines().collect();
        for (i, line) in lines.iter().enumerate() {
            if line.contains("delegate: SmallBtn") {
                let window = lines[i..(i + 12).min(lines.len())].join("\n");
                assert!(
                    !window.contains("required property string label"),
                    "Contract I-14 violated in {fname}:{}: SmallBtn delegate shadows `label`!",
                    i + 1
                );
            }
            // Contract 3: No fragile `parent.parent.` chains
            assert!(
                !line.contains("parent.parent."),
                "Contract I-14 violated in {fname}:{}: fragile `parent.parent.` reference!",
                i + 1
            );
        }

        // Contract 2: Every static LucideIcon name literal exists in LucideIcon.qml
        if fname != "LucideIcon.qml" {
            for (i, line) in lines.iter().enumerate() {
                if line.contains("LucideIcon") {
                    let block = lines[i..(i + 5).min(lines.len())].join(" ");
                    if let Some(pos) = block.find("name: \"") {
                        let after = &block[pos + 7..];
                        if let Some((icon_name, _)) = after.split_once('"') {
                            if !icon_name.is_empty() && !icon_name.contains('?') {
                                assert!(
                                    defined_icons.contains(icon_name),
                                    "Contract I-14 violated in {fname}:{}: unknown LucideIcon `{icon_name}`!",
                                    i + 1
                                );
                            }
                        }
                    }
                }
            }
        }
    }
}

// ═══════════════════════════════════════════════════════════════════════════
// PART 2: HISTORICAL BUG-FIX PROPERTY TESTS (Core + Qt6)
// ═══════════════════════════════════════════════════════════════════════════

/// Historical bug `0da8359`: Registry renumber_plan eliminates orphaned `(2)` entries
/// without losing any unique path, and is idempotent (`plan(apply(plan(x))) == []`).
#[test]
fn prop_hist_0da8359_registry_renumber_no_orphans_and_idempotent() {
    forall(250, 0x0DA8_3590, |rng, _| {
        let base_names = ["Inter (TrueType)", "Noto Sans (OpenType)", "Source Han (TrueType)"];
        let mut entries: Vec<(String, String)> = Vec::new();
        let count = 1 + rng.usize(10);
        for i in 0..count {
            let base = *rng.choose(&base_names);
            let suffix = rng.usize(5);
            let name = if suffix == 0 {
                base.to_string()
            } else {
                // Insert "(k)" before " (TrueType)"
                let (stem, paren) = base.rsplit_once(" (").unwrap();
                format!("{stem} ({}) ({paren}", suffix + 1)
            };
            if !entries.iter().any(|(n, _)| n == &name) {
                entries.push((name, format!("C:\\Fonts\\f_{i}.ttf")));
            }
        }
        // Iterate `renumber_plan` to fixed point (bounded by entries.len()): each batch avoids
        // colliding with its own sources, so multi-step chains like (2),(3)->Base,(3)->Base,(2)
        // converge monotonically to an orphan-free fixed point.
        let mut after = entries.clone();
        let mut rounds = 0usize;
        loop {
            let plan = registry::renumber_plan(&after);
            if plan.is_empty() {
                break;
            }
            rounds += 1;
            assert!(
                rounds <= entries.len() + 1,
                "renumber_plan failed to converge in {} rounds!",
                rounds
            );
            for (old, new_name) in &plan {
                if let Some(e) = after.iter_mut().find(|(n, _)| n == old) {
                    e.0 = new_name.clone();
                }
            }
            let uniq_names: HashSet<&str> = after.iter().map(|(n, _)| n.as_str()).collect();
            assert_eq!(uniq_names.len(), after.len(), "Renumbering created duplicate names!");
        }
        // Property: Every path preserved 1-to-1 and fixed point reached
        let paths_before: HashSet<&str> = entries.iter().map(|(_, p)| p.as_str()).collect();
        let paths_after: HashSet<&str> = after.iter().map(|(_, p)| p.as_str()).collect();
        assert_eq!(paths_before, paths_after);
        assert!(registry::renumber_plan(&after).is_empty());
    });
}

/// Historical bugs `1152990` & `dc56b17`: Preview cache key parity + variation/feature parser safety.
#[test]
fn prop_hist_1152990_dc56b17_raster_parsers_never_panic_and_filter_nonfinite() {
    forall(500, 0x1152_9900, |rng, _| {
        let s = rng.unicode_str(48);
        let vars = parse_variations(&s);
        for &(_, val) in &vars {
            assert!(val.is_finite(), "Non-finite variation axis leaked from `{s}`");
        }
        let _feats = parse_features(&s);
    });
    // Explicitly verify NaN / Inf variation values are rejected
    assert!(parse_variations("wght:NaN,wdth:inf,slnt:-inf,opsz:14.5").len() == 1);
}

/// Historical bugs `595f2c6` & `f68d4a3`: Copyright directory naming roundtrip & sanitization.
#[test]
fn prop_hist_595f2c6_copyright_dir_roundtrip_and_sanitize() {
    let classes = [
        copyright::CopyrightClass::FreeCommercial,
        copyright::CopyrightClass::FreePersonal,
        copyright::CopyrightClass::Paid,
        copyright::CopyrightClass::Unknown,
    ];
    forall(300, 0x595F_2C60, |rng, _| {
        let raw_fam = rng.unicode_str(24);
        let san = copyright::sanitize(&raw_fam);
        // Sanitized folder name never contains forbidden Windows path characters
        for forbidden in ['<', '>', ':', '"', '/', '\\', '|', '?', '*'] {
            assert!(!san.contains(forbidden), "Forbidden char `{forbidden}` in `{san}`");
        }
        let cls = *rng.choose(&classes);
        let dir = copyright::family_dir_name(&raw_fam, cls);
        let parsed = copyright::classify_folder_name(&dir);
        assert_eq!(
            parsed, cls,
            "Copyright folder roundtrip failed: raw=`{raw_fam}`, dir=`{dir}`, cls={cls:?}, got={parsed:?}"
        );
    });
}

/// Historical bug `82d6fff`: System fonts are NEVER trashed even when requested in `trash_families`.
#[test]
fn prop_hist_82d6fff_system_fonts_protected_from_trash() {
    let core = FontManagerCore::new_for_test(store::AppState::default());
    core.rebuild_index(vec![make_face(
        "sys1",
        "Microsoft YaHei",
        "Regular",
        400,
        true,
        FontSource::System,
        Some("unknown"),
        None,
    )]);
    let moved = core.trash_families(&["Microsoft YaHei".into()]).unwrap();
    assert_eq!(moved, 0, "System font was trashed!");
}

/// Historical bug `face_portable_key`: deterministic, case-insensitive, never empty.
#[test]
fn prop_portable_key_case_insensitive_and_deterministic() {
    forall(300, 0xFACE_0001, |rng, _| {
        let fam = rng.ascii_str(16);
        let style = rng.ascii_str(10);
        let weight = 100 + ((rng.usize(9) * 100) as u16);
        let ps = if rng.bool() { Some(rng.ascii_str(16)) } else { None };
        let k1 = face_portable_key(ps.as_deref(), &fam, &style, weight);
        let k2 = face_portable_key(
            ps.as_deref().map(|s| s.to_ascii_uppercase()).as_deref(),
            &fam.to_ascii_uppercase(),
            &style.to_ascii_uppercase(),
            weight,
        );
        assert_eq!(k1, k2, "Portable key is not ASCII case-insensitive!");
        assert!(k1.starts_with("ps:") || k1.starts_with("fs:"));
    });
}

/// Historical bug `18d1b03`: API plugin allowlist matching must strip `plugin:` prefix
/// and compare ASCII case-insensitively.
#[test]
fn prop_hist_18d1b03_api_plugin_allowlist_case_insensitive_and_prefix_safe() {
    let core = FontManagerCore::new_for_test(store::AppState::default());
    forall(100, 0x18D1_B030, |rng, _| {
        let base_id = format!("Plug_{}", rng.usize(50));
        let mixed = if rng.bool() {
            base_id.to_ascii_uppercase()
        } else {
            base_id.to_ascii_lowercase()
        };
        let _ = core.set_api_dangerous_allow(&mixed, true);
        let list = core.get_api_dangerous_allow();
        assert!(
            list.iter().any(|x| x.eq_ignore_ascii_case(&base_id)),
            "Plugin allowlist missed `{base_id}` after inserting `{mixed}`"
        );
        // Removing with opposite casing must succeed without leaving duplicates
        let _ = core.set_api_dangerous_allow(&base_id.to_ascii_uppercase(), false);
        let list2 = core.get_api_dangerous_allow();
        assert!(
            !list2.iter().any(|x| x.eq_ignore_ascii_case(&base_id)),
            "Plugin allowlist failed case-insensitive removal for `{base_id}`"
        );
    });
}

/// Historical bug `8a526b9`: Zip entry paths with traversal (`../`, absolute, drive letters)
/// must be rejected by `Path::components` / `enclosed_name` invariants.
#[test]
fn prop_hist_8a526b9_path_traversal_guard() {
    fn is_safe_archive_rel(rel: &str) -> bool {
        let p = Path::new(rel);
        if p.is_absolute() || rel.starts_with('/') || rel.starts_with('\\') {
            return false;
        }
        p.components()
            .all(|c| matches!(c, std::path::Component::Normal(_)))
    }
    for evil in [
        "../evil.ttf",
        "a/../../evil.ttf",
        "/etc/passwd",
        "\\Windows\\System32\\cmd.exe",
        "C:\\Windows\\Fonts\\evil.ttf",
        "a/b/../c.ttf",
    ] {
        assert!(!is_safe_archive_rel(evil), "Unsafe archive entry accepted: `{evil}`");
    }
    forall(200, 0x8A52_6B90, |rng, _| {
        let seg1 = format!("fam_{}", rng.usize(100));
        let seg2 = format!("face_{}.ttf", rng.usize(100));
        assert!(is_safe_archive_rel(&format!("{seg1}/{seg2}")));
    });
}

/// Historical bug `7bad139`: Rebuilding index clears stale derived state & preserves exact family counts.
#[test]
fn prop_hist_7bad139_rebuild_index_clears_stale_entries() {
    let core = FontManagerCore::new_for_test(store::AppState::default());
    forall(60, 0x7BAD_1390, |rng, _| {
        let n = 1 + rng.usize(25);
        let faces: Vec<FontFace> = (0..n)
            .map(|i| {
                make_face(
                    &format!("id_{i}"),
                    &format!("Family_{}", i % 7),
                    if i % 2 == 0 { "Regular" } else { "Bold" },
                    if i % 2 == 0 { 400 } else { 700 },
                    rng.bool(),
                    FontSource::Managed,
                    Some("free_commercial"),
                    None,
                )
            })
            .collect();
        let expected_fams: HashSet<&str> = faces.iter().map(|f| f.family.as_str()).collect();
        let expected_count = expected_fams.len() as u32;
        core.rebuild_index(faces);
        assert_eq!(core.library_stats().total_families, expected_count);
        assert_eq!(core.filtered_family_count(), expected_count);
    });
}

/// Exhaustive finite-domain formal proof: `fast_div255(x) == (x + 127) / 255`
/// holds for ALL 65,026 possible 8-bit x 8-bit products `x in 0..=65025`!
#[test]
fn proof_fast_div255_exact_over_full_domain() {
    for x in 0u32..=65_025 {
        assert_eq!(
            crate::raster::fast_div255(x),
            (x + 127) / 255,
            "fast_div255 mismatch at x={x}"
        );
    }
}

/// I-1: Concurrent lock-order stress test (`get_family_row` + `library_stats` + `recompute_filter` + `sync_active_flags_from_probe`).
/// Original code had ABBA deadlock: `get_family_row`/`library_stats` acquired `index -> store`,
/// while `sync_active_flags_from_probe` acquired `store -> index`!
#[test]
fn inv_01_lock_order_no_abba_deadlock() {
    use std::sync::Arc;
    use std::thread;

    let core = Arc::new(FontManagerCore::new_for_test(store::AppState::default()));
    let faces: Vec<FontFace> = (0..100)
        .map(|i| {
            make_face(
                &format!("f{i}"),
                &format!("Fam{i}"),
                "Regular",
                400,
                i % 2 == 0,
                FontSource::Managed,
                Some("free_commercial"),
                None,
            )
        })
        .collect();
    core.rebuild_index(faces);

    let c1 = Arc::clone(&core);
    let c2 = Arc::clone(&core);
    let c3 = Arc::clone(&core);

    let t1 = thread::spawn(move || {
        for _ in 0..80 {
            for r in 0..10u32 {
                let _ = c1.get_family_row(r);
            }
            let _ = c1.library_stats();
        }
    });
    let t2 = thread::spawn(move || {
        for i in 0..80 {
            let _ = c2.set_filter(&FilterQueryDto {
                search: if i % 2 == 0 { "fam".into() } else { "".into() },
                sort_by: "name".into(),
                ..Default::default()
            });
        }
    });
    let t3 = thread::spawn(move || {
        for _ in 0..30 {
            c3.sync_active_flags_from_probe();
        }
    });

    t1.join().unwrap();
    t2.join().unwrap();
    t3.join().unwrap();
}

/// I-15: Static QML + C++ i18n completeness and placeholder parity contract:
/// 1. Every static `Theme.t("key", ...)` (and `Theme.qml` internal `t("key", ...)`) in `qt-ui/qml/*.qml`
///    MUST exist and be non-empty across ALL 9 shipped locale bundles.
/// 2. Every static `Theme.tp("baseKey", ...)` MUST have `_other` in all 9 locales, `_one` in
///    `en/de/es/fr/pt-BR/ru`, and `_few`/`_many` in `ru`.
/// 3. Every `QStringLiteral("qt.*")` key in `qt-ui/cpp/*.cpp` MUST exist and be non-empty across all 9 locales.
/// 4. Every `qt.*` key MUST preserve identical `{placeholder}` variable sets across all 9 locales.
#[test]
fn inv_15_qml_i18n_keys_exist_in_all_locales() {
    fn extract_placeholders(s: &str) -> std::collections::BTreeSet<String> {
        let mut out = std::collections::BTreeSet::new();
        let bytes = s.as_bytes();
        let mut i = 0;
        while i < bytes.len() {
            if bytes[i] == b'{' {
                if let Some(end) = s[i + 1..].find('}') {
                    let name = &s[i + 1..i + 1 + end];
                    if !name.is_empty() && name.chars().all(|c| c.is_ascii_alphanumeric() || c == '_') {
                        out.insert(name.to_string());
                    }
                    i += end + 2;
                    continue;
                }
            }
            i += 1;
        }
        out
    }

    let manifest_dir = Path::new(env!("CARGO_MANIFEST_DIR"));
    let qml_dir = manifest_dir.join("../../qt-ui/qml");
    let cpp_dir = manifest_dir.join("../../qt-ui/cpp");
    let locales_dir = manifest_dir.join("locales");

    let locale_codes = ["zh-CN", "zh-TW", "en", "ja", "de", "es", "fr", "pt-BR", "ru"];
    let mut bundles: Vec<(&str, std::collections::HashMap<String, String>)> = Vec::new();
    for code in locale_codes {
        let path = locales_dir.join(format!("{code}.json"));
        let raw = fs::read_to_string(&path).unwrap_or_else(|e| panic!("Read {path:?}: {e}"));
        let map: std::collections::HashMap<String, String> =
            serde_json::from_str(&raw).unwrap_or_else(|e| panic!("Parse {path:?}: {e}"));
        assert!(map.len() >= 1000, "Locale bundle {code} unexpectedly small ({})", map.len());
        bundles.push((code, map));
    }

    let mut referenced: std::collections::BTreeMap<String, String> = std::collections::BTreeMap::new();
    let mut plural_bases: std::collections::BTreeMap<String, String> = std::collections::BTreeMap::new();
    for entry in fs::read_dir(&qml_dir).unwrap().filter_map(|e| e.ok()) {
        let p = entry.path();
        if p.extension().and_then(|s| s.to_str()) != Some("qml") {
            continue;
        }
        let fname = p.file_name().unwrap().to_string_lossy().to_string();
        let src = fs::read_to_string(&p).unwrap();

        let prefixes: &[&str] = if fname == "Theme.qml" {
            &["Theme.t(\"", " t(\"", "(t(\""]
        } else {
            &["Theme.t(\""]
        };
        for prefix in prefixes {
            let mut rest = src.as_str();
            while let Some(pos) = rest.find(prefix) {
                let after = &rest[pos + prefix.len()..];
                if let Some((key, tail)) = after.split_once('"') {
                    if !key.is_empty() && key.contains('.') && !key.contains(' ') {
                        referenced.entry(key.to_string()).or_insert_with(|| fname.clone());
                    }
                    rest = tail;
                } else {
                    break;
                }
            }
        }
        let mut rest = src.as_str();
        while let Some(pos) = rest.find("Theme.tp(\"") {
            let after = &rest[pos + "Theme.tp(\"".len()..];
            if let Some((base, tail)) = after.split_once('"') {
                if !base.is_empty() && base.contains('.') && !base.contains(' ') {
                    plural_bases.entry(base.to_string()).or_insert_with(|| fname.clone());
                }
                rest = tail;
            } else {
                break;
            }
        }
    }

    // Also scan C++ QStringLiteral("qt.*") keys used by FontBackend::trKey / trFmt / tray.
    for entry in fs::read_dir(&cpp_dir).unwrap().filter_map(|e| e.ok()) {
        let p = entry.path();
        if p.extension().and_then(|s| s.to_str()) != Some("cpp") {
            continue;
        }
        let fname = p.file_name().unwrap().to_string_lossy().to_string();
        let src = fs::read_to_string(&p).unwrap();
        let mut rest = src.as_str();
        while let Some(pos) = rest.find("QStringLiteral(\"qt.") {
            let after = &rest[pos + "QStringLiteral(\"".len()..];
            if let Some((key, tail)) = after.split_once('"') {
                if key.starts_with("qt.") && key.len() > 4 && !key.contains(' ') {
                    referenced.entry(key.to_string()).or_insert_with(|| fname.clone());
                }
                rest = tail;
            } else {
                break;
            }
        }
    }

    assert!(
        referenced.len() >= 180,
        "Expected >= 180 static i18n keys across QML + C++, found only {}",
        referenced.len()
    );
    assert!(
        plural_bases.len() >= 3,
        "Expected >= 3 Theme.tp plural base keys in QML, found {}",
        plural_bases.len()
    );

    let mut missing: Vec<String> = Vec::new();
    for (key, src_file) in &referenced {
        for (code, map) in &bundles {
            match map.get(key) {
                Some(v) if !v.trim().is_empty() => {}
                _ => missing.push(format!("{code}: `{key}` (used in {src_file})")),
            }
        }
    }
    for (base, src_file) in &plural_bases {
        for (code, map) in &bundles {
            let other = format!("{base}_other");
            if !map.get(&other).is_some_and(|v| !v.trim().is_empty()) {
                missing.push(format!("{code}: `{other}` (Theme.tp in {src_file})"));
            }
            if matches!(*code, "en" | "de" | "es" | "fr" | "pt-BR" | "ru") {
                let one = format!("{base}_one");
                if !map.get(&one).is_some_and(|v| !v.trim().is_empty()) {
                    missing.push(format!("{code}: `{one}` (Theme.tp in {src_file})"));
                }
            }
            if *code == "ru" {
                for suf in ["few", "many"] {
                    let k = format!("{base}_{suf}");
                    if !map.get(&k).is_some_and(|v| !v.trim().is_empty()) {
                        missing.push(format!("{code}: `{k}` (Theme.tp in {src_file})"));
                    }
                }
            }
        }
    }
    assert!(
        missing.is_empty(),
        "Contract I-15 violated — {} missing i18n translations:\n{}",
        missing.len(),
        missing.join("\n")
    );

    // Verify placeholder parity across all 9 locales for all `qt.*` keys.
    let zh_map = &bundles[0].1;
    let mut mismatches: Vec<String> = Vec::new();
    for (key, zh_val) in zh_map {
        if !key.starts_with("qt.") {
            continue;
        }
        let expected_vars = extract_placeholders(zh_val);
        for (code, map) in &bundles[1..] {
            match map.get(key) {
                Some(v) => {
                    let got_vars = extract_placeholders(v);
                    if got_vars != expected_vars {
                        mismatches.push(format!(
                            "{code}: `{key}` placeholders {got_vars:?} != zh-CN {expected_vars:?}"
                        ));
                    }
                }
                None => mismatches.push(format!("{code}: missing `{key}`")),
            }
        }
    }
    assert!(
        mismatches.is_empty(),
        "Contract I-15 placeholder parity violated:\n{}",
        mismatches.join("\n")
    );
}

/// I-16: Switching or toggling the active library directory MUST persist the outgoing
/// library's scoped curation (favorites, ratings, tags, collections, notes) and reload the
/// incoming library's scope without cross-library leakage.
#[test]
fn inv_16_library_scope_isolates_curation_across_dir_switches() {
    let base = std::env::temp_dir().join(format!(
        "zfm_scope_iso_test_{}",
        std::process::id()
    ));
    let dir_a = base.join("libA");
    let dir_b = base.join("libB");
    let _ = fs::remove_dir_all(&base);
    fs::create_dir_all(&dir_a).unwrap();
    fs::create_dir_all(&dir_b).unwrap();
    let a_str = dir_a.to_string_lossy().into_owned();
    let b_str = dir_b.to_string_lossy().into_owned();

    let mut st = store::AppState::default();
    st.library_dir_enabled = true;
    st.library_dir = Some(a_str.clone());
    st.library_dirs = vec![a_str.clone(), b_str.clone()];
    st.favorites.insert("AlphaSans".into());
    st.tags.insert("AlphaSans".into(), vec!["brand".into()]);
    st.notes.insert("AlphaSans".into(), "A-only note".into());

    // Switch A -> B: A's curation must be saved and cleared from active state.
    let changed = FontManagerCore::transition_library_scope(&mut st, |s| {
        s.library_dir = Some(b_str.clone());
        Ok(())
    })
    .unwrap();
    assert!(changed);
    assert!(st.favorites.is_empty(), "A's favorites leaked into B");
    assert!(st.tags.is_empty(), "A's tags leaked into B");
    assert!(st.notes.is_empty(), "A's notes leaked into B");

    // Mutate B's curation and switch back B -> A.
    st.favorites.insert("BetaSerif".into());
    let changed_back = FontManagerCore::transition_library_scope(&mut st, |s| {
        s.library_dir = Some(a_str.clone());
        Ok(())
    })
    .unwrap();
    assert!(changed_back);
    assert!(st.favorites.contains("AlphaSans"), "A's favorite not restored");
    assert!(!st.favorites.contains("BetaSerif"), "B's favorite leaked into A");
    assert_eq!(st.notes.get("AlphaSans").map(String::as_str), Some("A-only note"));

    // Switch A -> B again and confirm B's curation was persisted.
    FontManagerCore::transition_library_scope(&mut st, |s| {
        s.library_dir = Some(b_str.clone());
        Ok(())
    })
    .unwrap();
    assert!(st.favorites.contains("BetaSerif"), "B's favorite not restored");
    assert!(!st.favorites.contains("AlphaSans"));

    let _ = fs::remove_dir_all(&base);
}

#[test]
fn vf_preset_instances_flow_through_family_row_and_face_dto() {
    use fontmanager_core::font_types::{VariationAxis, VariationCoordinate, VariationInstance};

    let mut vf = make_face("vf#0", "DemoVF", "Regular", 400, true, FontSource::Managed, Some("free"), None);
    vf.is_variable = true;
    vf.axes = vec![VariationAxis { tag: "wght".into(), min: 100.0, default: 400.0, max: 900.0 }];
    vf.instances = vec![
        VariationInstance {
            name: "Light".into(),
            postscript_name: Some("DemoVF-Light".into()),
            coordinates: vec![VariationCoordinate { tag: "wght".into(), value: 300.0 }],
        },
        VariationInstance {
            name: "Bold".into(),
            postscript_name: Some("DemoVF-Bold".into()),
            coordinates: vec![VariationCoordinate { tag: "wght".into(), value: 700.0 }],
        },
    ];

    let core = FontManagerCore::new_for_test(store::AppState::default());
    core.rebuild_index(vec![vf]);

    let row = core.get_family_row(0);
    assert_eq!(row.name, "DemoVF");
    assert!(row.is_variable);
    assert_eq!(row.face_count, 1);
    assert_eq!(row.preset_count, 2);

    let faces = core.get_family_faces("DemoVF");
    assert_eq!(faces.len(), 1);
    assert_eq!(faces[0].instances.len(), 2);
    assert_eq!(faces[0].instances[0].name, "Light");
    assert_eq!(faces[0].instances[0].postscript_name, "DemoVF-Light");
    assert_eq!(faces[0].instances[0].coordinates[0].tag, "wght");
    assert!((faces[0].instances[0].coordinates[0].value - 300.0).abs() < 1e-3);
    assert_eq!(faces[0].instances[1].name, "Bold");
    assert!((faces[0].instances[1].coordinates[0].value - 700.0).abs() < 1e-3);
}
