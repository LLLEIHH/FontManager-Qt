#![cfg_attr(
    not(any(target_os = "windows", target_os = "macos")),
    allow(dead_code, unused_imports)
)]

use std::process::Command;

pub const NOT_RUNNING: &str = "not-running";

#[derive(Clone, Copy)]
pub enum Target {
    Photoshop,
    Illustrator,
    /// CorelDRAW Graphics Suite：没有 JavaScript 接口，只能直接操纵 COM 对象模型
    CorelDraw,
}

impl Target {
    pub fn parse(s: &str) -> Result<Self, String> {
        match s {
            "photoshop" => Ok(Target::Photoshop),
            "illustrator" => Ok(Target::Illustrator),
            "coreldraw" => Ok(Target::CorelDraw),
            other => Err(format!("unknown application: {other}")),
        }
    }

    fn is_corel(self) -> bool {
        matches!(self, Target::CorelDraw)
    }
}

pub fn available() -> bool {
    cfg!(any(target_os = "windows", target_os = "macos"))
}

pub(crate) fn js_string(s: &str) -> String {
    serde_json::to_string(s)
        .unwrap_or_else(|_| "\"\"".to_string())
        .replace('\u{2028}', "\\u2028")
        .replace('\u{2029}', "\\u2029")
}

/**
 * 目标软件里可能登记的名字。
 *
 * 字体文件里写的 PostScript 名，和 PS / AI / CorelDRAW 实际列出来的名字
 * 经常只差一个分隔符：文件里叫 `D3 Euronism`，软件里叫 `D3-Euronism`；
 * 反之 `Graverplate Regular` / `Graverplate-Regular` 也有。
 * 全库比对过一遍：352 个「激活了但名字对不上」的字面里，有 85 个是这种写法差异，
 * 多试几个变体就能救回来。剩下的多半是目标软件根本没加载（需要重启软件）。
 */
pub(crate) fn push_candidate(out: &mut Vec<String>, v: &str) {
    let v = v.trim();
    if v.is_empty() {
        return;
    }
    if !out.iter().any(|x: &String| x.eq_ignore_ascii_case(v)) {
        out.push(v.to_string());
    }
}

fn push_ps_variants(out: &mut Vec<String>, ps: &str) {
    let ps = ps.trim();
    if ps.is_empty() {
        return;
    }
    push_candidate(out, ps);
    push_candidate(out, &ps.replace(' ', "-"));
    push_candidate(out, &ps.replace('-', " "));
    push_candidate(out, &ps.replace([' ', '-'], ""));
}

pub(crate) fn font_candidates(postscript: &str, family: &str, label: &str, aliases: &[String]) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    push_ps_variants(&mut out, postscript);
    push_candidate(&mut out, family);
    push_candidate(&mut out, &family.replace(' ', "-"));
    push_candidate(&mut out, label);
    // 本地化族名（「思源宋体 CN」这类）：CorelDRAW 的中文字体就是按中文名登记的，
    // PS / AI 在中文系统上也常按本地化名匹配。放在最后，只在前面的名字都不认时才用，
    // 免得把西文字体误配到同名的中文变体上。
    for alias in aliases {
        push_candidate(&mut out, alias);
    }
    out
}

/// VF 预设实例专用候选：只放带具体字重/实例信息的名字，**绝不放裸族名或 Regular 默认 PostScript 名**，
/// 否则 PS / AI 会先命中默认 Regular 而悄悄降级字重。
pub(crate) fn instance_font_candidates(
    postscript: &str,
    extra_postscripts: &[String],
    family: &str,
    label: &str,
    aliases: &[String],
    style_aliases: &[String],
) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    push_ps_variants(&mut out, postscript);
    for ep in extra_postscripts {
        push_ps_variants(&mut out, ep);
    }
    push_candidate(&mut out, label);
    let mut fam_list: Vec<&str> = Vec::new();
    if !family.trim().is_empty() {
        fam_list.push(family.trim());
    }
    for a in aliases {
        let a = a.trim();
        if !a.is_empty() && !fam_list.iter().any(|x| x.eq_ignore_ascii_case(a)) {
            fam_list.push(a);
        }
    }
    for fam in fam_list {
        for st in style_aliases {
            let st = st.trim();
            if st.is_empty() {
                continue;
            }
            push_candidate(&mut out, &format!("{fam} {st}"));
            push_candidate(&mut out, &format!("{fam}-{st}"));
            let compact = st.replace(' ', "");
            if compact != st {
                push_candidate(&mut out, &format!("{fam}-{compact}"));
            }
        }
    }
    out
}

pub(crate) fn family_candidates(family: &str, aliases: &[String]) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    push_candidate(&mut out, family);
    for a in aliases {
        push_candidate(&mut out, a);
    }
    out
}

pub(crate) fn js_array(items: &[String]) -> String {
    let body: Vec<String> = items
        .iter()
        .map(|s| {
            js_string(s)
                .replace('\u{2028}', "\\u2028")
                .replace('\u{2029}', "\\u2029")
        })
        .collect();
    format!("[{}]", body.join(", "))
}

#[allow(dead_code)]
fn photoshop_script(postscript: &str, label: &str, family_name: &str, aliases: &[String]) -> String {
    photoshop_script_with_style(postscript, label, family_name, aliases, &[], &[])
}

fn photoshop_script_with_style(
    postscript: &str,
    label: &str,
    family_name: &str,
    aliases: &[String],
    style_aliases: &[String],
    extra_postscripts: &[String],
) -> String {
    let cands_vec = if style_aliases.is_empty() {
        font_candidates(postscript, family_name, label, aliases)
    } else {
        instance_font_candidates(postscript, extra_postscripts, family_name, label, aliases, style_aliases)
    };
    let fam_cands_vec = family_candidates(family_name, aliases);
    let mut style_cands_vec: Vec<String> = Vec::new();
    for s in style_aliases {
        push_candidate(&mut style_cands_vec, s);
    }
    format!(
        r#"(function () {{
  var family = {family};
  // 新建文字图层时写进图层名与内容的显示名。
  // ⚠️ 必须在这里显式声明：脚本里原来直接写 `layer.name = label`，而 Rust 侧形参叫
  // `_label`、`format!` 也没插值 —— 走到「没选中文字 → 新建文字图层」那条分支就抛
  // ReferenceError: label is not defined，被外层 try/catch 吞掉后返回 font-not-found，
  // 前端于是弹「PS 不认识这个字体」（用户 2026-11 报的「在 PS 里用不了」）。
  var label = {label};
  var cands = {cands};
  var famCands = {fam_cands};
  var styleCands = {style_cands};
  var strictStyle = styleCands.length > 0;
  /**
   * 字体名归一化比较。
   *
   * Photoshop 会把字体名归一化后再回读：写 `Arial MT` 读回 `ArialMT`、
   * 写 `D3-Euronism` 读回 `D3 Euronism`，大小写也可能变。原来用 `===` 精确比较，
   * 套用成功也会被判成失败 → 又是 font-not-found → 前端弹「PS 不认识这个字体」。
   * 规则与 CorelDRAW 那条链路一致（`comhost.ps1` 的 Norm-FontName，1.9.16 踩过同一个坑）：
   * 去掉空白 / 连字符 / 下划线后转小写。
   */
  function norm(s) {{
    if (!s) {{ return ""; }}
    return String(s).replace(/[\s\-_]/g, "").toLowerCase();
  }}
  function normStripVar(s) {{
    if (!s) {{ return ""; }}
    return norm(String(s).replace(/\s*(variable|vf)\b/gi, ""));
  }}
  function sameName(a, b) {{
    if (!a || !b) {{ return false; }}
    return norm(a) === norm(b);
  }}
  function psOf(tf) {{
    if (!tf) {{ return ""; }}
    try {{ if (tf.postScriptName) {{ return tf.postScriptName; }} }} catch (e) {{}}
    try {{ if (tf.postscriptName) {{ return tf.postscriptName; }} }} catch (e) {{}}
    try {{ if (tf.name) {{ return tf.name; }} }} catch (e) {{}}
    return "";
  }}
  var styleSet = {{}};
  for (var si = 0; si < styleCands.length; si++) {{
    var nst = norm(styleCands[si]);
    if (nst) {{ styleSet[nst] = true; }}
  }}
  var font = strictStyle ? null : (cands.length > 0 ? cands[0] : family);
  var matchedFont = null;
  // 1) 软件登记的名字可能和字体文件里不一样（空格 / 连字符最常见），挨个试 getByName；
  //    VF 预设字重模式下必须校验 ff.style 匹配目标字重，防止命中默认 Regular。
  for (var ci = 0; ci < cands.length; ci++) {{
    try {{
      var ff = app.fonts.getByName(cands[ci]);
      if (ff) {{
        var ffPs = psOf(ff) || cands[ci];
        if (!strictStyle) {{
          font = ffPs;
          matchedFont = ff;
          break;
        }}
        var ffStyle = "";
        try {{ ffStyle = ff.style || ""; }} catch (es) {{}}
        if ((ffStyle && styleSet[norm(ffStyle)]) || (!ffStyle && sameName(ffPs, cands[ci]))) {{
          font = ffPs;
          matchedFont = ff;
          break;
        }}
      }}
    }} catch (e0) {{}}
  }}
  // 2) VF 预设字重在 Photoshop 里常由 CoolType 动态合成 PostScript 名（如 Bahnschrift_500wght_100wdth），
  //    直接按 (family, style) 遍历 app.fonts 即可拿到 PS 内部登记的精确 postScriptName。
  if (strictStyle && !font) {{
    var famSet = {{}}, famStripSet = {{}}, fullSet = {{}};
    for (var fi = 0; fi < famCands.length; fi++) {{
      var nf = norm(famCands[fi]);
      if (nf) {{ famSet[nf] = true; }}
      var nfs = normStripVar(famCands[fi]);
      if (nfs) {{ famStripSet[nfs] = true; }}
      for (var sk = 0; sk < styleCands.length; sk++) {{
        var combo = norm(famCands[fi] + styleCands[sk]);
        if (combo) {{ fullSet[combo] = true; }}
      }}
    }}
    var fallbackMatch = null;
    var fallbackObj = null;
    for (var ai = 0; ai < app.fonts.length; ai++) {{
      var tf = app.fonts[ai];
      var tfFam = "", tfStyle = "", tfName = "", tfPs = "";
      try {{
        tfFam = tf.family || "";
        tfStyle = tf.style || "";
        tfName = tf.name || "";
        tfPs = psOf(tf);
      }} catch (e1) {{ continue; }}
      if (!tfPs) {{ continue; }}
      if (famSet[norm(tfFam)] && styleSet[norm(tfStyle)]) {{
        font = tfPs;
        matchedFont = tf;
        break;
      }}
      if (!fallbackMatch && ((famStripSet[normStripVar(tfFam)] && styleSet[norm(tfStyle)]) || fullSet[norm(tfName)] || fullSet[norm(tfPs)])) {{
        fallbackMatch = tfPs;
        fallbackObj = tf;
      }}
    }}
    if (!font && fallbackMatch) {{ font = fallbackMatch; matchedFont = fallbackObj; }}
  }}
  if (strictStyle && !font) {{ return "font-not-found"; }}
  if (app.documents.length === 0) {{ return "no-document"; }}
  var doc = app.activeDocument;

  function applyFontToLayer(layer) {{
    var prevActive = null;
    var switched = false;
    try {{
      prevActive = doc.activeLayer;
      if (prevActive !== layer) {{ doc.activeLayer = layer; switched = true; }}
    }} catch (eSw) {{}}
    var ok = false;
    // 优先走 ActionManager setd TxtS：绕过 Photoshop ExtendScript DOM
    // `layer.textItem.font = ...` 在同款可变字体内切换预设字重（如 Regular -> Medium）
    // 被静默忽略的已知缺陷；PS 会据此自动同步 fontDesignAxes 与全部轴坐标。
    if (matchedFont) {{
      try {{
        var r = new ActionReference();
        r.putProperty(charIDToTypeID("Prpr"), charIDToTypeID("TxtS"));
        r.putEnumerated(charIDToTypeID("TxLr"), charIDToTypeID("Ordn"), charIDToTypeID("Trgt"));
        var d = new ActionDescriptor();
        d.putReference(charIDToTypeID("null"), r);
        var sd = new ActionDescriptor();
        sd.putString(stringIDToTypeID("fontPostScriptName"), font);
        var mfFam = "", mfStyle = "";
        try {{ mfFam = matchedFont.family || ""; }} catch (ef) {{}}
        try {{ mfStyle = matchedFont.style || ""; }} catch (es2) {{}}
        if (mfFam) {{ sd.putString(stringIDToTypeID("fontName"), mfFam); }}
        if (mfStyle) {{ sd.putString(stringIDToTypeID("fontStyleName"), mfStyle); }}
        d.putObject(charIDToTypeID("T   "), charIDToTypeID("TxtS"), sd);
        executeAction(charIDToTypeID("setd"), d, DialogModes.NO);
        ok = true;
      }} catch (eAm) {{}}
    }}
    if (!ok) {{
      try {{ layer.textItem.font = font; ok = true; }} catch (e) {{
        if (!strictStyle) {{
          try {{ layer.textItem.font = family; ok = true; }} catch (e2) {{}}
        }}
      }}
    }}
    if (switched && prevActive) {{ try {{ doc.activeLayer = prevActive; }} catch (eRs) {{}} }}
    return ok;
  }}

  function hasBackground() {{ try {{ doc.backgroundLayer; return true; }} catch (e) {{ return false; }} }}

  function selectedIndices() {{
    var out = [];
    var ref = new ActionReference();
    ref.putEnumerated(charIDToTypeID("Dcmn"), charIDToTypeID("Ordn"), charIDToTypeID("Trgt"));
    var desc = executeActionGet(ref);
    var key = stringIDToTypeID("targetLayers");
    if (desc.hasKey(key)) {{
      var list = desc.getList(key);
      var offset = hasBackground() ? 0 : 1;
      for (var i = 0; i < list.count; i++) {{ out.push(list.getReference(i).getIndex() + offset); }}
    }}
    return out;
  }}

  function selectByIndex(idx, add) {{
    var ref = new ActionReference();
    ref.putIndex(charIDToTypeID("Lyr "), idx);
    var desc = new ActionDescriptor();
    desc.putReference(charIDToTypeID("null"), ref);
    if (add) {{
      desc.putEnumerated(stringIDToTypeID("selectionModifier"), stringIDToTypeID("selectionModifierType"), stringIDToTypeID("addToSelection"));
    }}
    desc.putBoolean(charIDToTypeID("MkVs"), false);
    executeAction(charIDToTypeID("slct"), desc, DialogModes.NO);
  }}

  var unknown = false;
  var sawText = false;
  /**
   * 用户**主动**选中的非文字图层（照片、形状……）。
   *
   * 为什么要单独记：Photoshop 新建文档后会自动选中背景层，`targetLayers` 因此永远非空。
   * 原来直接用「有没有选中」判断「用户是不是选了一个非文字图层」，于是
   * 「什么都没选 → 新建一行写着字体名的文字」那条分支在 PS 里**永远走不到**：
   * 用户打开 PS 点「在 Photoshop 中应用」只会得到 no-text-selected，画布上什么都没有
   * （2026-11 客户报「PS 无法应用字体」，AI / CDR 因为能直接新建所以正常）。
   * 背景层是 PS 自己选的，不算用户的选择；只有背景层之外的非文字图层才算。
   */
  var sawOtherLayer = false;

  /**
   * 在一个图层上换字体。用户点的是「换掉选中文字的字体」，所以：
   * - 组（LayerSet）要递归进去，把里面所有文字图层都换掉——用户在图层面板里
   *   点中的往往是整个组，之前只看 activeLayer 的 kind，组一律不算文字，
   *   结果就是明明选中了文字却跑去新建图层；
   * - 静态字体在 PostScript 名认不出时再试一次字族名；VF 预设字重严禁回退裸族名（否则会降级为 Regular）；
   * - 赋值抛异常或读回不一致都算「这个字体 PS 不认识」。
   */
  function applyTo(layer) {{
    if (layer.typename === "LayerSet") {{
      var n = 0, i;
      for (i = 0; i < layer.artLayers.length; i++) {{ var a = applyTo(layer.artLayers[i]); if (a > 0) n += a; }}
      for (i = 0; i < layer.layerSets.length; i++) {{ var b = applyTo(layer.layerSets[i]); if (b > 0) n += b; }}
      return n;
    }}
    // 背景层是 PS 自动选中的，不算「用户主动选中的非文字图层」（见 sawOtherLayer）
    if (layer.kind !== LayerKind.TEXT) {{
      try {{ if (layer.isBackgroundLayer !== true) {{ sawOtherLayer = true; }} }} catch (e) {{ sawOtherLayer = true; }}
      return 0;
    }}
    sawText = true;
    if (!applyFontToLayer(layer)) {{ unknown = true; return 0; }}
    var cur = layer.textItem.font;
    // 归一化比较：PS 会改写字体名的空格 / 连字符 / 大小写（见 sameName）
    if (sameName(cur, font) || (!strictStyle && sameName(cur, family))) {{ return 1; }}
    unknown = true;
    return 0;
  }}

  var applied = 0, r;
  var indices = [];
  try {{ indices = selectedIndices(); }} catch (e) {{ indices = []; }}
  var hadSelection = indices.length > 0;
  if (indices.length > 1) {{
    for (var i = 0; i < indices.length; i++) {{
      try {{ selectByIndex(indices[i], false); r = applyTo(doc.activeLayer); if (r > 0) applied += r; }} catch (e) {{}}
    }}
    try {{ selectByIndex(indices[0], false); for (var j = 1; j < indices.length; j++) selectByIndex(indices[j], true); }} catch (e) {{}}
  }} else {{
    try {{ r = applyTo(doc.activeLayer); if (r > 0) applied += r; }} catch (e) {{}}
  }}
  if (applied > 0) {{ return "applied:" + applied; }}
  if (unknown) {{ return "font-not-found"; }}
  // 用户主动选中的是照片 / 形状这类非文字图层：不要悄悄新建，明确告诉用户先去选中文字。
  // 只选中背景层时**继续往下走**去新建文字 —— 那是 PS 新建文档的默认状态，不是用户的选择。
  if (hadSelection && sawOtherLayer) {{ return "no-text-selected"; }}
  if (doc.mode === DocumentMode.BITMAP || doc.mode === DocumentMode.INDEXEDCOLOR) {{ return "apply-failed"; }}

  var prevUnits = app.preferences.rulerUnits;
  app.preferences.rulerUnits = Units.PIXELS;
  var layer = null;
  try {{
    layer = doc.artLayers.add();
    layer.kind = LayerKind.TEXT;
    layer.name = label;
    layer.textItem.contents = label;
    layer.textItem.size = 48;
    layer.textItem.position = [doc.width.value / 8, doc.height.value / 2];
    if (!applyFontToLayer(layer)) {{ layer.remove(); return "font-not-found"; }}
    if (!sameName(layer.textItem.font, font) && (strictStyle || !sameName(layer.textItem.font, family))) {{ layer.remove(); return "font-not-found"; }}
  }} catch (e) {{
    if (layer) {{ try {{ layer.remove(); }} catch (e2) {{}} }}
    return "font-not-found";
  }} finally {{
    app.preferences.rulerUnits = prevUnits;
  }}
  return "created";
}})();"#,
        family = js_string(family_name),
        label = js_string(label),
        cands = js_array(&cands_vec),
        fam_cands = js_array(&fam_cands_vec),
        style_cands = js_array(&style_cands_vec),
    )
}

#[allow(dead_code)]
fn illustrator_script(postscript: &str, label: &str, family_name: &str, aliases: &[String]) -> String {
    illustrator_script_with_style(postscript, label, family_name, aliases, &[], &[])
}

fn illustrator_script_with_style(
    postscript: &str,
    label: &str,
    family_name: &str,
    aliases: &[String],
    style_aliases: &[String],
    extra_postscripts: &[String],
) -> String {
    let cands_vec = if style_aliases.is_empty() {
        font_candidates(postscript, family_name, label, aliases)
    } else {
        instance_font_candidates(postscript, extra_postscripts, family_name, label, aliases, style_aliases)
    };
    let fam_cands_vec = family_candidates(family_name, aliases);
    let mut style_cands_vec: Vec<String> = Vec::new();
    for s in style_aliases {
        push_candidate(&mut style_cands_vec, s);
    }
    format!(
        r#"(function () {{
  var family = {family};
  // 与 photoshop_script 同一个坑：脚本里 `frame.contents = label` 用到 label，
  // 但形参原来叫 `_label` 且没插值 —— 走到「没选中文字 → 新建文本」那条分支就抛
  // ReferenceError，被 catch 吞掉后一律返回 apply-failed（Illustrator 侧症状）。
  var label = {label};
  var cands = {cands};
  var famCands = {fam_cands};
  var styleCands = {style_cands};
  var strictStyle = styleCands.length > 0;
  function norm(s) {{
    if (!s) {{ return ""; }}
    return String(s).replace(/[\s\-_]/g, "").toLowerCase();
  }}
  function normStripVar(s) {{
    if (!s) {{ return ""; }}
    return norm(String(s).replace(/\s*(variable|vf)\b/gi, ""));
  }}
  var styleSet = {{}};
  for (var si = 0; si < styleCands.length; si++) {{
    var nst = norm(styleCands[si]);
    if (nst) {{ styleSet[nst] = true; }}
  }}
  var name = cands.length > 0 ? cands[0] : family;
  if (app.documents.length === 0) {{ return "no-document"; }}
  var doc = app.activeDocument;
  var font = null;
  // 名字变体逐个试：文件里叫 D3 Euronism、软件里叫 D3-Euronism 这种情况很常见
  for (var ci = 0; ci < cands.length; ci++) {{
    try {{
      var hit = app.textFonts.getByName(cands[ci]);
      if (hit) {{
        var hitStyle = "";
        try {{ hitStyle = hit.style || ""; }} catch (es) {{}}
        if (!strictStyle || !hitStyle || styleSet[norm(hitStyle)]) {{
          font = hit;
          name = cands[ci];
          break;
        }}
      }}
    }} catch (e0) {{}}
  }}
  if (strictStyle && !font) {{
    var famSet = {{}}, famStripSet = {{}}, fullSet = {{}};
    for (var fi = 0; fi < famCands.length; fi++) {{
      var nf = norm(famCands[fi]);
      if (nf) {{ famSet[nf] = true; }}
      var nfs = normStripVar(famCands[fi]);
      if (nfs) {{ famStripSet[nfs] = true; }}
      for (var sk = 0; sk < styleCands.length; sk++) {{
        var combo = norm(famCands[fi] + styleCands[sk]);
        if (combo) {{ fullSet[combo] = true; }}
      }}
    }}
    var fallbackHit = null;
    for (var ai = 0; ai < app.textFonts.length; ai++) {{
      var tf = app.textFonts[ai];
      var tfFam = "", tfStyle = "", tfName = "";
      try {{ tfFam = tf.family || ""; tfStyle = tf.style || ""; tfName = tf.name || ""; }} catch (e1) {{ continue; }}
      if (famSet[norm(tfFam)] && styleSet[norm(tfStyle)]) {{
        font = tf;
        break;
      }}
      if (!fallbackHit && ((famStripSet[normStripVar(tfFam)] && styleSet[norm(tfStyle)]) || fullSet[norm(tfName)])) {{
        fallbackHit = tf;
      }}
    }}
    if (!font && fallbackHit) {{ font = fallbackHit; }}
  }}
  if (!font) {{ return "font-not-found"; }}

  var applied = 0;

  /**
   * 与 Photoshop 一致的语义：换掉「选中的文字」的字体。
   * 编组（GroupItem）要递归进去——用选择工具点中的常是编组，
   * 之前只认 TextFrame/TextRange，编组一律不算文字，结果跑去新建。
   */
  function applyItem(item) {{
    try {{
      if (item.typename === "TextFrame") {{ item.textRange.characterAttributes.textFont = font; applied++; }}
      else if (item.typename === "TextRange") {{ item.characterAttributes.textFont = font; applied++; }}
      else if (item.typename === "GroupItem") {{
        for (var k = 0; k < item.pageItems.length; k++) {{ applyItem(item.pageItems[k]); }}
      }}
    }} catch (e) {{}}
  }}

  var sel = doc.selection;
  if (sel && sel.length) {{
    for (var i = 0; i < sel.length; i++) {{ applyItem(sel[i]); }}
  }}
  if (applied > 0) {{ return "applied:" + applied; }}
  // 有选中但没有文字（或只有路径 / 图片）：不要悄悄新建，明确告诉用户
  if (sel && sel.length) {{ return "no-text-selected"; }}

  var frame = null;
  try {{
    frame = doc.textFrames.add();
    frame.contents = label;
    frame.textRange.characterAttributes.textFont = font;
    frame.textRange.characterAttributes.size = 48;
    frame.position = [doc.width / 8, doc.height / 2];
  }} catch (e) {{
    if (frame) {{ try {{ frame.remove(); }} catch (e2) {{}} }}
    return "apply-failed";
  }}
  return "created";
}})();"#,
        family = js_string(family_name),
        label = js_string(label),
        cands = js_array(&cands_vec),
        fam_cands = js_array(&fam_cands_vec),
        style_cands = js_array(&style_cands_vec),
    )
}

#[allow(dead_code)]
fn script_for(
    target: Target,
    postscript: &str,
    label: &str,
    family_name: &str,
    aliases: &[String],
) -> String {
    script_for_with_style(target, postscript, label, family_name, aliases, &[], &[])
}

fn script_for_with_style(
    target: Target,
    postscript: &str,
    label: &str,
    family_name: &str,
    aliases: &[String],
    style_aliases: &[String],
    extra_postscripts: &[String],
) -> String {
    match target {
        Target::Photoshop => photoshop_script_with_style(
            postscript,
            label,
            family_name,
            aliases,
            style_aliases,
            extra_postscripts,
        ),
        Target::Illustrator => illustrator_script_with_style(
            postscript,
            label,
            family_name,
            aliases,
            style_aliases,
            extra_postscripts,
        ),
        // CorelDRAW 不走 JavaScript，脚本由 Windows 分支直接生成
        Target::CorelDraw => String::new(),
    }
}

/// Minimal RFC 4648 Base64 encoder for passing arbitrary UTF-8 safely into PowerShell 5.1.
#[cfg(target_os = "windows")]
fn ps_base64(bytes: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let b0 = chunk[0] as u32;
        let b1 = chunk.get(1).copied().unwrap_or(0) as u32;
        let b2 = chunk.get(2).copied().unwrap_or(0) as u32;
        let n = (b0 << 16) | (b1 << 8) | b2;
        out.push(TABLE[((n >> 18) & 0x3F) as usize] as char);
        out.push(TABLE[((n >> 12) & 0x3F) as usize] as char);
        out.push(if chunk.len() > 1 { TABLE[((n >> 6) & 0x3F) as usize] as char } else { '=' });
        out.push(if chunk.len() > 2 { TABLE[(n & 0x3F) as usize] as char } else { '=' });
    }
    out
}

/// PowerShell 单引号字符串字面量。
/// PowerShell 5.1 会把 Unicode 弯引号（U+2018..=U+201B）也识别为单引号定界符；
/// 若输入包含弯引号或换行/空字符，改用 Base64 解码表达式彻底隔绝注入。
#[cfg(target_os = "windows")]
fn ps_quote(s: &str) -> String {
    let needs_b64 = s.chars().any(|c| matches!(c, '\u{2018}'..='\u{201B}' | '\0' | '\r' | '\n'));
    if needs_b64 {
        format!(
            "([System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('{}')))",
            ps_base64(s.as_bytes())
        )
    } else {
        format!("'{}'", s.replace('\'', "''"))
    }
}

/**
 * 目标软件的进程名（`Get-Process -Name`）。
 *
 * 只为一件事存在：`Marshal.GetActiveObject` 失败时用来区分「真没运行」和
 * 「在跑但 ROT 里取不到」（权限 / 位数不一致 / 启动顺序），后者一律报
 * 「Photoshop 没运行」会把人指到完全错误的方向上。
 */
#[cfg(target_os = "windows")]
fn process_name(target: Target) -> &'static str {
    match target {
        Target::Photoshop => "Photoshop",
        Target::Illustrator => "Illustrator",
        // CorelDRAW 走 comhost，脚本里自己按 'CorelDRW' 判断进程，这里用不到
        Target::CorelDraw => "CorelDRW",
    }
}

/**
 * CorelDRAW：没有 DoJavaScript 之类的脚本入口，只能直接驱动 COM 对象模型。
 * 语义与 Photoshop / Illustrator 一致——
 * 没在运行就报 not-running（不替用户拉软件）；选中的文本换字体；
 * 没选中文本时新建一个美术字。
 *
 * 几个在 CorelDRAW Graphics Suite 2022（v24）上逐步实测出来的坑，别改回去：
 *
 * 1) CorelDRAW **不注册 Running Object Table**：进程明明在跑，
 *    `Marshal.GetActiveObject('CorelDRAW.Application')` 也一律返回
 *    MK_E_UNAVAILABLE (0x800401E3)。所以「是否在运行」只能看进程
 *    （`Get-Process CorelDRW`），连接走 `[Type]::GetTypeFromProgID` +
 *    `[Activator]::CreateInstance`（挂到现有实例上，复用同一批文档）。
 *    **绝对不要在没运行时替用户激活**：机器上常装着多个版本的 CorelDRAW，
 *    无版本号的主 ProgID 指向哪个版本不可控，会把旧版拉起来。
 * 2) 多版本共存的机器上，先读每个 ProgID 的 CLSID\LocalServer32，
 *    挑「exe 路径 = 正在运行的 CorelDRW.exe」的那个版本再连接。
 * 3) 没有 `Documents.Add()`，建文档用 **`$app.CreateDocument()`**。
 * 4) 换字体用 **`Shape.Text.Story.Font`**（直接赋值 + 读回来比对）。
 *    `IVGStructFontProperties` 结构体的 `.Name` 在 2022 上**写不进去**
 *    （连结构体自身的 `.Name` 都不变），所以不能走 FontProperties 路线。
 * 5) CorelDRAW 认不出的字体名会被**静默忽略**（不抛异常），唯一可靠的成功判据
 *    是赋值后读回来比对（`-eq` 在 PowerShell 里对字符串大小写不敏感）。
 * 6) `Layer.CreateArtisticText` 只有 **三参版本**可用；
 *    带字体名 / 字号的 4、5 参重载会 DISP_E_TYPEMISMATCH。字号随后用
 *    `Text.Story.Size` 设置，单位是「点」，与文档单位无关。
 */
#[cfg(target_os = "windows")]
const CORELDRAW_TEMPLATE: &str = r#"$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

# 与 PS / AI 同一条规则：没在运行就直接报未运行，不替用户拉软件。
$procsAll = @(Get-Process -Name 'CorelDRW' -ErrorAction SilentlyContinue)
if ($procsAll.Count -eq 0) { Write-Output 'not-running'; exit 0 }
$procs = @($procsAll | Where-Object { $_.Path })

# 主 ProgID + 各版本后缀，从高到低试（22 ~ 26 对应 CorelDRAW X8 之后的版本号）
$ids = @('CorelDRAW.Application','CorelDRAW.Application.26','CorelDRAW.Application.25','CorelDRAW.Application.24','CorelDRAW.Application.23','CorelDRAW.Application.22','CorelDRAW.Application.21','CorelDRAW.Application.20','CorelDRAW.Application.19','CorelDRAW.Application.18','CorelDRAW.Application.17')

# 读某个 ProgID 的 COM 服务器 exe 路径（LocalServer32 形如 "C:\...\CorelDRW.exe" /Automation）
function Get-ProgIDExe($id) {
  try {
    $t = [Type]::GetTypeFromProgID($id)
    if (-not $t) { return $null }
    $key = 'Registry::HKEY_CLASSES_ROOT\CLSID\' + $t.GUID.ToString('B') + '\LocalServer32'
    $v = (Get-ItemProperty -Path $key -ErrorAction SilentlyContinue).'(default)'
    if (-not $v) { return $null }
    if ($v -match '^"([^"]+)"') { return $Matches[1] }
    return ($v -split '\s+')[0]
  } catch { return $null }
}

$app = $null
# 优先：LocalServer32 的 exe 和正在运行的进程是同一个文件 → 挂到这个版本上
foreach ($id in $ids) {
  if ($app) { break }
  $exe = Get-ProgIDExe $id
  if (-not $exe -or $procs.Count -eq 0) { continue }
  foreach ($p in $procs) {
    if ($exe -ieq $p.Path) {
      try { $app = [Activator]::CreateInstance([Type]::GetTypeFromProgID($id)) } catch { $app = $null }
      break
    }
  }
}
# 兜底：进程路径拿不到（权限）或对不上注册表（便携版）就按 ProgID 顺序挂
if (-not $app) {
  foreach ($id in $ids) {
    if ($app) { break }
    try { $app = [Activator]::CreateInstance([Type]::GetTypeFromProgID($id)) } catch { $app = $null }
  }
}
if (-not $app) { Write-Output 'not-running'; exit 0 }

# 进程起来了不代表 automation 已挂上，轮询 Version 等它就绪（最多 30 秒）
$ready = $false
$until = [DateTime]::Now.AddSeconds(30)
while (-not $ready -and [DateTime]::Now -lt $until) {
  try { if ($app.Version) { $ready = $true } } catch { Start-Sleep -Milliseconds 200 }
}
if (-not $ready) { Write-Output 'launch-timeout'; exit 0 }
try { $app.Visible = $true } catch {}

$doc = $null
try { $doc = $app.ActiveDocument } catch { $doc = $null }
if (-not $doc) { try { $doc = $app.CreateDocument() } catch { $doc = $null } }
if (-not $doc) { Write-Output 'no-document'; exit 0 }

$names = @({FONTS})

# 名字归一化：CorelDRAW 会把传入的别名**翻译成它自己的登记名**再回读 ——
# 「微軟正黑體 Light」和「MicrosoftJhengHeiLight」赋值后回读都是
# 「Microsoft JhengHei Light」。所以判断成功与否不能直接比字符串，
# 要先去掉空格、转小写再比（1.9.17 修：老写法把成功的赋值误判成失败，
# 于是一路试到族名，字重被静默降级成 Regular）。
function Norm-FontName([string]$s) {
  if (-not $s) { return '' }
  return ($s -replace '\s', '').ToLowerInvariant()
}

# 返回 'no-text'（没有文字）/ 'ok' / 'fail'（有文字但候选名全都没被接受）
function Set-CorelFont($shape, $cands) {
  $story = $null
  try { $story = $shape.Text.Story } catch { $story = $null }
  if (-not $story) { return 'no-text' }
  foreach ($n in $cands) {
    try {
      $story.Font = $n
      # 赋值是**异步落盘**的：实测把中文内容换成拉丁内容后，字体要过一会儿才真的变。
      # 只等 10ms 会读到旧字体、把成功判成失败 —— 然后一路降级到族名（Regular）
      # 或者报 font-rejected。这里轮询最多 6×40ms，看到生效就立刻返回。
      for ($i = 0; $i -lt 6; $i++) {
        Start-Sleep -Milliseconds 40
        if ((Norm-FontName ([string]$story.Font)) -eq (Norm-FontName ([string]$n))) { return 'ok' }
      }
    } catch {}
  }
  return 'fail'
}

$shapes = @()
try {
  $sr = $app.ActiveSelectionRange
  if ($sr -and $sr.Shapes -and $sr.Shapes.Count -gt 0) { foreach ($s in $sr.Shapes) { $shapes += $s } }
} catch {}
if ($shapes.Count -eq 0) {
  try { $one = $app.ActiveShape; if ($one) { $shapes += $one } } catch {}
}

# 失败码细分：字体在 CorelDRAW 字体列表里、但赋值被静默吞掉 → 'font-rejected'
# （最常见的原因：给中文文字套用不含中文字形的西文字体，CorelDRAW 只认能覆盖该文字的字体）
function Get-FailCode() {
  try {
    # 用哈希表比对：装了上万字体的机器上，把 FontList 逐个塞进数组再遍历是 O(n²)，
    # 光是这段就能耗掉几秒。键同样走归一化 —— FontList 里是 CDR 的登记名
    # （英文名），我们传的可能是中文名或 PostScript 名。
    $want = @{}
    foreach ($n in $names) { $want[(Norm-FontName ([string]$n))] = $true }
    foreach ($f in $app.FontList) {
      if ($want.ContainsKey((Norm-FontName ([string]$f)))) { return 'font-rejected' }
    }
  } catch {}
  return 'font-not-found'
}

$applied = 0
$unknown = $false
foreach ($s in $shapes) {
  $r = Set-CorelFont $s $names
  if ($r -eq 'ok') { $applied = $applied + 1 }
  elseif ($r -eq 'fail') { $unknown = $true }
}
if ($applied -gt 0) { Write-Output ('applied:' + $applied); exit 0 }
if ($unknown) { Write-Output (Get-FailCode); exit 0 }

# 没选中任何文字：新建一段美术字把字体铺上去。
# 坐标是文档单位（默认英寸），原点在页面左下角，取「靠左 + 页面上方 40%」处。
$layer = $null
try { $layer = $doc.ActiveLayer } catch { $layer = $null }
if (-not $layer) { Write-Output 'apply-failed'; exit 0 }

$x = 1; $y = 5
try { $x = [double]$doc.ActivePage.SizeWidth * 0.1 } catch { $x = 1 }
try { $y = [double]$doc.ActivePage.SizeHeight * 0.6 } catch { $y = 5 }
if ($y -le 0) { $y = 5 }

foreach ($n in $names) {
  $made = $null
  try { $made = $layer.CreateArtisticText([double]$x, [double]$y, {LABEL}) } catch { $made = $null }
  if (-not $made) { continue }
  if ((Set-CorelFont $made $names) -eq 'ok') {
    try { $made.Text.Story.Size = 48 } catch {}
    try { $made.CreateSelection() } catch {}
    Write-Output 'created'; exit 0
  }
  # 套不上很可能是「字体和文字的语言不匹配」：CorelDRAW 会拒绝把繁体字体
  # （微軟正黑體 / 蘋方）套到简体中文文字上 —— 赋值不报错，但回读还是原字体。
  # 这时把内容换成拉丁示例再试一次：拉丁字符没有语言限制，字体能正常生效，
  # 用户至少能在画布上看到这个字体长什么样（字体名在提示里已经说过了）。
  try { $made.Text.Story.Text = 'Hello lIEOzo' } catch {}
  if ((Set-CorelFont $made $names) -eq 'ok') {
    try { $made.Text.Story.Size = 48 } catch {}
    try { $made.CreateSelection() } catch {}
    Write-Output 'created'; exit 0
  }
  # 字体没认出来就别留痕迹
  try { $made.Delete() } catch {}
}
Write-Output (Get-FailCode)
"#;

#[cfg(target_os = "windows")]
#[allow(dead_code)]
fn coreldraw_script(family_name: &str, postscript: &str, label: &str, aliases: &[String]) -> String {
    coreldraw_script_with_style(family_name, postscript, label, aliases, &[], &[])
}

#[cfg(target_os = "windows")]
fn coreldraw_script_with_style(
    family_name: &str,
    postscript: &str,
    label: &str,
    aliases: &[String],
    style_aliases: &[String],
    extra_postscripts: &[String],
) -> String {
    let fonts = corel_font_names_with_style(
        family_name,
        postscript,
        label,
        aliases,
        style_aliases,
        extra_postscripts,
    )
        .iter()
        .map(|n| ps_quote(n))
        .collect::<Vec<_>>()
        .join(",");
    let quoted_label = ps_quote(label);
    // Single-pass template substitution so `{LABEL}` inside substituted font names is never re-expanded.
    let mut out = String::with_capacity(CORELDRAW_TEMPLATE.len() + fonts.len() + quoted_label.len());
    let mut rest = CORELDRAW_TEMPLATE;
    while !rest.is_empty() {
        let next_f = rest.find("{FONTS}");
        let next_l = rest.find("{LABEL}");
        match (next_f, next_l) {
            (Some(fi), Some(li)) if fi <= li => {
                out.push_str(&rest[..fi]);
                out.push_str(&fonts);
                rest = &rest[fi + "{FONTS}".len()..];
            }
            (Some(fi), None) => {
                out.push_str(&rest[..fi]);
                out.push_str(&fonts);
                rest = &rest[fi + "{FONTS}".len()..];
            }
            (_, Some(li)) => {
                out.push_str(&rest[..li]);
                out.push_str(&quoted_label);
                rest = &rest[li + "{LABEL}".len()..];
            }
            (None, None) => {
                out.push_str(rest);
                break;
            }
        }
    }
    out
}

/// 候选字体名：**带字重的名字一律排在族名前面**（CorelDRAW 认哪个用哪个）。
///
/// 顺序是 1.9.16 修的：老顺序是 [label, postscript, 族名, 别名…]，而 CorelDRAW 对
/// 「微軟正黑體」这类字族的别名列表是 `['微軟正黑體', 'Microsoft JhengHei',
/// '微軟正黑體 Light', 'Microsoft JhengHei Light']` —— 族名排在 Light 专属名**前面**，
/// 于是 `Story.Font = "Microsoft JhengHei"` 先成功，字重被悄悄降级成 Regular，
/// 结果就是「双击 Light，画布上还是 Regular」。
/// 现在把族名与「等于族名的别名」挪到最后，只在没有精确字重名时才降级。
#[cfg(target_os = "windows")]
#[allow(dead_code)]
fn corel_font_names(family_name: &str, postscript: &str, label: &str, aliases: &[String]) -> Vec<String> {
    corel_font_names_with_style(family_name, postscript, label, aliases, &[], &[])
}

#[cfg(target_os = "windows")]
fn corel_font_names_with_style(
    family_name: &str,
    postscript: &str,
    label: &str,
    aliases: &[String],
    style_aliases: &[String],
    extra_postscripts: &[String],
) -> Vec<String> {
    fn push_unique(fonts: &mut Vec<String>, name: &str) {
        let n = name.trim();
        if !n.is_empty() && !fonts.iter().any(|x| x.eq_ignore_ascii_case(n)) {
            fonts.push(n.to_string());
        }
    }

    if !style_aliases.is_empty() {
        let mut fonts: Vec<String> = Vec::new();
        push_unique(&mut fonts, label);
        push_unique(&mut fonts, postscript);
        for ep in extra_postscripts {
            push_unique(&mut fonts, ep);
        }
        let mut combos: Vec<String> = Vec::new();
        let mut fams = family_candidates(family_name, aliases);
        fams.sort_by_key(|a| std::cmp::Reverse(a.chars().count()));
        for fam in &fams {
            for st in style_aliases {
                let st = st.trim();
                if !st.is_empty() {
                    combos.push(format!("{fam} {st}"));
                }
            }
        }
        for c in combos {
            push_unique(&mut fonts, &c);
        }
        return fonts;
    }

    let mut fonts: Vec<String> = Vec::new();
    // 1) 精确字重名：显示名（「微軟正黑體 Light」）与 PostScript 名（MicrosoftJhengHeiLight）
    push_unique(&mut fonts, label);
    push_unique(&mut fonts, postscript);
    // 2) 带字重的本地化名：**按长度从长到短**试。
    //    CorelDRAW 的别名列表里族名（`Microsoft JhengHei`）排在
    //    `Microsoft JhengHei Light` 前面，顺序照抄就会先用族名把字重降级成 Regular。
    //    同一字面的所有别名都指向同一款字，谁先谁后都正确 —— 唯一要保证的是
    //    「更长的那个（带字重的）先试」，所以按长度降序排。
    let mut specific: Vec<&str> = aliases
        .iter()
        .map(|a| a.trim())
        .filter(|a| !a.is_empty() && !a.eq_ignore_ascii_case(family_name))
        .collect();
    specific.sort_by_key(|a| std::cmp::Reverse(a.chars().count()));
    for a in specific {
        push_unique(&mut fonts, a);
    }
    // 3) 族名兜底：只有前面都没命中才用它，此时字重必然降级成 Regular
    push_unique(&mut fonts, family_name);
    for alias in aliases {
        if alias.trim().eq_ignore_ascii_case(family_name) {
            push_unique(&mut fonts, alias);
        }
    }
    fonts
}

fn finish(out: std::process::Output) -> Result<String, String> {
    let stdout = String::from_utf8_lossy(&out.stdout).trim().to_string();
    if !out.status.success() {
        let stderr = String::from_utf8_lossy(&out.stderr).trim().to_string();
        return Err(if stderr.is_empty() { stdout } else { stderr });
    }

    Ok(stdout.lines().last().unwrap_or("").trim().to_string())
}

#[cfg(target_os = "windows")]
pub fn apply(
    target: Target,
    postscript: &str,
    label: &str,
    family_name: &str,
    aliases: &[String],
) -> Result<String, String> {
    apply_with_style(target, postscript, label, family_name, aliases, &[], &[])
}

#[cfg(target_os = "windows")]
pub fn apply_with_style(
    target: Target,
    postscript: &str,
    label: &str,
    family_name: &str,
    aliases: &[String],
    style_aliases: &[String],
    extra_postscripts: &[String],
) -> Result<String, String> {
    use std::os::windows::process::CommandExt;
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;

    // CorelDRAW 走常驻宿主：它把 COM 连接攥在手里，避免每次点字体都重付
    // 「首次访问对象图」那 4 秒的初始化税（详见 comhost.rs 顶部注释）。
    // 宿主出任何问题（起不来 / 超时 / 崩了）都回落到下面的一次性脚本，
    // 保证功能不会因为这一层而整体不可用。
    if target.is_corel() {
        let names = corel_font_names_with_style(
            family_name,
            postscript,
            label,
            aliases,
            style_aliases,
            extra_postscripts,
        );
        match crate::comhost::apply(label, &names) {
            Ok(outcome) => return Ok(outcome),
            // 超时不要直接报给用户：宿主可能只是攥着一个已经卡住的连接（CorelDRAW
            // 忙过一次就会留下这种连接）。丢掉宿主重新起一个，新连接通常 0.6 秒就通。
            // 实测：冷宿主 646ms / 热宿主 250ms，一次重试的成本远小于让用户白等 25 秒。
            Err(e) if e.contains("timeout") => {
                crate::comhost::shutdown();
                match crate::comhost::apply(label, &names) {
                    Ok(outcome) => return Ok(outcome),
                    // 重试也超时 = CorelDRAW 真的没响应（模态框 / 正在渲大图）
                    Err(e2) if e2.contains("timeout") => {
                        return Ok("app-no-response".to_string());
                    }
                    // 重试时是宿主自身的问题，仍按老路回落一次性脚本
                    Err(_) => {}
                }
            }
            // 其余都是宿主自身的问题（起不来 / 崩了 / 管道断了），回落到一次性脚本
            Err(_) => {}
        }
    }

    // CorelDRAW 没有脚本入口，整段 PowerShell 自己驱动 COM；Photoshop / Illustrator
    // 则把 JSX 落盘后交给 DoJavaScript 执行。
    let (ps, script_path) = if target.is_corel() {
        (
            coreldraw_script_with_style(
                family_name,
                postscript,
                label,
                aliases,
                style_aliases,
                extra_postscripts,
            ),
            None,
        )
    } else {
        let prog_id = match target {
            Target::Photoshop => "Photoshop.Application",
            Target::Illustrator => "Illustrator.Application",
            Target::CorelDraw => unreachable!(),
        };
        static JSX_SEQ: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
        let seq = JSX_SEQ.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        let path = std::env::temp_dir()
            .join(format!("fontmanager-apply-{}-{seq}.jsx", std::process::id()));
        /*
         * 落盘必须是 **UTF-8 with BOM**。
         *
         * ExtendScript 打开 .jsx 时没有 BOM 就按系统 ANSI（简中机器上是 GBK）解码，
         * 中文族名（如「黑」JNR(1)）会整段乱码 → 名字匹配不上 → 用户看到
         * 「PS 不认识这个字体」。BOM 是它认 UTF-8 的唯一开关。
         */
        let script = script_for_with_style(
            target,
            postscript,
            label,
            family_name,
            aliases,
            style_aliases,
            extra_postscripts,
        );
        let mut bytes = Vec::with_capacity(script.len() + 3);
        bytes.extend_from_slice(&[0xEF, 0xBB, 0xBF]);
        bytes.extend_from_slice(script.as_bytes());
        std::fs::write(&path, &bytes).map_err(|e| e.to_string())?;
        /*
         * 路径转成正斜杠：ExtendScript 在 Windows 上一样认 `/`，
         * 而 `\` 一旦经过别的转义层就会变成转义序列（`\f` `\t` 之类）把路径弄坏。
         */
        let jsx = ps_quote(&path.to_string_lossy().replace('\\', "/"));
        let proc = process_name(target);
        /*
         * 优先 `DoJavaScriptFile`：让 ExtendScript 自己按文件编码读，中文族名不会在
         * 「整段长字符串塞进 COM」这一步被 UTF-16/ANSI 折腾。旧路径（`DoJavaScript`
         * 传整段代码）留作兜底 —— 少数版本 / 权限下 DoJavaScriptFile 会抛异常。
         *
         * GetActiveObject 失败时先看进程：PS 明明在跑、只是 ROT 里取不到（权限 / 位数 /
         * 启动顺序）却告诉用户「Photoshop 没运行」是彻底误导。进程在 → 报
         * `ps-error:com-unavailable`（前端把 `ps-error:` 之后的内容原样当副标题显示）。
         */
        (format!(
            "$ErrorActionPreference = 'Stop'\n\
             try {{ [Console]::OutputEncoding = [Text.Encoding]::UTF8 }} catch {{}}\n\
             try {{ $a = [Runtime.InteropServices.Marshal]::GetActiveObject('{prog_id}') }} catch {{\n\
               if (@(Get-Process -Name '{proc}' -ErrorAction SilentlyContinue).Count -gt 0) {{ Write-Output 'ps-error:com-unavailable'; exit 0 }}\n\
               Write-Output '{NOT_RUNNING}'; exit 0\n\
             }}\n\
             $jsx = {jsx}\n\
             try {{ $r = $a.DoJavaScriptFile($jsx); Write-Output ([string]$r) }} catch {{\n\
               try {{ $r = $a.DoJavaScript([IO.File]::ReadAllText($jsx, [Text.Encoding]::UTF8)); Write-Output ([string]$r) }} catch {{ Write-Output ('ps-error:' + $_.Exception.Message) }}\n\
             }}\n"
        ), Some(path))
    };

    let utf16: Vec<u8> = ps.encode_utf16().flat_map(|w| w.to_le_bytes()).collect();
    let encoded = base64_encode(&utf16);

    let system_root = std::env::var("SystemRoot").unwrap_or_else(|_| "C:\\Windows".to_string());
    let exe = format!("{system_root}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe");
    let exe = if std::path::Path::new(&exe).exists() { exe } else { "powershell".to_string() };

    // CorelDRAW 脚本里有轮询与读回比对（最多再等 30 秒就绪），给 60 秒足够；
    // 未运行的情况脚本自己立刻返回。PS / AI 只是执行一段 JSX，几秒就够。
    let budget = if target.is_corel() {
        std::time::Duration::from_secs(60)
    } else {
        std::time::Duration::from_secs(30)
    };
    let mut child = match Command::new(exe)
        // -Sta：CorelDRAW 这类单线程套间的 COM 服务器在非交互 powershell 下
        // 默认可能是 MTA，显式指定避免属性写入被静默丢弃。
        .args([
            "-NoProfile",
            "-NonInteractive",
            "-Sta",
            "-ExecutionPolicy",
            "Bypass",
            "-EncodedCommand",
            &encoded,
        ])
        .creation_flags(CREATE_NO_WINDOW)
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::piped())
        .spawn()
    {
        Ok(c) => c,
        Err(e) => return Err(e.to_string()),
    };

    // 脚本只在最后打印一行结果，所以边跑边读 stdout：拿到结果就杀掉子进程。
    // 原因：PowerShell 跑完脚本后，退出时要释放 CorelDRAW 的 COM 对象（CLR/RCW 收尾），
    // 实测那段要 4~7 秒，而脚本本体只花 1~2 秒——等它「优雅退出」是纯浪费。
    let stdout_pipe = child.stdout.take();
    let (tx, rx) = std::sync::mpsc::channel::<Option<String>>();
    if let Some(mut so) = stdout_pipe {
        std::thread::spawn(move || {
            use std::io::BufRead;
            let mut reader = std::io::BufReader::new(&mut so);
            let mut buf = String::new();
            loop {
                buf.clear();
                match reader.read_line(&mut buf) {
                    Ok(0) => break,
                    Ok(_) => {
                        let line = buf.trim().to_string();
                        if !line.is_empty() && tx.send(Some(line)).is_err() {
                            return;
                        }
                    }
                    Err(_) => break,
                }
            }
            let _ = tx.send(None);
        });
    } else {
        let _ = tx.send(None);
    }

    let deadline = std::time::Instant::now() + budget;
    let mut lines: Vec<String> = Vec::new();
    let mut killed_early = false;
    loop {
        let left = deadline.saturating_duration_since(std::time::Instant::now());
        if left.is_zero() {
            let _ = child.kill();
            let _ = child.wait();
            if let Some(path) = script_path.as_ref() {
                let _ = std::fs::remove_file(path);
            }
            return Ok(if target.is_corel() {
                "launch-timeout".to_string()
            } else {
                "ps-error:timeout".to_string()
            });
        }
        match rx.recv_timeout(left) {
            Ok(Some(line)) => {
                // 进程还活着说明脚本已打完结果、正在收尾 → 直接杀掉
                let alive = matches!(child.try_wait(), Ok(None));
                lines.push(line);
                if alive {
                    let _ = child.kill();
                    let _ = child.wait();
                    killed_early = true;
                    break;
                }
            }
            Ok(None) => break,
            Err(_) => {
                let _ = child.kill();
                let _ = child.wait();
                if let Some(path) = script_path.as_ref() {
                    let _ = std::fs::remove_file(path);
                }
                return Ok(if target.is_corel() {
                    "launch-timeout".to_string()
                } else {
                    "ps-error:timeout".to_string()
                });
            }
        }
    }

    if let Some(path) = script_path {
        let _ = std::fs::remove_file(&path);
    }

    // 提前杀掉的分支：脚本已经给出结果，退出码不可信（是我们 kill 的），直接采信最后一行
    if killed_early {
        return Ok(lines.last().cloned().unwrap_or_default());
    }

    // 进程自己结束：沿用「退出码 + stderr」判定（脚本报错走这条）
    let status = match child.wait() {
        Ok(s) => s,
        Err(e) => return Err(e.to_string()),
    };
    let mut stderr = Vec::new();
    if let Some(mut e) = child.stderr.take() {
        use std::io::Read;
        let _ = e.read_to_end(&mut stderr);
    }
    let out = std::process::Output {
        status,
        stdout: lines.join("\n").into_bytes(),
        stderr,
    };
    finish(out)
}

#[cfg(target_os = "windows")]
pub(crate) fn base64_decode(s: &str) -> Option<String> {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut lookup = [255u8; 256];
    for (i, c) in TABLE.iter().enumerate() {
        lookup[*c as usize] = i as u8;
    }
    let mut out: Vec<u8> = Vec::with_capacity(s.len() / 4 * 3);
    let mut acc: u32 = 0;
    let mut bits = 0u32;
    for b in s.bytes() {
        if b == b'=' || b == b'\n' || b == b'\r' || b == b' ' {
            continue;
        }
        let v = lookup[b as usize];
        if v == 255 {
            return None;
        }
        acc = (acc << 6) | u32::from(v);
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            out.push(((acc >> bits) & 0xFF) as u8);
        }
    }
    String::from_utf8(out).ok()
}

/// 在运行中的 Photoshop / Illustrator 中执行任意返回 UTF-8 字符串（通常为 JSON）的 ExtendScript。
/// Windows 上使用 `#ZFM#` + Base64 单行协议回传，避免多行文本或控制台编码截断；拿到结果后立即结束 PowerShell 进程，避开 COM/RCW 退出卡顿。
#[cfg(target_os = "windows")]
pub(crate) fn run_jsx_payload(target: Target, script: &str, timeout_secs: u64) -> Result<String, String> {
    use std::os::windows::process::CommandExt;
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;
    const PREFIX: &str = "#ZFM#";

    let prog_id = match target {
        Target::Photoshop => "Photoshop.Application",
        Target::Illustrator => "Illustrator.Application",
        Target::CorelDraw => return Err("CorelDRAW 不支持 ExtendScript".to_string()),
    };
    let proc_name = process_name(target);

    static DOC_JSX_SEQ: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
    let seq = DOC_JSX_SEQ.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let path = std::env::temp_dir()
        .join(format!("fontmanager-doc-{}-{seq}.jsx", std::process::id()));

    let mut bytes = Vec::with_capacity(script.len() + 3);
    bytes.extend_from_slice(&[0xEF, 0xBB, 0xBF]);
    bytes.extend_from_slice(script.as_bytes());
    std::fs::write(&path, &bytes).map_err(|e| e.to_string())?;

    let jsx = ps_quote(&path.to_string_lossy().replace('\\', "/"));
    let ps = format!(
        "$ErrorActionPreference = 'Stop'\n\
         try {{ [Console]::OutputEncoding = [Text.Encoding]::UTF8 }} catch {{}}\n\
         function Send([string]$t) {{ Write-Output ('{PREFIX}' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($t))) }}\n\
         try {{ $a = [Runtime.InteropServices.Marshal]::GetActiveObject('{prog_id}') }} catch {{\n\
           if (@(Get-Process -Name '{proc_name}' -ErrorAction SilentlyContinue).Count -gt 0) {{ Send '{{\"ok\":false,\"code\":\"com-unavailable\"}}'; exit 0 }}\n\
           Send '{{\"ok\":false,\"code\":\"not-running\"}}'; exit 0\n\
         }}\n\
         $jsx = {jsx}\n\
         try {{\n\
           $r = $a.DoJavaScriptFile($jsx)\n\
           Send ([string]$r)\n\
         }} catch {{\n\
           $m1 = $_.Exception.Message\n\
           try {{\n\
             $r = $a.DoJavaScript([IO.File]::ReadAllText($jsx, [Text.Encoding]::UTF8))\n\
             Send ([string]$r)\n\
           }} catch {{\n\
             $m = $_.Exception.Message\n\
             if (-not $m) {{ $m = $m1 }}\n\
             $code = 'ps-error'\n\
             if ($m -match '80010001|8001010A|800706BA|busy|rejected|modal|dialog') {{ $code = 'app-busy' }}\n\
             $safe = ($m -replace '\\\\', '\\\\\\\\' -replace '\"', '\\\"' -replace '[\\r\\n]+', ' ')\n\
             Send ('{{\"ok\":false,\"code\":\"' + $code + '\",\"error\":\"' + $safe + '\"}}')\n\
           }}\n\
         }}\n"
    );

    let utf16: Vec<u8> = ps.encode_utf16().flat_map(|w| w.to_le_bytes()).collect();
    let encoded = base64_encode(&utf16);
    let system_root = std::env::var("SystemRoot").unwrap_or_else(|_| "C:\\Windows".to_string());
    let exe = format!("{system_root}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe");
    let exe = if std::path::Path::new(&exe).exists() { exe } else { "powershell".to_string() };

    let mut child = match Command::new(exe)
        .args([
            "-NoProfile",
            "-NonInteractive",
            "-Sta",
            "-ExecutionPolicy",
            "Bypass",
            "-EncodedCommand",
            &encoded,
        ])
        .creation_flags(CREATE_NO_WINDOW)
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::piped())
        .spawn()
    {
        Ok(c) => c,
        Err(e) => {
            let _ = std::fs::remove_file(&path);
            return Err(e.to_string());
        }
    };

    let stdout_pipe = child.stdout.take();
    let (tx, rx) = std::sync::mpsc::channel::<Option<String>>();
    if let Some(mut so) = stdout_pipe {
        std::thread::spawn(move || {
            use std::io::BufRead;
            let mut reader = std::io::BufReader::new(&mut so);
            let mut buf = String::new();
            loop {
                buf.clear();
                match reader.read_line(&mut buf) {
                    Ok(0) => break,
                    Ok(_) => {
                        let line = buf.trim().to_string();
                        if !line.is_empty() && tx.send(Some(line)).is_err() {
                            return;
                        }
                    }
                    Err(_) => break,
                }
            }
            let _ = tx.send(None);
        });
    } else {
        let _ = tx.send(None);
    }

    let deadline = std::time::Instant::now() + std::time::Duration::from_secs(timeout_secs.max(5));
    let mut payload_b64: Option<String> = None;
    loop {
        let left = deadline.saturating_duration_since(std::time::Instant::now());
        if left.is_zero() {
            let _ = child.kill();
            let _ = child.wait();
            let _ = std::fs::remove_file(&path);
            return Ok(r#"{"ok":false,"code":"timeout","error":"timeout"}"#.to_string());
        }
        match rx.recv_timeout(left) {
            Ok(Some(line)) => {
                if let Some(rest) = line.strip_prefix(PREFIX) {
                    payload_b64 = Some(rest.trim().to_string());
                    if matches!(child.try_wait(), Ok(None)) {
                        let _ = child.kill();
                        let _ = child.wait();
                    }
                    break;
                }
            }
            Ok(None) => break,
            Err(_) => {
                let _ = child.kill();
                let _ = child.wait();
                let _ = std::fs::remove_file(&path);
                return Ok(r#"{"ok":false,"code":"timeout","error":"timeout"}"#.to_string());
            }
        }
    }

    let _ = std::fs::remove_file(&path);
    if let Some(b64) = payload_b64 {
        return base64_decode(&b64).ok_or_else(|| "decode adobe payload failed".to_string());
    }

    let mut stderr = Vec::new();
    if let Some(mut e) = child.stderr.take() {
        use std::io::Read;
        let _ = e.read_to_end(&mut stderr);
    }
    let _ = child.wait();
    let err_txt = String::from_utf8_lossy(&stderr).trim().to_string();
    if err_txt.is_empty() {
        Err("adobe script produced no output".to_string())
    } else {
        Err(err_txt)
    }
}

#[cfg(target_os = "windows")]
pub(crate) fn base64_encode(bytes: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let b = [chunk[0], *chunk.get(1).unwrap_or(&0), *chunk.get(2).unwrap_or(&0)];
        let n = (u32::from(b[0]) << 16) | (u32::from(b[1]) << 8) | u32::from(b[2]);
        out.push(TABLE[(n >> 18) as usize & 63] as char);
        out.push(TABLE[(n >> 12) as usize & 63] as char);
        out.push(if chunk.len() > 1 { TABLE[(n >> 6) as usize & 63] as char } else { '=' });
        out.push(if chunk.len() > 2 { TABLE[n as usize & 63] as char } else { '=' });
    }
    out
}

/// 只读探针：确认能不能接上 Photoshop / Illustrator，顺便量一下要多久。
///
/// 底部那条预热指示器需要「现在到底是不是热的」。这两个软件没有常驻连接，
/// 所以这里测的是「接一次要多少毫秒」——这个数字就是用户点击后要等的时间。
#[cfg(target_os = "windows")]
pub fn probe(target: Target) -> Result<(bool, u32), String> {
    use std::os::windows::process::CommandExt;
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;

    let prog_id = match target {
        Target::Photoshop => "Photoshop.Application",
        Target::Illustrator => "Illustrator.Application",
        Target::CorelDraw => return Err("probe: CorelDRAW 走 comhost".to_string()),
    };
    let ps = format!(
        "$ErrorActionPreference = 'Stop'\n\
         try {{ [Console]::OutputEncoding = [Text.Encoding]::UTF8 }} catch {{}}\n\
         try {{ $a = [Runtime.InteropServices.Marshal]::GetActiveObject('{prog_id}') }} catch {{ Write-Output '{NOT_RUNNING}'; exit 0 }}\n\
         if ($a) {{ Write-Output ('ok:' + [string]$a.Name) }} else {{ Write-Output '{NOT_RUNNING}' }}\n"
    );
    let utf16: Vec<u8> = ps.encode_utf16().flat_map(|w| w.to_le_bytes()).collect();
    let encoded = base64_encode(&utf16);

    let system_root = std::env::var("SystemRoot").unwrap_or_else(|_| "C:\\Windows".to_string());
    let exe = format!("{system_root}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe");
    let exe = if std::path::Path::new(&exe).exists() { exe } else { "powershell".to_string() };

    let started = std::time::Instant::now();
    let mut child = Command::new(exe)
        .args([
            "-NoProfile",
            "-NonInteractive",
            "-Sta",
            "-ExecutionPolicy",
            "Bypass",
            "-EncodedCommand",
            &encoded,
        ])
        .creation_flags(CREATE_NO_WINDOW)
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::piped())
        .stderr(std::process::Stdio::null())
        .spawn()
        .map_err(|e| e.to_string())?;

    let deadline = started + std::time::Duration::from_secs(15);
    loop {
        match child.try_wait() {
            Ok(Some(_)) => break,
            Ok(None) => {
                if std::time::Instant::now() >= deadline {
                    let _ = child.kill();
                    let _ = child.wait();
                    return Err("probe: timeout".to_string());
                }
                std::thread::sleep(std::time::Duration::from_millis(40));
            }
            Err(e) => return Err(e.to_string()),
        }
    }
    let ms = started.elapsed().as_millis() as u32;
    let mut buf = String::new();
    if let Some(mut out) = child.stdout.take() {
        use std::io::Read;
        let mut raw = Vec::new();
        let _ = out.read_to_end(&mut raw);
        buf = String::from_utf8_lossy(&raw).to_string();
    }
    let first = buf.lines().map(str::trim).find(|l| !l.is_empty()).unwrap_or("");
    if first.starts_with("ok:") {
        Ok((true, ms))
    } else {
        Ok((false, ms))
    }
}

#[cfg(target_os = "macos")]
pub fn apply(
    target: Target,
    postscript: &str,
    label: &str,
    family_name: &str,
    aliases: &[String],
) -> Result<String, String> {
    apply_with_style(target, postscript, label, family_name, aliases, &[], &[])
}

#[cfg(target_os = "macos")]
pub fn apply_with_style(
    target: Target,
    postscript: &str,
    label: &str,
    family_name: &str,
    aliases: &[String],
    style_aliases: &[String],
    extra_postscripts: &[String],
) -> Result<String, String> {
    let bundle = match target {
        Target::Photoshop => "com.adobe.Photoshop",
        Target::Illustrator => "com.adobe.illustrator",
        // CorelDRAW 没有 macOS 版
        Target::CorelDraw => return Err("CorelDRAW is Windows-only".into()),
    };

    let probe = Command::new("osascript")
        .args([
            "-e",
            &format!(
                r#"tell application "System Events" to (exists (first application process whose bundle identifier is "{bundle}"))"#
            ),
        ])
        .output()
        .map_err(|e| e.to_string())?;
    if String::from_utf8_lossy(&probe.stdout).trim() != "true" {
        return Ok(NOT_RUNNING.to_string());
    }

    let out = Command::new("osascript")
        .args([
            "-e",
            "on run argv",
            "-e",
            &format!(r#"tell application id "{bundle}" to do javascript (item 1 of argv)"#),
            "-e",
            "end run",
            &script_for_with_style(
                target,
                postscript,
                label,
                family_name,
                aliases,
                style_aliases,
                extra_postscripts,
            ),
        ])
        .output()
        .map_err(|e| e.to_string())?;
    finish(out)
}

#[cfg(target_os = "macos")]
pub(crate) fn run_jsx_payload(target: Target, script: &str, _timeout_secs: u64) -> Result<String, String> {
    let bundle = match target {
        Target::Photoshop => "com.adobe.Photoshop",
        Target::Illustrator => "com.adobe.illustrator",
        Target::CorelDraw => return Err("CorelDRAW is Windows-only".into()),
    };
    let probe = Command::new("osascript")
        .args([
            "-e",
            &format!(
                r#"tell application "System Events" to (exists (first application process whose bundle identifier is "{bundle}"))"#
            ),
        ])
        .output()
        .map_err(|e| e.to_string())?;
    if String::from_utf8_lossy(&probe.stdout).trim() != "true" {
        return Ok(r#"{"ok":false,"code":"not-running"}"#.to_string());
    }
    let out = Command::new("osascript")
        .args([
            "-e",
            "on run argv",
            "-e",
            &format!(r#"tell application id "{bundle}" to do javascript (item 1 of argv)"#),
            "-e",
            "end run",
            script,
        ])
        .output()
        .map_err(|e| e.to_string())?;
    let stdout = String::from_utf8_lossy(&out.stdout).trim().to_string();
    if !out.status.success() {
        let stderr = String::from_utf8_lossy(&out.stderr).trim().to_string();
        return Err(if stderr.is_empty() { stdout } else { stderr });
    }
    Ok(stdout)
}

#[cfg(not(any(target_os = "windows", target_os = "macos")))]
pub(crate) fn run_jsx_payload(_target: Target, _script: &str, _timeout_secs: u64) -> Result<String, String> {
    Err("Photoshop integration is only available on Windows and macOS".into())
}

#[cfg(not(any(target_os = "windows", target_os = "macos")))]
pub fn apply(
    _target: Target,
    _postscript: &str,
    _label: &str,
    _family_name: &str,
    _aliases: &[String],
) -> Result<String, String> {
    Err("Photoshop and Illustrator integration is only available on Windows and macOS".into())
}

#[cfg(not(any(target_os = "windows", target_os = "macos")))]
pub fn apply_with_style(
    _target: Target,
    _postscript: &str,
    _label: &str,
    _family_name: &str,
    _aliases: &[String],
    _style_aliases: &[String],
    _extra_postscripts: &[String],
) -> Result<String, String> {
    Err("Photoshop and Illustrator integration is only available on Windows and macOS".into())
}

/// 将目标设计软件的主窗口切到前台并获取焦点（用于「应用字体后自动切换至目标软件」开关）。
#[cfg(target_os = "windows")]
pub fn focus_app(target: Target) -> bool {
    use windows_sys::Win32::Foundation::{BOOL, HWND, LPARAM};
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        AllowSetForegroundWindow, BringWindowToTop, EnumWindows, GetWindow, GetWindowLongW,
        GetWindowTextLengthW, GetWindowThreadProcessId, IsIconic, IsWindowVisible,
        SetForegroundWindow, ShowWindow, GWL_EXSTYLE, GW_OWNER, SW_RESTORE, WS_EX_TOOLWINDOW,
    };

    let exes: &[&str] = match target {
        Target::Photoshop => &["photoshop.exe"],
        Target::Illustrator => &["illustrator.exe"],
        Target::CorelDraw => &["coreldrw.exe", "coreldrw.exe.exe"],
    };
    let pids = crate::procs::pids_for_exes(exes);
    if pids.is_empty() {
        return false;
    }

    struct SearchState<'a> {
        pids: &'a [u32],
        found_hwnd: HWND,
        found_pid: u32,
    }

    unsafe extern "system" fn enum_proc(hwnd: HWND, lparam: LPARAM) -> BOOL {
        let state = &mut *(lparam as *mut SearchState<'_>);
        if IsWindowVisible(hwnd) == 0 {
            return 1;
        }
        let mut pid: u32 = 0;
        GetWindowThreadProcessId(hwnd, &mut pid);
        if pid == 0 || !state.pids.contains(&pid) {
            return 1;
        }
        // 只挑顶层主窗口：排除从属浮窗（GW_OWNER 非空）、工具面板（WS_EX_TOOLWINDOW）和无标题辅助窗口
        if !GetWindow(hwnd, GW_OWNER).is_null() {
            return 1;
        }
        let ex_style = GetWindowLongW(hwnd, GWL_EXSTYLE) as u32;
        if (ex_style & WS_EX_TOOLWINDOW) != 0 {
            return 1;
        }
        if GetWindowTextLengthW(hwnd) <= 0 {
            return 1;
        }
        state.found_hwnd = hwnd;
        state.found_pid = pid;
        0
    }

    let mut state = SearchState {
        pids: &pids,
        found_hwnd: std::ptr::null_mut(),
        found_pid: 0,
    };
    unsafe {
        EnumWindows(Some(enum_proc), &mut state as *mut SearchState<'_> as LPARAM);
        if state.found_hwnd.is_null() {
            return false;
        }
        AllowSetForegroundWindow(state.found_pid);
        if IsIconic(state.found_hwnd) != 0 {
            ShowWindow(state.found_hwnd, SW_RESTORE);
        }
        BringWindowToTop(state.found_hwnd);
        SetForegroundWindow(state.found_hwnd) != 0
    }
}

#[cfg(target_os = "macos")]
pub fn focus_app(target: Target) -> bool {
    let bundle = match target {
        Target::Photoshop => "com.adobe.Photoshop",
        Target::Illustrator => "com.adobe.illustrator",
        Target::CorelDraw => return false,
    };
    Command::new("osascript")
        .args(["-e", &format!(r#"tell application id "{bundle}" to activate"#)])
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

#[cfg(not(any(target_os = "windows", target_os = "macos")))]
pub fn focus_app(_target: Target) -> bool {
    false
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scripts_embed_names_safely() {
        let ps = photoshop_script("My\"Font-Bold", "My Font-Bold", "Fam \\ ily", &[]);
        // 0.9.3 起脚本改为候选数组逐个试（var cands = [...]），名字经 js_string 转义嵌入
        assert!(ps.contains(r#"var cands = ["My\"Font-Bold""#));
        assert!(ps.contains(r#"var family = "Fam \\ ily";"#));
        let ai = illustrator_script("Inter-Regular", "Inter Regular", "Inter", &[]);
        assert!(ai.contains(r#"app.textFonts.getByName(cands[ci])"#));
        assert!(ai.contains(r#"var cands = ["Inter-Regular""#));
        assert!(ai.contains(r#"var family = "Inter";"#));
        // 选中了非文字图层要报 no-text-selected，不能再悄悄新建
        assert!(ps.contains("no-text-selected"));
        assert!(ai.contains("no-text-selected"));
        // PS 组要递归；AI 编组要递归
        assert!(ps.contains("LayerSet"));
        assert!(ai.contains("GroupItem"));
    }

    #[test]
    fn ps_script_handles_failures_gracefully() {
        let ps = photoshop_script("SomeFont-Regular", "SomeFont Regular", "Fam", &[]);
        assert!(ps.contains("catch (e)"));
        assert!(ps.contains("apply-failed"));
        assert!(ps.contains("DocumentMode.BITMAP"));
        assert!(ps.contains("font-not-found"));
        let ai = illustrator_script("SomeFont-Regular", "SomeFont Regular", "Fam", &[]);
        assert!(ai.contains("apply-failed"));
        assert!(ai.contains("frame.remove()"));
    }

    #[test]
    fn coreldraw_is_a_known_target() {
        assert!(Target::parse("coreldraw").is_ok());
        assert!(Target::parse("nope").is_err());
    }

    /// 缺陷 2-A 的护栏：脚本里用到的 `label` 必须有声明、有插值。
    ///
    /// 原来是「Rust 形参叫 `_label`、`format!` 也没插值，脚本里直接写
    /// `layer.name = label` / `frame.contents = label`」。只要走到
    /// 「没选中文字 → 新建一个文字图层」那条分支就抛
    /// `ReferenceError: label is not defined`，被外层 try/catch 吞掉后返回
    /// font-not-found / apply-failed，前端于是弹「PS 不认识这个字体」——
    /// 这就是用户 2026-11 报的「在 Photoshop 里用不了」。
    #[test]
    fn ps_script_declares_label() {
        // 用带中文和括号的显示名，顺带验证 js_string 转义后能原样出现在声明里
        let ps = photoshop_script("HYQiHei-EES", "「黑」JNR(1)", "「黑」JNR(1)", &[]);
        // 注释里也会出现 label 字样，逐行比对前先把整行注释去掉
        let code: String = ps
            .lines()
            .filter(|l| !l.trim_start().starts_with("//"))
            .collect::<Vec<_>>()
            .join("\n");
        assert!(
            code.contains(r#"var label = "「黑」JNR(1)";"#),
            "label 必须以字面量显式声明（别依赖隐式全局）"
        );
        let decl = code.find("var label =").expect("PS 脚本必须声明 label");
        let use_at = code.find("layer.name = label;").expect("新建图层要写 label");
        assert!(decl < use_at, "声明必须在使用之前");
        assert!(code.contains("layer.textItem.contents = label;"));
        // 除了那一处 `var label = "…"`，不能再有「凭空来的」label：
        // 每一处出现都必须落在声明之后
        for (idx, _) in code.match_indices("label") {
            assert!(idx >= decl, "脚本里出现了声明之前的 label 引用");
        }
    }

    /// Illustrator 是同一个坑（`frame.contents = label`，形参原来叫 `_label`）：
    /// 症状不是 font-not-found 而是 apply-failed，但用户看到的同样是「套用失败」。
    #[test]
    fn illustrator_script_declares_label() {
        let ai = illustrator_script("HYQiHei-EES", "「黑」JNR(1)", "「黑」JNR(1)", &[]);
        assert!(ai.contains(r#"var label = "「黑」JNR(1)";"#));
        let decl = ai.find("var label =").expect("AI 脚本必须声明 label");
        let use_at = ai.find("frame.contents = label;").expect("新建文本要写 label");
        assert!(decl < use_at, "声明必须在使用之前");
    }

    /// 缺陷 2-C 的护栏：字体名回读要用归一化比较。
    ///
    /// Photoshop 会把名字归一化再回读（写 `Arial MT` 读回 `ArialMT`），
    /// 用 `===` 精确比较就会把「套用成功」判成失败 → 又弹「不认识这个字体」。
    /// JS 侧没法在 `cargo test` 里执行，所以这里用 Rust 镜像同一套规则当规格，
    /// 同时校验脚本里用的正则就是这套规则。
    #[test]
    fn ps_script_normalizes_font_names() {
        fn norm(s: &str) -> String {
            s.chars()
                .filter(|c| !matches!(c, ' ' | '\t' | '-' | '_'))
                .flat_map(|c| c.to_lowercase())
                .collect()
        }
        // 空格：写 Arial MT，PS 回读 ArialMT
        assert_eq!(norm("Arial MT"), norm("ArialMT"));
        // 连字符：写 D3-Euronism，PS 回读 D3 Euronism
        assert_eq!(norm("D3-Euronism"), norm("D3 Euronism"));
        // 大小写
        assert_eq!(norm("SourceHanSans"), norm("sourcehansans"));
        // 归一化不能把不同字重混成一个
        assert_ne!(norm("Arial MT"), norm("Arial MT Bold"));

        let ps = photoshop_script("ArialMT", "Arial MT", "Arial MT", &[]);
        assert!(ps.contains("function sameName("), "要有归一化比较函数");
        assert!(
            ps.contains(r#"replace(/[\s\-_]/g, "")"#),
            "脚本里的正则必须与上面 norm() 同一套规则（去空白 / 连字符 / 下划线）"
        );
        assert!(ps.contains("sameName(cur, font)"), "回读字体名要走归一化比较");
        assert!(!ps.contains("cur === font"), "不能再有精确字符串比较");
        assert!(
            ps.contains("!sameName(layer.textItem.font, font)"),
            "新建图层那条分支的校验也要归一化"
        );
    }

    /// 缺陷 2-D 的护栏：PS 的「新建文字」分支必须真的可达。
    ///
    /// 症状（2026-11 客户）：在 Photoshop 里点「在 Photoshop 中应用」，画布上什么都不出现，
    /// 只弹一条「未选中文字图层」；同样的字在 Illustrator / CorelDRAW 里能正常新建。
    ///
    /// 根因：PS 新建文档后会自动选中背景层，所以 `selectedIndices()` 永远非空。
    /// 老代码用「有没有选中」直接判定「用户选的是非文字图层」，
    /// 于是 `if (hadSelection) return "no-text-selected"` 把新建分支彻底堵死。
    /// 现在只把「背景层之外的非文字图层」算作用户的选择。
    #[test]
    fn ps_script_creates_text_when_only_background_selected() {
        let ps = photoshop_script("X-Regular", "X Regular", "X", &[]);
        assert!(ps.contains("var sawOtherLayer = false;"), "要单独记「用户主动选中的非文字图层」");
        assert!(ps.contains("isBackgroundLayer"), "必须区分背景层与用户选中的照片/形状图层");
        assert!(
            ps.contains(r#"if (hadSelection && sawOtherLayer)"#),
            "no-text-selected 只能在用户主动选中非文字图层时返回"
        );
        assert!(
            !ps.contains(r#"if (hadSelection) { return "no-text-selected"; }"#),
            "回到「只要有选中就不新建」就等于把 PS 的新建分支重新堵死"
        );
        // 新建分支本身还在（内容 = label、48pt）
        assert!(ps.contains("layer.textItem.contents = label;"));
        assert!(ps.contains("return \"created\";"));
    }

    /// 真机调试用：把 PS / AI 的 JSX 落到 rust-target/scripts/，
    /// 供 Fonts工程文件/adobe_app_e2e.py 直接喂给 Photoshop / Illustrator 执行。
    /// 跑法：cargo test dump_scripts -- --exact --nocapture
    #[test]
    fn dump_scripts_for_e2e() {
        let dir = std::path::Path::new("../../../rust-target/scripts");
        let _ = std::fs::create_dir_all(dir);
        for (name, target) in [
            ("photoshop.jsx", Target::Photoshop),
            ("illustrator.jsx", Target::Illustrator),
        ] {
            let body = script_for(target, "ArialMT", "Arial", "Arial", &[]);
            std::fs::write(dir.join(name), body).expect("write jsx");
        }
        std::fs::write(dir.join("photoshop.font-not-found.jsx"), photoshop_script("NoSuchFont-XYZ", "NoSuchFont", "NoSuchFont", &[]))
            .expect("write jsx");
        std::fs::write(dir.join("illustrator.font-not-found.jsx"), illustrator_script("NoSuchFont-XYZ", "NoSuchFont", "NoSuchFont", &[]))
            .expect("write jsx");
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn coreldraw_script_embeds_names_safely() {
        let s = coreldraw_script("Bob's Font", "BobsFont-Regular", "Bob's Font Regular", &[]);
        assert!(s.contains("'Bob''s Font'"), "单引号必须转义");
        assert!(s.contains("'BobsFont-Regular'"));
        assert!(!s.contains("{FONTS}"), "占位符要替换掉");
        assert!(!s.contains("{LABEL}"));
        assert!(s.contains("ActiveSelectionRange"));
        assert!(s.contains("CreateArtisticText"));
        // 必须靠 GetTypeFromProgID + Activator 激活：CorelDRAW 不注册 ROT，
        // Marshal.GetActiveObject 即使进程在跑也返回 MK_E_UNAVAILABLE
        assert!(s.contains("[Type]::GetTypeFromProgID"), "要走 COM 激活而不是 GetActiveObject");
        assert!(s.contains("[Activator]::CreateInstance"));
        assert!(!s.contains("GetActiveObject"));
        // 2022 上没有 Documents.Add，也没有四/五参 CreateArtisticText
        assert!(s.contains("CreateDocument"));
        assert!(!s.contains("Documents.Add"));
        assert!(s.contains("CreateArtisticText([double]$x, [double]$y,"), "只有三参版本可用");
        // 换字体要走 Story.Font（FontProperties 的 Name 写不进去）
        assert!(s.contains("$story.Font"), "换字体要走 Story.Font（FontProperties 的 Name 写不进去）");
        assert!(s.contains("Text.Story"));
        assert!(!s.contains("FontProperties"));
        assert!(s.contains("not-running"), "没运行就报未运行，不替用户拉软件");
        assert!(s.contains("Get-Process -Name 'CorelDRW'"), "用进程判断是否在运行（CorelDRAW 不注册 ROT）");
        assert!(s.contains("LocalServer32"), "多版本机器要按运行中的 exe 匹配 ProgID 版本");
        assert!(s.contains("launch-timeout"));
        assert!(s.contains("no-document"));
        assert!(s.contains("applied:"));
        assert!(s.contains("font-not-found"));
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn coreldraw_script_deduplicates_identical_names() {
        let s = coreldraw_script("Inter", "Inter", "Inter", &[]);
        assert_eq!(s.matches("'Inter'").count(), 2, "名字数组 + 新建文本各用一次");
    }

    /// 1.9.17 的回归护栏：带字重的名字必须排在族名前面。
    ///
    /// 真实数据（微軟正黑體 Light）的别名顺序是
    /// `['微軟正黑體', 'Microsoft JhengHei', '微軟正黑體 Light', 'Microsoft JhengHei Light']`
    /// —— 族名夹在中间，照抄顺序就会先用 `Microsoft JhengHei` 把字重降级成 Regular。
    #[cfg(target_os = "windows")]
    #[test]
    fn coreldraw_names_try_weight_before_family() {
        let aliases: Vec<String> = [
            "微軟正黑體",
            "Microsoft JhengHei",
            "微軟正黑體 Light",
            "Microsoft JhengHei Light",
        ]
        .iter()
        .map(|s| s.to_string())
        .collect();
        let names = corel_font_names("微軟正黑體", "MicrosoftJhengHeiLight", "微軟正黑體 Light", &aliases);
        let at = |want: &str| names.iter().position(|x| x == want).unwrap_or(usize::MAX);
        assert!(
            at("Microsoft JhengHei Light") < at("Microsoft JhengHei"),
            "带字重的英文全名必须先于族名：{names:?}"
        );
        assert!(
            at("微軟正黑體 Light") < at("Microsoft JhengHei"),
            "带字重的中文全名必须先于族名：{names:?}"
        );
        assert_eq!(*names.last().unwrap(), "微軟正黑體", "族名只能作为最后的兜底");
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn base64_matches_standard() {
        assert_eq!(base64_encode(b""), "");
        assert_eq!(base64_encode(b"f"), "Zg==");
        assert_eq!(base64_encode(b"fo"), "Zm8=");
        assert_eq!(base64_encode(b"foo"), "Zm9v");
        assert_eq!(base64_encode(b"foobar"), "Zm9vYmFy");
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn ps_quote_uses_base64_for_smart_quotes_and_controls() {
        let smart = ps_quote("Font\u{2018}Test\u{2019}");
        assert!(smart.contains("FromBase64String"), "smart quotes must use Base64: {smart}");
        let nl = ps_quote("Line1\nLine2");
        assert!(nl.contains("FromBase64String"), "newlines must use Base64: {nl}");
        assert_eq!(ps_quote("Arial"), "'Arial'");
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn coreldraw_script_single_pass_prevents_template_injection() {
        let s = coreldraw_script("Inter-Regular", "My {FONTS} Label", "Inter", &[]);
        // Single-pass template replacement must NOT expand {FONTS} inside the label value.
        assert!(s.contains("'My {FONTS} Label'"), "literal placeholder in label should remain intact");
        assert!(!s.contains("{LABEL}"), "template token {{LABEL}} must be replaced");
    }

    #[test]
    fn js_string_escapes_unicode_line_separators() {
        let escaped = js_string("a\u{2028}b\u{2029}c");
        assert!(escaped.contains("\\u2028"), "U+2028 must be escaped: {escaped}");
        assert!(escaped.contains("\\u2029"), "U+2029 must be escaped: {escaped}");
        assert!(!escaped.contains('\u{2028}') && !escaped.contains('\u{2029}'));
    }

    #[test]
    fn ps_vf_instance_script_never_downgrades_to_regular_or_bare_family() {
        let ps = photoshop_script_with_style(
            "",
            "Noto Sans SC Medium",
            "Noto Sans SC",
            &["思源黑体 CN".into()],
            &["Medium".into(), "中等".into()],
            &["NotoSansSC-Medium".into(), "NotoSansSC_500wght".into()],
        );
        // Must use capital-S postScriptName (ExtendScript TextFont property)
        assert!(ps.contains("tf.postScriptName"));
        // Must pass styleCands and scan app.fonts by (family, style)
        assert!(ps.contains(r#"var styleCands = ["Medium", "中等"];"#));
        assert!(ps.contains("famSet[norm(tfFam)] && styleSet[norm(tfStyle)]"));
        // Must NOT put bare family name in cands (which resolves to Regular!)
        let cands_line = ps.lines().find(|l| l.trim_start().starts_with("var cands = ")).unwrap();
        assert!(cands_line.contains("NotoSansSC-Medium"));
        assert!(cands_line.contains("NotoSansSC_500wght"));
        assert!(!cands_line.contains(r#""Noto Sans SC","#));
        assert!(!cands_line.contains(r#""Noto Sans SC"]"#));
        // Strict style guard prevents silent fallback to family (Regular)
        assert!(ps.contains("if (strictStyle && !font) { return \"font-not-found\"; }"));
        assert!(ps.contains("if (!strictStyle) {"));
        // Uses ActionManager setd TxtS so switching weights within the same VF layer works
        assert!(ps.contains(r#"charIDToTypeID("TxtS")"#));
        assert!(ps.contains(r#"stringIDToTypeID("fontPostScriptName")"#));
        assert!(ps.contains(r#"stringIDToTypeID("fontStyleName")"#));
    }
}
