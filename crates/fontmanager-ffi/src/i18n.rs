//! 9-language i18n loader directly reusing `src/locales/*.json` with zero duplication.

use std::collections::HashMap;
use std::sync::OnceLock;

pub const SUPPORTED_LOCALES: &[(&str, &str)] = &[
    ("zh-CN", "简体中文"),
    ("zh-TW", "繁體中文"),
    ("en", "English"),
    ("ja", "日本語"),
    ("de", "Deutsch"),
    ("es", "Español"),
    ("fr", "Français"),
    ("pt-BR", "Português (BR)"),
    ("ru", "Русский"),
];

const LOCALE_SOURCES: &[(&str, &str)] = &[
    ("zh-CN", include_str!("../../../src/locales/zh-CN.json")),
    ("zh-TW", include_str!("../../../src/locales/zh-TW.json")),
    ("en", include_str!("../../../src/locales/en.json")),
    ("ja", include_str!("../../../src/locales/ja.json")),
    ("de", include_str!("../../../src/locales/de.json")),
    ("es", include_str!("../../../src/locales/es.json")),
    ("fr", include_str!("../../../src/locales/fr.json")),
    ("pt-BR", include_str!("../../../src/locales/pt-BR.json")),
    ("ru", include_str!("../../../src/locales/ru.json")),
];

fn tables() -> &'static HashMap<&'static str, HashMap<String, String>> {
    static TABLES: OnceLock<HashMap<&'static str, HashMap<String, String>>> = OnceLock::new();
    TABLES.get_or_init(|| {
        let mut out = HashMap::new();
        for &(code, raw) in LOCALE_SOURCES {
            let parsed = serde_json::from_str::<HashMap<String, String>>(raw).unwrap_or_default();
            out.insert(code, parsed);
        }
        out
    })
}

pub fn normalize_locale(raw: &str) -> &'static str {
    let clean = raw.trim();
    for &(code, _) in SUPPORTED_LOCALES {
        if code.eq_ignore_ascii_case(clean) {
            return code;
        }
    }
    let lower = clean.to_ascii_lowercase();
    if lower.starts_with("zh-tw") || lower.starts_with("zh-hk") || lower.starts_with("zh-hant") {
        "zh-TW"
    } else if lower.starts_with("zh") {
        "zh-CN"
    } else if lower.starts_with("ja") {
        "ja"
    } else if lower.starts_with("de") {
        "de"
    } else if lower.starts_with("es") {
        "es"
    } else if lower.starts_with("fr") {
        "fr"
    } else if lower.starts_with("pt") {
        "pt-BR"
    } else if lower.starts_with("ru") {
        "ru"
    } else if lower.starts_with("en") {
        "en"
    } else {
        "zh-CN"
    }
}

pub fn translate(locale: &str, key: &str) -> String {
    let norm = normalize_locale(locale);
    let map = tables();
    if let Some(val) = map.get(norm).and_then(|t| t.get(key)) {
        return val.clone();
    }
    if norm != "en" {
        if let Some(val) = map.get("en").and_then(|t| t.get(key)) {
            return val.clone();
        }
    }
    key.to_string()
}

pub fn locale_json(locale: &str) -> String {
    let norm = normalize_locale(locale);
    for &(code, raw) in LOCALE_SOURCES {
        if code == norm {
            return raw.to_string();
        }
    }
    LOCALE_SOURCES[0].1.to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn loads_all_nine_locales_cleanly() {
        for &(code, _) in SUPPORTED_LOCALES {
            let map = tables().get(code).expect("locale table exists");
            assert!(
                map.len() > 200,
                "locale {code} unexpectedly small ({} keys)",
                map.len()
            );
        }
        assert_ne!(translate("zh-CN", "about.appRepo"), "about.appRepo");
        assert_ne!(translate("en", "about.appRepo"), "about.appRepo");
        assert_eq!(normalize_locale("zh-Hant"), "zh-TW");
    }
}
