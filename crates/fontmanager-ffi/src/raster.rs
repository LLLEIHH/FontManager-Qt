//! 4K DPR-aware pure-Rust font preview rasterizer with a strictly byte-bounded LRU cache.
//!
//! Replaces Chromium's `FontFace` loading path (whose `document.fonts.delete()` does not
//! reliably return memory to the OS) with deterministic `swash` shaping + rasterization
//! into Premultiplied RGBA8888 buffers directly consumed by Qt's `QImage`.

use std::cell::RefCell;
use std::collections::{HashMap, VecDeque};
use std::fs;
use std::sync::Arc;
use swash::scale::{Render, ScaleContext, Source, StrikeWith};
use swash::shape::ShapeContext;
use swash::zeno::Format;
use swash::{FontRef, Setting};

/// Default preview raster cache cap: 32 MiB (covers 200+ crisp 4K preview cards while
/// keeping total process RSS tight).
pub const DEFAULT_CACHE_LIMIT_BYTES: usize = 32 * 1024 * 1024;
/// Bound raw font file buffer cache so scrolling thousands of CJK fonts never spikes RAM.
const MAX_FONT_FILE_CACHE_BYTES: usize = 12 * 1024 * 1024;

thread_local! {
    static SHAPE_CTX: RefCell<ShapeContext> = RefCell::new(ShapeContext::new());
    static SCALE_CTX: RefCell<ScaleContext> = RefCell::new(ScaleContext::new());
}

#[derive(Debug, Clone)]
pub struct RenderedBitmap {
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub struct RasterKey {
    pub face_id: String,
    pub text: String,
    pub size_tenth_px: u32,
    pub dpr_hundredths: u32,
    pub max_width_px: u32,
    pub color_rgba: u32,
    pub variation_spec: String,
}

/// Strictly byte-bounded LRU cache. Evicted bitmaps are immediately dropped, freeing RAM.
pub struct PreviewCache {
    limit_bytes: usize,
    total_bytes: usize,
    order: VecDeque<RasterKey>,
    entries: HashMap<RasterKey, Arc<RenderedBitmap>>,
    file_total_bytes: usize,
    file_order: VecDeque<String>,
    file_entries: HashMap<String, Arc<Vec<u8>>>,
}

impl PreviewCache {
    pub fn new(limit_bytes: usize) -> Self {
        Self {
            limit_bytes: limit_bytes.max(4 * 1024 * 1024),
            total_bytes: 0,
            order: VecDeque::new(),
            entries: HashMap::new(),
            file_total_bytes: 0,
            file_order: VecDeque::new(),
            file_entries: HashMap::new(),
        }
    }

    pub fn bytes(&self) -> usize {
        self.total_bytes + self.file_total_bytes
    }

    pub fn limit_bytes(&self) -> usize {
        self.limit_bytes
    }

    pub fn set_limit_bytes(&mut self, limit_bytes: usize) {
        self.limit_bytes = limit_bytes.max(4 * 1024 * 1024);
        self.evict_bitmaps();
    }

    pub fn clear(&mut self) {
        self.entries.clear();
        self.order.clear();
        self.total_bytes = 0;
        self.file_entries.clear();
        self.file_order.clear();
        self.file_total_bytes = 0;
    }

    pub fn get(&mut self, key: &RasterKey) -> Option<Arc<RenderedBitmap>> {
        let hit = self.entries.get(key).cloned()?;
        if let Some(pos) = self.order.iter().position(|k| k == key) {
            self.order.remove(pos);
        }
        self.order.push_back(key.clone());
        Some(hit)
    }

    pub fn insert(&mut self, key: RasterKey, bitmap: RenderedBitmap) -> Arc<RenderedBitmap> {
        let arc = Arc::new(bitmap);
        let size = arc.rgba.len();
        if size > self.limit_bytes {
            return arc;
        }
        if let Some(old) = self.entries.remove(&key) {
            self.total_bytes = self.total_bytes.saturating_sub(old.rgba.len());
            if let Some(pos) = self.order.iter().position(|k| k == &key) {
                self.order.remove(pos);
            }
        }
        self.total_bytes = self.total_bytes.saturating_add(size);
        self.entries.insert(key.clone(), Arc::clone(&arc));
        self.order.push_back(key);
        self.evict_bitmaps();
        arc
    }

    pub fn load_font_bytes(&mut self, path: &str) -> Option<Arc<Vec<u8>>> {
        if let Some(hit) = self.file_entries.get(path).cloned() {
            if let Some(pos) = self.file_order.iter().position(|p| p == path) {
                self.file_order.remove(pos);
            }
            self.file_order.push_back(path.to_string());
            return Some(hit);
        }
        let data = fs::read(path).ok()?;
        let len = data.len();
        let arc = Arc::new(data);
        // Do not pin huge >16 MiB CJK fonts inside the file buffer cache; keep them ephemeral.
        if len <= MAX_FONT_FILE_CACHE_BYTES / 2 {
            self.file_total_bytes = self.file_total_bytes.saturating_add(len);
            self.file_entries.insert(path.to_string(), Arc::clone(&arc));
            self.file_order.push_back(path.to_string());
            while self.file_total_bytes > MAX_FONT_FILE_CACHE_BYTES {
                let Some(oldest) = self.file_order.pop_front() else {
                    break;
                };
                if let Some(removed) = self.file_entries.remove(&oldest) {
                    self.file_total_bytes = self.file_total_bytes.saturating_sub(removed.len());
                }
            }
        }
        Some(arc)
    }

    fn evict_bitmaps(&mut self) {
        while self.total_bytes > self.limit_bytes {
            let Some(oldest) = self.order.pop_front() else {
                break;
            };
            if let Some(removed) = self.entries.remove(&oldest) {
                self.total_bytes = self.total_bytes.saturating_sub(removed.rgba.len());
            }
        }
    }
}

/// Parse `"wght:700,wdth:110.5"` into `(tag, value)` variation settings.
pub fn parse_variations(spec: &str) -> Vec<(swash::Tag, f32)> {
    let mut out = Vec::new();
    for part in spec.split(',') {
        let part = part.trim();
        if part.is_empty() {
            continue;
        }
        let Some((tag_s, val_s)) = part.split_once(':') else {
            continue;
        };
        let tag_bytes = tag_s.trim().as_bytes();
        if tag_bytes.len() != 4 {
            continue;
        }
        let Ok(val) = val_s.trim().parse::<f32>() else {
            continue;
        };
        if !val.is_finite() {
            continue;
        }
        let tag = swash::tag_from_bytes(&[tag_bytes[0], tag_bytes[1], tag_bytes[2], tag_bytes[3]]);
        out.push((tag, val));
    }
    out
}

/// Render a single-line preview of `text` using `font_bytes` (supporting `.ttf`/`.otf`/`.ttc`
/// and variable axes) at exact physical resolution (`size_px * dpr`).
///
/// Output pixels are **Premultiplied RGBA8888** (`QImage::Format_RGBA8888_Premultiplied`).
pub fn rasterize_text(
    font_bytes: &[u8],
    face_index: u32,
    text: &str,
    size_px: f32,
    dpr: f32,
    max_width_px: u32,
    color_rgba: u32,
    variation_spec: &str,
) -> Option<RenderedBitmap> {
    if text.is_empty() {
        return None;
    }
    let font = FontRef::from_index(font_bytes, face_index as usize)?;
    let dpr = dpr.clamp(1.0, 4.0);
    let phys_size = (size_px.clamp(8.0, 144.0) * dpr).round();
    let max_phys_w = ((max_width_px.clamp(64, 4096) as f32) * dpr).round() as u32;

    let variations = parse_variations(variation_spec);
    let settings: Vec<Setting<f32>> = variations
        .iter()
        .map(|(tag, value)| Setting {
            tag: *tag,
            value: *value,
        })
        .collect();

    let metrics = font.metrics(&[]).scale(phys_size);
    let ascent = if metrics.ascent > 0.0 {
        metrics.ascent
    } else {
        phys_size * 0.82
    };
    let descent = if metrics.descent > 0.0 {
        metrics.descent
    } else {
        phys_size * 0.22
    };

    let pad_x = (4.0 * dpr).ceil() as i32;
    let pad_y = (4.0 * dpr).ceil() as i32;
    let baseline_y = pad_y + ascent.ceil() as i32;
    let height = ((ascent + descent).ceil() as i32 + pad_y * 2).clamp(16, 1024) as u32;

    struct PositionedGlyph {
        id: u16,
        x: f32,
        y: f32,
    }
    let mut glyphs: Vec<PositionedGlyph> = Vec::new();
    let mut pen_x = pad_x as f32;

    SHAPE_CTX.with(|cell| {
        let mut shape_ctx = cell.borrow_mut();
        let mut shaper = shape_ctx
            .builder(font)
            .size(phys_size)
            .variations(settings.iter().copied())
            .build();
        shaper.add_str(text);
        shaper.shape_with(|cluster| {
            for g in cluster.glyphs {
                if pen_x > max_phys_w as f32 {
                    break;
                }
                glyphs.push(PositionedGlyph {
                    id: g.id,
                    x: pen_x + g.x,
                    y: baseline_y as f32 - g.y,
                });
                pen_x += g.advance;
            }
        });
    });

    if glyphs.is_empty() {
        return None;
    }

    let width = ((pen_x.ceil() as u32) + pad_x as u32).clamp(1, max_phys_w);
    let mut rgba = vec![0u8; (width as usize) * (height as usize) * 4];

    let src_r = ((color_rgba >> 24) & 0xFF) as u32;
    let src_g = ((color_rgba >> 16) & 0xFF) as u32;
    let src_b = ((color_rgba >> 8) & 0xFF) as u32;
    let src_a = (color_rgba & 0xFF) as u32;

    let sources = &[
        Source::ColorOutline(0),
        Source::ColorBitmap(StrikeWith::BestFit),
        Source::Outline,
    ];

    SCALE_CTX.with(|cell| {
        let mut scale_ctx = cell.borrow_mut();
        let mut scaler = scale_ctx
            .builder(font)
            .size(phys_size)
            .hint(phys_size <= 36.0)
            .variations(settings.iter().copied())
            .build();

        for pg in &glyphs {
            let Some(image) = Render::new(sources)
                .format(Format::Alpha)
                .render(&mut scaler, pg.id)
            else {
                continue;
            };
            let gw = image.placement.width as i32;
            let gh = image.placement.height as i32;
            if gw <= 0 || gh <= 0 {
                continue;
            }
            let gx0 = pg.x.round() as i32 + image.placement.left;
            let gy0 = pg.y.round() as i32 - image.placement.top;

            match image.content {
                swash::scale::image::Content::Mask => {
                    for row in 0..gh {
                        let dy = gy0 + row;
                        if dy < 0 || dy >= height as i32 {
                            continue;
                        }
                        let src_row = (row * gw) as usize;
                        let dst_row = (dy as usize) * (width as usize) * 4;
                        for col in 0..gw {
                            let dx = gx0 + col;
                            if dx < 0 || dx >= width as i32 {
                                continue;
                            }
                            let cov = image.data[src_row + col as usize] as u32;
                            if cov == 0 {
                                continue;
                            }
                            let a = (cov * src_a + 127) / 255;
                            let pr = (src_r * a + 127) / 255;
                            let pg_c = (src_g * a + 127) / 255;
                            let pb = (src_b * a + 127) / 255;

                            let idx = dst_row + (dx as usize) * 4;
                            let inv_a = 255 - a;
                            rgba[idx] =
                                (pr + ((rgba[idx] as u32) * inv_a + 127) / 255).min(255) as u8;
                            rgba[idx + 1] =
                                (pg_c + ((rgba[idx + 1] as u32) * inv_a + 127) / 255).min(255)
                                    as u8;
                            rgba[idx + 2] =
                                (pb + ((rgba[idx + 2] as u32) * inv_a + 127) / 255).min(255) as u8;
                            rgba[idx + 3] =
                                (a + ((rgba[idx + 3] as u32) * inv_a + 127) / 255).min(255) as u8;
                        }
                    }
                }
                swash::scale::image::Content::Color => {
                    for row in 0..gh {
                        let dy = gy0 + row;
                        if dy < 0 || dy >= height as i32 {
                            continue;
                        }
                        let src_row = (row * gw) as usize * 4;
                        let dst_row = (dy as usize) * (width as usize) * 4;
                        for col in 0..gw {
                            let dx = gx0 + col;
                            if dx < 0 || dx >= width as i32 {
                                continue;
                            }
                            let si = src_row + (col as usize) * 4;
                            let a = image.data[si + 3] as u32;
                            if a == 0 {
                                continue;
                            }
                            let pr = ((image.data[si] as u32) * a + 127) / 255;
                            let pg_c = ((image.data[si + 1] as u32) * a + 127) / 255;
                            let pb = ((image.data[si + 2] as u32) * a + 127) / 255;
                            let idx = dst_row + (dx as usize) * 4;
                            let inv_a = 255 - a;
                            rgba[idx] =
                                (pr + ((rgba[idx] as u32) * inv_a + 127) / 255).min(255) as u8;
                            rgba[idx + 1] =
                                (pg_c + ((rgba[idx + 1] as u32) * inv_a + 127) / 255).min(255)
                                    as u8;
                            rgba[idx + 2] =
                                (pb + ((rgba[idx + 2] as u32) * inv_a + 127) / 255).min(255) as u8;
                            rgba[idx + 3] =
                                (a + ((rgba[idx + 3] as u32) * inv_a + 127) / 255).min(255) as u8;
                        }
                    }
                }
                _ => {}
            }
        }
    });

    Some(RenderedBitmap {
        width,
        height,
        rgba,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_variable_font_axes() {
        let parsed = parse_variations("wght:700, wdth:112.5, bad, opsz:24");
        assert_eq!(parsed.len(), 3);
        assert_eq!(parsed[0].1, 700.0);
        assert_eq!(parsed[1].1, 112.5);
        assert_eq!(parsed[2].1, 24.0);
    }

    #[test]
    fn preview_cache_respects_strict_byte_cap() {
        let mut cache = PreviewCache::new(4 * 1024 * 1024);
        for i in 0..8u32 {
            let key = RasterKey {
                face_id: format!("face-{i}"),
                text: "Hello".into(),
                size_tenth_px: 320,
                dpr_hundredths: 200,
                max_width_px: 800,
                color_rgba: 0xFFFFFFFF,
                variation_spec: String::new(),
            };
            cache.insert(
                key,
                RenderedBitmap {
                    width: 512,
                    height: 512,
                    rgba: vec![0u8; 512 * 512 * 4], // 1 MiB each
                },
            );
        }
        assert!(
            cache.bytes() <= 4 * 1024 * 1024,
            "cache bytes {} exceeded 4 MiB cap",
            cache.bytes()
        );
        cache.clear();
        assert_eq!(cache.bytes(), 0);
    }

    #[test]
    fn rasterizes_real_system_font_at_1x_and_2x_4k_dpr() {
        let candidates = [
            r"C:\Windows\Fonts\segoeui.ttf",
            r"C:\Windows\Fonts\arial.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ];
        let Some(path) = candidates.iter().find(|p| std::path::Path::new(p).is_file()) else {
            return;
        };
        let bytes = fs::read(path).expect("read system font");
        let img1x = rasterize_text(&bytes, 0, "FontManager 4K", 32.0, 1.0, 600, 0xE8E8E8FF, "")
            .expect("1x render");
        let img2x = rasterize_text(&bytes, 0, "FontManager 4K", 32.0, 2.0, 600, 0xE8E8E8FF, "")
            .expect("2x render");

        assert!(img2x.width > img1x.width * 18 / 10);
        assert!(img2x.height > img1x.height * 18 / 10);
        assert!(img2x.rgba.iter().any(|&b| b > 0), "expected visible ink pixels");
    }
}
