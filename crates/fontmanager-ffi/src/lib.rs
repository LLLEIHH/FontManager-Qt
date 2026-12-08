//! C++ / Qt 6 `cxx` bridge exposing `fontmanager-core` and the 4K Rust rasterizer.

mod engine;
mod http_api;
mod i18n;
mod parity;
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
        scripts: Vec<String>,
        features: Vec<String>,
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
        rating: u8,
        is_variable: bool,
        primary_face_id: String,
        primary_path: String,
        primary_face_index: u32,
        tags: Vec<String>,
        session_active: bool,
        has_conflict: bool,
        broken_faces: u32,
        total_size: u64,
        glyph_count: u32,
        copyright_expired: bool,
    }

    #[derive(Default)]
    struct FamilyDetailMetaDto {
        family: String,
        rating: u8,
        favorite: bool,
        note: String,
        copyright: String,
        copyright_class: String,
        auto_copyright_class: String,
        copyright_override: String,
        copyright_expiry: String,
        copyright_expired: bool,
        license: String,
        license_url: String,
        license_note: String,
        foundry: String,
        tags: Vec<String>,
        collections: Vec<String>,
        snapshots: Vec<String>,
        info_files: Vec<String>,
        conflict_paths: Vec<String>,
        han_count: u32,
        charset_total: u32,
        session_active: bool,
        total_size: u64,
    }

    #[derive(Default)]
    struct FilterQueryDto {
        search: String,
        classification: String,
        copyright_filter: String,
        nav_mode: String,
        sort_by: String,
        rating_min: u8,
        source_filter: String,
        script_filter: String,
        format_filter: String,
        feature_filter: String,
        char_filter: String,
        variable_only: bool,
        toggleable_only: bool,
        incomplete_only: bool,
    }

    #[derive(Default)]
    struct LibraryStatsDto {
        total_families: u32,
        filtered_families: u32,
        total_faces: u32,
        active_families: u32,
        session_families: u32,
        deactivated_families: u32,
        system_families: u32,
        last_imported_families: u32,
        variable_families: u32,
        favorite_families: u32,
        trash_count: u32,
        snapshot_count: u32,
        cache_bytes: u64,
        cache_limit_bytes: u64,
        process_rss_bytes: u64,
    }

    #[derive(Default)]
    struct RasterImageDto {
        width: u32,
        height: u32,
        baseline_y: u32,
        rgba: Vec<u8>,
        ok: bool,
    }

    #[derive(Default)]
    struct TagCountDto {
        name: String,
        count: u32,
        color: String,
        group: String,
    }

    #[derive(Default)]
    struct TagGroupDto {
        name: String,
        color: String,
    }

    #[derive(Default)]
    struct SnapshotSummaryDto {
        name: String,
        created_at: u64,
        entry_count: u32,
    }

    #[derive(Default)]
    struct TrashEntryDto {
        id: String,
        original_path: String,
        trashed_path: String,
        family: String,
        trashed_at: u64,
    }

    #[derive(Default)]
    struct ApplyReportDto {
        name: String,
        activated: u32,
        deactivated: u32,
        missing: u32,
    }

    #[derive(Default)]
    struct ImportReportDto {
        installed_count: u32,
        duplicate_count: u32,
        error_count: u32,
        summary: String,
    }

    #[derive(Default)]
    struct LocaleOptionDto {
        code: String,
        label: String,
    }

    #[derive(Default)]
    struct SettingsDto {
        library_dir: String,
        default_library_dir: String,
        library_dir_enabled: bool,
        library_dirs: Vec<String>,
        data_root: String,
        extra_dirs: Vec<String>,
        auto_activate_imports: bool,
        watch_enabled: bool,
        online_fonts_enabled: bool,
        affinity_enabled: bool,
        affinity_deactivate_on_quit: bool,
        close_to_tray: bool,
        start_minimized: bool,
        restore_on_launch: bool,
        reduce_motion: bool,
        sound_level: String,
        quickbar_hotkey: String,
        quickbar_hotkey_opens: bool,
        text_render_mode: String,
        frame_glow: String,
        frame_glow_quick: String,
        reduce_transparency: bool,
        auto_tag_enabled: bool,
        update_check_auto: bool,
        export_fonts: bool,
        last_pack_at: String,
        detail_panel_width: u32,
        sidebar_width: u32,
        autostart: bool,
        import_mode: String,
    }

    #[derive(Default)]
    struct AffinityStatusDto {
        enabled: bool,
        reachable: bool,
        version: String,
        doc_count: u32,
        error: String,
    }

    #[derive(Default)]
    struct LabelResyncReportDto {
        dry_run: bool,
        checked: u32,
        changed: u32,
        unchanged: u32,
        no_evidence: u32,
        errors: Vec<String>,
        samples: Vec<String>,
    }

    #[derive(Default)]
    struct InstalledPluginDto {
        id: String,
        name: String,
        version: String,
        description: String,
        dir: String,
        enabled: bool,
    }

    #[derive(Default)]
    struct UpdateInfoDto {
        current: String,
        latest: String,
        has_update: bool,
        url: String,
        notes: String,
        published_at: String,
    }

    #[derive(Default)]
    struct RunningAppsDto {
        photoshop: bool,
        illustrator: bool,
        coreldraw: bool,
    }

    #[derive(Default)]
    struct OnlineFamilyDto {
        id: String,
        family: String,
        category: String,
        license: String,
        variable: bool,
        weight_count: u32,
        subsets: String,
        installed: bool,
    }

    #[derive(Default)]
    struct ApiStatusDto {
        enabled: bool,
        running: bool,
        port: u16,
        requested_port: u16,
        token: String,
        base_url: String,
        api_json_path: String,
        dangerous: bool,
    }

    #[derive(Default)]
    struct DuplicateFileDto {
        path: String,
        file_name: String,
        family: String,
        style: String,
        format: String,
        file_size: u64,
        active: bool,
        in_managed: bool,
        recommended_keep: bool,
    }

    #[derive(Default)]
    struct DuplicateGroupDto {
        group_id: String,
        kind: String,
        title: String,
        subtitle: String,
        reclaimable_bytes: u64,
        items: Vec<DuplicateFileDto>,
    }

    #[derive(Default)]
    struct SystemDedupeReportDto {
        moved: u32,
        failed: u32,
        bytes: u64,
        dest: String,
        dry_run: bool,
        skipped_different: u32,
        skipped_partial: u32,
        samples: Vec<String>,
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
        fn get_family_detail_meta(core: &FontManagerCore, family_name: &str)
            -> FamilyDetailMetaDto;

        fn set_family_active(core: &FontManagerCore, family_name: &str, active: bool)
            -> Result<bool>;
        fn set_families_active_bulk(
            core: &FontManagerCore,
            families: &[String],
            active: bool,
        ) -> Result<u32>;
        fn set_face_active(core: &FontManagerCore, face_id: &str, active: bool) -> Result<bool>;
        fn set_favorite(core: &FontManagerCore, family_name: &str, favorite: bool) -> Result<bool>;
        fn set_rating(core: &FontManagerCore, family_name: &str, stars: u8) -> Result<u8>;
        fn set_family_tags(
            core: &FontManagerCore,
            family_name: &str,
            tags: &[String],
        ) -> Result<()>;
        fn add_tag_to_families(
            core: &FontManagerCore,
            families: &[String],
            tag: &str,
        ) -> Result<u32>;
        fn set_family_note(core: &FontManagerCore, family_name: &str, note: &str) -> Result<()>;

        // Tags & Collections
        fn list_tags(core: &FontManagerCore) -> Vec<TagCountDto>;
        fn list_collections(core: &FontManagerCore) -> Vec<TagCountDto>;
        fn create_collection(
            core: &FontManagerCore,
            name: &str,
            families: &[String],
        ) -> Result<()>;
        fn add_families_to_collection(
            core: &FontManagerCore,
            name: &str,
            families: &[String],
        ) -> Result<u32>;
        fn delete_collection(core: &FontManagerCore, name: &str) -> Result<()>;
        fn apply_collection(
            core: &FontManagerCore,
            name: &str,
            merge: bool,
        ) -> Result<ApplyReportDto>;

        // Snapshots
        fn list_snapshots(core: &FontManagerCore) -> Vec<SnapshotSummaryDto>;
        fn create_snapshot(core: &FontManagerCore, name: &str) -> Result<u32>;
        fn delete_snapshot(core: &FontManagerCore, name: &str) -> Result<()>;
        fn apply_snapshot(
            core: &FontManagerCore,
            name: &str,
            merge: bool,
        ) -> Result<ApplyReportDto>;

        // Trash & Import
        fn list_trash(core: &FontManagerCore) -> Vec<TrashEntryDto>;
        fn trash_families(core: &FontManagerCore, families: &[String]) -> Result<u32>;
        fn restore_trash_entry(core: &FontManagerCore, entry_id: &str) -> Result<bool>;
        fn delete_trash_entry(core: &FontManagerCore, entry_id: &str) -> Result<()>;
        fn empty_trash(core: &FontManagerCore) -> Result<()>;
        fn import_font_paths(
            core: &FontManagerCore,
            paths: &[String],
            mode: &str,
        ) -> Result<ImportReportDto>;

        // Stats & 4K Rasterizer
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
            features_spec: &str,
        ) -> RasterImageDto;
        #[allow(clippy::too_many_arguments)]
        fn try_cached_preview_rgba(
            core: &FontManagerCore,
            face_id: &str,
            text: &str,
            size_px: f32,
            dpr: f32,
            max_width_px: u32,
            color_rgba: u32,
            variation_spec: &str,
            features_spec: &str,
        ) -> RasterImageDto;
        fn set_raster_cache_limit_mb(core: &FontManagerCore, mb: u32);
        fn clear_raster_cache(core: &FontManagerCore);
        fn get_charset_codepoints(
            core: &FontManagerCore,
            face_id: &str,
            max_count: u32,
        ) -> Vec<u32>;

        // Preferences & 9-language i18n
        fn get_ui_scale_pref(core: &FontManagerCore) -> f64;
        fn set_ui_scale_pref(core: &FontManagerCore, scale: f64) -> Result<()>;
        fn get_theme_pref(core: &FontManagerCore) -> String;
        fn set_theme_pref(core: &FontManagerCore, theme: &str) -> Result<()>;
        fn get_locale_pref(core: &FontManagerCore) -> String;
        fn set_locale_pref(core: &FontManagerCore, locale: &str) -> Result<()>;
        fn available_locales() -> Vec<LocaleOptionDto>;
        fn translate_key(locale: &str, key: &str) -> String;
        fn locale_bundle_json(locale: &str) -> String;

        // Phase 3: Settings, Extra Dirs, Watcher
        fn get_settings(core: &FontManagerCore) -> SettingsDto;
        fn add_extra_dir(core: &FontManagerCore, dir: &str) -> Result<bool>;
        fn remove_extra_dir(core: &FontManagerCore, dir: &str) -> Result<bool>;
        fn set_auto_activate_imports(core: &FontManagerCore, on: bool) -> Result<()>;
        fn set_watch_enabled(core: &FontManagerCore, on: bool) -> Result<()>;
        fn set_online_fonts_enabled(core: &FontManagerCore, on: bool) -> Result<()>;
        fn set_affinity_enabled(core: &FontManagerCore, on: bool) -> Result<()>;
        fn set_close_to_tray(core: &FontManagerCore, on: bool) -> Result<()>;
        fn set_detail_panel_width(core: &FontManagerCore, width: u32) -> Result<()>;
        fn set_sidebar_width(core: &FontManagerCore, width: u32) -> Result<()>;
        fn set_import_mode(core: &FontManagerCore, mode: &str) -> Result<()>;
        fn poll_watcher_dirty(core: &FontManagerCore) -> bool;
        fn check_for_update(force: bool) -> Result<UpdateInfoDto>;

        // Phase 3: Export / Pack & Design App Integration
        fn export_family_zip(
            core: &FontManagerCore,
            family_name: &str,
            dest_zip: &str,
        ) -> Result<String>;
        fn export_library_pack(core: &FontManagerCore, dest_path: &str) -> Result<String>;
        fn import_library_pack(core: &FontManagerCore, src_path: &str) -> Result<String>;
        fn running_design_apps() -> RunningAppsDto;
        fn apply_face_to_app(
            core: &FontManagerCore,
            face_id: &str,
            target_app: &str,
        ) -> Result<String>;

        // Phase 3: Online Fonts (Google Fonts / Fontsource)
        fn fetch_online_catalogue(
            core: &FontManagerCore,
            force: bool,
        ) -> Result<Vec<OnlineFamilyDto>>;
        fn install_online_family(core: &FontManagerCore, id: &str) -> Result<String>;

        // Phase 5: Local HTTP API & Duplicate Detection / Cleanup
        fn get_api_status(core: &FontManagerCore) -> ApiStatusDto;
        fn set_api_enabled(core: &FontManagerCore, enabled: bool) -> Result<ApiStatusDto>;
        fn set_api_port(core: &FontManagerCore, port: u16) -> Result<ApiStatusDto>;
        fn set_api_dangerous(core: &FontManagerCore, dangerous: bool) -> Result<ApiStatusDto>;
        fn reset_api_token(core: &FontManagerCore) -> Result<ApiStatusDto>;

        fn scan_library_duplicates(core: &FontManagerCore) -> Vec<DuplicateGroupDto>;
        fn trash_duplicate_files(core: &FontManagerCore, paths: &[String]) -> Result<u32>;
        fn dedupe_against_system(
            core: &FontManagerCore,
            dry_run: bool,
        ) -> Result<SystemDedupeReportDto>;
        fn restore_system_deduped(core: &FontManagerCore) -> Result<SystemDedupeReportDto>;

        // Phase 6: Full Original Feature Parity
        fn activate_families_session(
            core: &FontManagerCore,
            families: &[String],
        ) -> Result<u32>;
        fn revert_session_activations(core: &FontManagerCore) -> u32;
        fn set_copyright_status(
            core: &FontManagerCore,
            family: &str,
            status: &str,
        ) -> Result<String>;
        fn set_copyright_expiry(
            core: &FontManagerCore,
            family: &str,
            expiry: &str,
        ) -> Result<()>;

        fn list_tag_groups(core: &FontManagerCore) -> Vec<TagGroupDto>;
        fn set_tag_color(core: &FontManagerCore, tag: &str, color: &str) -> Result<()>;
        fn set_tag_group(core: &FontManagerCore, tag: &str, group: &str) -> Result<()>;
        fn rename_tag(core: &FontManagerCore, old_name: &str, new_name: &str) -> Result<u32>;
        fn delete_tag(core: &FontManagerCore, tag: &str) -> Result<u32>;
        fn create_tag_group(core: &FontManagerCore, name: &str, color: &str) -> Result<()>;
        fn rename_tag_group(
            core: &FontManagerCore,
            old_name: &str,
            new_name: &str,
        ) -> Result<()>;
        fn delete_tag_group(core: &FontManagerCore, name: &str) -> Result<()>;

        fn rename_collection(
            core: &FontManagerCore,
            old_name: &str,
            new_name: &str,
        ) -> Result<()>;
        fn remove_families_from_collection(
            core: &FontManagerCore,
            name: &str,
            families: &[String],
        ) -> Result<u32>;
        fn create_snapshot_from_collection(
            core: &FontManagerCore,
            col_name: &str,
            snap_name: &str,
        ) -> Result<u32>;
        fn rename_snapshot(
            core: &FontManagerCore,
            old_name: &str,
            new_name: &str,
        ) -> Result<()>;
        fn clear_snapshot(core: &FontManagerCore, name: &str) -> Result<()>;
        fn add_active_to_snapshot(core: &FontManagerCore, name: &str) -> Result<u32>;
        fn toggle_family_in_snapshot(
            core: &FontManagerCore,
            snap_name: &str,
            family_name: &str,
        ) -> Result<bool>;
        fn remove_missing_from_snapshot(core: &FontManagerCore, name: &str) -> Result<u32>;
        fn export_snapshot_file(
            core: &FontManagerCore,
            name: &str,
            dest_path: &str,
        ) -> Result<String>;
        fn import_snapshot_file(
            core: &FontManagerCore,
            src_path: &str,
            mode: &str,
        ) -> Result<String>;

        fn export_single_face(
            core: &FontManagerCore,
            face_id: &str,
            dest_path: &str,
        ) -> Result<String>;
        fn export_families_to_dir(
            core: &FontManagerCore,
            families: &[String],
            dest_dir: &str,
        ) -> Result<u32>;
        fn export_font_list_md(
            core: &FontManagerCore,
            families: &[String],
            title: &str,
            dest_path: &str,
        ) -> Result<String>;
        fn export_curation_json(core: &FontManagerCore, dest_path: &str) -> Result<String>;
        fn import_curation_json(core: &FontManagerCore, src_path: &str) -> Result<String>;

        fn set_library_dir_enabled(core: &FontManagerCore, enabled: bool) -> Result<()>;
        fn add_library_dir(core: &FontManagerCore, dir: &str) -> Result<()>;
        fn switch_library_dir(core: &FontManagerCore, dir: &str) -> Result<()>;
        fn change_library_dir(core: &FontManagerCore, old_dir: &str, new_dir: &str) -> Result<()>;
        fn remove_library_dir(core: &FontManagerCore, dir: &str) -> Result<()>;
        fn resync_library_labels(
            core: &FontManagerCore,
            dry_run: bool,
        ) -> Result<LabelResyncReportDto>;

        fn set_affinity_deactivate_on_quit(core: &FontManagerCore, on: bool) -> Result<()>;
        fn get_affinity_status(core: &FontManagerCore) -> AffinityStatusDto;
        fn set_bool_pref(core: &FontManagerCore, key: &str, val: bool) -> Result<()>;
        fn set_string_pref(core: &FontManagerCore, key: &str, val: &str) -> Result<()>;
        fn get_string_pref(core: &FontManagerCore, key: &str, default_val: &str) -> String;
        fn play_ui_sound(core: &FontManagerCore, kind: &str);
        fn get_api_dangerous_allow(core: &FontManagerCore) -> Vec<String>;
        fn set_api_dangerous_allow(
            core: &FontManagerCore,
            client_id: &str,
            allowed: bool,
        ) -> Result<Vec<String>>;
        fn get_autostart() -> bool;
        fn set_autostart(enabled: bool) -> Result<()>;
        fn plugins_dir_path() -> String;
        fn list_installed_plugins() -> Vec<InstalledPluginDto>;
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

fn get_family_detail_meta(
    core: &FontManagerCore,
    family_name: &str,
) -> ffi::FamilyDetailMetaDto {
    core.get_family_detail_meta(family_name)
}

fn set_family_active(core: &FontManagerCore, family_name: &str, active: bool) -> Result<bool, String> {
    core.set_family_active(family_name, active)
}

fn set_families_active_bulk(
    core: &FontManagerCore,
    families: &[String],
    active: bool,
) -> Result<u32, String> {
    core.set_families_active_bulk(families, active)
}

fn set_face_active(core: &FontManagerCore, face_id: &str, active: bool) -> Result<bool, String> {
    core.set_face_active(face_id, active)
}

fn set_favorite(core: &FontManagerCore, family_name: &str, favorite: bool) -> Result<bool, String> {
    core.set_favorite(family_name, favorite)
}

fn set_rating(core: &FontManagerCore, family_name: &str, stars: u8) -> Result<u8, String> {
    core.set_rating(family_name, stars)
}

fn set_family_tags(
    core: &FontManagerCore,
    family_name: &str,
    tags: &[String],
) -> Result<(), String> {
    core.set_family_tags(family_name, tags)
}

fn add_tag_to_families(
    core: &FontManagerCore,
    families: &[String],
    tag: &str,
) -> Result<u32, String> {
    core.add_tag_to_families(families, tag)
}

fn set_family_note(core: &FontManagerCore, family_name: &str, note: &str) -> Result<(), String> {
    core.set_family_note(family_name, note)
}

fn list_tags(core: &FontManagerCore) -> Vec<ffi::TagCountDto> {
    core.list_tags()
}

fn list_collections(core: &FontManagerCore) -> Vec<ffi::TagCountDto> {
    core.list_collections()
}

fn create_collection(
    core: &FontManagerCore,
    name: &str,
    families: &[String],
) -> Result<(), String> {
    core.create_collection(name, families)
}

fn add_families_to_collection(
    core: &FontManagerCore,
    name: &str,
    families: &[String],
) -> Result<u32, String> {
    core.add_families_to_collection(name, families)
}

fn delete_collection(core: &FontManagerCore, name: &str) -> Result<(), String> {
    core.delete_collection(name)
}

fn apply_collection(
    core: &FontManagerCore,
    name: &str,
    merge: bool,
) -> Result<ffi::ApplyReportDto, String> {
    core.apply_collection(name, merge)
}

fn list_snapshots(core: &FontManagerCore) -> Vec<ffi::SnapshotSummaryDto> {
    core.list_snapshots()
}

fn create_snapshot(core: &FontManagerCore, name: &str) -> Result<u32, String> {
    core.create_snapshot(name)
}

fn delete_snapshot(core: &FontManagerCore, name: &str) -> Result<(), String> {
    core.delete_snapshot(name)
}

fn apply_snapshot(
    core: &FontManagerCore,
    name: &str,
    merge: bool,
) -> Result<ffi::ApplyReportDto, String> {
    core.apply_snapshot(name, merge)
}

fn list_trash(core: &FontManagerCore) -> Vec<ffi::TrashEntryDto> {
    core.list_trash()
}

fn trash_families(core: &FontManagerCore, families: &[String]) -> Result<u32, String> {
    core.trash_families(families)
}

fn restore_trash_entry(core: &FontManagerCore, entry_id: &str) -> Result<bool, String> {
    core.restore_trash_entry(entry_id)
}

fn delete_trash_entry(core: &FontManagerCore, entry_id: &str) -> Result<(), String> {
    core.delete_trash_entry(entry_id)
}

fn empty_trash(core: &FontManagerCore) -> Result<(), String> {
    core.empty_trash()
}

fn import_font_paths(
    core: &FontManagerCore,
    paths: &[String],
    mode: &str,
) -> Result<ffi::ImportReportDto, String> {
    core.import_font_paths(paths, mode)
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
    features_spec: &str,
) -> ffi::RasterImageDto {
    core.render_preview_rgba(
        face_id,
        text,
        size_px,
        dpr,
        max_width_px,
        color_rgba,
        variation_spec,
        features_spec,
    )
}

#[allow(clippy::too_many_arguments)]
fn try_cached_preview_rgba(
    core: &FontManagerCore,
    face_id: &str,
    text: &str,
    size_px: f32,
    dpr: f32,
    max_width_px: u32,
    color_rgba: u32,
    variation_spec: &str,
    features_spec: &str,
) -> ffi::RasterImageDto {
    core.try_cached_preview_rgba(
        face_id,
        text,
        size_px,
        dpr,
        max_width_px,
        color_rgba,
        variation_spec,
        features_spec,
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

fn get_locale_pref(core: &FontManagerCore) -> String {
    core.get_locale_pref()
}

fn set_locale_pref(core: &FontManagerCore, locale: &str) -> Result<(), String> {
    core.set_locale_pref(locale)
}

fn available_locales() -> Vec<ffi::LocaleOptionDto> {
    i18n::SUPPORTED_LOCALES
        .iter()
        .map(|&(code, label)| ffi::LocaleOptionDto {
            code: code.to_string(),
            label: label.to_string(),
        })
        .collect()
}

fn translate_key(locale: &str, key: &str) -> String {
    i18n::translate(locale, key)
}

fn locale_bundle_json(locale: &str) -> String {
    i18n::locale_json(locale)
}

fn get_settings(core: &FontManagerCore) -> ffi::SettingsDto {
    core.get_settings()
}

fn add_extra_dir(core: &FontManagerCore, dir: &str) -> Result<bool, String> {
    core.add_extra_dir(dir)
}

fn remove_extra_dir(core: &FontManagerCore, dir: &str) -> Result<bool, String> {
    core.remove_extra_dir(dir)
}

fn set_auto_activate_imports(core: &FontManagerCore, on: bool) -> Result<(), String> {
    core.set_auto_activate_imports(on)
}

fn set_watch_enabled(core: &FontManagerCore, on: bool) -> Result<(), String> {
    core.set_watch_enabled(on)
}

fn set_online_fonts_enabled(core: &FontManagerCore, on: bool) -> Result<(), String> {
    core.set_online_fonts_enabled(on)
}

fn set_affinity_enabled(core: &FontManagerCore, on: bool) -> Result<(), String> {
    core.set_affinity_enabled(on)
}

fn set_close_to_tray(core: &FontManagerCore, on: bool) -> Result<(), String> {
    core.set_close_to_tray(on)
}

fn set_detail_panel_width(core: &FontManagerCore, width: u32) -> Result<(), String> {
    core.set_detail_panel_width(width)
}

fn set_sidebar_width(core: &FontManagerCore, width: u32) -> Result<(), String> {
    core.set_sidebar_width(width)
}

fn set_import_mode(core: &FontManagerCore, mode: &str) -> Result<(), String> {
    core.set_import_mode(mode)
}

fn poll_watcher_dirty(core: &FontManagerCore) -> bool {
    core.poll_watcher_dirty()
}

fn check_for_update(force: bool) -> Result<ffi::UpdateInfoDto, String> {
    FontManagerCore::check_for_update(force)
}

fn export_family_zip(
    core: &FontManagerCore,
    family_name: &str,
    dest_zip: &str,
) -> Result<String, String> {
    core.export_family_zip(family_name, dest_zip)
}

fn export_library_pack(core: &FontManagerCore, dest_path: &str) -> Result<String, String> {
    core.export_library_pack(dest_path)
}

fn import_library_pack(core: &FontManagerCore, src_path: &str) -> Result<String, String> {
    core.import_library_pack(src_path)
}

fn running_design_apps() -> ffi::RunningAppsDto {
    FontManagerCore::running_design_apps()
}

fn apply_face_to_app(
    core: &FontManagerCore,
    face_id: &str,
    target_app: &str,
) -> Result<String, String> {
    core.apply_face_to_app(face_id, target_app)
}

fn fetch_online_catalogue(
    core: &FontManagerCore,
    force: bool,
) -> Result<Vec<ffi::OnlineFamilyDto>, String> {
    core.fetch_online_catalogue(force)
}

fn install_online_family(core: &FontManagerCore, id: &str) -> Result<String, String> {
    core.install_online_family(id)
}

fn get_api_status(core: &FontManagerCore) -> ffi::ApiStatusDto {
    core.get_api_status()
}

fn set_api_enabled(core: &FontManagerCore, enabled: bool) -> Result<ffi::ApiStatusDto, String> {
    core.set_api_enabled(enabled)
}

fn set_api_port(core: &FontManagerCore, port: u16) -> Result<ffi::ApiStatusDto, String> {
    core.set_api_port(port)
}

fn set_api_dangerous(core: &FontManagerCore, dangerous: bool) -> Result<ffi::ApiStatusDto, String> {
    core.set_api_dangerous(dangerous)
}

fn reset_api_token(core: &FontManagerCore) -> Result<ffi::ApiStatusDto, String> {
    core.reset_api_token()
}

fn scan_library_duplicates(core: &FontManagerCore) -> Vec<ffi::DuplicateGroupDto> {
    core.scan_library_duplicates()
}

fn trash_duplicate_files(core: &FontManagerCore, paths: &[String]) -> Result<u32, String> {
    core.trash_duplicate_files(paths)
}

fn dedupe_against_system(
    core: &FontManagerCore,
    dry_run: bool,
) -> Result<ffi::SystemDedupeReportDto, String> {
    core.dedupe_against_system(dry_run)
}

fn restore_system_deduped(core: &FontManagerCore) -> Result<ffi::SystemDedupeReportDto, String> {
    core.restore_system_deduped()
}

fn activate_families_session(core: &FontManagerCore, families: &[String]) -> Result<u32, String> {
    core.activate_families_session(families)
}

fn revert_session_activations(core: &FontManagerCore) -> u32 {
    core.revert_session_activations()
}

fn set_copyright_status(
    core: &FontManagerCore,
    family: &str,
    status: &str,
) -> Result<String, String> {
    core.set_copyright_status(family, status)
}

fn set_copyright_expiry(core: &FontManagerCore, family: &str, expiry: &str) -> Result<(), String> {
    core.set_copyright_expiry(family, expiry)
}

fn list_tag_groups(core: &FontManagerCore) -> Vec<ffi::TagGroupDto> {
    core.list_tag_groups()
}

fn set_tag_color(core: &FontManagerCore, tag: &str, color: &str) -> Result<(), String> {
    core.set_tag_color(tag, color)
}

fn set_tag_group(core: &FontManagerCore, tag: &str, group: &str) -> Result<(), String> {
    core.set_tag_group(tag, group)
}

fn rename_tag(core: &FontManagerCore, old_name: &str, new_name: &str) -> Result<u32, String> {
    core.rename_tag(old_name, new_name)
}

fn delete_tag(core: &FontManagerCore, tag: &str) -> Result<u32, String> {
    core.delete_tag(tag)
}

fn create_tag_group(core: &FontManagerCore, name: &str, color: &str) -> Result<(), String> {
    core.create_tag_group(name, color)
}

fn rename_tag_group(
    core: &FontManagerCore,
    old_name: &str,
    new_name: &str,
) -> Result<(), String> {
    core.rename_tag_group(old_name, new_name)
}

fn delete_tag_group(core: &FontManagerCore, name: &str) -> Result<(), String> {
    core.delete_tag_group(name)
}

fn rename_collection(
    core: &FontManagerCore,
    old_name: &str,
    new_name: &str,
) -> Result<(), String> {
    core.rename_collection(old_name, new_name)
}

fn remove_families_from_collection(
    core: &FontManagerCore,
    name: &str,
    families: &[String],
) -> Result<u32, String> {
    core.remove_families_from_collection(name, families)
}

fn create_snapshot_from_collection(
    core: &FontManagerCore,
    col_name: &str,
    snap_name: &str,
) -> Result<u32, String> {
    core.create_snapshot_from_collection(col_name, snap_name)
}

fn rename_snapshot(
    core: &FontManagerCore,
    old_name: &str,
    new_name: &str,
) -> Result<(), String> {
    core.rename_snapshot(old_name, new_name)
}

fn clear_snapshot(core: &FontManagerCore, name: &str) -> Result<(), String> {
    core.clear_snapshot(name)
}

fn add_active_to_snapshot(core: &FontManagerCore, name: &str) -> Result<u32, String> {
    core.add_active_to_snapshot(name)
}

fn toggle_family_in_snapshot(
    core: &FontManagerCore,
    snap_name: &str,
    family_name: &str,
) -> Result<bool, String> {
    core.toggle_family_in_snapshot(snap_name, family_name)
}

fn remove_missing_from_snapshot(core: &FontManagerCore, name: &str) -> Result<u32, String> {
    core.remove_missing_from_snapshot(name)
}

fn export_snapshot_file(
    core: &FontManagerCore,
    name: &str,
    dest_path: &str,
) -> Result<String, String> {
    core.export_snapshot_file(name, dest_path)
}

fn import_snapshot_file(
    core: &FontManagerCore,
    src_path: &str,
    mode: &str,
) -> Result<String, String> {
    core.import_snapshot_file(src_path, mode)
}

fn export_single_face(
    core: &FontManagerCore,
    face_id: &str,
    dest_path: &str,
) -> Result<String, String> {
    core.export_single_face(face_id, dest_path)
}

fn export_families_to_dir(
    core: &FontManagerCore,
    families: &[String],
    dest_dir: &str,
) -> Result<u32, String> {
    core.export_families_to_dir(families, dest_dir)
}

fn export_font_list_md(
    core: &FontManagerCore,
    families: &[String],
    title: &str,
    dest_path: &str,
) -> Result<String, String> {
    core.export_font_list_md(families, title, dest_path)
}

fn export_curation_json(core: &FontManagerCore, dest_path: &str) -> Result<String, String> {
    core.export_curation_json(dest_path)
}

fn import_curation_json(core: &FontManagerCore, src_path: &str) -> Result<String, String> {
    core.import_curation_json(src_path)
}

fn set_library_dir_enabled(core: &FontManagerCore, enabled: bool) -> Result<(), String> {
    core.set_library_dir_enabled(enabled)
}

fn add_library_dir(core: &FontManagerCore, dir: &str) -> Result<(), String> {
    core.add_library_dir(dir)
}

fn switch_library_dir(core: &FontManagerCore, dir: &str) -> Result<(), String> {
    core.switch_library_dir(dir)
}

fn change_library_dir(
    core: &FontManagerCore,
    old_dir: &str,
    new_dir: &str,
) -> Result<(), String> {
    core.change_library_dir(old_dir, new_dir)
}

fn remove_library_dir(core: &FontManagerCore, dir: &str) -> Result<(), String> {
    core.remove_library_dir(dir)
}

fn resync_library_labels(
    core: &FontManagerCore,
    dry_run: bool,
) -> Result<ffi::LabelResyncReportDto, String> {
    core.resync_library_labels(dry_run)
}

fn set_affinity_deactivate_on_quit(core: &FontManagerCore, on: bool) -> Result<(), String> {
    core.set_affinity_deactivate_on_quit(on)
}

fn get_affinity_status(core: &FontManagerCore) -> ffi::AffinityStatusDto {
    core.get_affinity_status()
}

fn set_bool_pref(core: &FontManagerCore, key: &str, val: bool) -> Result<(), String> {
    core.set_bool_pref(key, val)
}

fn set_string_pref(core: &FontManagerCore, key: &str, val: &str) -> Result<(), String> {
    core.set_string_pref(key, val)
}

fn get_string_pref(core: &FontManagerCore, key: &str, default_val: &str) -> String {
    core.get_string_pref(key, default_val)
}

fn play_ui_sound(core: &FontManagerCore, kind: &str) {
    core.play_ui_sound(kind)
}

fn get_api_dangerous_allow(core: &FontManagerCore) -> Vec<String> {
    core.get_api_dangerous_allow()
}

fn set_api_dangerous_allow(
    core: &FontManagerCore,
    client_id: &str,
    allowed: bool,
) -> Result<Vec<String>, String> {
    core.set_api_dangerous_allow(client_id, allowed)
}

fn get_autostart() -> bool {
    parity::get_autostart()
}

fn set_autostart(enabled: bool) -> Result<(), String> {
    parity::set_autostart(enabled)
}

fn plugins_dir_path() -> String {
    parity::plugins_dir_path()
}

fn list_installed_plugins() -> Vec<ffi::InstalledPluginDto> {
    parity::list_installed_plugins()
}
