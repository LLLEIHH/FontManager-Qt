//! 4K DPR-aware pure-Rust font preview rasterizer with an O(1) strictly byte-bounded LRU cache.

use std::cell::RefCell;
use std::collections::HashMap;
use std::fs;
use std::hash::{BuildHasherDefault, Hash, Hasher};
use std::sync::{Arc, OnceLock};
use std::time::{Duration, Instant};
use swash::scale::{Render, ScaleContext, Source, StrikeWith};
use swash::shape::ShapeContext;
use swash::zeno::{Format, Vector};
use swash::{FontRef, Setting};

#[derive(Default)]
struct FxHasher(u64);
impl Hasher for FxHasher {
    #[inline] fn finish(&self) -> u64 { self.0 }
    #[inline] fn write(&mut self, bytes: &[u8]) {
        const K: u64 = 0x517C_C1B7_2722_0A95;
        let mut h = self.0;
        let mut chunks = bytes.chunks_exact(8);
        for c in &mut chunks { h = (h.rotate_left(5) ^ u64::from_ne_bytes(c.try_into().unwrap())).wrapping_mul(K); }
        for &b in chunks.remainder() { h = (h.rotate_left(5) ^ (b as u64)).wrapping_mul(K); }
        self.0 = h;
    }
    #[inline] fn write_u32(&mut self, i: u32) { self.0 = (self.0.rotate_left(5) ^ (i as u64)).wrapping_mul(0x517C_C1B7_2722_0A95); }
    #[inline] fn write_usize(&mut self, i: usize) { self.0 = (self.0.rotate_left(5) ^ (i as u64)).wrapping_mul(0x517C_C1B7_2722_0A95); }
}
type FastMap<K, V> = HashMap<K, V, BuildHasherDefault<FxHasher>>;

pub const DEFAULT_CACHE_LIMIT_BYTES: usize = 24 * 1024 * 1024;
const MAX_FONT_FILE_CACHE_BYTES: usize = 16 * 1024 * 1024;
pub const IDLE_FONT_FILE_EVICT_SECS: u64 = 20;

/// Exact fast `(x + 127) / 255` for all `x <= 65025`.
#[inline(always)]
pub(crate) fn fast_div255(x: u32) -> u32 { let t = x + 128; (t + (t >> 8)) >> 8 }

thread_local! {
    static SHAPE_CTX: RefCell<ShapeContext> = RefCell::new(ShapeContext::new());
    static SCALE_CTX: RefCell<ScaleContext> = RefCell::new(ScaleContext::new());
}

fn gamma_lut(slot: &'static OnceLock<[u8; 256]>, f: impl FnOnce(f32) -> f32 + Copy) -> &'static [u8; 256] {
    slot.get_or_init(|| {
        let mut t = [0u8; 256];
        for (i, s) in t.iter_mut().enumerate() { *s = (f(i as f32 / 255.0) * 255.0).round().clamp(0.0, 255.0) as u8; }
        t[0] = 0; t[255] = 255;
        t
    })
}
fn light_on_dark_lut() -> &'static [u8; 256] { static L: OnceLock<[u8; 256]> = OnceLock::new(); gamma_lut(&L, |c| c.powf(1.0 / 1.65)) }
fn dark_on_light_lut() -> &'static [u8; 256] { static L: OnceLock<[u8; 256]> = OnceLock::new(); gamma_lut(&L, |c| 1.0 - (1.0 - c).powf(1.0 / 1.55)) }

#[derive(Debug, Clone)]
pub struct RenderedBitmap { pub width: u32, pub height: u32, pub baseline_y: u32, pub rgba: Vec<u8> }

#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct RasterKey {
    pub face_id: String, pub text: String, pub size_tenth_px: u32, pub dpr_hundredths: u32,
    pub max_width_px: u32, pub color_rgba: u32, pub variation_spec: String, pub features_spec: String,
}

const NONE: u32 = u32::MAX;
struct LruNode<K, V> { key: K, val: Arc<V>, size: usize, prev: u32, next: u32 }

/// O(1) byte-bounded intrusive doubly-linked slab LRU cache.
struct ByteLru<K, V> {
    limit: usize, total: usize, head: u32, tail: u32,
    nodes: Vec<Option<LruNode<K, V>>>, free: Vec<u32>, index: FastMap<K, u32>,
}

impl<K: Eq + Hash + Clone, V> ByteLru<K, V> {
    fn new(limit: usize) -> Self {
        Self { limit, total: 0, head: NONE, tail: NONE, nodes: Vec::new(), free: Vec::new(), index: FastMap::default() }
    }
    fn clear(&mut self) {
        self.nodes.clear();
        self.nodes.shrink_to_fit();
        self.free.clear();
        self.free.shrink_to_fit();
        self.index.clear();
        self.index.shrink_to_fit();
        self.head = NONE;
        self.tail = NONE;
        self.total = 0;
    }
    fn set_limit(&mut self, limit: usize) { self.limit = limit; self.evict(); }

    #[inline]
    fn unlink(&mut self, idx: u32) {
        let (prev, next) = { let n = self.nodes[idx as usize].as_ref().unwrap(); (n.prev, n.next) };
        if prev != NONE { self.nodes[prev as usize].as_mut().unwrap().next = next; } else { self.head = next; }
        if next != NONE { self.nodes[next as usize].as_mut().unwrap().prev = prev; } else { self.tail = prev; }
        let n = self.nodes[idx as usize].as_mut().unwrap();
        n.prev = NONE; n.next = NONE;
    }

    #[inline]
    fn push_tail(&mut self, idx: u32) {
        let old = self.tail;
        if old != NONE { self.nodes[old as usize].as_mut().unwrap().next = idx; } else { self.head = idx; }
        let n = self.nodes[idx as usize].as_mut().unwrap();
        n.prev = old; n.next = NONE; self.tail = idx;
    }

    #[inline]
    fn get<Q: Hash + Eq + ?Sized>(&mut self, key: &Q) -> Option<Arc<V>> where K: std::borrow::Borrow<Q> {
        let &idx = self.index.get(key)?;
        if idx != self.tail { self.unlink(idx); self.push_tail(idx); }
        self.nodes[idx as usize].as_ref().map(|n| Arc::clone(&n.val))
    }

    fn insert(&mut self, key: K, val: Arc<V>, size: usize) -> Arc<V> {
        if size > self.limit { return val; }
        if let Some(old_idx) = self.index.remove(&key) {
            self.unlink(old_idx);
            if let Some(old) = self.nodes[old_idx as usize].take() { self.total = self.total.saturating_sub(old.size); }
            self.free.push(old_idx);
        }
        let node = LruNode { key: key.clone(), val: Arc::clone(&val), size, prev: NONE, next: NONE };
        let idx = if let Some(slot) = self.free.pop() { self.nodes[slot as usize] = Some(node); slot }
                  else { let slot = self.nodes.len() as u32; self.nodes.push(Some(node)); slot };
        self.index.insert(key, idx);
        self.total = self.total.saturating_add(size);
        self.push_tail(idx);
        self.evict();
        val
    }

    fn evict(&mut self) {
        while self.total > self.limit && self.head != NONE {
            let idx = self.head;
            self.unlink(idx);
            if let Some(removed) = self.nodes[idx as usize].take() {
                self.index.remove(&removed.key);
                self.total = self.total.saturating_sub(removed.size);
            }
            self.free.push(idx);
        }
    }
}

pub struct PreviewCache {
    bitmaps: ByteLru<RasterKey, RenderedBitmap>,
    files: ByteLru<String, Vec<u8>>,
    last_file_access: Option<Instant>,
}

impl PreviewCache {
    pub fn new(limit_bytes: usize) -> Self {
        let cap = limit_bytes.max(4 * 1024 * 1024);
        Self {
            bitmaps: ByteLru::new(cap),
            files: ByteLru::new(MAX_FONT_FILE_CACHE_BYTES.min(cap)),
            last_file_access: None,
        }
    }
    #[cfg(test)]
    pub fn bytes(&self) -> usize { self.bitmaps.total }
    #[cfg(test)]
    pub fn limit_bytes(&self) -> usize { self.bitmaps.limit }
    #[cfg(test)]
    pub fn font_file_bytes(&self) -> usize { self.files.total }
    pub fn total_bytes(&self) -> usize { self.bitmaps.total.saturating_add(self.files.total) }
    pub fn total_limit_bytes(&self) -> usize { self.bitmaps.limit.saturating_add(self.files.limit) }
    pub fn set_limit_bytes(&mut self, limit_bytes: usize) {
        let cap = limit_bytes.max(4 * 1024 * 1024);
        self.bitmaps.set_limit(cap);
        self.files.set_limit(MAX_FONT_FILE_CACHE_BYTES.min(cap));
        if self.files.total == 0 { self.last_file_access = None; }
    }
    pub fn clear(&mut self) { self.bitmaps.clear(); self.files.clear(); self.last_file_access = None; }
    pub fn evict_idle_font_files(&mut self, max_idle: Duration) -> bool {
        if self.files.total == 0 { return false; }
        if self.last_file_access.is_some_and(|t| t.elapsed() >= max_idle) {
            self.files.clear();
            self.last_file_access = None;
            return true;
        }
        false
    }
    pub fn get(&mut self, key: &RasterKey) -> Option<Arc<RenderedBitmap>> { self.bitmaps.get(key) }
    pub fn insert(&mut self, key: RasterKey, bmp: RenderedBitmap) -> Arc<RenderedBitmap> {
        let sz = bmp.rgba.len();
        self.bitmaps.insert(key, Arc::new(bmp), sz)
    }
    pub fn get_font_bytes(&mut self, path: &str) -> Option<Arc<Vec<u8>>> {
        let hit = self.files.get(path)?;
        self.last_file_access = Some(Instant::now());
        Some(hit)
    }
    pub fn insert_font_bytes(&mut self, path: String, data: Arc<Vec<u8>>) -> Arc<Vec<u8>> {
        let len = data.len();
        if len <= self.files.limit {
            self.last_file_access = Some(Instant::now());
            self.files.insert(path, data, len)
        } else {
            data
        }
    }
    #[allow(dead_code)]
    pub fn load_font_bytes(&mut self, path: &str) -> Option<Arc<Vec<u8>>> {
        if let Some(hit) = self.get_font_bytes(path) { return Some(hit); }
        Some(self.insert_font_bytes(path.to_string(), Arc::new(fs::read(path).ok()?)))
    }
}

fn parse_tag_pairs<'a>(spec: &'a str) -> impl Iterator<Item = (swash::Tag, &'a str)> {
    spec.split(',').filter_map(|part| {
        let (t, v) = part.trim().split_once(':').or_else(|| part.trim().split_once('='))?;
        let tb = t.trim().as_bytes();
        (tb.len() == 4).then(|| (swash::tag_from_bytes(&[tb[0], tb[1], tb[2], tb[3]]), v.trim()))
    })
}

pub fn parse_variations(spec: &str) -> Vec<(swash::Tag, f32)> {
    parse_tag_pairs(spec).filter_map(|(tag, v)| v.parse::<f32>().ok().filter(|x| x.is_finite()).map(|x| (tag, x))).collect()
}

pub fn parse_features(spec: &str) -> Vec<Setting<u16>> {
    parse_tag_pairs(spec).filter_map(|(tag, v)| v.parse::<u16>().ok().map(|value| Setting { tag, value })).collect()
}

pub(crate) fn clamp_finite_f32(v: f32, lo: f32, hi: f32, fallback: f32) -> f32 {
    if v.is_finite() { v.clamp(lo, hi) } else { fallback.clamp(lo, hi) }
}

#[inline(always)]
fn blend_premul(rgba: &mut [u8], idx: usize, sr: u32, sg: u32, sb: u32, a: u32) {
    if rgba[idx + 3] == 0 {
        rgba[idx] = sr as u8; rgba[idx + 1] = sg as u8; rgba[idx + 2] = sb as u8; rgba[idx + 3] = a as u8;
    } else {
        let inv = 255 - a;
        rgba[idx] = (sr + fast_div255(rgba[idx] as u32 * inv)).min(255) as u8;
        rgba[idx + 1] = (sg + fast_div255(rgba[idx + 1] as u32 * inv)).min(255) as u8;
        rgba[idx + 2] = (sb + fast_div255(rgba[idx + 2] as u32 * inv)).min(255) as u8;
        rgba[idx + 3] = (a + fast_div255(rgba[idx + 3] as u32 * inv)).min(255) as u8;
    }
}

#[allow(clippy::too_many_arguments)]
pub fn rasterize_text(
    font_bytes: &[u8], face_index: u32, text: &str, size_px: f32, dpr: f32,
    max_width_px: u32, color_rgba: u32, variation_spec: &str, features_spec: &str,
) -> Option<RenderedBitmap> {
    if text.is_empty() { return None; }
    let font = FontRef::from_index(font_bytes, face_index as usize)?;
    let dpr = clamp_finite_f32(dpr, 1.0, 4.0, 1.0);
    let phys_size = (clamp_finite_f32(size_px, 8.0, 144.0, 32.0) * dpr).round();
    let max_phys_w = ((max_width_px.clamp(24, 4096) as f32) * dpr).ceil() as u32;

    let settings: Vec<Setting<f32>> = parse_variations(variation_spec).into_iter().map(|(tag, value)| Setting { tag, value }).collect();
    let features = parse_features(features_spec);
    let norm_coords: Vec<swash::NormalizedCoord> = if settings.is_empty() { Vec::new() }
        else { font.variations().normalized_coords(settings.iter().copied()).collect() };
    let metrics = font.metrics(&norm_coords).scale(phys_size);
    let ascent = if metrics.ascent > 0.0 { metrics.ascent } else { phys_size * 0.82 };
    let descent = if metrics.descent > 0.0 { metrics.descent } else { phys_size * 0.22 };
    let (pad_x, pad_y) = ((2.0 * dpr).ceil() as i32, (2.0 * dpr).ceil() as i32);

    let (mut glyphs, mut pen_x): (Vec<(u16, f32, f32)>, f32) = (Vec::new(), pad_x as f32);
    SHAPE_CTX.with(|cell| {
        let mut sc = cell.borrow_mut();
        let mut shaper = sc.builder(font).size(phys_size).variations(settings.iter().copied()).features(features.iter().copied()).build();
        shaper.add_str(text);
        shaper.shape_with(|cluster| {
            for g in cluster.glyphs {
                if pen_x > max_phys_w as f32 { break; }
                glyphs.push((g.id, pen_x + g.x, -g.y));
                pen_x += g.advance;
            }
        });
    });
    if glyphs.is_empty() { return None; }

    let sources = &[Source::ColorOutline(0), Source::ColorBitmap(StrikeWith::BestFit), Source::Outline];
    let mut rendered: Vec<(i32, i32, swash::scale::image::Image)> = Vec::with_capacity(glyphs.len());
    let (mut min_y, mut max_y, mut max_x) = (-(ascent.ceil() as i32), descent.ceil() as i32, (pen_x.ceil() as i32) + pad_x);

    SCALE_CTX.with(|cell| {
        let mut sc = cell.borrow_mut();
        let mut scaler = sc.builder(font).size(phys_size).hint(phys_size <= 48.0).variations(settings.iter().copied()).build();
        for &(gid, gx, gy) in &glyphs {
            let fx = gx.floor();
            let q = ((gx - fx) * 4.0).round() * 0.25;
            let (bx, sub) = if q >= 1.0 { (fx as i32 + 1, 0.0) } else { (fx as i32, q) };
            let Some(img) = Render::new(sources).format(Format::Alpha).offset(Vector::new(sub, 0.0)).render(&mut scaler, gid) else { continue; };
            if img.placement.width == 0 || img.placement.height == 0
                || img.placement.width > 4096 || img.placement.height > 4096
            {
                continue;
            }
            let (gw, gh) = (img.placement.width as i32, img.placement.height as i32);
            let gx0 = bx.saturating_add(img.placement.left).clamp(-32768, 32768);
            let gy_rel = (gy.round() as i32).saturating_sub(img.placement.top).clamp(-32768, 32768);
            min_y = min_y.min(gy_rel);
            max_y = max_y.max(gy_rel.saturating_add(gh));
            max_x = max_x.max(gx0.saturating_add(gw).saturating_add(pad_x));
            rendered.push((gx0, gy_rel, img));
        }
    });

    let clamped_top = min_y.max(-((phys_size * 1.45).ceil() as i32));
    let clamped_bottom = max_y.min((phys_size * 0.85).ceil() as i32);
    let baseline_y = pad_y - clamped_top;
    let height = ((clamped_bottom - clamped_top) + pad_y * 2).clamp(12, 1024) as u32;
    let width = (max_x.max(1) as u32).clamp(1, max_phys_w);
    let mut rgba = vec![0u8; (width as usize) * (height as usize) * 4];

    let (sr, sg, sb, sa) = ((color_rgba >> 24) & 0xFF, (color_rgba >> 16) & 0xFF, (color_rgba >> 8) & 0xFF, color_rgba & 0xFF);
    let cov_lut = if 0.299 * (sr as f32) + 0.587 * (sg as f32) + 0.114 * (sb as f32) > 127.5 { light_on_dark_lut() } else { dark_on_light_lut() };
    let mut color_lut = [[0u8; 4]; 256];
    for (i, slot) in color_lut.iter_mut().enumerate() {
        let a = fast_div255(cov_lut[i] as u32 * sa);
        if a > 0 { *slot = [fast_div255(sr * a) as u8, fast_div255(sg * a) as u8, fast_div255(sb * a) as u8, a as u8]; }
    }

    let (w_i, h_i, stride) = (width as i32, height as i32, (width as usize) * 4);
    for (gx0, gy_rel, img) in &rendered {
        let (gw, gh) = (img.placement.width as i32, img.placement.height as i32);
        let gy0 = baseline_y.saturating_add(*gy_rel);
        let (r0, r1, c0, c1) = (
            gy0.saturating_neg().max(0),
            h_i.saturating_sub(gy0).min(gh),
            gx0.saturating_neg().max(0),
            w_i.saturating_sub(*gx0).min(gw),
        );
        if r0 >= r1 || c0 >= c1 { continue; }
        let src = img.data.as_slice();
        let expected_src = match img.content {
            swash::scale::image::Content::Mask => (gw as usize).saturating_mul(gh as usize),
            swash::scale::image::Content::Color => (gw as usize).saturating_mul(gh as usize).saturating_mul(4),
            _ => continue,
        };
        if src.len() < expected_src { continue; }
        match img.content {
            swash::scale::image::Content::Mask => {
                for row in r0..r1 {
                    let (srow, drow) = ((row * gw) as usize, ((gy0 + row) as usize) * stride);
                    for col in c0..c1 {
                        let cov = src[srow + col as usize];
                        if cov == 0 { continue; }
                        let px = color_lut[cov as usize];
                        if px[3] == 0 { continue; }
                        let idx = drow + ((gx0 + col) as usize) * 4;
                        if rgba[idx + 3] == 0 { rgba[idx..idx + 4].copy_from_slice(&px); }
                        else { blend_premul(&mut rgba, idx, px[0] as u32, px[1] as u32, px[2] as u32, px[3] as u32); }
                    }
                }
            }
            swash::scale::image::Content::Color => {
                for row in r0..r1 {
                    let (srow, drow) = ((row * gw) as usize * 4, ((gy0 + row) as usize) * stride);
                    for col in c0..c1 {
                        let si = srow + (col as usize) * 4;
                        let a = src[si + 3] as u32;
                        if a == 0 { continue; }
                        blend_premul(&mut rgba, drow + ((gx0 + col) as usize) * 4,
                            fast_div255(src[si] as u32 * a), fast_div255(src[si + 1] as u32 * a), fast_div255(src[si + 2] as u32 * a), a);
                    }
                }
            }
            _ => {}
        }
    }

    Some(RenderedBitmap { width, height, baseline_y: baseline_y.max(0) as u32, rgba })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_variable_font_axes() {
        let p = parse_variations("wght:700, wdth=112.5, bad, opsz:24");
        assert_eq!(p.len(), 3); assert_eq!(p[0].1, 700.0); assert_eq!(p[1].1, 112.5); assert_eq!(p[2].1, 24.0);
    }
    #[test]
    fn parses_opentype_features() {
        let p = parse_features("liga:1, dlig=1, smcp:1, calt:0, bad");
        assert_eq!(p.len(), 4); assert_eq!(p[0].value, 1); assert_eq!(p[3].value, 0);
    }
    #[test]
    fn gamma_luts_preserve_endpoints_and_polarity() {
        let (dark, light) = (light_on_dark_lut(), dark_on_light_lut());
        assert_eq!((dark[0], dark[255], light[0], light[255]), (0, 255, 0, 255));
        assert!(dark[128] > 150 && light[128] < 110);
    }
    #[test]
    fn preview_cache_respects_strict_byte_cap() {
        let mut cache = PreviewCache::new(4 * 1024 * 1024);
        for i in 0..8u32 {
            cache.insert(
                RasterKey { face_id: format!("face-{i}"), text: "Hello".into(), size_tenth_px: 320, dpr_hundredths: 200, max_width_px: 800, color_rgba: 0xFFFFFFFF, variation_spec: String::new(), features_spec: String::new() },
                RenderedBitmap { width: 512, height: 512, baseline_y: 400, rgba: vec![0u8; 512 * 512 * 4] },
            );
        }
        assert!(cache.bytes() <= 4 * 1024 * 1024);
        cache.clear();
        assert_eq!(cache.bytes(), 0);
    }
    #[test]
    fn idle_eviction_clears_font_files_but_keeps_bitmaps() {
        let mut cache = PreviewCache::new(8 * 1024 * 1024);
        let key = RasterKey { face_id: "f1".into(), text: "Hi".into(), size_tenth_px: 320, dpr_hundredths: 100, max_width_px: 200, color_rgba: 0xFFFFFFFF, variation_spec: String::new(), features_spec: String::new() };
        cache.insert(key.clone(), RenderedBitmap { width: 64, height: 32, baseline_y: 24, rgba: vec![1u8; 64 * 32 * 4] });
        cache.insert_font_bytes("C:/fake/a.ttf".into(), Arc::new(vec![7u8; 1024 * 1024]));
        assert_eq!(cache.font_file_bytes(), 1024 * 1024);
        assert!(!cache.evict_idle_font_files(Duration::from_secs(60)));
        assert_eq!(cache.font_file_bytes(), 1024 * 1024);
        assert!(cache.evict_idle_font_files(Duration::ZERO));
        assert_eq!(cache.font_file_bytes(), 0);
        assert!(cache.get(&key).is_some());
    }
    #[test]
    fn rasterizes_real_system_font_at_1x_and_2x_4k_dpr() {
        let Some(path) = [r"C:\Windows\Fonts\msyh.ttc", r"C:\Windows\Fonts\segoeui.ttf", r"C:\Windows\Fonts\arial.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/System/Library/Fonts/Helvetica.ttc"].iter().find(|p| std::path::Path::new(p).is_file()) else { return; };
        let bytes = fs::read(path).expect("read system font");
        let img1x = rasterize_text(&bytes, 0, "永和九年 FontManager 4K", 32.0, 1.0, 600, 0xE8E8E8FF, "", "liga:1").expect("1x");
        let img2x = rasterize_text(&bytes, 0, "永和九年 FontManager 4K", 32.0, 2.0, 600, 0xE8E8E8FF, "", "liga:1").expect("2x");
        assert!(img2x.width > img1x.width * 18 / 10 && img2x.height > img1x.height * 18 / 10 && img2x.rgba.iter().any(|&b| b > 0));
    }
}
