//! Repeatable Release-mode microbenchmarks for FontManager Qt6 + FFI hot paths.
//! Run with:
//! `cargo test -p fontmanager-ffi --release --offline bench_all_hotpaths -- --ignored --nocapture`

use crate::engine::FontManagerCore;
use crate::ffi::FilterQueryDto;
use crate::raster::{rasterize_text, PreviewCache, RasterKey, RenderedBitmap, DEFAULT_CACHE_LIMIT_BYTES};
use fontmanager_core::font_types::{Classification, FontFace, FontFormat, FontSource};
use fontmanager_core::store;
use std::hint::black_box;
use std::time::Instant;

fn make_synthetic_core(num_families: usize) -> FontManagerCore {
    let mut st = store::AppState::default();
    let mut col_members = Vec::with_capacity(400);
    let mut faces = Vec::with_capacity(num_families * 3);
    let classes = [
        Classification::Sans,
        Classification::Serif,
        Classification::Mono,
        Classification::Display,
        Classification::Script,
    ];
    let cpy = ["free_commercial", "free_personal", "paid", "unknown"];
    let styles = [("Regular", 400u16, false), ("Bold", 700, false), ("Italic", 400, true)];

    for i in 0..num_families {
        let fam = format!("FontFamily_{:04}_测试字族", i);
        if i % 5 == 0 {
            st.favorites.insert(fam.clone());
        }
        if i % 4 == 0 {
            st.tags.insert(fam.clone(), vec!["品牌设计".into(), "海报标题".into(), format!("tag_{}", i % 20)]);
        }
        if i % 6 == 0 {
            st.notes.insert(fam.clone(), format!("客户项目 A-{} 推荐使用", i));
        }
        if i < 400 {
            col_members.push(fam.clone());
        }
        for (si, &(style, weight, italic)) in styles.iter().enumerate() {
            let id = format!("f_{}_{}", i, si);
            faces.push(FontFace {
                id: id.clone(),
                path: format!("C:/Fonts/{fam}/{id}.ttf"),
                preview_path: None,
                face_index: 0,
                family: fam.clone(),
                style: style.into(),
                postscript_name: Some(format!("FontFamily{:04}-{}", i, style)),
                localized_names: Vec::new(),
                foundry: Some("Bench Foundry".into()),
                license: Some("OFL-1.1".into()),
                license_url: None,
                copyright: Some("Copyright Bench".into()),
                copyright_class: Some(cpy[i % cpy.len()].into()),
                license_note: None,
                format: if i % 3 == 0 { FontFormat::Otf } else { FontFormat::Ttf },
                is_variable: i % 10 == 0,
                axes: Vec::new(),
                instances: Vec::new(),
                weight,
                italic,
                monospaced: classes[i % classes.len()] == Classification::Mono,
                classification: classes[i % classes.len()],
                panose: None,
                s_family_class: None,
                scripts: vec!["Latn".into(), "Hani".into()],
                features: vec!["liga".into(), "kern".into()],
                glyph_count: 6500,
                incomplete: None,
                name_fallback: false,
                file_size: 250_000 + (i as u64 * 17),
                source: if i % 8 == 0 { FontSource::System } else { FontSource::Managed },
                deactivatable: i % 8 != 0,
                active: i % 2 == 0,
                added_at: Some(1_700_000_000 + i as u64),
            });
        }
    }
    st.collections.insert("Design".into(), col_members);

    let core = FontManagerCore::new_for_test(st);
    core.rebuild_index(faces);
    core
}

#[test]
#[ignore]
fn bench_all_hotpaths() {
    let core = make_synthetic_core(2000);
    assert_eq!(core.filtered_family_count(), 2000);

    // 1. recompute_filter (default name sort, 2000 families)
    let q_all = FilterQueryDto {
        nav_mode: "all".into(),
        sort_by: "name".into(),
        ..Default::default()
    };
    let iters = 100;
    let t0 = Instant::now();
    for _ in 0..iters {
        black_box(core.set_filter(&q_all));
    }
    let d_filter_name = t0.elapsed().as_secs_f64() * 1e6 / iters as f64;

    // 2. recompute_filter (search + collection nav, 2000 families)
    let q_col = FilterQueryDto {
        nav_mode: "collection:Design".into(),
        search: "海报".into(),
        sort_by: "name".into(),
        ..Default::default()
    };
    let t0 = Instant::now();
    for _ in 0..iters {
        black_box(core.set_filter(&q_col));
    }
    let d_filter_col = t0.elapsed().as_secs_f64() * 1e6 / iters as f64;

    // Reset to all 2000
    core.set_filter(&q_all);

    // 3. Viewport model reads: simulate 30 visible cards x 23 roles via chunk-cached batch FFI
    let t0 = Instant::now();
    for _ in 0..200 {
        let batch = core.get_family_rows_range(0, 32);
        for row in 0..30usize {
            let item = &batch[row];
            for _role in 0..23 {
                black_box(&item.name);
            }
        }
    }
    let d_viewport_batched = t0.elapsed().as_secs_f64() * 1e6 / 200.0;

    // 4. notifyFamilyMutated: O(1) find_filtered_family_row (2000 families)
    let target_name = "FontFamily_1999_测试字族";
    // Warm reverse map once, then measure amortized O(1) lookups
    black_box(core.find_filtered_family_row(target_name));
    let t0 = Instant::now();
    for _ in 0..10_000 {
        black_box(core.find_filtered_family_row(target_name));
    }
    let d_find_row_o1 = t0.elapsed().as_secs_f64() * 1e6 / 10_000.0;

    // 5. get_family_faces lookup on last family (1000 lookups)
    let t0 = Instant::now();
    for _ in 0..1000 {
        black_box(core.get_family_faces(target_name));
    }
    let d_get_faces = t0.elapsed().as_secs_f64() * 1e6 / 1000.0;

    // 6. PreviewCache LRU 10,000 get hits across 800 entries
    let mut cache = PreviewCache::new(DEFAULT_CACHE_LIMIT_BYTES);
    let mut keys = Vec::with_capacity(800);
    for i in 0..800u32 {
        let k = RasterKey {
            face_id: format!("face_{i}"),
            text: "永和九年 FontManager 0123".into(),
            size_tenth_px: 320,
            dpr_hundredths: 200,
            max_width_px: 480,
            color_rgba: 0xE8E8E8FF,
            variation_spec: String::new(),
            features_spec: String::new(),
        };
        cache.insert(
            k.clone(),
            RenderedBitmap {
                width: 64,
                height: 32,
                baseline_y: 24,
                rgba: vec![0u8; 64 * 32 * 4],
            },
        );
        keys.push(k);
    }
    let t0 = Instant::now();
    for step in 0..10_000usize {
        black_box(cache.get(&keys[(step * 131) % keys.len()]));
    }
    let d_cache_10k = t0.elapsed().as_secs_f64() * 1e6;

    // 7. rasterize_text on a real Windows system font (if available)
    let font_candidates = [
        r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\msyh.ttc",
    ];
    let mut d_raster_us = 0.0;
    for p in font_candidates {
        if let Ok(bytes) = std::fs::read(p) {
            let t0 = Instant::now();
            for _ in 0..100 {
                black_box(rasterize_text(
                    &bytes,
                    0,
                    "FontManager Quick Preview 0123456789",
                    32.0,
                    2.0,
                    960,
                    0xE8E8E8FF,
                    "",
                    "",
                ));
            }
            d_raster_us = t0.elapsed().as_secs_f64() * 1e6 / 100.0;
            break;
        }
    }

    println!("=== BENCHMARK RESULTS ===");
    println!("1. recompute_filter (all, name sort, 2000 fam): {:>10.2} us/op", d_filter_name);
    println!("2. recompute_filter (col+search, 2000 fam)    : {:>10.2} us/op", d_filter_col);
    println!("3. viewport 30 rows x 23 roles (batched FFI)  : {:>10.2} us/frame", d_viewport_batched);
    println!("4. find row by name (O(1) FFI lookup, 2000)   : {:>10.3} us/op", d_find_row_o1);
    println!("5. get_family_faces (last of 2000)            : {:>10.2} us/op", d_get_faces);
    println!("6. PreviewCache 10,000 LRU hits (800 entries) : {:>10.2} us/10k", d_cache_10k);
    println!("7. rasterize_text (real TTF @ 2x DPR)         : {:>10.2} us/op", d_raster_us);
}
