//! Local loopback-only HTTP API server for FontManager Qt 6 (protocol-compatible with `src-tauri/src/api.rs`).

use axum::{
    extract::{DefaultBodyLimit, Path as AxPath, Query, Request, State},
    http::{HeaderMap, StatusCode},
    middleware::{self, Next},
    response::{IntoResponse, Response},
    routing::{get, post, put},
    Json, Router,
};
use fontmanager_core::{
    adobe, installer, procs, scanner,
    services::{self, fonts, snapshot},
    store::{self, Store},
};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::{BTreeMap, HashSet};
use std::net::{Ipv4Addr, SocketAddr, TcpListener};
use std::path::PathBuf;
use std::sync::{atomic::{AtomicBool, AtomicU64, Ordering}, Arc, Mutex};
use tokio::sync::oneshot;

pub const API_VERSION: &str = "1";

#[derive(Clone, Debug, Default)]
pub struct ApiStatus {
    pub enabled: bool, pub running: bool, pub port: u16, pub requested_port: u16,
    pub token: String, pub base_url: String, pub api_json_path: String, pub dangerous: bool,
}

#[derive(Debug, Clone, Default)]
struct ApiCfg { enabled: bool, port: u16, want_port: u16, token: String, dangerous: bool }

struct RunningServer { shutdown_tx: Option<oneshot::Sender<()>>, join_handle: Option<std::thread::JoinHandle<()>> }
impl RunningServer {
    fn stop(&mut self) {
        if let Some(tx) = self.shutdown_tx.take() { let _ = tx.send(()); }
        if let Some(h) = self.join_handle.take() { let _ = h.join(); }
    }
}

struct ApiState { store: Store, dirty_flag: Arc<AtomicBool>, cfg: Mutex<ApiCfg> }
pub struct LocalHttpApi { state: Arc<ApiState>, server: Mutex<Option<RunningServer>> }
impl Drop for LocalHttpApi { fn drop(&mut self) { self.stop_server(); } }

impl LocalHttpApi {
    pub fn new(store: Store, dirty_flag: Arc<AtomicBool>) -> Self {
        let api = Self { state: Arc::new(ApiState { store, dirty_flag, cfg: Mutex::new(ApiCfg::default()) }), server: Mutex::new(None) };
        api.apply_prefs();
        api
    }
    #[cfg(test)]
    pub fn new_offline(store: Store, dirty_flag: Arc<AtomicBool>) -> Self {
        Self { state: Arc::new(ApiState { store, dirty_flag, cfg: Mutex::new(ApiCfg::default()) }), server: Mutex::new(None) }
    }
    pub fn status(&self) -> ApiStatus {
        let c = self.state.cfg.lock().map(|c| c.clone()).unwrap_or_default();
        let running = c.enabled && c.port != 0;
        ApiStatus {
            enabled: c.enabled, running, port: c.port, requested_port: c.want_port, token: c.token,
            base_url: if running { format!("http://127.0.0.1:{}/api/v1", c.port) } else { String::new() },
            api_json_path: api_json_path().to_string_lossy().into_owned(), dangerous: c.dangerous,
        }
    }
    fn set_api_pref(&self, key: &str, val: Value) -> Result<ApiStatus, String> {
        {
            let mut st = self.state.store.0.lock().map_err(|e| e.to_string())?;
            ensure_prefs_object(&mut st.prefs);
            if let Some(map) = st.prefs.as_object_mut() { map.insert(key.into(), val); }
            store::save_prefs(&st)?;
        }
        self.apply_prefs();
        Ok(self.status())
    }
    pub fn set_enabled(&self, enabled: bool) -> Result<ApiStatus, String> { self.set_api_pref("apiEnabled", json!(enabled)) }
    pub fn set_port(&self, port: u16) -> Result<ApiStatus, String> { self.set_api_pref("apiPort", json!(normalize_port((port != 0).then_some(port as i64)))) }
    pub fn set_dangerous(&self, dangerous: bool) -> Result<ApiStatus, String> { self.set_api_pref("apiDangerous", json!(dangerous)) }
    pub fn reset_token(&self) -> Result<ApiStatus, String> { self.set_api_pref("apiToken", json!(random_hex())) }

    pub fn apply_prefs(&self) {
        cleanup_stale_api_json();
        let prefs = self.state.store.0.lock().map(|s| s.prefs.clone()).unwrap_or(Value::Null);
        let enabled = prefs.get("apiEnabled").and_then(Value::as_bool).unwrap_or(false);
        let dangerous = prefs.get("apiDangerous").and_then(Value::as_bool).unwrap_or(false);
        let want_port = normalize_port(prefs.get("apiPort").and_then(Value::as_i64));
        let mut token = prefs.get("apiToken").and_then(Value::as_str).map(str::trim).filter(|s| !s.is_empty()).unwrap_or("").to_string();
        if token.is_empty() {
            token = random_hex();
            if let Ok(mut st) = self.state.store.0.lock() {
                ensure_prefs_object(&mut st.prefs);
                if let Some(map) = st.prefs.as_object_mut() { map.insert("apiToken".into(), json!(token)); }
                let _ = store::save_prefs(&st);
            }
        }
        let need_restart = {
            let mut c = self.state.cfg.lock().unwrap_or_else(|e| e.into_inner());
            let changed = c.enabled != enabled || c.want_port != want_port || c.token != token || (enabled && c.port == 0);
            c.enabled = enabled; c.dangerous = dangerous; c.want_port = want_port; c.token = token.clone();
            changed
        };
        if need_restart {
            self.stop_server();
            if enabled {
                if let Err(e) = self.start_server() {
                    fontmanager_core::diag::log(&format!("[qt-api] 启动失败：{e}"));
                    if let Ok(mut c) = self.state.cfg.lock() { c.enabled = false; c.port = 0; }
                }
            }
        } else if enabled { sync_api_json_dangerous(dangerous); }
    }

    fn stop_server(&self) {
        if let Ok(mut srv) = self.server.lock() { if let Some(mut r) = srv.take() { r.stop(); } }
        if let Ok(mut c) = self.state.cfg.lock() { c.port = 0; }
        let _ = std::fs::remove_file(api_json_path());
    }

    fn start_server(&self) -> Result<u16, String> {
        let (token, dangerous, want_port) = { let c = self.state.cfg.lock().map_err(|e| e.to_string())?; (c.token.clone(), c.dangerous, c.want_port) };
        let bind = |p: u16| TcpListener::bind(SocketAddr::from((Ipv4Addr::LOCALHOST, p)));
        let std_listener = if want_port > 0 { bind(want_port).or_else(|_| bind(0)) } else { bind(0) }
            .map_err(|e| format!("绑定 127.0.0.1:0 失败：{e}"))?;
        let port = std_listener.local_addr().map_err(|e| e.to_string())?.port();
        std_listener.set_nonblocking(true).map_err(|e| e.to_string())?;
        let (tx, rx) = oneshot::channel::<()>();
        let state = Arc::clone(&self.state);
        let join = std::thread::Builder::new().name("zfm-http-api".into()).spawn(move || {
            let Ok(rt) = tokio::runtime::Builder::new_current_thread().enable_all().build() else { return; };
            rt.block_on(async move {
                let Ok(listener) = tokio::net::TcpListener::from_std(std_listener) else { return; };
                let _ = axum::serve(listener, build_router(state)).with_graceful_shutdown(async { let _ = rx.await; }).await;
            });
        }).map_err(|e| format!("启动 API 线程失败：{e}"))?;
        if let Ok(mut srv) = self.server.lock() { *srv = Some(RunningServer { shutdown_tx: Some(tx), join_handle: Some(join) }); }
        if let Ok(mut c) = self.state.cfg.lock() { c.port = port; c.enabled = true; }
        write_api_json(port, &token, dangerous);
        fontmanager_core::diag::log(&format!("[qt-api] 已监听 http://127.0.0.1:{port}/api/v1"));
        Ok(port)
    }
}

fn ensure_prefs_object(prefs: &mut Value) { if !prefs.is_object() { *prefs = Value::Object(serde_json::Map::new()); } }
pub fn normalize_port(v: Option<i64>) -> u16 { match v { Some(n) if (1024..=65535).contains(&n) => n as u16, _ => 0 } }

fn random_hex() -> String {
    use std::hash::{BuildHasher, Hash, Hasher};
    static COUNTER: AtomicU64 = AtomicU64::new(0);
    (0..2).map(|_| {
        let mut h = std::collections::hash_map::RandomState::new().build_hasher();
        services::now_ms().hash(&mut h); std::process::id().hash(&mut h); COUNTER.fetch_add(1, Ordering::Relaxed).hash(&mut h);
        format!("{:016x}", h.finish())
    }).collect()
}

fn api_json_path() -> PathBuf { store::data_root().join("api.json") }

fn cleanup_stale_api_json() {
    let path = api_json_path();
    let Ok(text) = std::fs::read_to_string(&path) else { return; };
    let alive = serde_json::from_str::<Value>(&text).ok()
        .and_then(|v| v.get("pid").and_then(Value::as_u64)) == Some(std::process::id() as u64);
    if !alive { let _ = std::fs::remove_file(&path); }
}

#[derive(Serialize)] #[serde(rename_all = "camelCase")]
struct ApiDoc<'a> { port: u16, token: &'a str, base: String, version: &'a str, dangerous: bool, started_at: u64, pid: u32 }

fn write_api_json(port: u16, token: &str, dangerous: bool) {
    let doc = ApiDoc { port, token, base: format!("http://127.0.0.1:{port}/api/v1"), version: env!("CARGO_PKG_VERSION"), dangerous, started_at: services::now_ms(), pid: std::process::id() };
    let _ = std::fs::create_dir_all(store::data_root());
    if let Ok(text) = serde_json::to_string_pretty(&doc) { let _ = std::fs::write(api_json_path(), text); }
}

fn sync_api_json_dangerous(dangerous: bool) {
    let path = api_json_path();
    let Ok(mut doc) = std::fs::read_to_string(&path).ok().and_then(|t| serde_json::from_str::<Value>(&t).ok()).ok_or(()) else { return; };
    if doc.get("dangerous").and_then(Value::as_bool) != Some(dangerous) {
        doc["dangerous"] = Value::Bool(dangerous);
        if let Ok(out) = serde_json::to_string_pretty(&doc) { let _ = std::fs::write(&path, out); }
    }
}

// ───────────────────────────── Router & Security Middleware ─────────────────────────────

fn build_router(state: Arc<ApiState>) -> Router {
    Router::new()
        .route("/api/v1/health", get(health))
        .route("/api/v1/routes", get(list_routes))
        .route("/api/v1/fonts", get(list_fonts))
        .route("/api/v1/fonts/families", get(list_families))
        .route("/api/v1/fonts/activate", post(activate_fonts))
        .route("/api/v1/fonts/deactivate", post(deactivate_fonts))
        .route("/api/v1/fonts/scan", post(scan_fonts))
        .route("/api/v1/fonts/apply", post(apply_font))
        .route("/api/v1/fonts/{family}", get(font_detail))
        .route("/api/v1/apps/active", get(active_apps))
        .route("/api/v1/library", get(library_info))
        .route("/api/v1/library/dedupe", post(library_dedupe))
        .route("/api/v1/library/restore-deduped", post(library_restore_deduped))
        .route("/api/v1/curation", get(get_curation))
        .route("/api/v1/curation/rating", put(set_rating))
        .route("/api/v1/curation/favorite", put(set_favorite))
        .route("/api/v1/curation/tags", put(set_tags))
        .route("/api/v1/curation/note", put(set_note))
        .route("/api/v1/tags", get(list_tags))
        .route("/api/v1/collections", get(list_collections))
        .route("/api/v1/collections/{name}/apply", post(apply_collection))
        .route("/api/v1/snapshots", get(list_snapshots).post(create_snapshot))
        .route("/api/v1/snapshots/{name}/apply", post(apply_snapshot))
        .route("/api/v1/trash", get(list_trash).delete(empty_trash))
        .route("/api/v1/trash/restore", post(restore_trash))
        .route("/api/v1/system/paths", get(system_paths))
        .layer(DefaultBodyLimit::max(8 * 1024 * 1024))
        .layer(middleware::from_fn_with_state(state.clone(), auth_middleware))
        .with_state(state)
}

pub(crate) fn is_loopback_host(host: &str) -> bool {
    let h = host.trim().to_ascii_lowercase();
    if matches!(h.as_str(), "localhost" | "127.0.0.1" | "[::1]") { return true; }
    ["127.0.0.1:", "localhost:", "[::1]:"].iter().any(|p| h.strip_prefix(p).is_some_and(|r| matches!(r.parse::<u16>(), Ok(port) if port > 0)))
}

pub(crate) fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    a.len() == b.len() && a.iter().zip(b.iter()).fold(0u8, |acc, (&x, &y)| acc | (x ^ y)) == 0
}

pub(crate) fn extract_bearer(headers: &HeaderMap) -> Option<String> {
    let raw = headers.get(axum::http::header::AUTHORIZATION)?.to_str().ok()?;
    (raw.len() >= 7 && raw[..7].eq_ignore_ascii_case("bearer ")).then(|| raw[7..].trim().to_string())
}

async fn auth_middleware(State(state): State<Arc<ApiState>>, req: Request, next: Next) -> Response {
    if let Some(host) = req.headers().get(axum::http::header::HOST).and_then(|v| v.to_str().ok()) {
        if !is_loopback_host(host) { return err_resp(StatusCode::FORBIDDEN, "只允许回环地址 (127.0.0.1 / localhost) 访问"); }
    }
    let expected = state.cfg.lock().map(|c| c.token.clone()).unwrap_or_default();
    let provided = extract_bearer(req.headers()).unwrap_or_default();
    if expected.is_empty() || !constant_time_eq(provided.as_bytes(), expected.as_bytes()) {
        return err_resp(StatusCode::UNAUTHORIZED, "缺少或无效的 Bearer 令牌");
    }
    next.run(req).await
}

fn err_resp(status: StatusCode, msg: impl Into<String>) -> Response { (status, Json(json!({ "ok": false, "error": msg.into() }))).into_response() }
fn mark_dirty(state: &ApiState) { state.dirty_flag.store(true, Ordering::Release); }
async fn run_blocking<T: Send + 'static>(f: impl FnOnce() -> Result<T, String> + Send + 'static) -> Result<T, String> {
    tokio::task::spawn_blocking(f).await.map_err(|e| e.to_string()).and_then(|r| r)
}
fn lib_dir_of(state: &ApiState) -> PathBuf {
    state.store.0.lock().map(|st| scanner::effective_managed_dir(st.active_library_dir())).unwrap_or_else(|_| scanner::managed_font_dir())
}
fn apply_report_resp(state: &ApiState, res: Result<snapshot::ApplyReport, String>) -> Response {
    match res {
        Ok(r) => { mark_dirty(state); Json(json!({ "ok": true, "name": r.snapshot, "activated": r.activated, "deactivated": r.deactivated, "missing": r.missing })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

// ───────────────────────────── Endpoints ─────────────────────────────

async fn health(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let dangerous = state.cfg.lock().map(|c| c.dangerous).unwrap_or(false);
    Json(json!({ "ok": true, "version": env!("CARGO_PKG_VERSION"), "apiVersion": API_VERSION, "engine": "qt6-rust", "pid": std::process::id(), "dangerous": dangerous }))
}

async fn list_routes() -> impl IntoResponse {
    const ROUTES: &[(&str, &str, &str)] = &[
        ("GET", "/api/v1/health", "探活与版本信息"), ("GET", "/api/v1/routes", "接口目录"),
        ("GET", "/api/v1/fonts", "查询全部字面"), ("GET", "/api/v1/fonts/families", "查询字族列表"),
        ("GET", "/api/v1/fonts/{family}", "查询单个字族详情"), ("POST", "/api/v1/fonts/activate", "激活字面或字族"),
        ("POST", "/api/v1/fonts/deactivate", "停用字面或字族"), ("POST", "/api/v1/fonts/scan", "触发重新扫描字库"),
        ("POST", "/api/v1/fonts/apply", "套用字体到 PS/AI/CDR"), ("GET", "/api/v1/apps/active", "检查正在运行的设计软件"),
        ("GET", "/api/v1/library", "字库路径与统计"), ("POST", "/api/v1/library/dedupe", "与系统字体去重归置"),
        ("POST", "/api/v1/library/restore-deduped", "还原已归置的重复字体"), ("GET", "/api/v1/curation", "收藏/评分/标签/备注总览"),
        ("PUT", "/api/v1/curation/rating", "设置字族评分 (0-5)"), ("PUT", "/api/v1/curation/favorite", "设置字族收藏"),
        ("PUT", "/api/v1/curation/tags", "设置字族标签"), ("PUT", "/api/v1/curation/note", "设置字族备注"),
        ("GET", "/api/v1/tags", "所有标签"), ("GET", "/api/v1/collections", "所有分组"),
        ("POST", "/api/v1/collections/{name}/apply", "切换或合并启用分组"), ("GET", "/api/v1/snapshots", "所有快照"),
        ("POST", "/api/v1/snapshots", "创建快照"), ("POST", "/api/v1/snapshots/{name}/apply", "应用快照"),
        ("GET", "/api/v1/trash", "回收站列表"), ("POST", "/api/v1/trash/restore", "还原回收站条目"),
        ("DELETE", "/api/v1/trash", "清空回收站 (需开启危险操作)"), ("GET", "/api/v1/system/paths", "系统与数据目录路径"),
    ];
    let routes: Vec<Value> = ROUTES.iter().map(|&(m, p, s)| json!({ "method": m, "path": p, "summary": s })).collect();
    Json(json!({ "ok": true, "apiVersion": API_VERSION, "routes": routes }))
}

#[derive(Deserialize)] struct FontQuery { q: Option<String>, family: Option<String>, active: Option<bool>, limit: Option<usize>, offset: Option<usize> }
#[derive(Deserialize)] struct ToggleReq { #[serde(default)] ids: Vec<String>, #[serde(default)] families: Vec<String> }
#[derive(Deserialize)] #[serde(rename_all = "camelCase")] struct ApplyFontReq { app: String, #[serde(default)] postscript_name: String, #[serde(default)] family: String, #[serde(default)] style: String }
#[derive(Deserialize, Default)] #[serde(rename_all = "camelCase")] struct DedupeReq { #[serde(default)] dry_run: bool }
#[derive(Deserialize)] struct RatingReq { family: String, stars: u8 }
#[derive(Deserialize)] struct FavReq { family: String, favorite: bool }
#[derive(Deserialize)] struct TagsReq { family: String, tags: Vec<String> }
#[derive(Deserialize)] struct NoteReq { family: String, note: String }
#[derive(Deserialize, Default)] struct ApplyModeReq { #[serde(default)] merge: bool }
#[derive(Deserialize)] struct CreateSnapReq { name: String }
#[derive(Deserialize)] struct RestoreTrashReq { id: String }

async fn list_fonts(Query(p): Query<FontQuery>) -> impl IntoResponse {
    let q = p.q.as_deref().unwrap_or("").trim().to_lowercase();
    let fam_f = p.family.as_deref().unwrap_or("").trim();
    let matched: Vec<_> = fonts::snapshot_faces().into_iter().filter(|f| {
        p.active.is_none_or(|a| f.active == a)
            && (fam_f.is_empty() || f.family.eq_ignore_ascii_case(fam_f))
            && (q.is_empty() || f.family.to_lowercase().contains(&q) || f.style.to_lowercase().contains(&q)
                || f.postscript_name.as_deref().unwrap_or("").to_lowercase().contains(&q))
    }).collect();
    let total = matched.len();
    let items: Vec<_> = matched.into_iter().skip(p.offset.unwrap_or(0).min(total)).take(p.limit.unwrap_or(500).min(5000)).collect();
    Json(json!({ "ok": true, "total": total, "items": items }))
}

async fn list_families(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let cur = services::curation::get(&state.store).ok();
    let favs: HashSet<String> = cur.as_ref().map(|c| c.favorites.iter().cloned().collect()).unwrap_or_default();
    let mut by_fam: BTreeMap<String, (usize, usize)> = BTreeMap::new();
    for f in &fonts::snapshot_faces() { let e = by_fam.entry(f.family.clone()).or_insert((0, 0)); e.0 += 1; if f.active { e.1 += 1; } }
    let items: Vec<Value> = by_fam.into_iter().map(|(name, (total, active))| json!({
        "family": name, "faceCount": total, "activeCount": active, "active": active > 0, "favorite": favs.contains(&name),
        "rating": cur.as_ref().and_then(|c| c.ratings.get(&name).copied()).unwrap_or(0),
        "tags": cur.as_ref().and_then(|c| c.tags.get(&name).cloned()).unwrap_or_default(),
    })).collect();
    Json(json!({ "ok": true, "total": items.len(), "items": items }))
}

async fn font_detail(State(state): State<Arc<ApiState>>, AxPath(family): AxPath<String>) -> Response {
    let faces: Vec<_> = fonts::snapshot_faces().into_iter().filter(|f| f.family == family).collect();
    if faces.is_empty() { return err_resp(StatusCode::NOT_FOUND, format!("找不到字族：{family}")); }
    let curation = services::curation::get(&state.store).ok().map(|c| json!({
        "favorite": c.favorites.iter().any(|x| x == &family), "rating": c.ratings.get(&family).copied().unwrap_or(0),
        "tags": c.tags.get(&family).cloned().unwrap_or_default(), "note": c.notes.get(&family).cloned().unwrap_or_default(),
    })).unwrap_or(json!({}));
    Json(json!({ "ok": true, "family": family, "faces": faces, "curation": curation })).into_response()
}

async fn activate_fonts(State(s): State<Arc<ApiState>>, Json(b): Json<ToggleReq>) -> Response { toggle_fonts_impl(s, b, true).await }
async fn deactivate_fonts(State(s): State<Arc<ApiState>>, Json(b): Json<ToggleReq>) -> Response { toggle_fonts_impl(s, b, false).await }

async fn toggle_fonts_impl(state: Arc<ApiState>, body: ToggleReq, active: bool) -> Response {
    let (fam_set, id_set): (HashSet<_>, HashSet<_>) = (body.families.into_iter().collect(), body.ids.into_iter().collect());
    let mut seen = HashSet::new();
    let paths: Vec<String> = fonts::snapshot_faces().into_iter()
        .filter(|f| (id_set.contains(&f.id) || fam_set.contains(&f.family)) && seen.insert(f.path.clone()))
        .map(|f| f.path).collect();
    if paths.is_empty() { return err_resp(StatusCode::BAD_REQUEST, "未匹配到任何字体文件"); }
    let store = state.store.clone();
    match run_blocking(move || fonts::set_paths_active(&store, &paths, active)).await {
        Ok(rep) => { mark_dirty(&state); Json(json!({ "ok": true, "changed": rep.faces, "skippedSystem": rep.skipped_system, "active": active })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn scan_fonts(State(state): State<Arc<ApiState>>) -> Response { mark_dirty(&state); Json(json!({ "ok": true, "scheduled": true })).into_response() }

async fn apply_font(Json(b): Json<ApplyFontReq>) -> Response {
    let target = match adobe::Target::parse(&b.app) { Ok(t) => t, Err(e) => return err_resp(StatusCode::BAD_REQUEST, e) };
    let label = if b.style.trim().is_empty() { b.family.clone() } else { format!("{} {}", b.family, b.style) };
    match run_blocking(move || adobe::apply(target, &b.postscript_name, &label, &b.family, &[])).await {
        Ok(outcome) => Json(json!({ "ok": true, "outcome": outcome })).into_response(),
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn active_apps() -> impl IntoResponse {
    #[cfg(target_os = "windows")]
    let (ps, ai, cdr) = tokio::task::spawn_blocking(procs::targets_running).await.unwrap_or((false, false, false));
    #[cfg(not(target_os = "windows"))]
    let (ps, ai, cdr) = (false, false, false);
    Json(json!({ "ok": true, "photoshop": ps, "illustrator": ai, "coreldraw": cdr }))
}

async fn library_info(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let (lib_dir, extra_dirs) = state.store.0.lock()
        .map(|st| (scanner::effective_managed_dir(st.active_library_dir()).to_string_lossy().into_owned(), st.extra_dirs.clone()))
        .unwrap_or_default();
    Json(json!({ "ok": true, "libraryDir": lib_dir, "dataRoot": store::data_root().to_string_lossy().into_owned(), "extraDirs": extra_dirs, "faceCount": fonts::face_count() }))
}

async fn library_dedupe(State(state): State<Arc<ApiState>>, body: Option<Json<DedupeReq>>) -> Response {
    let (dry, lib) = (body.map(|b| b.dry_run).unwrap_or(true), lib_dir_of(&state));
    match tokio::task::spawn_blocking(move || scanner::dedupe_library(&lib, dry)).await.ok() {
        Some(rep) => { if !dry && rep.moved > 0 { mark_dirty(&state); } Json(json!({ "ok": true, "report": rep })).into_response() }
        None => err_resp(StatusCode::INTERNAL_SERVER_ERROR, "去重任务执行中断"),
    }
}

async fn library_restore_deduped(State(state): State<Arc<ApiState>>) -> Response {
    let lib = lib_dir_of(&state);
    match tokio::task::spawn_blocking(move || scanner::restore_deduped(&lib)).await.ok() {
        Some(rep) => { if rep.moved > 0 { mark_dirty(&state); } Json(json!({ "ok": true, "report": rep })).into_response() }
        None => err_resp(StatusCode::INTERNAL_SERVER_ERROR, "还原任务执行中断"),
    }
}

async fn get_curation(State(state): State<Arc<ApiState>>) -> Response {
    match services::curation::get(&state.store) {
        Ok(c) => Json(json!({ "ok": true, "favorites": c.favorites, "ratings": c.ratings, "tags": c.tags, "collections": c.collections, "notes": c.notes })).into_response(),
        Err(e) => err_resp(StatusCode::INTERNAL_SERVER_ERROR, e),
    }
}

async fn set_rating(State(s): State<Arc<ApiState>>, Json(b): Json<RatingReq>) -> Response {
    match services::curation::set_rating(&s.store, &b.family, b.stars) {
        Ok(stars) => { mark_dirty(&s); Json(json!({ "ok": true, "family": b.family, "stars": stars })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn set_favorite(State(s): State<Arc<ApiState>>, Json(b): Json<FavReq>) -> Response {
    match services::curation::set_favorite(&s.store, &b.family, b.favorite) {
        Ok(()) => { mark_dirty(&s); Json(json!({ "ok": true, "family": b.family, "favorite": b.favorite })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn set_tags(State(s): State<Arc<ApiState>>, Json(b): Json<TagsReq>) -> Response {
    match services::curation::set_tags(&s.store, &b.family, &b.tags) {
        Ok(()) => { mark_dirty(&s); Json(json!({ "ok": true, "family": b.family, "tags": b.tags })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn set_note(State(s): State<Arc<ApiState>>, Json(b): Json<NoteReq>) -> Response {
    match services::curation::set_note(&s.store, &b.family, &b.note) {
        Ok(()) => { mark_dirty(&s); Json(json!({ "ok": true, "family": b.family, "note": b.note })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn list_tags(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let mut counts: BTreeMap<String, usize> = Default::default();
    if let Ok(st) = state.store.0.lock() { for l in st.tags.values() { for t in l { *counts.entry(t.clone()).or_insert(0) += 1; } } }
    Json(json!({ "ok": true, "items": counts.into_iter().map(|(name, count)| json!({ "name": name, "count": count })).collect::<Vec<_>>() }))
}
async fn list_collections(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let items: Vec<Value> = state.store.0.lock().map(|st| st.collections.iter().map(|(n, f)| json!({ "name": n, "families": f, "count": f.len() })).collect()).unwrap_or_default();
    Json(json!({ "ok": true, "items": items }))
}
async fn apply_collection(State(state): State<Arc<ApiState>>, AxPath(name): AxPath<String>, body: Option<Json<ApplyModeReq>>) -> Response {
    let mode = if body.map(|b| b.merge).unwrap_or(false) { snapshot::ApplyMode::Merge } else { snapshot::ApplyMode::Switch };
    let store = state.store.clone();
    apply_report_resp(&state, run_blocking(move || snapshot::apply_collection(&store, &name, mode)).await)
}
async fn list_snapshots(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let items: Vec<Value> = state.store.0.lock().map(|st| st.snapshots.iter().map(|s| json!({ "name": s.name, "createdAt": s.created_at, "count": s.entries.len() })).collect()).unwrap_or_default();
    Json(json!({ "ok": true, "items": items }))
}
async fn create_snapshot(State(state): State<Arc<ApiState>>, Json(body): Json<CreateSnapReq>) -> Response {
    let (store, name) = (state.store.clone(), body.name.clone());
    match run_blocking(move || snapshot::create(&store, &name, None)).await {
        Ok(list) => { mark_dirty(&state); let count = list.iter().find(|s| s.name == body.name).map(|s| s.entries.len()).unwrap_or(0); Json(json!({ "ok": true, "name": body.name, "count": count })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn apply_snapshot(State(state): State<Arc<ApiState>>, AxPath(name): AxPath<String>, body: Option<Json<ApplyModeReq>>) -> Response {
    let mode = if body.map(|b| b.merge).unwrap_or(false) { snapshot::ApplyMode::Merge } else { snapshot::ApplyMode::Switch };
    let store = state.store.clone();
    apply_report_resp(&state, run_blocking(move || snapshot::apply_with(&store, &name, mode)).await)
}

async fn list_trash() -> impl IntoResponse {
    Json(json!({ "ok": true, "items": tokio::task::spawn_blocking(installer::list_trash).await.unwrap_or_default() }))
}
async fn restore_trash(State(state): State<Arc<ApiState>>, Json(body): Json<RestoreTrashReq>) -> Response {
    let id = body.id;
    match run_blocking(move || installer::restore(&id)).await {
        Ok(outcome) => {
            if let installer::RestoreOutcome::Relinked(path) = outcome {
                if let Ok(mut st) = state.store.0.lock() { st.linked.insert(path); let _ = store::save(&st); }
            }
            mark_dirty(&state); Json(json!({ "ok": true })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn empty_trash(State(state): State<Arc<ApiState>>) -> Response {
    if !state.cfg.lock().map(|c| c.dangerous).unwrap_or(false) {
        return err_resp(StatusCode::FORBIDDEN, "清空回收站属于危险操作，请先在设置页开启「允许危险写操作」");
    }
    match run_blocking(installer::empty_trash).await {
        Ok(()) => { mark_dirty(&state); Json(json!({ "ok": true })).into_response() }
        Err(e) => err_resp(StatusCode::INTERNAL_SERVER_ERROR, e),
    }
}
async fn system_paths(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    Json(json!({ "ok": true, "dataRoot": store::data_root().to_string_lossy().into_owned(), "libraryDir": lib_dir_of(&state).to_string_lossy().into_owned(), "apiJson": api_json_path().to_string_lossy().into_owned() }))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn loopback_host_validation_blocks_external_domains() {
        for ok in ["127.0.0.1", "127.0.0.1:48291", "localhost:8080", "[::1]:1234"] { assert!(is_loopback_host(ok)); }
        for bad in ["evil.com", "127.0.0.1.evil.com", "192.168.1.5:8080"] { assert!(!is_loopback_host(bad)); }
    }
    #[test]
    fn normalize_port_bounds() {
        assert_eq!(normalize_port(None), 0); assert_eq!(normalize_port(Some(0)), 0); assert_eq!(normalize_port(Some(80)), 0);
        assert_eq!(normalize_port(Some(1024)), 1024); assert_eq!(normalize_port(Some(49152)), 49152); assert_eq!(normalize_port(Some(70000)), 0);
    }
    #[test]
    fn random_hex_generates_distinct_32_char_tokens() {
        let (a, b) = (random_hex(), random_hex());
        assert_eq!(a.len(), 32); assert_eq!(b.len(), 32); assert_ne!(a, b);
    }
}
