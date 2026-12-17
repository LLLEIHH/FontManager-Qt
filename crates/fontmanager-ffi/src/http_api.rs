//! Local loopback-only HTTP API server for FontManager Qt 6 (protocol-compatible with `src-tauri/src/api.rs`).

use crate::engine::format_str;
use crate::parity::{
    effective_face_copyright, is_expiry_past, normalize_copyright_status, parse_expiry_date,
    rename_family_dir_state, set_pref_map_entry,
};
use axum::{
    extract::{DefaultBodyLimit, Path as AxPath, Query, Request, State},
    http::{HeaderMap, StatusCode},
    middleware::{self, Next},
    response::{IntoResponse, Response},
    routing::{delete, get, post, put},
    Json, Router,
};
use fontmanager_core::{
    adobe, copyright,
    font_types::{FontFace, FontSource},
    installer, procs, scanner,
    services::{self, fonts, snapshot},
    store::{self, Store, TagGroup},
};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::{BTreeMap, HashMap, HashSet};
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
impl Drop for RunningServer { fn drop(&mut self) { self.stop(); } }

struct ApiState { store: Store, dirty_flag: Arc<AtomicBool>, cfg: Mutex<ApiCfg> }
pub struct LocalHttpApi { state: Arc<ApiState>, server: Mutex<Option<RunningServer>>, lifecycle: Mutex<()> }
impl Drop for LocalHttpApi { fn drop(&mut self) { self.stop_server(); } }

impl LocalHttpApi {
    pub fn new(store: Store, dirty_flag: Arc<AtomicBool>) -> Self {
        let api = Self {
            state: Arc::new(ApiState { store, dirty_flag, cfg: Mutex::new(ApiCfg::default()) }),
            server: Mutex::new(None),
            lifecycle: Mutex::new(()),
        };
        api.apply_prefs();
        api
    }
    #[cfg(test)]
    pub fn new_offline(store: Store, dirty_flag: Arc<AtomicBool>) -> Self {
        Self {
            state: Arc::new(ApiState { store, dirty_flag, cfg: Mutex::new(ApiCfg::default()) }),
            server: Mutex::new(None),
            lifecycle: Mutex::new(()),
        }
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
        let _guard = self.lifecycle.lock().unwrap_or_else(|e| e.into_inner());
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
                use std::future::IntoFuture;
                let (grace_tx, grace_rx) = oneshot::channel::<()>();
                let mut srv = Box::pin(
                    axum::serve(listener, build_router(state))
                        .with_graceful_shutdown(async { let _ = grace_rx.await; })
                        .into_future()
                );
                tokio::select! {
                    _ = &mut srv => {}
                    _ = rx => {
                        let _ = grace_tx.send(());
                        // Bound shutdown wait so stalled keep-alive sockets never freeze the Qt UI thread.
                        let _ = tokio::time::timeout(std::time::Duration::from_secs(2), srv).await;
                    }
                }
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
    #[cfg(target_os = "windows")]
    {
        #[link(name = "bcrypt")]
        extern "system" {
            fn BCryptGenRandom(h_alg: *mut std::ffi::c_void, pb_buf: *mut u8, cb_buf: u32, dw_flags: u32) -> i32;
        }
        const BCRYPT_USE_SYSTEM_PREFERRED_RNG: u32 = 0x0000_0002;
        let mut bytes = [0u8; 16];
        let status = unsafe {
            BCryptGenRandom(std::ptr::null_mut(), bytes.as_mut_ptr(), bytes.len() as u32, BCRYPT_USE_SYSTEM_PREFERRED_RNG)
        };
        if status == 0 {
            return bytes.iter().map(|b| format!("{b:02x}")).collect();
        }
    }
    use std::hash::{BuildHasher, Hash, Hasher};
    static COUNTER: AtomicU64 = AtomicU64::new(0);
    (0..2).map(|_| {
        let mut h = std::collections::hash_map::RandomState::new().build_hasher();
        services::now_ms().hash(&mut h); std::process::id().hash(&mut h); COUNTER.fetch_add(1, Ordering::Relaxed).hash(&mut h);
        format!("{:016x}", h.finish())
    }).collect()
}

fn write_file_atomic(path: &std::path::Path, content: &str) {
    static SEQ: AtomicU64 = AtomicU64::new(0);
    let seq = SEQ.fetch_add(1, Ordering::Relaxed);
    let tmp = path.with_extension(format!("json.{}.{seq}.tmp", std::process::id()));
    if std::fs::write(&tmp, content).is_ok() {
        if std::fs::rename(&tmp, path).is_err() {
            let _ = std::fs::remove_file(path);
            if std::fs::rename(&tmp, path).is_err() {
                let _ = std::fs::remove_file(&tmp);
            }
        }
    }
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
    if let Ok(text) = serde_json::to_string_pretty(&doc) { write_file_atomic(&api_json_path(), &text); }
}

fn sync_api_json_dangerous(dangerous: bool) {
    let path = api_json_path();
    let Ok(mut doc) = std::fs::read_to_string(&path).ok().and_then(|t| serde_json::from_str::<Value>(&t).ok()).ok_or(()) else { return; };
    if doc.get("dangerous").and_then(Value::as_bool) != Some(dangerous) {
        doc["dangerous"] = Value::Bool(dangerous);
        if let Ok(out) = serde_json::to_string_pretty(&doc) { write_file_atomic(&path, &out); }
    }
}

// ───────────────────────────── Router & Security Middleware ─────────────────────────────

fn build_router(state: Arc<ApiState>) -> Router {
    Router::new()
        .route("/api/v1/health", get(health))
        .route("/api/v1/routes", get(list_routes))
        .route("/api/v1/fonts", get(list_fonts))
        .route("/api/v1/fonts/families", get(list_families))
        .route("/api/v1/fonts/audit", get(audit_fonts))
        .route("/api/v1/fonts/activate", post(activate_fonts))
        .route("/api/v1/fonts/deactivate", post(deactivate_fonts))
        .route("/api/v1/fonts/scan", post(scan_fonts))
        .route("/api/v1/fonts/apply", post(apply_font))
        .route("/api/v1/fonts/{family}", get(font_detail))
        .route("/api/v1/apps/active", get(active_apps))
        .route("/api/v1/apps/photoshop/fonts", get(scan_ps_doc_fonts))
        .route("/api/v1/apps/photoshop/fonts/replace", post(replace_ps_doc_fonts))
        .route("/api/v1/library", get(library_info))
        .route("/api/v1/library/dedupe", post(library_dedupe))
        .route("/api/v1/library/restore-deduped", post(library_restore_deduped))
        .route("/api/v1/curation", get(get_curation))
        .route("/api/v1/curation/rating", put(set_rating))
        .route("/api/v1/curation/favorite", put(set_favorite))
        .route("/api/v1/curation/tags", put(set_tags))
        .route("/api/v1/curation/note", put(set_note))
        .route("/api/v1/curation/copyright", put(set_copyright))
        .route("/api/v1/curation/collection", put(set_collection_api))
        .route("/api/v1/curation/batch", post(batch_curate))
        .route("/api/v1/tags", get(list_tags))
        .route("/api/v1/tags/{name}", put(update_tag).delete(delete_tag))
        .route("/api/v1/tag-groups", get(list_tag_groups).post(create_tag_group))
        .route("/api/v1/tag-groups/{name}", delete(delete_tag_group))
        .route("/api/v1/collections", get(list_collections))
        .route("/api/v1/collections/{name}", delete(delete_collection_api))
        .route("/api/v1/collections/{name}/apply", post(apply_collection))
        .route("/api/v1/snapshots", get(list_snapshots).post(create_snapshot))
        .route("/api/v1/snapshots/{name}", delete(delete_snapshot))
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
    match req.headers().get(axum::http::header::HOST) {
        Some(h) => match h.to_str() {
            Ok(host) if is_loopback_host(host) => {}
            _ => return err_resp(StatusCode::FORBIDDEN, "只允许回环地址 (127.0.0.1 / localhost) 访问"),
        },
        None => return err_resp(StatusCode::FORBIDDEN, "缺少 Host 请求头"),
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

pub(crate) fn extract_client_id(headers: &HeaderMap) -> String {
    headers
        .get("x-zfm-client")
        .and_then(|v| v.to_str().ok())
        .map(|s| s.trim().to_ascii_lowercase())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "api".to_string())
}

pub(crate) fn client_allowed(client: &str, allow: &[String]) -> bool {
    let clean = client.trim().to_ascii_lowercase();
    if clean.is_empty() { return false; }
    let prefix = clean.split_once(':').map(|(p, _)| p);
    allow.iter().any(|entry| {
        let e = entry.trim().to_ascii_lowercase();
        e == clean || prefix.is_some_and(|p| e == p)
    })
}

fn require_dangerous(state: &ApiState, headers: &HeaderMap, action: &str) -> Result<(), Response> {
    let dangerous = state.cfg.lock().map(|c| c.dangerous).unwrap_or(false);
    if !dangerous {
        return Err(err_resp(
            StatusCode::FORBIDDEN,
            format!("「{action}」属于高风险操作，请先在设置页 → 本地 API 中开启「允许危险操作」"),
        ));
    }
    let client = extract_client_id(headers);
    let allow: Vec<String> = state.store.0.lock().ok()
        .and_then(|st| st.prefs.get("apiDangerousAllow").and_then(Value::as_array).cloned())
        .map(|arr| arr.into_iter().filter_map(|v| v.as_str().map(str::to_string)).collect())
        .unwrap_or_default();
    if !client_allowed(&client, &allow) {
        return Err(err_resp(
            StatusCode::FORBIDDEN,
            format!("客户端「{client}」未被授权执行「{action}」，请在设置页 → 本地 API 的「允许谁做重大操作」中勾选或添加 {client}"),
        ));
    }
    Ok(())
}

async fn run_blocking<T: Send + 'static>(f: impl FnOnce() -> Result<T, String> + Send + 'static) -> Result<T, String> {
    tokio::task::spawn_blocking(f).await.map_err(|e| e.to_string()).and_then(|r| r)
}
fn lib_dir_of(state: &ApiState) -> PathBuf {
    state.store.0.lock().map(|st| scanner::effective_managed_dir(st.active_library_dir())).unwrap_or_else(|_| scanner::managed_font_dir())
}
fn apply_report_resp(state: &ApiState, res: Result<snapshot::ApplyReport, String>) -> Response {
    match res {
        Ok(r) => {
            mark_dirty(state);
            Json(json!({
                "ok": true,
                "name": r.snapshot,
                "activated": r.activated,
                "deactivated": r.deactivated,
                "missing": r.missing,
                "report": {
                    "snapshot": r.snapshot,
                    "activated": r.activated,
                    "deactivated": r.deactivated,
                    "missing": r.missing,
                }
            })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

// ───────────────────────────── Endpoints ─────────────────────────────

async fn health(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let (dangerous, port) = state.cfg.lock().map(|c| (c.dangerous, c.port)).unwrap_or((false, 0));
    let faces = fonts::face_count();
    let families = fonts::family_count();
    Json(json!({
        "ok": true,
        "version": env!("CARGO_PKG_VERSION"),
        "apiVersion": API_VERSION,
        "engine": "qt6-rust",
        "pid": std::process::id(),
        "port": port,
        "faces": faces,
        "families": families,
        "dangerous": dangerous
    }))
}

async fn list_routes() -> impl IntoResponse {
    const ROUTES: &[(&str, &str, &str)] = &[
        ("GET", "/api/v1/health", "探活与版本信息"), ("GET", "/api/v1/routes", "接口目录"),
        ("GET", "/api/v1/fonts", "查询全部字面（支持 q/family/license/active/limit/offset）"),
        ("GET", "/api/v1/fonts/families", "查询字族列表"),
        ("GET", "/api/v1/fonts/audit", "按字族分页输出版权与分类审计摘要（供 AI 整理）"),
        ("GET", "/api/v1/fonts/{family}", "查询单个字族详情"), ("POST", "/api/v1/fonts/activate", "激活字面或字族"),
        ("POST", "/api/v1/fonts/deactivate", "停用字面或字族"), ("POST", "/api/v1/fonts/scan", "触发重新扫描字库"),
        ("POST", "/api/v1/fonts/apply", "套用字体到 PS/AI/CDR"), ("GET", "/api/v1/apps/active", "检查正在运行的设计软件"),
        ("GET", "/api/v1/apps/photoshop/fonts", "扫描 Photoshop 活动文档已用与缺失字体"),
        ("POST", "/api/v1/apps/photoshop/fonts/replace", "批量替换 Photoshop 活动文档中的指定字体"),
        ("GET", "/api/v1/library", "字库路径与统计"), ("POST", "/api/v1/library/dedupe", "与系统字体去重归置"),
        ("POST", "/api/v1/library/restore-deduped", "还原已归置的重复字体"), ("GET", "/api/v1/curation", "收藏/评分/标签/分组/备注/版权总览"),
        ("PUT", "/api/v1/curation/rating", "设置字族评分 (0-5)"), ("PUT", "/api/v1/curation/favorite", "设置字族收藏"),
        ("PUT", "/api/v1/curation/tags", "设置字族标签"), ("PUT", "/api/v1/curation/note", "设置字族备注"),
        ("PUT", "/api/v1/curation/copyright", "标记字族版权状态与到期日期"),
        ("PUT", "/api/v1/curation/collection", "创建或更新字体分组（replace/add/remove）"),
        ("POST", "/api/v1/curation/batch", "批量标记版权、打标签、归分组、写备注（支持 dryRun 预览）"),
        ("GET", "/api/v1/tags", "所有标签及颜色/分组"), ("PUT", "/api/v1/tags/{name}", "设置标签颜色/所属分组或改名"),
        ("DELETE", "/api/v1/tags/{name}", "全局删除标签"), ("GET", "/api/v1/tag-groups", "所有标签分组"),
        ("POST", "/api/v1/tag-groups", "创建标签分组"), ("DELETE", "/api/v1/tag-groups/{name}", "删除标签分组"),
        ("GET", "/api/v1/collections", "所有分组"), ("DELETE", "/api/v1/collections/{name}", "删除分组"),
        ("POST", "/api/v1/collections/{name}/apply", "切换或合并启用分组"), ("GET", "/api/v1/snapshots", "所有快照"),
        ("POST", "/api/v1/snapshots", "创建快照"), ("DELETE", "/api/v1/snapshots/{name}", "删除快照"),
        ("POST", "/api/v1/snapshots/{name}/apply", "应用快照"),
        ("GET", "/api/v1/trash", "回收站列表"), ("POST", "/api/v1/trash/restore", "还原回收站条目"),
        ("DELETE", "/api/v1/trash", "清空回收站 (需开启危险操作)"), ("GET", "/api/v1/system/paths", "系统与数据目录路径"),
    ];
    let routes: Vec<Value> = ROUTES.iter().map(|&(m, p, s)| json!({ "method": m, "path": p, "summary": s })).collect();
    Json(json!({ "ok": true, "apiVersion": API_VERSION, "routes": routes }))
}

#[derive(Deserialize)]
struct FontQuery {
    q: Option<String>,
    family: Option<String>,
    license: Option<String>,
    active: Option<bool>,
    limit: Option<usize>,
    offset: Option<usize>,
}
#[derive(Deserialize)]
struct AuditQuery {
    q: Option<String>,
    license: Option<String>,
    untagged: Option<bool>,
    source: Option<String>,
    tag: Option<String>,
    collection: Option<String>,
    limit: Option<usize>,
    offset: Option<usize>,
}
#[derive(Deserialize)] struct ToggleReq { #[serde(default)] ids: Vec<String>, #[serde(default)] families: Vec<String> }
#[derive(Deserialize)] #[serde(rename_all = "camelCase")] struct ApplyFontReq { app: String, #[serde(default)] postscript_name: String, #[serde(default)] family: String, #[serde(default)] style: String }
#[derive(Deserialize, Default)] #[serde(rename_all = "camelCase")] struct DedupeReq { #[serde(default)] dry_run: bool }
#[derive(Deserialize)] struct RatingReq { family: String, stars: u8 }
#[derive(Deserialize)] struct FavReq { family: String, favorite: bool }
#[derive(Deserialize)] struct TagsReq { family: String, tags: Vec<String> }
#[derive(Deserialize)] struct NoteReq { family: String, note: String }
#[derive(Deserialize)] #[serde(rename_all = "camelCase")] struct CopyrightReq { family: String, status: String, #[serde(default)] expiry: Option<String> }
#[derive(Deserialize)] #[serde(rename_all = "camelCase")] struct CollectionReq { name: String, #[serde(default)] families: Vec<String>, #[serde(default)] mode: Option<String> }
#[derive(Deserialize)] #[serde(rename_all = "camelCase")] struct UpdateTagReq { #[serde(default)] color: Option<String>, #[serde(default)] group: Option<String>, #[serde(default)] new_name: Option<String> }
#[derive(Deserialize)] struct CreateTagGroupReq { name: String, #[serde(default)] color: Option<String> }
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct BatchCurateItem {
    family: String,
    #[serde(default)] copyright_status: Option<String>,
    #[serde(default)] copyright_expiry: Option<String>,
    #[serde(default)] tags: Option<Vec<String>>,
    #[serde(default)] tags_mode: Option<String>,
    #[serde(default)] collections: Option<Vec<String>>,
    #[serde(default)] collections_mode: Option<String>,
    #[serde(default)] note: Option<String>,
    #[serde(default)] rating: Option<u8>,
    #[serde(default)] favorite: Option<bool>,
}
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct BatchTagMetaItem {
    tag: String,
    #[serde(default)] color: Option<String>,
    #[serde(default)] group: Option<String>,
}
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct BatchCurateReq {
    #[serde(default)] dry_run: bool,
    #[serde(default)] items: Vec<BatchCurateItem>,
    #[serde(default)] tag_meta: Vec<BatchTagMetaItem>,
}
#[derive(Deserialize, Default)] struct ApplyModeReq { #[serde(default)] merge: bool }
#[derive(Deserialize)] struct CreateSnapReq { name: String, #[serde(default)] families: Vec<String> }
#[derive(Deserialize)] struct RestoreTrashReq { id: String }

fn truncate_chars(s: &str, max_chars: usize) -> String {
    let trimmed = s.trim();
    if trimmed.chars().count() <= max_chars {
        return trimmed.to_string();
    }
    let prefix: String = trimmed.chars().take(max_chars).collect();
    format!("{prefix}…")
}

fn pref_str_map(prefs: &Value, key: &str) -> HashMap<String, String> {
    prefs.get(key)
        .and_then(Value::as_object)
        .map(|o| o.iter().filter_map(|(k, v)| v.as_str().map(|s| (k.clone(), s.to_string()))).collect())
        .unwrap_or_default()
}

fn validate_copyright_status_strict(raw: &str) -> Result<&'static str, String> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "auto" => Ok("auto"),
        "free" | "commercial" | "free_commercial" | "freecommercial" => Ok("free_commercial"),
        "personal" | "free_personal" | "freepersonal" => Ok("free_personal"),
        "paid" => Ok("paid"),
        "timelimited" | "time_limited" => Ok("timelimited"),
        "unknown" => Ok("unknown"),
        other => Err(format!(
            "无效的版权状态「{other}」：仅支持 auto / free_commercial / free_personal / paid / timelimited / unknown"
        )),
    }
}

fn validate_expiry_opt(expiry: Option<&str>) -> Result<Option<String>, String> {
    match expiry {
        None => Ok(None),
        Some(raw) => {
            let clean = raw.trim();
            if clean.is_empty() {
                Ok(Some(String::new()))
            } else if parse_expiry_date(clean).is_some() {
                Ok(Some(clean.to_string()))
            } else {
                Err(format!("到期日期「{clean}」格式无效，必须是 YYYY-MM-DD（或传空字符串清除）"))
            }
        }
    }
}

fn effective_family_copyright(face: &FontFace, cpy_overrides: &HashMap<String, String>) -> (String, String, String) {
    let auto_cls = effective_face_copyright(face);
    let ov = cpy_overrides
        .get(&face.family)
        .map(|s| normalize_copyright_status(s))
        .unwrap_or("auto");
    let eff = if ov != "auto" { ov.to_string() } else { auto_cls.clone() };
    (eff, auto_cls, ov.to_string())
}

fn license_matches(eff: &str, want: &str) -> bool {
    match want {
        "" | "all" => true,
        "free" => eff == "free_commercial" || eff == "free_personal",
        other => eff == other,
    }
}

fn preferred_face_display(face: &FontFace) -> String {
    face.localized_names
        .iter()
        .find(|n| n.lang.starts_with("zh") && !n.name.trim().is_empty())
        .map(|z| z.name.clone())
        .unwrap_or_else(|| face.family.clone())
}

async fn list_fonts(State(state): State<Arc<ApiState>>, Query(p): Query<FontQuery>) -> impl IntoResponse {
    let q = p.q.as_deref().unwrap_or("").trim().to_lowercase();
    let fam_f = p.family.as_deref().unwrap_or("").trim();
    let lic_f = p.license.as_deref().unwrap_or("").trim().to_ascii_lowercase();
    let cpy_ov = state.store.0.lock().map(|st| pref_str_map(&st.prefs, "copyrightStatus")).unwrap_or_default();

    let faces_arc = fonts::snapshot_faces_shared();
    let matched: Vec<FontFace> = faces_arc.iter().filter_map(|f| {
        if !p.active.is_none_or(|a| f.active == a) { return None; }
        if !fam_f.is_empty() && !f.family.eq_ignore_ascii_case(fam_f) { return None; }
        let (eff, _, _) = effective_family_copyright(f, &cpy_ov);
        if !lic_f.is_empty() && !license_matches(&eff, &lic_f) { return None; }
        if !q.is_empty()
            && !f.family.to_lowercase().contains(&q)
            && !f.style.to_lowercase().contains(&q)
            && !f.path.to_lowercase().contains(&q)
            && !f.postscript_name.as_deref().unwrap_or("").to_lowercase().contains(&q)
            && !f.localized_names.iter().any(|n| n.name.to_lowercase().contains(&q))
        {
            return None;
        }
        let mut cloned = f.clone();
        cloned.copyright_class = Some(eff);
        Some(cloned)
    }).collect();
    let total = matched.len();
    let offset = p.offset.unwrap_or(0).min(total);
    let limit = p.limit.unwrap_or(500).min(5000);
    let items: Vec<_> = matched.into_iter().skip(offset).take(limit).collect();
    Json(json!({ "ok": true, "total": total, "offset": offset, "limit": limit, "faces": items }))
}

async fn list_families(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let cur = services::curation::get(&state.store).ok();
    let favs: HashSet<String> = cur.as_ref().map(|c| c.favorites.iter().cloned().collect()).unwrap_or_default();
    let mut by_fam: BTreeMap<String, (usize, usize)> = BTreeMap::new();
    let faces_arc = fonts::snapshot_faces_shared();
    for f in faces_arc.iter() { let e = by_fam.entry(f.family.clone()).or_insert((0, 0)); e.0 += 1; if f.active { e.1 += 1; } }
    let names: Vec<String> = by_fam.keys().cloned().collect();
    let items: Vec<Value> = by_fam.into_iter().map(|(name, (total, active))| json!({
        "family": name, "faceCount": total, "activeCount": active, "active": active > 0, "favorite": favs.contains(&name),
        "rating": cur.as_ref().and_then(|c| c.ratings.get(&name).copied()).unwrap_or(0),
        "tags": cur.as_ref().and_then(|c| c.tags.get(&name).cloned()).unwrap_or_default(),
    })).collect();
    Json(json!({ "ok": true, "total": names.len(), "families": names, "items": items }))
}

async fn audit_fonts(State(state): State<Arc<ApiState>>, Query(p): Query<AuditQuery>) -> impl IntoResponse {
    let q = p.q.as_deref().unwrap_or("").trim().to_lowercase();
    let lic_f = p.license.as_deref().unwrap_or("all").trim().to_ascii_lowercase();
    let src_f = p.source.as_deref().unwrap_or("all").trim().to_ascii_lowercase();
    let tag_f = p.tag.as_deref().unwrap_or("").trim().to_string();
    let col_f = p.collection.as_deref().unwrap_or("").trim().to_string();
    let untagged_only = p.untagged.unwrap_or(false);
    let limit = p.limit.unwrap_or(50).clamp(1, 200);
    let offset = p.offset.unwrap_or(0);

    let (tags_map, cols_map, favs, notes_map, ratings_map, cpy_ov, cpy_exp) = {
        let st = state.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let ratings: HashMap<String, u8> = st.prefs.get("ratings")
            .and_then(|v| serde_json::from_value(v.clone()).ok())
            .unwrap_or_default();
        (
            st.tags.clone(),
            st.collections.clone(),
            st.favorites.clone(),
            st.notes.clone(),
            ratings,
            pref_str_map(&st.prefs, "copyrightStatus"),
            pref_str_map(&st.prefs, "copyrightExpiry"),
        )
    };

    let mut fam_cols: HashMap<String, Vec<String>> = HashMap::new();
    for (col_name, members) in &cols_map {
        for fam in members {
            fam_cols.entry(fam.clone()).or_default().push(col_name.clone());
        }
    }
    for v in fam_cols.values_mut() { v.sort(); }

    let faces_arc = fonts::snapshot_faces_shared();
    let mut grouped: BTreeMap<&str, Vec<&FontFace>> = BTreeMap::new();
    for face in faces_arc.iter() {
        grouped.entry(face.family.as_str()).or_default().push(face);
    }

    let mut rows: Vec<Value> = Vec::new();
    for (family_ref, faces) in grouped {
        let family = family_ref.to_string();
        let primary = faces
            .iter()
            .find(|f| f.style.eq_ignore_ascii_case("regular") || f.weight == 400)
            .unwrap_or(&faces[0]);
        let display_name = preferred_face_display(primary);
        let source = if faces.iter().all(|f| f.source == FontSource::System) { "system" } else { "user" };
        if src_f != "all" && !src_f.is_empty() && source != src_f { continue; }

        let (eff_cpy, auto_cpy, ov_cpy) = effective_family_copyright(primary, &cpy_ov);
        if !license_matches(&eff_cpy, &lic_f) { continue; }

        let fam_tags = tags_map.get(&family).cloned().unwrap_or_default();
        if untagged_only && !fam_tags.is_empty() { continue; }
        if !tag_f.is_empty() && !fam_tags.iter().any(|t| t.eq_ignore_ascii_case(&tag_f)) { continue; }

        let my_cols = fam_cols.get(&family).cloned().unwrap_or_default();
        if !col_f.is_empty() && !my_cols.iter().any(|c| c == &col_f) { continue; }

        let foundry = primary.foundry.clone().unwrap_or_default();
        let embedded_cpy = primary.copyright.clone().unwrap_or_default();
        let embedded_lic = primary.license.clone().unwrap_or_default();
        let lic_url = primary.license_url.clone().unwrap_or_default();
        let lic_note = primary.license_note.clone().unwrap_or_default();

        if !q.is_empty()
            && !family.to_lowercase().contains(&q)
            && !display_name.to_lowercase().contains(&q)
            && !foundry.to_lowercase().contains(&q)
            && !embedded_cpy.to_lowercase().contains(&q)
            && !embedded_lic.to_lowercase().contains(&q)
        {
            continue;
        }

        let expiry = cpy_exp.get(&family).cloned().unwrap_or_default();
        let expired = eff_cpy == "timelimited" && is_expiry_past(&expiry);
        let styles: Vec<String> = faces.iter().take(8).map(|f| f.style.clone()).collect();
        let mut formats: Vec<&str> = faces.iter().map(|f| format_str(f.format)).collect();
        formats.sort_unstable();
        formats.dedup();
        let is_variable = faces.iter().any(|f| !f.axes.is_empty());
        let preset_count: usize = faces.iter().map(|f| f.instances.len()).sum();
        let presets: Vec<String> = faces
            .iter()
            .flat_map(|f| f.instances.iter().map(|i| i.name.clone()))
            .take(24)
            .collect();
        let mut scripts: Vec<String> = faces.iter().flat_map(|f| f.scripts.iter().cloned()).collect();
        scripts.sort();
        scripts.dedup();
        let note = notes_map.get(&family).map(|n| truncate_chars(n, 160)).unwrap_or_default();

        rows.push(json!({
            "family": family,
            "displayName": display_name,
            "source": source,
            "faceCount": faces.len(),
            "presetCount": preset_count,
            "styles": styles,
            "presets": presets,
            "formats": formats,
            "isVariable": is_variable,
            "foundry": foundry,
            "copyrightClass": eff_cpy,
            "autoCopyrightClass": auto_cpy,
            "copyrightOverride": ov_cpy,
            "copyrightExpiry": expiry,
            "copyrightExpired": expired,
            "copyright": truncate_chars(&embedded_cpy, 240),
            "license": truncate_chars(&embedded_lic, 240),
            "licenseUrl": lic_url,
            "licenseNote": truncate_chars(&lic_note, 160),
            "scripts": scripts,
            "tags": fam_tags,
            "collections": my_cols,
            "rating": ratings_map.get(&family).copied().unwrap_or(0),
            "favorite": favs.contains(&family),
            "note": note,
        }));
    }

    let total = rows.len();
    let page: Vec<Value> = rows.into_iter().skip(offset.min(total)).take(limit).collect();
    let has_more = total > offset + page.len();
    let mut body = json!({
        "ok": true,
        "total": total,
        "count": page.len(),
        "offset": offset,
        "limit": limit,
        "hasMore": has_more,
        "items": page,
    });
    if has_more {
        body["nextOffset"] = json!(offset + page.len());
    }
    Json(body)
}

fn canonicalize_family(raw: &str) -> String {
    let trimmed = raw.trim();
    if trimmed.is_empty() { return String::new(); }
    let faces = fonts::snapshot_faces_shared();
    if let Some(exact) = faces.iter().find(|f| f.family == trimmed) {
        return exact.family.clone();
    }
    if let Some(ci) = faces.iter().find(|f| f.family.eq_ignore_ascii_case(trimmed)) {
        return ci.family.clone();
    }
    trimmed.to_string()
}

async fn font_detail(State(state): State<Arc<ApiState>>, AxPath(raw_family): AxPath<String>) -> Response {
    let family = canonicalize_family(&raw_family);
    let faces_arc = fonts::snapshot_faces_shared();
    let faces: Vec<FontFace> = faces_arc.iter().filter(|f| f.family == family).cloned().collect();
    if faces.is_empty() { return err_resp(StatusCode::NOT_FOUND, format!("找不到字族：{raw_family}")); }
    let primary = faces.iter().find(|f| f.style.eq_ignore_ascii_case("regular") || f.weight == 400).unwrap_or(&faces[0]);
    let (curation, copyright_info) = {
        let st = state.store.0.lock().unwrap_or_else(|e| e.into_inner());
        let cpy_ov = pref_str_map(&st.prefs, "copyrightStatus");
        let cpy_exp = pref_str_map(&st.prefs, "copyrightExpiry");
        let (eff_cpy, auto_cpy, ov_cpy) = effective_family_copyright(primary, &cpy_ov);
        let expiry = cpy_exp.get(&family).cloned().unwrap_or_default();
        let expired = eff_cpy == "timelimited" && is_expiry_past(&expiry);
        let rating = st.prefs.get("ratings").and_then(|v| v.get(&family)).and_then(Value::as_u64).map(|v| v.min(5) as u8).unwrap_or(0);
        let mut collections: Vec<String> = st.collections.iter().filter(|(_, v)| v.iter().any(|x| x == &family)).map(|(k, _)| k.clone()).collect();
        collections.sort();
        let cur = json!({
            "favorite": st.favorites.contains(&family),
            "rating": rating,
            "tags": st.tags.get(&family).cloned().unwrap_or_default(),
            "collections": collections,
            "note": st.notes.get(&family).cloned().unwrap_or_default(),
        });
        let cpy = json!({
            "copyrightClass": eff_cpy,
            "autoCopyrightClass": auto_cpy,
            "copyrightOverride": ov_cpy,
            "copyrightExpiry": expiry,
            "copyrightExpired": expired,
            "foundry": primary.foundry.clone().unwrap_or_default(),
            "copyright": primary.copyright.clone().unwrap_or_default(),
            "license": primary.license.clone().unwrap_or_default(),
            "licenseUrl": primary.license_url.clone().unwrap_or_default(),
            "licenseNote": primary.license_note.clone().unwrap_or_default(),
        });
        (cur, cpy)
    };
    Json(json!({ "ok": true, "family": family, "faces": faces, "curation": curation, "copyright": copyright_info })).into_response()
}

async fn activate_fonts(State(s): State<Arc<ApiState>>, headers: HeaderMap, Json(b): Json<ToggleReq>) -> Response {
    if let Err(r) = require_dangerous(&s, &headers, "启用字体") { return r; }
    toggle_fonts_impl(s, b, true).await
}
async fn deactivate_fonts(State(s): State<Arc<ApiState>>, headers: HeaderMap, Json(b): Json<ToggleReq>) -> Response {
    if let Err(r) = require_dangerous(&s, &headers, "停用字体") { return r; }
    toggle_fonts_impl(s, b, false).await
}

async fn toggle_fonts_impl(state: Arc<ApiState>, body: ToggleReq, active: bool) -> Response {
    let fam_lower: HashSet<String> = body.families.into_iter().map(|s| s.trim().to_ascii_lowercase()).filter(|s| !s.is_empty()).collect();
    let id_set: HashSet<String> = body.ids.into_iter().collect();
    let mut seen = HashSet::new();
    let faces_arc = fonts::snapshot_faces_shared();
    let paths: Vec<String> = faces_arc.iter()
        .filter(|f| (id_set.contains(&f.id) || fam_lower.contains(&f.family.to_ascii_lowercase())) && seen.insert(f.path.clone()))
        .map(|f| f.path.clone()).collect();
    if paths.is_empty() { return err_resp(StatusCode::BAD_REQUEST, "未匹配到任何字体文件"); }
    let store = state.store.clone();
    match run_blocking(move || fonts::set_paths_active(&store, &paths, active)).await {
        Ok(rep) => { mark_dirty(&state); Json(json!({ "ok": true, "faces": rep.faces, "changed": rep.faces, "skippedSystem": rep.skipped_system, "active": active })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn scan_fonts(State(state): State<Arc<ApiState>>, headers: HeaderMap) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "重新扫描字库") { return r; }
    mark_dirty(&state);
    Json(json!({ "ok": true, "scheduled": true })).into_response()
}

async fn apply_font(State(state): State<Arc<ApiState>>, headers: HeaderMap, Json(b): Json<ApplyFontReq>) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "套用字体到设计软件") { return r; }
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

async fn scan_ps_doc_fonts() -> Response {
    match run_blocking(fontmanager_core::ps_doc_fonts::scan_photoshop_document_fonts).await {
        Ok(rep) => Json(serde_json::to_value(rep).unwrap_or_else(|_| json!({ "ok": false }))).into_response(),
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct ReplacePsDocFontsReq {
    #[serde(default = "default_true_api")]
    include_hidden: bool,
    #[serde(default = "default_true_api")]
    unlock_locked: bool,
    #[serde(default)]
    mappings: Vec<fontmanager_core::ps_doc_fonts::ReplaceMappingSpec>,
}

fn default_true_api() -> bool { true }

async fn replace_ps_doc_fonts(
    State(state): State<Arc<ApiState>>,
    headers: HeaderMap,
    Json(b): Json<ReplacePsDocFontsReq>,
) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "替换 Photoshop 文档字体") { return r; }
    let label = format!("FontManager API 替换 {} 项字体", b.mappings.len());
    match run_blocking(move || {
        fontmanager_core::ps_doc_fonts::replace_photoshop_document_fonts(
            &b.mappings,
            b.include_hidden,
            b.unlock_locked,
            &label,
        )
    })
    .await
    {
        Ok(rep) => Json(serde_json::to_value(rep).unwrap_or_else(|_| json!({ "ok": false }))).into_response(),
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn library_info(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let (lib_dir, extra_dirs) = state.store.0.lock()
        .map(|st| (scanner::effective_managed_dir(st.active_library_dir()).to_string_lossy().into_owned(), st.extra_dirs.clone()))
        .unwrap_or_default();
    Json(json!({ "ok": true, "libraryDir": lib_dir, "dataRoot": store::data_root().to_string_lossy().into_owned(), "extraDirs": extra_dirs, "faceCount": fonts::face_count() }))
}

async fn library_dedupe(State(state): State<Arc<ApiState>>, headers: HeaderMap, body: Option<Json<DedupeReq>>) -> Response {
    let (dry, lib) = (body.map(|b| b.dry_run).unwrap_or(true), lib_dir_of(&state));
    if !dry {
        if let Err(r) = require_dangerous(&state, &headers, "系统字体去重归置") { return r; }
    }
    match tokio::task::spawn_blocking(move || scanner::dedupe_library(&lib, dry)).await.ok() {
        Some(rep) => { if !dry && rep.moved > 0 { mark_dirty(&state); } Json(json!({ "ok": true, "report": rep })).into_response() }
        None => err_resp(StatusCode::INTERNAL_SERVER_ERROR, "去重任务执行中断"),
    }
}

async fn library_restore_deduped(State(state): State<Arc<ApiState>>, headers: HeaderMap) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "还原已归置重复字体") { return r; }
    let lib = lib_dir_of(&state);
    match tokio::task::spawn_blocking(move || scanner::restore_deduped(&lib)).await.ok() {
        Some(rep) => { if rep.moved > 0 { mark_dirty(&state); } Json(json!({ "ok": true, "report": rep })).into_response() }
        None => err_resp(StatusCode::INTERNAL_SERVER_ERROR, "还原任务执行中断"),
    }
}

async fn get_curation(State(state): State<Arc<ApiState>>) -> Response {
    match services::curation::get(&state.store) {
        Ok(c) => {
            let (tag_meta, tag_groups, cpy_status, cpy_expiry) = state.store.0.lock()
                .map(|st| (
                    st.tag_meta.clone(),
                    st.tag_groups.clone(),
                    pref_str_map(&st.prefs, "copyrightStatus"),
                    pref_str_map(&st.prefs, "copyrightExpiry"),
                ))
                .unwrap_or_default();
            Json(json!({
                "ok": true,
                "favorites": c.favorites,
                "ratings": c.ratings,
                "tags": c.tags,
                "tagMeta": tag_meta,
                "tagGroups": tag_groups,
                "collections": c.collections,
                "notes": c.notes,
                "copyrightStatus": cpy_status,
                "copyrightExpiry": cpy_expiry,
            })).into_response()
        }
        Err(e) => err_resp(StatusCode::INTERNAL_SERVER_ERROR, e),
    }
}

async fn set_rating(State(s): State<Arc<ApiState>>, Json(b): Json<RatingReq>) -> Response {
    if b.stars > 5 { return err_resp(StatusCode::BAD_REQUEST, "stars 必须在 0..5"); }
    let fam = canonicalize_family(&b.family);
    match services::curation::set_rating(&s.store, &fam, b.stars) {
        Ok(stars) => { mark_dirty(&s); Json(json!({ "ok": true, "family": fam, "stars": stars })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn set_favorite(State(s): State<Arc<ApiState>>, Json(b): Json<FavReq>) -> Response {
    let fam = canonicalize_family(&b.family);
    match services::curation::set_favorite(&s.store, &fam, b.favorite) {
        Ok(()) => { mark_dirty(&s); Json(json!({ "ok": true, "family": fam, "favorite": b.favorite })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn set_tags(State(s): State<Arc<ApiState>>, Json(b): Json<TagsReq>) -> Response {
    let fam = canonicalize_family(&b.family);
    let mut clean_tags = Vec::new();
    for raw in &b.tags {
        let t = raw.trim();
        if t.is_empty() { continue; }
        match store::validate_tag_name(t) {
            Ok(v) => { if !clean_tags.contains(&v) { clean_tags.push(v); } }
            Err(e) => return err_resp(StatusCode::BAD_REQUEST, format!("标签「{t}」无效：{e}")),
        }
    }
    match services::curation::set_tags(&s.store, &fam, &clean_tags) {
        Ok(()) => {
            if let Ok(mut st) = s.store.0.lock() { store::normalize_tags(&mut st); let _ = store::save(&st); }
            mark_dirty(&s);
            Json(json!({ "ok": true, "family": fam, "tags": clean_tags })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn set_note(State(s): State<Arc<ApiState>>, Json(b): Json<NoteReq>) -> Response {
    let fam = canonicalize_family(&b.family);
    match services::curation::set_note(&s.store, &fam, &b.note) {
        Ok(()) => { mark_dirty(&s); Json(json!({ "ok": true, "family": fam, "note": b.note })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn set_copyright(State(s): State<Arc<ApiState>>, Json(b): Json<CopyrightReq>) -> Response {
    let fam = canonicalize_family(&b.family);
    if fam.is_empty() { return err_resp(StatusCode::BAD_REQUEST, "family 不能为空"); }
    let norm = match validate_copyright_status_strict(&b.status) { Ok(v) => v, Err(e) => return err_resp(StatusCode::BAD_REQUEST, e) };
    let expiry_opt = match validate_expiry_opt(b.expiry.as_deref()) { Ok(v) => v, Err(e) => return err_resp(StatusCode::BAD_REQUEST, e) };

    let store = s.store.clone();
    let fam_clone = fam.clone();
    let res = run_blocking(move || -> Result<(String, String, bool), String> {
        let mut st = store.0.lock().map_err(|e| e.to_string())?;
        set_pref_map_entry(&mut st, "copyrightStatus", &fam_clone, (norm != "auto").then_some(norm));
        if let Some(ref exp) = expiry_opt {
            set_pref_map_entry(&mut st, "copyrightExpiry", &fam_clone, (!exp.is_empty()).then_some(exp.as_str()));
        } else if norm == "auto" {
            set_pref_map_entry(&mut st, "copyrightExpiry", &fam_clone, None);
        }
        let library = scanner::effective_managed_dir(st.active_library_dir());
        let mut renamed = 0usize;
        for dir in copyright::family_dirs_for(&library, &fam_clone) {
            let class = copyright::class_from_status(norm).unwrap_or_else(|| copyright::classify_dir(&dir));
            let target = dir.parent().unwrap_or(library.as_path()).join(copyright::family_dir_name(&fam_clone, class));
            if target != dir && rename_family_dir_state(&mut st, &dir, &target).is_ok() { renamed += 1; }
        }
        if renamed > 0 { installer::refresh_system_font_cache(); }
        store::save(&st)?;
        let cur_exp = st.prefs.get("copyrightExpiry").and_then(|v| v.get(&fam_clone)).and_then(Value::as_str).unwrap_or("").to_string();
        let expired = norm == "timelimited" && is_expiry_past(&cur_exp);
        Ok((norm.to_string(), cur_exp, expired))
    }).await;

    match res {
        Ok((ov, exp, expired)) => {
            mark_dirty(&s);
            Json(json!({ "ok": true, "family": fam, "copyrightOverride": ov, "copyrightExpiry": exp, "copyrightExpired": expired })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn set_collection_api(State(s): State<Arc<ApiState>>, Json(b): Json<CollectionReq>) -> Response {
    let name = b.name.trim().to_string();
    if name.is_empty() { return err_resp(StatusCode::BAD_REQUEST, "分组名不能为空"); }
    let mode = b.mode.as_deref().unwrap_or("replace").trim().to_ascii_lowercase();
    let cleaned: Vec<String> = b.families.into_iter().map(|f| f.trim().to_string()).filter(|f| !f.is_empty()).collect();

    let res = match mode.as_str() {
        "replace" => services::curation::set_collection(&s.store, &name, &cleaned).map(|()| {
            s.store.0.lock().ok().and_then(|st| st.collections.get(&name).cloned()).unwrap_or_default()
        }),
        "add" => (|| -> Result<Vec<String>, String> {
            let mut st = s.store.0.lock().map_err(|e| e.to_string())?;
            let entry = st.collections.entry(name.clone()).or_default();
            for f in cleaned { if !entry.contains(&f) { entry.push(f); } }
            let out = entry.clone();
            store::save(&st)?;
            Ok(out)
        })(),
        "remove" => (|| -> Result<Vec<String>, String> {
            let remove_set: HashSet<String> = cleaned.into_iter().collect();
            let mut st = s.store.0.lock().map_err(|e| e.to_string())?;
            let out = if let Some(entry) = st.collections.get_mut(&name) {
                entry.retain(|f| !remove_set.contains(f));
                entry.clone()
            } else {
                return Err(format!("没有名为「{name}」的分组"));
            };
            store::save(&st)?;
            Ok(out)
        })(),
        other => return err_resp(StatusCode::BAD_REQUEST, format!("不支持的 mode「{other}」，仅支持 replace / add / remove")),
    };

    match res {
        Ok(members) => { mark_dirty(&s); Json(json!({ "ok": true, "name": name, "mode": mode, "count": members.len(), "families": members })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn delete_collection_api(State(s): State<Arc<ApiState>>, headers: HeaderMap, AxPath(name): AxPath<String>) -> Response {
    if let Err(r) = require_dangerous(&s, &headers, "删除分组") { return r; }
    match services::curation::delete_collection(&s.store, name.trim()) {
        Ok(()) => { mark_dirty(&s); Json(json!({ "ok": true, "name": name.trim() })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn update_tag(State(s): State<Arc<ApiState>>, AxPath(name): AxPath<String>, Json(b): Json<UpdateTagReq>) -> Response {
    let mut tag = name.trim().to_string();
    if tag.is_empty() { return err_resp(StatusCode::BAD_REQUEST, "标签名不能为空"); }
    let color_opt = if let Some(ref raw) = b.color {
        let opt = (!raw.trim().is_empty()).then(|| raw.trim().to_ascii_lowercase());
        if let Err(e) = store::validate_tag_color(&opt) { return err_resp(StatusCode::BAD_REQUEST, e); }
        Some(opt)
    } else { None };
    let new_name_opt = if let Some(ref raw) = b.new_name {
        match store::validate_tag_name(raw) { Ok(v) => Some(v), Err(e) => return err_resp(StatusCode::BAD_REQUEST, e) }
    } else { None };

    let res = (|| -> Result<String, String> {
        let mut st = s.store.0.lock().map_err(|e| e.to_string())?;
        if let Some(new_name) = new_name_opt {
            if new_name != tag {
                store::rename_tag_in_state(&mut st, &tag, &new_name);
                tag = new_name;
            }
        }
        if let Some(opt_c) = color_opt {
            st.tag_meta.entry(tag.clone()).or_default().color = opt_c;
        }
        if let Some(ref grp_raw) = b.group {
            let g = grp_raw.trim().to_string();
            if !g.is_empty() {
                store::validate_group_name(&g)?;
                if !st.tag_groups.iter().any(|x| x.name == g) {
                    st.tag_groups.push(TagGroup { name: g.clone(), color: None });
                }
            }
            st.tag_meta.entry(tag.clone()).or_default().group = (!g.is_empty()).then_some(g);
        }
        store::normalize_tags(&mut st);
        store::save(&st)?;
        Ok(tag)
    })();

    match res {
        Ok(final_name) => { mark_dirty(&s); Json(json!({ "ok": true, "name": final_name })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn delete_tag(State(s): State<Arc<ApiState>>, headers: HeaderMap, AxPath(name): AxPath<String>) -> Response {
    if let Err(r) = require_dangerous(&s, &headers, "删除标签") { return r; }
    let clean = name.trim().to_string();
    if clean.is_empty() { return err_resp(StatusCode::BAD_REQUEST, "标签名不能为空"); }
    let res = (|| -> Result<usize, String> {
        let mut st = s.store.0.lock().map_err(|e| e.to_string())?;
        let removed = store::delete_tag_in_state(&mut st, &clean);
        store::save(&st)?;
        Ok(removed)
    })();
    match res {
        Ok(removed) => { mark_dirty(&s); Json(json!({ "ok": true, "name": clean, "removed": removed })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn list_tag_groups(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let items: Vec<Value> = state.store.0.lock()
        .map(|st| st.tag_groups.iter().map(|g| json!({ "name": g.name, "color": g.color })).collect())
        .unwrap_or_default();
    Json(json!({ "ok": true, "items": items }))
}

async fn create_tag_group(State(s): State<Arc<ApiState>>, Json(b): Json<CreateTagGroupReq>) -> Response {
    let clean = match store::validate_group_name(&b.name) { Ok(v) => v, Err(e) => return err_resp(StatusCode::BAD_REQUEST, e) };
    let color_opt = b.color.as_deref().map(str::trim).filter(|c| !c.is_empty()).map(str::to_ascii_lowercase);
    if let Err(e) = store::validate_tag_color(&color_opt) { return err_resp(StatusCode::BAD_REQUEST, e); }
    let res = (|| -> Result<(), String> {
        let mut st = s.store.0.lock().map_err(|e| e.to_string())?;
        if let Some(existing) = st.tag_groups.iter_mut().find(|g| g.name == clean) {
            if color_opt.is_some() { existing.color = color_opt; }
        } else {
            st.tag_groups.push(TagGroup { name: clean.clone(), color: color_opt });
        }
        store::save(&st)
    })();
    match res {
        Ok(()) => { mark_dirty(&s); Json(json!({ "ok": true, "name": clean })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn delete_tag_group(State(s): State<Arc<ApiState>>, headers: HeaderMap, AxPath(name): AxPath<String>) -> Response {
    if let Err(r) = require_dangerous(&s, &headers, "删除标签分组") { return r; }
    let clean = name.trim().to_string();
    let res = (|| -> Result<usize, String> {
        let mut st = s.store.0.lock().map_err(|e| e.to_string())?;
        let freed = store::ungroup_in_state(&mut st, &clean);
        st.tag_groups.retain(|g| g.name != clean);
        store::save(&st)?;
        Ok(freed)
    })();
    match res {
        Ok(freed) => { mark_dirty(&s); Json(json!({ "ok": true, "name": clean, "freedTags": freed })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn batch_curate(State(s): State<Arc<ApiState>>, Json(b): Json<BatchCurateReq>) -> Response {
    if b.items.is_empty() && b.tag_meta.is_empty() {
        return err_resp(StatusCode::BAD_REQUEST, "items 与 tagMeta 不能同时为空");
    }
    if b.items.len() > 500 {
        return err_resp(StatusCode::BAD_REQUEST, format!("单次批量最多处理 500 个字族（收到 {}），请分批提交", b.items.len()));
    }

    // Pre-validate all payload fields before touching any state.
    let mut validated_items = Vec::with_capacity(b.items.len());
    for (idx, it) in b.items.iter().enumerate() {
        let fam = it.family.trim().to_string();
        if fam.is_empty() { return err_resp(StatusCode::BAD_REQUEST, format!("items[{idx}].family 不能为空")); }
        let cpy = match it.copyright_status.as_deref() {
            Some(raw) => Some(match validate_copyright_status_strict(raw) { Ok(v) => v, Err(e) => return err_resp(StatusCode::BAD_REQUEST, format!("items[{idx}] ({fam}): {e}")) }),
            None => None,
        };
        let exp = match validate_expiry_opt(it.copyright_expiry.as_deref()) {
            Ok(v) => v,
            Err(e) => return err_resp(StatusCode::BAD_REQUEST, format!("items[{idx}] ({fam}): {e}")),
        };
        let tags_mode = it.tags_mode.as_deref().unwrap_or("merge").trim().to_ascii_lowercase();
        if !matches!(tags_mode.as_str(), "merge" | "replace" | "remove") {
            return err_resp(StatusCode::BAD_REQUEST, format!("items[{idx}] ({fam}): tagsMode 仅支持 merge / replace / remove"));
        }
        let cols_mode = it.collections_mode.as_deref().unwrap_or("add").trim().to_ascii_lowercase();
        if !matches!(cols_mode.as_str(), "add" | "remove") {
            return err_resp(StatusCode::BAD_REQUEST, format!("items[{idx}] ({fam}): collectionsMode 仅支持 add / remove"));
        }
        if let Some(r) = it.rating {
            if r > 5 { return err_resp(StatusCode::BAD_REQUEST, format!("items[{idx}] ({fam}): rating 必须在 0..5")); }
        }
        let clean_tags: Option<Vec<String>> = if let Some(ref ts) = it.tags {
            let mut out = Vec::new();
            for raw_t in ts {
                let t = raw_t.trim();
                if t.is_empty() { continue; }
                match store::validate_tag_name(t) {
                    Ok(v) => { if !out.contains(&v) { out.push(v); } }
                    Err(e) => return err_resp(StatusCode::BAD_REQUEST, format!("items[{idx}] ({fam}) 标签「{t}」无效：{e}")),
                }
            }
            Some(out)
        } else { None };
        let clean_cols: Option<Vec<String>> = it.collections.as_ref().map(|cs| {
            let mut out = Vec::new();
            for c in cs { let t = c.trim(); if !t.is_empty() && !out.iter().any(|x| x == t) { out.push(t.to_string()); } }
            out
        });
        validated_items.push((fam, cpy, exp, clean_tags, tags_mode, clean_cols, cols_mode, it.note.clone(), it.rating, it.favorite));
    }

    let mut validated_tag_meta = Vec::with_capacity(b.tag_meta.len());
    for (idx, tm) in b.tag_meta.iter().enumerate() {
        let tag = match store::validate_tag_name(&tm.tag) {
            Ok(v) => v,
            Err(e) => return err_resp(StatusCode::BAD_REQUEST, format!("tagMeta[{idx}].tag 无效：{e}")),
        };
        let color = if let Some(ref c) = tm.color {
            let opt = (!c.trim().is_empty()).then(|| c.trim().to_ascii_lowercase());
            if let Err(e) = store::validate_tag_color(&opt) {
                return err_resp(StatusCode::BAD_REQUEST, format!("tagMeta[{idx}] ({tag}): {e}"));
            }
            Some(opt)
        } else { None };
        let group = if let Some(ref g) = tm.group {
            let clean = g.trim().to_string();
            if !clean.is_empty() {
                if let Err(e) = store::validate_group_name(&clean) {
                    return err_resp(StatusCode::BAD_REQUEST, format!("tagMeta[{idx}] ({tag}): {e}"));
                }
            }
            Some(clean)
        } else { None };
        validated_tag_meta.push((tag, color, group));
    }

    let faces_arc = fonts::snapshot_faces_shared();
    let known_ci: HashMap<String, String> = faces_arc.iter()
        .map(|f| (f.family.to_ascii_lowercase(), f.family.clone()))
        .collect();
    let dry_run = b.dry_run;
    let store = s.store.clone();

    let res = run_blocking(move || -> Result<Value, String> {
        let mut skipped_unknown: Vec<String> = Vec::new();
        let mut updated_families = 0usize;
        let mut copyright_updated = 0usize;
        let mut tags_updated = 0usize;
        let mut collections_updated = 0usize;
        let mut notes_updated = 0usize;
        let mut ratings_updated = 0usize;
        let mut favorites_updated = 0usize;
        let mut dirs_renamed = 0usize;

        let mut st = store.0.lock().map_err(|e| e.to_string())?;
        let library = scanner::effective_managed_dir(st.active_library_dir());

        for (raw_fam, cpy, exp, tags, tags_mode, cols, cols_mode, note, rating, favorite) in validated_items {
            let fam = match known_ci.get(&raw_fam.to_ascii_lowercase()) {
                Some(canon) => canon.clone(),
                None => {
                    skipped_unknown.push(raw_fam);
                    continue;
                }
            };
            let mut touched = false;
            if let Some(norm) = cpy {
                copyright_updated += 1;
                touched = true;
                if !dry_run {
                    set_pref_map_entry(&mut st, "copyrightStatus", &fam, (norm != "auto").then_some(norm));
                    if let Some(ref e) = exp {
                        set_pref_map_entry(&mut st, "copyrightExpiry", &fam, (!e.is_empty()).then_some(e.as_str()));
                    } else if norm == "auto" {
                        set_pref_map_entry(&mut st, "copyrightExpiry", &fam, None);
                    }
                    for dir in copyright::family_dirs_for(&library, &fam) {
                        let class = copyright::class_from_status(norm).unwrap_or_else(|| copyright::classify_dir(&dir));
                        let target = dir.parent().unwrap_or(library.as_path()).join(copyright::family_dir_name(&fam, class));
                        if target != dir && rename_family_dir_state(&mut st, &dir, &target).is_ok() { dirs_renamed += 1; }
                    }
                }
            } else if let Some(ref e) = exp {
                copyright_updated += 1;
                touched = true;
                if !dry_run {
                    set_pref_map_entry(&mut st, "copyrightExpiry", &fam, (!e.is_empty()).then_some(e.as_str()));
                }
            }

            if let Some(ts) = tags {
                tags_updated += 1;
                touched = true;
                if !dry_run {
                    match tags_mode.as_str() {
                        "replace" => {
                            if ts.is_empty() { st.tags.remove(&fam); } else { st.tags.insert(fam.clone(), ts); }
                        }
                        "remove" => {
                            let rem: HashSet<String> = ts.into_iter().collect();
                            if let Some(cur) = st.tags.get_mut(&fam) {
                                cur.retain(|t| !rem.contains(t));
                                if cur.is_empty() { st.tags.remove(&fam); }
                            }
                        }
                        _ => {
                            let cur = st.tags.entry(fam.clone()).or_default();
                            for t in ts { if !cur.contains(&t) { cur.push(t); } }
                            if cur.is_empty() { st.tags.remove(&fam); }
                        }
                    }
                }
            }

            if let Some(cs) = cols {
                collections_updated += 1;
                touched = true;
                if !dry_run {
                    for col_name in cs {
                        if cols_mode == "remove" {
                            if let Some(list) = st.collections.get_mut(&col_name) { list.retain(|f| f != &fam); }
                        } else {
                            let list = st.collections.entry(col_name).or_default();
                            if !list.contains(&fam) { list.push(fam.clone()); }
                        }
                    }
                }
            }

            if let Some(n) = note {
                notes_updated += 1;
                touched = true;
                if !dry_run {
                    if n.trim().is_empty() { st.notes.remove(&fam); } else { st.notes.insert(fam.clone(), n); }
                }
            }

            if let Some(stars) = rating {
                ratings_updated += 1;
                touched = true;
                if !dry_run {
                    ensure_prefs_object(&mut st.prefs);
                    let r_val = st.prefs.as_object_mut().unwrap().entry("ratings".to_string()).or_insert_with(|| json!({}));
                    if !r_val.is_object() { *r_val = json!({}); }
                    if let Some(obj) = r_val.as_object_mut() {
                        if (1..=5).contains(&stars) {
                            obj.insert(fam.clone(), json!(stars));
                            st.favorites.insert(fam.clone());
                        } else {
                            obj.remove(&fam);
                        }
                    }
                }
            }

            if let Some(fav) = favorite {
                favorites_updated += 1;
                touched = true;
                if !dry_run {
                    if fav { st.favorites.insert(fam.clone()); } else { st.favorites.remove(&fam); }
                }
            }

            if touched { updated_families += 1; }
        }

        let tag_meta_updated = validated_tag_meta.len();
        if !dry_run {
            for (tag, color, group) in validated_tag_meta {
                if let Some(opt_c) = color { st.tag_meta.entry(tag.clone()).or_default().color = opt_c; }
                if let Some(g) = group {
                    if !g.is_empty() && !st.tag_groups.iter().any(|x| x.name == g) {
                        st.tag_groups.push(TagGroup { name: g.clone(), color: None });
                    }
                    st.tag_meta.entry(tag.clone()).or_default().group = (!g.is_empty()).then_some(g);
                }
            }
            store::normalize_tags(&mut st);
            if dirs_renamed > 0 { installer::refresh_system_font_cache(); }
            store::save(&st)?;
        }

        Ok(json!({
            "ok": true,
            "dryRun": dry_run,
            "updatedFamilies": updated_families,
            "copyrightUpdated": copyright_updated,
            "tagsUpdated": tags_updated,
            "collectionsUpdated": collections_updated,
            "notesUpdated": notes_updated,
            "ratingsUpdated": ratings_updated,
            "favoritesUpdated": favorites_updated,
            "tagMetaUpdated": tag_meta_updated,
            "dirsRenamed": dirs_renamed,
            "skippedUnknownFamilies": skipped_unknown,
        }))
    }).await;

    match res {
        Ok(val) => {
            if !dry_run { mark_dirty(&s); }
            Json(val).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}

async fn list_tags(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let mut counts: BTreeMap<String, usize> = Default::default();
    let (meta, groups) = if let Ok(st) = state.store.0.lock() {
        for l in st.tags.values() { for t in l { *counts.entry(t.clone()).or_insert(0) += 1; } }
        (st.tag_meta.clone(), st.tag_groups.clone())
    } else {
        (HashMap::new(), Vec::new())
    };
    let items: Vec<Value> = counts.into_iter().map(|(name, count)| {
        let tm = meta.get(&name);
        json!({
            "name": name,
            "count": count,
            "color": tm.and_then(|m| m.color.clone()),
            "group": tm.and_then(|m| m.group.clone()),
        })
    }).collect();
    Json(json!({ "ok": true, "items": items, "tagGroups": groups }))
}
async fn list_collections(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let items: Vec<Value> = state.store.0.lock().map(|st| st.collections.iter().map(|(n, f)| json!({ "name": n, "families": f, "count": f.len() })).collect()).unwrap_or_default();
    Json(json!({ "ok": true, "items": items }))
}
async fn apply_collection(State(state): State<Arc<ApiState>>, headers: HeaderMap, AxPath(name): AxPath<String>, body: Option<Json<ApplyModeReq>>) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "应用分组激活状态") { return r; }
    let mode = if body.map(|b| b.merge).unwrap_or(false) { snapshot::ApplyMode::Merge } else { snapshot::ApplyMode::Switch };
    let store = state.store.clone();
    apply_report_resp(&state, run_blocking(move || snapshot::apply_collection(&store, &name, mode)).await)
}
async fn list_snapshots(State(state): State<Arc<ApiState>>) -> impl IntoResponse {
    let (snaps, items) = state.store.0.lock().map(|st| {
        let s = st.snapshots.clone();
        let i: Vec<Value> = s.iter().map(|x| json!({ "name": x.name, "createdAt": x.created_at, "count": x.entries.len() })).collect();
        (s, i)
    }).unwrap_or_default();
    Json(json!({ "ok": true, "snapshots": snaps, "items": items }))
}
async fn create_snapshot(State(state): State<Arc<ApiState>>, Json(body): Json<CreateSnapReq>) -> Response {
    let (store, name) = (state.store.clone(), body.name.clone());
    let fams_opt = (!body.families.is_empty()).then_some(body.families);
    match run_blocking(move || snapshot::create(&store, &name, fams_opt.as_deref())).await {
        Ok(list) => {
            mark_dirty(&state);
            let count = list.iter().find(|s| s.name == body.name).map(|s| s.entries.len()).unwrap_or(0);
            Json(json!({ "ok": true, "name": body.name, "count": count, "snapshots": list })).into_response()
        }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn delete_snapshot(State(state): State<Arc<ApiState>>, headers: HeaderMap, AxPath(name): AxPath<String>) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "删除快照") { return r; }
    let store = state.store.clone();
    let target = name.trim().to_string();
    let target_clone = target.clone();
    match run_blocking(move || snapshot::remove(&store, &target_clone)).await {
        Ok(()) => { mark_dirty(&state); Json(json!({ "ok": true, "name": target })).into_response() }
        Err(e) => err_resp(StatusCode::BAD_REQUEST, e),
    }
}
async fn apply_snapshot(State(state): State<Arc<ApiState>>, headers: HeaderMap, AxPath(name): AxPath<String>, body: Option<Json<ApplyModeReq>>) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "应用快照") { return r; }
    let mode = if body.map(|b| b.merge).unwrap_or(false) { snapshot::ApplyMode::Merge } else { snapshot::ApplyMode::Switch };
    let store = state.store.clone();
    apply_report_resp(&state, run_blocking(move || snapshot::apply_with(&store, &name, mode)).await)
}

async fn list_trash() -> impl IntoResponse {
    Json(json!({ "ok": true, "items": tokio::task::spawn_blocking(installer::list_trash).await.unwrap_or_default() }))
}
async fn restore_trash(State(state): State<Arc<ApiState>>, headers: HeaderMap, Json(body): Json<RestoreTrashReq>) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "还原回收站字体") { return r; }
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
async fn empty_trash(State(state): State<Arc<ApiState>>, headers: HeaderMap) -> Response {
    if let Err(r) = require_dangerous(&state, &headers, "清空回收站") { return r; }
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

    #[test]
    fn client_allowed_matches_exact_and_category_prefix_only() {
        let allow_cat = vec!["mcp".to_string()];
        assert!(client_allowed("mcp", &allow_cat));
        assert!(client_allowed("mcp:claude", &allow_cat));
        assert!(client_allowed("MCP:Cursor", &allow_cat));
        assert!(!client_allowed("mcp2:claude", &allow_cat));
        assert!(!client_allowed("api:script", &allow_cat));
        assert!(!client_allowed("", &allow_cat));

        let allow_exact = vec!["mcp:claude".to_string()];
        assert!(client_allowed("mcp:claude", &allow_exact));
        assert!(!client_allowed("mcp:codex", &allow_exact));
        assert!(!client_allowed("mcp", &allow_exact));
        assert!(!client_allowed("mcp:cl", &allow_exact));
    }

    #[test]
    fn extract_client_id_defaults_and_normalizes() {
        let mut hdrs = HeaderMap::new();
        assert_eq!(extract_client_id(&hdrs), "api");
        hdrs.insert("x-zfm-client", axum::http::HeaderValue::from_static("  MCP:Claude  "));
        assert_eq!(extract_client_id(&hdrs), "mcp:claude");
    }
}
