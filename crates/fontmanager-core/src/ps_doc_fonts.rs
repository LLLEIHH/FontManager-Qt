//! Photoshop 文档字体检测、图层定位与按字重批量替换（纯 ExtendScript + ActionManager）。
//!
//! 复用 `adobe.rs` 的 COM (Windows) / AppleScript (macOS) 通道，无需安装任何 Photoshop 插件。
//! 所有嵌入脚本严格遵守 Photoshop ExtendScript ES3 语法（无 `JSON.stringify`、`let`/`const`、箭头函数）。

use crate::adobe::{
    self, family_candidates, font_candidates, instance_font_candidates, js_array, js_string,
    push_candidate, Target,
};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct DocLayerRef {
    pub layer_id: i32,
    pub layer_name: String,
    pub text_snippet: String,
    pub visible: bool,
    pub locked: bool,
    pub range_count: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct RawDocFontUsage {
    pub key: String,
    pub postscript_name: String,
    pub font_name: String,
    pub style_name: String,
    pub missing: bool,
    pub layer_count: u32,
    pub range_count: u32,
    #[serde(default)]
    pub layers: Vec<DocLayerRef>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct RawDocScanResult {
    pub ok: bool,
    #[serde(default)]
    pub code: String,
    #[serde(default)]
    pub error: String,
    #[serde(default)]
    pub doc_name: String,
    #[serde(default)]
    pub text_layer_count: u32,
    #[serde(default)]
    pub smart_object_count: u32,
    #[serde(default)]
    pub fonts: Vec<RawDocFontUsage>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ReplaceTargetSpec {
    pub postscript: String,
    pub label: String,
    pub family: String,
    #[serde(default)]
    pub aliases: Vec<String>,
    #[serde(default)]
    pub style_aliases: Vec<String>,
    #[serde(default)]
    pub extra_postscripts: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ReplaceMappingSpec {
    pub from_key: String,
    pub from_ps: String,
    pub from_family: String,
    pub from_style: String,
    pub target: ReplaceTargetSpec,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct RawDocReplaceResult {
    pub ok: bool,
    #[serde(default)]
    pub code: String,
    #[serde(default)]
    pub error: String,
    #[serde(default)]
    pub doc_name: String,
    #[serde(default)]
    pub replaced_layers: u32,
    #[serde(default)]
    pub replaced_ranges: u32,
    #[serde(default)]
    pub skipped_hidden: u32,
    #[serde(default)]
    pub skipped_locked: u32,
    #[serde(default)]
    pub failed_layers: u32,
    #[serde(default)]
    pub unresolved_targets: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct RawLocateResult {
    pub ok: bool,
    #[serde(default)]
    pub code: String,
    #[serde(default)]
    pub error: String,
}

/// 字体名归一化（与 `adobe.rs` / `comhost.ps1` 一致）：去掉空白 / 连字符 / 下划线后转小写。
pub fn normalize_font_key(s: &str) -> String {
    s.chars()
        .filter(|c| !c.is_whitespace() && *c != '-' && *c != '_')
        .flat_map(|c| c.to_lowercase())
        .collect()
}

/// ES3 兼容的通用前置辅助片段（JSON 序列化 + 名称归一化 + 样式字体提取）。
const ES3_COMMON_HELPERS: &str = r#"
  function c2t(c) { return charIDToTypeID(c); }
  function s2t(s) { return stringIDToTypeID(s); }
  function trimStr(s) {
    if (!s) { return ""; }
    return String(s).replace(/^\s+|\s+$/g, "");
  }
  function norm(s) {
    if (!s) { return ""; }
    return String(s).replace(/[\s\-_]/g, "").toLowerCase();
  }
  function normStripVar(s) {
    if (!s) { return ""; }
    return norm(String(s).replace(/\s*(variable|vf)\b/gi, ""));
  }
  function sameName(a, b) {
    if (!a || !b) { return false; }
    return norm(a) === norm(b);
  }
  function psOf(tf) {
    if (!tf) { return ""; }
    try { if (tf.postScriptName) { return tf.postScriptName; } } catch (e) {}
    try { if (tf.postscriptName) { return tf.postscriptName; } } catch (e) {}
    try { if (tf.name) { return tf.name; } } catch (e) {}
    return "";
  }
  function jsonEsc(s) {
    var str = String(s);
    var out = '"';
    for (var i = 0; i < str.length; i++) {
      var ch = str.charAt(i);
      var code = str.charCodeAt(i);
      if (ch === '"') { out += '\\"'; }
      else if (ch === '\\') { out += '\\\\'; }
      else if (ch === '\b') { out += '\\b'; }
      else if (ch === '\f') { out += '\\f'; }
      else if (ch === '\n') { out += '\\n'; }
      else if (ch === '\r') { out += '\\r'; }
      else if (ch === '\t') { out += '\\t'; }
      else if (code === 0x2028) { out += '\\u2028'; }
      else if (code === 0x2029) { out += '\\u2029'; }
      else if (code < 0x20) {
        var hex = code.toString(16);
        while (hex.length < 4) { hex = "0" + hex; }
        out += "\\u" + hex;
      } else {
        out += ch;
      }
    }
    return out + '"';
  }
  function toJson(v) {
    if (v === null || v === undefined) { return "null"; }
    var t = typeof v;
    if (t === "boolean") { return v ? "true" : "false"; }
    if (t === "number") { return isFinite(v) ? String(v) : "0"; }
    if (t === "string") { return jsonEsc(v); }
    if (v instanceof Array) {
      var arr = [];
      for (var i = 0; i < v.length; i++) { arr.push(toJson(v[i])); }
      return "[" + arr.join(",") + "]";
    }
    var parts = [];
    for (var k in v) {
      if (v.hasOwnProperty(k)) {
        parts.push(jsonEsc(k) + ":" + toJson(v[k]));
      }
    }
    return "{" + parts.join(",") + "}";
  }
  function readStyleFont(stDesc) {
    var ps = "", fam = "", sty = "";
    try { if (stDesc.hasKey(s2t("fontPostScriptName"))) { ps = stDesc.getString(s2t("fontPostScriptName")); } } catch (e) {}
    try { if (stDesc.hasKey(s2t("fontName"))) { fam = stDesc.getString(s2t("fontName")); } } catch (e) {}
    try { if (stDesc.hasKey(s2t("fontStyleName"))) { sty = stDesc.getString(s2t("fontStyleName")); } } catch (e) {}
    if ((!ps || !fam) && stDesc.hasKey(s2t("baseParentStyle"))) {
      try {
        var bp = stDesc.getObjectValue(s2t("baseParentStyle"));
        if (!ps && bp.hasKey(s2t("fontPostScriptName"))) { ps = bp.getString(s2t("fontPostScriptName")); }
        if (!fam && bp.hasKey(s2t("fontName"))) { fam = bp.getString(s2t("fontName")); }
        if (!sty && bp.hasKey(s2t("fontStyleName"))) { sty = bp.getString(s2t("fontStyleName")); }
      } catch (e2) {}
    }
    return { ps: trimStr(ps), fam: trimStr(fam), sty: trimStr(sty) };
  }
  function isLayerLockedDesc(lDesc) {
    try {
      if (!lDesc.hasKey(s2t("layerLocking"))) { return false; }
      var lk = lDesc.getObjectValue(s2t("layerLocking"));
      if (lk.hasKey(s2t("protectAll")) && lk.getBoolean(s2t("protectAll"))) { return true; }
      if (lk.hasKey(s2t("protectComposite")) && lk.getBoolean(s2t("protectComposite"))) { return true; }
      if (lk.hasKey(s2t("protectPosition")) && lk.getBoolean(s2t("protectPosition"))) { return true; }
    } catch (e) {}
    return false;
  }
  function getLayerCount() {
    var dRef = new ActionReference();
    dRef.putProperty(c2t("Prpr"), s2t("numberOfLayers"));
    dRef.putEnumerated(c2t("Dcmn"), c2t("Ordn"), c2t("Trgt"));
    return executeActionGet(dRef).getInteger(s2t("numberOfLayers"));
  }
"#;

/// 生成扫描 Photoshop 活动文档字体的 ExtendScript。
pub fn build_ps_scan_script() -> String {
    format!(
        r#"(function () {{
{helpers}
  try {{
    if (app.documents.length === 0) {{
      return toJson({{ ok: false, code: "no-document", error: "" }});
    }}
    var doc = app.activeDocument;
    var docName = "";
    try {{ docName = doc.name || ""; }} catch (eN) {{}}

    // 1) 构建当前 Photoshop 已加载字体索引（按 PostScript 名、显示名、字族+字重）
    var psMap = {{}}, nameMap = {{}}, famStyleMap = {{}};
    for (var fi = 0; fi < app.fonts.length; fi++) {{
      var tf = app.fonts[fi];
      try {{
        var tfPs = psOf(tf);
        var tfName = tf.name || "";
        var tfFam = tf.family || "";
        var tfSty = tf.style || "";
        if (tfPs) {{ psMap[norm(tfPs)] = true; }}
        if (tfName) {{ nameMap[norm(tfName)] = true; }}
        if (tfFam) {{
          famStyleMap[norm(tfFam) + "\u0000" + norm(tfSty)] = true;
          if (!tfSty || norm(tfSty) === "regular") {{
            famStyleMap[norm(tfFam) + "\u0000"] = true;
          }}
        }}
      }} catch (eF) {{}}
    }}

    function isInstalled(ps, fam, sty) {{
      var nPs = norm(ps);
      var nFam = norm(fam);
      var nSty = norm(sty);
      if (nPs && (psMap[nPs] || nameMap[nPs])) {{ return true; }}
      if (nFam && nSty && famStyleMap[nFam + "\u0000" + nSty]) {{ return true; }}
      if (nFam && !nSty && (psMap[nFam] || nameMap[nFam] || famStyleMap[nFam + "\u0000"])) {{ return true; }}
      return false;
    }}

    var numLayers = getLayerCount();
    var textLayerCount = 0;
    var smartObjectCount = 0;
    var fontMap = {{}};
    var fontList = [];
    var MAX_LAYERS_PER_FONT = 80;

    for (var idx = 1; idx <= numLayers; idx++) {{
      var lDesc = null;
      try {{
        var lRef = new ActionReference();
        lRef.putIndex(c2t("Lyr "), idx);
        lDesc = executeActionGet(lRef);
      }} catch (eL) {{ continue; }}

      if (lDesc.hasKey(s2t("layerSection"))) {{
        var sec = typeIDToStringID(lDesc.getEnumerationValue(s2t("layerSection")));
        if (sec === "layerSectionStart" || sec === "layerSectionEnd") {{ continue; }}
      }}
      if (lDesc.hasKey(s2t("smartObject"))) {{
        smartObjectCount++;
        continue;
      }}
      if (!lDesc.hasKey(s2t("textKey"))) {{ continue; }}

      textLayerCount++;
      var layerId = 0;
      var layerName = "";
      var visible = true;
      var locked = isLayerLockedDesc(lDesc);
      try {{ layerId = lDesc.getInteger(s2t("layerID")); }} catch (e1) {{}}
      try {{ layerName = lDesc.getString(c2t("Nm  ")); }} catch (e2) {{}}
      try {{ if (lDesc.hasKey(s2t("visible"))) {{ visible = lDesc.getBoolean(s2t("visible")); }} }} catch (e3) {{}}

      var textDesc = null;
      try {{ textDesc = lDesc.getObjectValue(s2t("textKey")); }} catch (e4) {{ continue; }}
      var rawText = "";
      try {{ if (textDesc.hasKey(s2t("textKey"))) {{ rawText = textDesc.getString(s2t("textKey")); }} }} catch (e5) {{}}
      var cleanSnippet = trimStr(String(rawText).replace(/[\r\n\t]+/g, " ").replace(/\s+/g, " "));
      if (cleanSnippet.length > 48) {{ cleanSnippet = cleanSnippet.substring(0, 48) + "…"; }}

      if (!textDesc.hasKey(s2t("textStyleRange"))) {{ continue; }}
      var ranges = textDesc.getList(s2t("textStyleRange"));
      var perLayerCounts = {{}};
      var sawNonEmpty = false;
      for (var pass = 0; pass < 2; pass++) {{
        if (pass === 1 && sawNonEmpty) {{ break; }}
        for (var r = 0; r < ranges.count; r++) {{
          var rDesc = ranges.getObjectValue(r);
          var fromPos = 0, toPos = 0;
          try {{ fromPos = rDesc.getInteger(s2t("from")); }} catch (eFr) {{}}
          try {{ toPos = rDesc.getInteger(s2t("to")); }} catch (eTo) {{}}
          if (pass === 0) {{
            if (toPos <= fromPos) {{ continue; }}
            // 跳过仅包含尾部换行符的幽灵区间
            if (rawText.length > 0 && fromPos === rawText.length && toPos > rawText.length) {{ continue; }}
            sawNonEmpty = true;
          }}
          if (!rDesc.hasKey(s2t("textStyle"))) {{ continue; }}
          var stDesc = rDesc.getObjectValue(s2t("textStyle"));
          var info = readStyleFont(stDesc);
          if (!info.ps && !info.fam) {{ continue; }}

          var key = info.ps ? info.ps : (info.fam + "::" + info.sty);
          var mapKey = norm(key) || key;
          var entry = fontMap[mapKey];
          if (!entry) {{
            entry = {{
              key: key,
              postscriptName: info.ps,
              fontName: info.fam || info.ps,
              styleName: info.sty,
              missing: !isInstalled(info.ps, info.fam, info.sty),
              layerCount: 0,
              rangeCount: 0,
              layers: []
            }};
            fontMap[mapKey] = entry;
            fontList.push(entry);
          }} else {{
            if (!entry.postscriptName && info.ps) {{ entry.postscriptName = info.ps; }}
            if (!entry.fontName && info.fam) {{ entry.fontName = info.fam; }}
            if (!entry.styleName && info.sty) {{ entry.styleName = info.sty; }}
          }}
          entry.rangeCount++;
          perLayerCounts[mapKey] = (perLayerCounts[mapKey] || 0) + 1;
        }}
      }}

      for (var mk in perLayerCounts) {{
        if (!perLayerCounts.hasOwnProperty(mk)) {{ continue; }}
        var eItem = fontMap[mk];
        eItem.layerCount++;
        if (eItem.layers.length < MAX_LAYERS_PER_FONT) {{
          eItem.layers.push({{
            layerId: layerId,
            layerName: layerName,
            textSnippet: cleanSnippet,
            visible: visible,
            locked: locked,
            rangeCount: perLayerCounts[mk]
          }});
        }}
      }}
    }}

    // 缺失字体优先，其次按图层数降序，再按字体名升序
    fontList.sort(function (a, b) {{
      if (a.missing !== b.missing) {{ return a.missing ? -1 : 1; }}
      if (b.layerCount !== a.layerCount) {{ return b.layerCount - a.layerCount; }}
      var an = (a.fontName + " " + a.styleName).toLowerCase();
      var bn = (b.fontName + " " + b.styleName).toLowerCase();
      return an < bn ? -1 : (an > bn ? 1 : 0);
    }});

    return toJson({{
      ok: true,
      code: "ok",
      error: "",
      docName: docName,
      textLayerCount: textLayerCount,
      smartObjectCount: smartObjectCount,
      fonts: fontList
    }});
  }} catch (err) {{
    return toJson({{ ok: false, code: "ps-error", error: String(err && err.message ? err.message : err) }});
  }}
}})();"#,
        helpers = ES3_COMMON_HELPERS
    )
}

/// 生成在 Photoshop 中按 `layerID` 选中定位图层的 ExtendScript。
pub fn build_ps_locate_script(layer_id: i32) -> String {
    format!(
        r#"(function () {{
{helpers}
  try {{
    if (app.documents.length === 0) {{
      return toJson({{ ok: false, code: "no-document", error: "" }});
    }}
    var ref = new ActionReference();
    ref.putIdentifier(c2t("Lyr "), {layer_id});
    var desc = new ActionDescriptor();
    desc.putReference(c2t("null"), ref);
    desc.putBoolean(c2t("MkVs"), false);
    executeAction(c2t("slct"), desc, DialogModes.NO);
    return toJson({{ ok: true, code: "ok", error: "" }});
  }} catch (err) {{
    return toJson({{ ok: false, code: "layer-not-found", error: String(err && err.message ? err.message : err) }});
  }}
}})();"#,
        helpers = ES3_COMMON_HELPERS,
        layer_id = layer_id
    )
}

/// 生成批量替换 Photoshop 活动文档字体的 ExtendScript（支持混排保留、隐藏/锁定层、单步撤销）。
pub fn build_ps_replace_script(
    mappings: &[ReplaceMappingSpec],
    include_hidden: bool,
    unlock_locked: bool,
    history_label: &str,
) -> String {
    let mut js_mappings = Vec::with_capacity(mappings.len());
    for m in mappings {
        let cands = if m.target.style_aliases.is_empty() {
            font_candidates(
                &m.target.postscript,
                &m.target.family,
                &m.target.label,
                &m.target.aliases,
            )
        } else {
            instance_font_candidates(
                &m.target.postscript,
                &m.target.extra_postscripts,
                &m.target.family,
                &m.target.label,
                &m.target.aliases,
                &m.target.style_aliases,
            )
        };
        let fam_cands = family_candidates(&m.target.family, &m.target.aliases);
        let mut style_cands = Vec::new();
        for s in &m.target.style_aliases {
            push_candidate(&mut style_cands, s);
        }
        js_mappings.push(format!(
            "{{ fromKey: {fk}, fromPs: {fps}, fromFamily: {ffam}, fromStyle: {fsty}, cands: {cands}, famCands: {fam_cands}, styleCands: {style_cands}, fallbackFamily: {fb_fam} }}",
            fk = js_string(&m.from_key),
            fps = js_string(&m.from_ps),
            ffam = js_string(&m.from_family),
            fsty = js_string(&m.from_style),
            cands = js_array(&cands),
            fam_cands = js_array(&fam_cands),
            style_cands = js_array(&style_cands),
            fb_fam = js_string(&m.target.family),
        ));
    }

    format!(
        r#"(function () {{
{helpers}
  var mappings = [{mappings_body}];
  var includeHidden = {include_hidden};
  var unlockLocked = {unlock_locked};
  var historyLabel = {history_label};

  function resolveTargetFont(spec) {{
    var cands = spec.cands;
    var famCands = spec.famCands;
    var styleCands = spec.styleCands;
    var strictStyle = styleCands.length > 0;
    var styleSet = {{}};
    for (var si = 0; si < styleCands.length; si++) {{
      var nst = norm(styleCands[si]);
      if (nst) {{ styleSet[nst] = true; }}
    }}
    var resolved = null;
    for (var ci = 0; ci < cands.length; ci++) {{
      try {{
        var ff = app.fonts.getByName(cands[ci]);
        if (ff) {{
          var ffPs = psOf(ff) || cands[ci];
          var ffFam = "", ffStyle = "";
          try {{ ffFam = ff.family || ""; }} catch (e1) {{}}
          try {{ ffStyle = ff.style || ""; }} catch (e2) {{}}
          if (!strictStyle || (ffStyle && styleSet[norm(ffStyle)]) || (!ffStyle && sameName(ffPs, cands[ci]))) {{
            resolved = {{ ps: ffPs, fam: ffFam || spec.fallbackFamily, sty: ffStyle }};
            break;
          }}
        }}
      }} catch (e0) {{}}
    }}
    if (!resolved) {{
      var famSet = {{}}, famStripSet = {{}}, fullSet = {{}}, candSet = {{}};
      for (var c2 = 0; c2 < cands.length; c2++) {{
        var nc = norm(cands[c2]);
        if (nc) {{ candSet[nc] = true; }}
      }}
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
      for (var ai = 0; ai < app.fonts.length; ai++) {{
        var tf = app.fonts[ai];
        var tfFam = "", tfSty = "", tfName = "", tfPs = "";
        try {{
          tfFam = tf.family || "";
          tfSty = tf.style || "";
          tfName = tf.name || "";
          tfPs = psOf(tf);
        }} catch (e3) {{ continue; }}
        if (!tfPs) {{ continue; }}
        if (strictStyle) {{
          if (famSet[norm(tfFam)] && styleSet[norm(tfSty)]) {{
            resolved = {{ ps: tfPs, fam: tfFam || spec.fallbackFamily, sty: tfSty }};
            break;
          }}
          if (!fallbackHit && ((famStripSet[normStripVar(tfFam)] && styleSet[norm(tfSty)]) || fullSet[norm(tfName)] || fullSet[norm(tfPs)])) {{
            fallbackHit = {{ ps: tfPs, fam: tfFam || spec.fallbackFamily, sty: tfSty }};
          }}
        }} else {{
          if (candSet[norm(tfPs)] || candSet[norm(tfName)]) {{
            resolved = {{ ps: tfPs, fam: tfFam || spec.fallbackFamily, sty: tfSty }};
            break;
          }}
          if (!fallbackHit && famSet[norm(tfFam)]) {{
            fallbackHit = {{ ps: tfPs, fam: tfFam || spec.fallbackFamily, sty: tfSty }};
          }}
        }}
      }}
      if (!resolved && fallbackHit) {{ resolved = fallbackHit; }}
    }}
    return resolved;
  }}

  function matchMapping(info, resolvedList) {{
    for (var i = 0; i < resolvedList.length; i++) {{
      var m = resolvedList[i];
      if (m.fromPs && info.ps && sameName(m.fromPs, info.ps)) {{ return m; }}
      if (m.fromKey && info.ps && sameName(m.fromKey, info.ps)) {{ return m; }}
      if (m.fromFamily && info.fam && sameName(m.fromFamily, info.fam)) {{
        if (!m.fromStyle && !info.sty) {{ return m; }}
        if (m.fromStyle && info.sty && sameName(m.fromStyle, info.sty)) {{ return m; }}
      }}
    }}
    return null;
  }}

  function selectLayerById(layerId, add) {{
    var ref = new ActionReference();
    ref.putIdentifier(c2t("Lyr "), layerId);
    var desc = new ActionDescriptor();
    desc.putReference(c2t("null"), ref);
    if (add) {{
      desc.putEnumerated(s2t("selectionModifier"), s2t("selectionModifierType"), s2t("addToSelection"));
    }}
    desc.putBoolean(c2t("MkVs"), false);
    executeAction(c2t("slct"), desc, DialogModes.NO);
  }}

  function captureSelectedLayerIds() {{
    var ids = [];
    try {{
      var ref = new ActionReference();
      ref.putProperty(c2t("Prpr"), s2t("targetLayersIDs"));
      ref.putEnumerated(c2t("Dcmn"), c2t("Ordn"), c2t("Trgt"));
      var d = executeActionGet(ref);
      if (d.hasKey(s2t("targetLayersIDs"))) {{
        var list = d.getList(s2t("targetLayersIDs"));
        for (var i = 0; i < list.count; i++) {{
          ids.push(list.getReference(i).getIdentifier());
        }}
      }}
    }} catch (e) {{}}
    return ids;
  }}

  function applyUniformFont(target) {{
    var r = new ActionReference();
    r.putProperty(c2t("Prpr"), c2t("TxtS"));
    r.putEnumerated(c2t("TxLr"), c2t("Ordn"), c2t("Trgt"));
    var d = new ActionDescriptor();
    d.putReference(c2t("null"), r);
    var sd = new ActionDescriptor();
    sd.putString(s2t("fontPostScriptName"), target.ps);
    if (target.fam) {{ sd.putString(s2t("fontName"), target.fam); }}
    if (target.sty) {{ sd.putString(s2t("fontStyleName"), target.sty); }}
    d.putObject(c2t("T   "), c2t("TxtS"), sd);
    executeAction(c2t("setd"), d, DialogModes.NO);
  }}

  function applyMixedRanges(textDesc, resolvedList) {{
    var ranges = textDesc.getList(s2t("textStyleRange"));
    var newRanges = new ActionList();
    var changedCount = 0;
    for (var r = 0; r < ranges.count; r++) {{
      var rDesc = ranges.getObjectValue(r);
      if (rDesc.hasKey(s2t("textStyle"))) {{
        var stDesc = rDesc.getObjectValue(s2t("textStyle"));
        var info = readStyleFont(stDesc);
        var hit = matchMapping(info, resolvedList);
        if (hit) {{
          stDesc.putString(s2t("fontPostScriptName"), hit.target.ps);
          if (hit.target.fam) {{ stDesc.putString(s2t("fontName"), hit.target.fam); }}
          if (hit.target.sty) {{ stDesc.putString(s2t("fontStyleName"), hit.target.sty); }}
          try {{ stDesc.erase(s2t("fontScript")); }} catch (e1) {{}}
          try {{ stDesc.erase(s2t("fontTechnology")); }} catch (e2) {{}}
          try {{ stDesc.erase(s2t("fontAvailable")); }} catch (e3) {{}}
          try {{ stDesc.erase(s2t("fontDesignAxes")); }} catch (e4) {{}}
          try {{ stDesc.erase(s2t("axisValues")); }} catch (e5) {{}}
          rDesc.putObject(s2t("textStyle"), s2t("textStyle"), stDesc);
          changedCount++;
        }}
      }}
      newRanges.putObject(s2t("textStyleRange"), rDesc);
    }}
    textDesc.putList(s2t("textStyleRange"), newRanges);
    var setRef = new ActionReference();
    setRef.putEnumerated(c2t("TxLr"), c2t("Ordn"), c2t("Trgt"));
    var setDesc = new ActionDescriptor();
    setDesc.putReference(c2t("null"), setRef);
    setDesc.putObject(c2t("T   "), c2t("TxLr"), textDesc);
    executeAction(c2t("setd"), setDesc, DialogModes.NO);
    return changedCount;
  }}

  try {{
    if (app.documents.length === 0) {{
      return toJson({{ ok: false, code: "no-document", error: "" }});
    }}
    var doc = app.activeDocument;
    var docName = "";
    try {{ docName = doc.name || ""; }} catch (eN) {{}}

    var resolvedList = [];
    var unresolvedTargets = [];
    for (var mi = 0; mi < mappings.length; mi++) {{
      var res = resolveTargetFont(mappings[mi]);
      if (res) {{
        resolvedList.push({{
          fromKey: mappings[mi].fromKey,
          fromPs: mappings[mi].fromPs,
          fromFamily: mappings[mi].fromFamily,
          fromStyle: mappings[mi].fromStyle,
          target: res
        }});
      }} else {{
        unresolvedTargets.push(mappings[mi].fromKey);
      }}
    }}

    if (resolvedList.length === 0) {{
      return toJson({{
        ok: false,
        code: "target-font-not-found",
        error: "",
        docName: docName,
        replacedLayers: 0,
        replacedRanges: 0,
        skippedHidden: 0,
        skippedLocked: 0,
        failedLayers: 0,
        unresolvedTargets: unresolvedTargets
      }});
    }}

    var stats = {{
      replacedLayers: 0,
      replacedRanges: 0,
      skippedHidden: 0,
      skippedLocked: 0,
      failedLayers: 0
    }};

    var prevSelectedIds = captureSelectedLayerIds();

    $._zfmDocReplace = function () {{
      var numLayers = getLayerCount();
      var jobs = [];
      for (var idx = 1; idx <= numLayers; idx++) {{
        var lDesc = null;
        try {{
          var lRef = new ActionReference();
          lRef.putIndex(c2t("Lyr "), idx);
          lDesc = executeActionGet(lRef);
        }} catch (eL) {{ continue; }}

        if (lDesc.hasKey(s2t("layerSection"))) {{
          var sec = typeIDToStringID(lDesc.getEnumerationValue(s2t("layerSection")));
          if (sec === "layerSectionStart" || sec === "layerSectionEnd") {{ continue; }}
        }}
        if (!lDesc.hasKey(s2t("textKey"))) {{ continue; }}

        var textDesc = null;
        try {{ textDesc = lDesc.getObjectValue(s2t("textKey")); }} catch (eT) {{ continue; }}
        if (!textDesc.hasKey(s2t("textStyleRange"))) {{ continue; }}

        var ranges = textDesc.getList(s2t("textStyleRange"));
        var matchedRanges = 0;
        var singleTarget = null;
        var allSameTarget = true;
        for (var r = 0; r < ranges.count; r++) {{
          var rDesc = ranges.getObjectValue(r);
          if (!rDesc.hasKey(s2t("textStyle"))) {{ continue; }}
          var info = readStyleFont(rDesc.getObjectValue(s2t("textStyle")));
          var hit = matchMapping(info, resolvedList);
          if (hit) {{
            matchedRanges++;
            if (!singleTarget) {{ singleTarget = hit.target; }}
            else if (singleTarget.ps !== hit.target.ps) {{ allSameTarget = false; }}
          }} else {{
            allSameTarget = false;
          }}
        }}
        if (matchedRanges === 0) {{ continue; }}

        var visible = true;
        try {{ if (lDesc.hasKey(s2t("visible"))) {{ visible = lDesc.getBoolean(s2t("visible")); }} }} catch (eV) {{}}
        if (!visible && !includeHidden) {{
          stats.skippedHidden++;
          continue;
        }}
        var locked = isLayerLockedDesc(lDesc);
        if (locked && !unlockLocked) {{
          stats.skippedLocked++;
          continue;
        }}
        var layerId = 0;
        try {{ layerId = lDesc.getInteger(s2t("layerID")); }} catch (eId) {{ continue; }}
        jobs.push({{
          layerId: layerId,
          visible: visible,
          locked: locked,
          useUniform: (ranges.count === 1 && allSameTarget && singleTarget !== null),
          singleTarget: singleTarget,
          matchedRanges: matchedRanges
        }});
      }}

      for (var ji = 0; ji < jobs.length; ji++) {{
        var job = jobs[ji];
        var layer = null;
        var wasVisible = job.visible;
        var wasAllLocked = false;
        var wasPosLocked = false;
        var wasPxLocked = false;
        var unlockedParents = [];
        try {{
          selectLayerById(job.layerId, false);
          layer = doc.activeLayer;
          try {{ wasVisible = layer.visible; }} catch (e1) {{}}
          try {{ wasAllLocked = layer.allLocked; }} catch (e2) {{}}
          try {{ wasPosLocked = layer.positionLocked; }} catch (e3) {{}}
          try {{ wasPxLocked = layer.pixelsLocked; }} catch (e4) {{}}

          // 若父图层组被锁定，也临时解锁并在 finally 恢复
          var p = null;
          try {{ p = layer.parent; }} catch (eP) {{}}
          while (p && p.typename === "LayerSet") {{
            try {{
              if (p.allLocked) {{
                if (!unlockLocked) {{
                  stats.skippedLocked++;
                  layer = null;
                  break;
                }}
                p.allLocked = false;
                unlockedParents.push(p);
              }}
            }} catch (ePl) {{}}
            try {{ p = p.parent; }} catch (ePn) {{ break; }}
          }}
          if (!layer) {{ continue; }}

          if ((wasAllLocked || wasPosLocked || wasPxLocked) && !unlockLocked) {{
            stats.skippedLocked++;
            continue;
          }}
          if (wasAllLocked) {{ try {{ layer.allLocked = false; }} catch (eU1) {{}} }}
          if (wasPosLocked) {{ try {{ layer.positionLocked = false; }} catch (eU2) {{}} }}
          if (wasPxLocked) {{ try {{ layer.pixelsLocked = false; }} catch (eU3) {{}} }}

          var changed = 0;
          if (job.useUniform && job.singleTarget) {{
            try {{
              applyUniformFont(job.singleTarget);
              changed = job.matchedRanges;
            }} catch (eUni) {{
              var ref2 = new ActionReference();
              ref2.putIdentifier(c2t("Lyr "), job.layerId);
              var curDesc = executeActionGet(ref2).getObjectValue(s2t("textKey"));
              changed = applyMixedRanges(curDesc, resolvedList);
            }}
          }} else {{
            var ref3 = new ActionReference();
            ref3.putIdentifier(c2t("Lyr "), job.layerId);
            var curDesc2 = executeActionGet(ref3).getObjectValue(s2t("textKey"));
            changed = applyMixedRanges(curDesc2, resolvedList);
          }}
          if (changed > 0) {{
            stats.replacedLayers++;
            stats.replacedRanges += changed;
          }}
        }} catch (eJob) {{
          stats.failedLayers++;
        }} finally {{
          if (layer) {{
            if (wasPxLocked) {{ try {{ layer.pixelsLocked = true; }} catch (eR1) {{}} }}
            if (wasPosLocked) {{ try {{ layer.positionLocked = true; }} catch (eR2) {{}} }}
            if (wasAllLocked) {{ try {{ layer.allLocked = true; }} catch (eR3) {{}} }}
            if (!wasVisible) {{ try {{ if (layer.visible) {{ layer.visible = false; }} }} catch (eR4) {{}} }}
          }}
          for (var up = unlockedParents.length - 1; up >= 0; up--) {{
            try {{ unlockedParents[up].allLocked = true; }} catch (eRp) {{}}
          }}
        }}
      }}
    }};

    try {{
      doc.suspendHistory(historyLabel, "$._zfmDocReplace()");
    }} finally {{
      try {{ delete $._zfmDocReplace; }} catch (eDel) {{}}
      if (prevSelectedIds.length > 0) {{
        try {{
          selectLayerById(prevSelectedIds[0], false);
          for (var si = 1; si < prevSelectedIds.length; si++) {{
            selectLayerById(prevSelectedIds[si], true);
          }}
        }} catch (eSel) {{}}
      }}
    }}

    return toJson({{
      ok: true,
      code: "ok",
      error: "",
      docName: docName,
      replacedLayers: stats.replacedLayers,
      replacedRanges: stats.replacedRanges,
      skippedHidden: stats.skippedHidden,
      skippedLocked: stats.skippedLocked,
      failedLayers: stats.failedLayers,
      unresolvedTargets: unresolvedTargets
    }});
  }} catch (err) {{
    return toJson({{
      ok: false,
      code: "ps-error",
      error: String(err && err.message ? err.message : err)
    }});
  }}
}})();"#,
        helpers = ES3_COMMON_HELPERS,
        mappings_body = js_mappings.join(", "),
        include_hidden = if include_hidden { "true" } else { "false" },
        unlock_locked = if unlock_locked { "true" } else { "false" },
        history_label = js_string(history_label),
    )
}

/// 扫描运行中的 Photoshop 活动文档内使用的全部字体（含缺失判定与图层明细）。
pub fn scan_photoshop_document_fonts() -> Result<RawDocScanResult, String> {
    let script = build_ps_scan_script();
    let raw = adobe::run_jsx_payload(Target::Photoshop, &script, 30)?;
    serde_json::from_str::<RawDocScanResult>(&raw)
        .map_err(|e| format!("解析 Photoshop 扫描结果失败: {e} (raw: {})", raw.chars().take(160).collect::<String>()))
}

/// 在 Photoshop 中选中并定位指定 `layerID` 的文字图层。
pub fn locate_photoshop_layer(layer_id: i32) -> Result<RawLocateResult, String> {
    let script = build_ps_locate_script(layer_id);
    let raw = adobe::run_jsx_payload(Target::Photoshop, &script, 15)?;
    serde_json::from_str::<RawLocateResult>(&raw)
        .map_err(|e| format!("解析 Photoshop 图层定位结果失败: {e}"))
}

/// 在 Photoshop 活动文档中按映射表批量替换字体。
pub fn replace_photoshop_document_fonts(
    mappings: &[ReplaceMappingSpec],
    include_hidden: bool,
    unlock_locked: bool,
    history_label: &str,
) -> Result<RawDocReplaceResult, String> {
    if mappings.is_empty() {
        return Ok(RawDocReplaceResult {
            ok: true,
            code: "ok".into(),
            ..Default::default()
        });
    }
    let script = build_ps_replace_script(mappings, include_hidden, unlock_locked, history_label);
    let raw = adobe::run_jsx_payload(Target::Photoshop, &script, 60)?;
    serde_json::from_str::<RawDocReplaceResult>(&raw)
        .map_err(|e| format!("解析 Photoshop 替换结果失败: {e} (raw: {})", raw.chars().take(160).collect::<String>()))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn assert_es3_safe(script: &str) {
        assert!(!script.contains("JSON.stringify"), "Photoshop ExtendScript ES3 没有内置 JSON.stringify");
        assert!(!script.contains("=>"), "ExtendScript ES3 不支持箭头函数");
        for line in script.lines() {
            let t = line.trim_start();
            if t.starts_with("//") {
                continue;
            }
            assert!(!t.starts_with("let "), "ExtendScript ES3 不支持 let: {t}");
            assert!(!t.starts_with("const "), "ExtendScript ES3 不支持 const: {t}");
        }
    }

    #[test]
    fn scan_script_is_es3_safe_and_reads_text_style_ranges() {
        let s = build_ps_scan_script();
        assert_es3_safe(&s);
        assert!(s.contains(r#"s2t("textKey")"#));
        assert!(s.contains(r#"s2t("textStyleRange")"#));
        assert!(s.contains(r#"s2t("baseParentStyle")"#));
        assert!(s.contains(r#"s2t("smartObject")"#));
        assert!(s.contains(r#"s2t("fontPostScriptName")"#));
        assert!(s.contains("app.fonts"));
        assert!(s.contains("function toJson("));
    }

    #[test]
    fn locate_script_selects_by_layer_id_without_forcing_visible() {
        let s = build_ps_locate_script(42);
        assert_es3_safe(&s);
        assert!(s.contains(r#"ref.putIdentifier(c2t("Lyr "), 42);"#));
        assert!(s.contains(r#"desc.putBoolean(c2t("MkVs"), false);"#));
    }

    #[test]
    fn replace_script_preserves_mixed_styles_vf_weights_and_single_undo() {
        let mappings = vec![ReplaceMappingSpec {
            from_key: "MiSans-Regular".into(),
            from_ps: "MiSans-Regular".into(),
            from_family: "MiSans".into(),
            from_style: "Regular".into(),
            target: ReplaceTargetSpec {
                postscript: "SourceHanSansSC-Regular".into(),
                label: "思源黑体 Regular".into(),
                family: "Source Han Sans SC".into(),
                aliases: vec!["思源黑体 CN".into()],
                style_aliases: vec!["Regular".into(), "常规".into()],
                extra_postscripts: vec!["SourceHanSansSC_400wght".into()],
            },
        }];
        let s = build_ps_replace_script(&mappings, true, true, "替换缺失字体");
        assert_es3_safe(&s);
        assert!(s.contains("doc.suspendHistory(historyLabel"));
        assert!(s.contains("applyUniformFont"));
        assert!(s.contains("applyMixedRanges"));
        assert!(s.contains(r#"s2t("fontDesignAxes")"#));
        assert!(s.contains("unlockedParents"));
        assert!(s.contains("wasVisible"));
        assert!(s.contains("wasAllLocked"));
        assert!(s.contains("SourceHanSansSC_400wght"));
        // Strict style guard prevents VF downgrade to bare family
        assert!(!s.contains(r#"cands: ["SourceHanSansSC-Regular", "Source Han Sans SC""#));
    }

    #[test]
    fn normalize_font_key_matches_adobe_convention() {
        assert_eq!(normalize_font_key("MiSans-Regular"), normalize_font_key("MiSans Regular"));
        assert_eq!(normalize_font_key("Source_Han_Sans"), normalize_font_key("sourcehansans"));
        assert_ne!(normalize_font_key("MiSans-Regular"), normalize_font_key("MiSans-Bold"));
    }
}
