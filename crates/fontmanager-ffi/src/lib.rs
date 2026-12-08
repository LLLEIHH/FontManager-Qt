//! C++ / Qt 6 `cxx` bridge exposing `fontmanager-core` and the 4K Rust rasterizer.

mod engine;
mod raster;

pub use engine::FontManagerCore;

#[cxx::bridge(namespace = "zfm")]
pub mod ffi {
    #[derive(Default)]
    struct VariationAxisDto {
        tag: String,
        min: f32,
        default_val: f32,
        max: f32,
    }

    #[derive(Default)]
    struct FaceSummaryDto {
        id: String,
        path: String,
        preview_path: String,
        face_index: u32,
        family: String,
        style: String,
        postscript_name: String,
        format: String,
        weight: u16,
        italic: bool,
        is_variable: bool,
        active: bool,
        deactivatable: bool,
        source: String,
        glyph_count: u16,
        file_size: u64,
        axes: Vec<VariationAxisDto>,
    }

    #[derive(Default)]
    struct FamilyRowDto {
        name: String,
        display_name: String,
        classification: String,
        format: String,
        copyright_class: String,
        source: String,
        face_count: u32,
        active_count: u32,
        all_active: bool,
        any_active: bool,
        favorite: bool,
        is_variable: bool,
        primary_face_id: String,
        primary_path: String,
        primary_face_index: u32,
        tags: Vec<String>,
    }

    #[derive(Default)]
    struct FilterQueryDto {
        search: String,
        classification: String,
        nav_mode: String,
        sort_by: String,
    }

    #[derive(Default)]
    struct LibraryStatsDto {
        total_families: u32,
        filtered_families: u32,
        total_faces: u32,
        active_families: u32,
        favorite_families: u32,
        cache_bytes: u64,
        cache_limit_bytes: u64,
        process_rss_bytes: u64,
    }

    #[derive(Default)]
    struct RasterImageDto {
        width: u32,
        height: u32,
        rgba: Vec<u8>,
        ok: bool,
    }

    #[derive(Default)]
    struct TagCountDto {
        name: String,
        count: u32,
    }

    extern "Rust" {
        type FontManagerCore;

        fn create_core() -> Box<FontManagerCore>;
        fn app_version() -> String;
        fn scan_library_sync(core: &FontManagerCore) -> Result<u32>;
        fn set_filter(core: &FontManagerCore, query: &FilterQueryDto) -> u32;
        fn filtered_family_count(core: &FontManagerCore) -> u32;
        fn get_family_row(core: &FontManagerCore, index: u32) -> FamilyRowDto;
        fn get_family_faces(core: &FontManagerCore, family_name: &str) -> Vec<FaceSummaryDto>;
        fn set_family_active(core: &FontManagerCore, family_name: &str, active: bool)
            -> Result<bool>;
        fn set_favorite(core: &FontManagerCore, family_name: &str, favorite: bool) -> Result<bool>;
        fn list_tags(core: &FontManagerCore) -> Vec<TagCountDto>;
        fn list_collections(core: &FontManagerCore) -> Vec<TagCountDto>;
        fn library_stats(core: &FontManagerCore) -> LibraryStatsDto;
        #[allow(clippy::too_many_arguments)]
        fn render_preview_rgba(
            core: &FontManagerCore,
            face_id: &str,
            text: &str,
            size_px: f32,
            dpr: f32,
            max_width_px: u32,
            color_rgba: u32,
            variation_spec: &str,
        ) -> RasterImageDto;
        fn set_raster_cache_limit_mb(core: &FontManagerCore, mb: u32);
        fn clear_raster_cache(core: &FontManagerCore);
        fn get_charset_codepoints(
            core: &FontManagerCore,
            face_id: &str,
            max_count: u32,
        ) -> Vec<u32>;
        fn get_ui_scale_pref(core: &FontManagerCore) -> f64;
        fn set_ui_scale_pref(core: &FontManagerCore, scale: f64) -> Result<()>;
        fn get_theme_pref(core: &FontManagerCore) -> String;
        fn set_theme_pref(core: &FontManagerCore, theme: &str) -> Result<()>;
    }
}

fn create_core() -> Box<FontManagerCore> {
    Box::new(FontManagerCore::new())
}

fn app_version() -> String {
    env!("CARGO_PKG_VERSION").to_string()
}

fn scan_library_sync(core: &FontManagerCore) -> Result<u32, String> {
    core.scan_library_sync()
}

fn set_filter(core: &FontManagerCore, query: &ffi::FilterQueryDto) -> u32 {
    core.set_filter(query)
}

fn filtered_family_count(core: &FontManagerCore) -> u32 {
    core.filtered_family_count()
}

fn get_family_row(core: &FontManagerCore, index: u32) -> ffi::FamilyRowDto {
    core.get_family_row(index)
}

fn get_family_faces(core: &FontManagerCore, family_name: &str) -> Vec<ffi::FaceSummaryDto> {
    core.get_family_faces(family_name)
}

fn set_family_active(core: &FontManagerCore, family_name: &str, active: bool) -> Result<bool, String> {
    core.set_family_active(family_name, active)
}

fn set_favorite(core: &FontManagerCore, family_name: &str, favorite: bool) -> Result<bool, String> {
    core.set_favorite(family_name, favorite)
}

fn list_tags(core: &FontManagerCore) -> Vec<ffi::TagCountDto> {
    core.list_tags()
}

fn list_collections(core: &FontManagerCore) -> Vec<ffi::TagCountDto> {
    core.list_collections()
}

fn library_stats(core: &FontManagerCore) -> ffi::LibraryStatsDto {
    core.library_stats()
}

#[allow(clippy::too_many_arguments)]
fn render_preview_rgba(
    core: &FontManagerCore,
    face_id: &str,
    text: &str,
    size_px: f32,
    dpr: f32,
    max_width_px: u32,
    color_rgba: u32,
    variation_spec: &str,
) -> ffi::RasterImageDto {
    core.render_preview_rgba(
        face_id,
        text,
        size_px,
        dpr,
        max_width_px,
        color_rgba,
        variation_spec,
    )
}

fn set_raster_cache_limit_mb(core: &FontManagerCore, mb: u32) {
    core.set_raster_cache_limit_mb(mb);
}

fn clear_raster_cache(core: &FontManagerCore) {
    core.clear_raster_cache();
}

fn get_charset_codepoints(core: &FontManagerCore, face_id: &str, max_count: u32) -> Vec<u32> {
    core.get_charset_codepoints(face_id, max_count)
}

fn get_ui_scale_pref(core: &FontManagerCore) -> f64 {
    core.get_ui_scale_pref()
}

fn set_ui_scale_pref(core: &FontManagerCore, scale: f64) -> Result<(), String> {
    core.set_ui_scale_pref(scale)
}

fn get_theme_pref(core: &FontManagerCore) -> String {
    core.get_theme_pref()
}

fn set_theme_pref(core: &FontManagerCore, theme: &str) -> Result<(), String> {
    core.set_theme_pref(theme)
}
