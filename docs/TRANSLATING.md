# Translating FontManager-Qt

All interface text lives in one JSON file per language under [`crates/fontmanager-ffi/locales/`](../crates/fontmanager-ffi/locales). Adding a language or refining an awkward phrase only requires editing JSON files — no QML or C++ changes are needed for existing languages.

Thank you for helping! A translation that reads naturally to native speakers is worth far more than a literal word-for-word translation.

**You do not have to write code to help:**
1. **Open a pull request** editing the JSON file for your language.
2. **Or open an issue** with the key, current text, and your suggested wording (screenshots are especially helpful for truncation or alignment issues).

Currently shipping (9 locales):
`简体中文 (zh-CN)`, `繁體中文 (zh-TW)`, `English (en)`, `日本語 (ja)`, `Deutsch (de)`, `Español (es)`, `Français (fr)`, `Português (BR) (pt-BR)`, `Русский (ru)`.

---

## Improving an Existing Language

1. Open the file for your language, e.g. `crates/fontmanager-ffi/locales/ja.json`.
2. Edit only the translated value on the right-hand side of `:`. Keep the key on the left unchanged.
3. Run `cargo test --workspace --lib` (optional if editing on GitHub) and open a pull request.

---

## Adding a New Language

1. Copy `crates/fontmanager-ffi/locales/en.json` to `crates/fontmanager-ffi/locales/<code>.json`, where `<code>` is a BCP-47 tag (e.g. `ko`, `it`, `pl`, `tr`).
2. Translate the values cleanly and idiomatically. Any missing key automatically falls back to `en.json` at runtime, though complete translations are preferred so CI contract checks pass.
3. Register the locale in [`crates/fontmanager-ffi/src/i18n.rs`](../crates/fontmanager-ffi/src/i18n.rs):
   - Add `("<code>", "<Endonym>")` to `SUPPORTED_LOCALES` (use the language's own name, e.g. `"한국어"`, `"Italiano"`).
   - Add `("<code>", include_str!("../locales/<code>.json"))` to `LOCALE_SOURCES`.
   - Add a matching prefix rule in `normalize_locale()`.
4. Run `cargo test --workspace --lib` to verify JSON parsing and key coverage.

---

## Translation Guidelines

- **Translate idiomatically for the target region and typography domain**:
  - Use authentic regional software terminology (e.g., `zh-TW` uses 繁體中文慣用語 such as `字型`、`啟用`、`停用`、`檢視`、`偏好設定`, not mainland `zh-CN` terms converted character-by-character).
  - Avoid rigid literal translations in Japanese, German, French, Spanish, Portuguese, and Russian — match native desktop app phrasing.
- **Keep `{placeholders}` intact**:
  - Runtime variables like `{count}`, `{name}`, `{ver}`, `{dir}` must keep their exact key names (validated automatically across all 9 locales for all `qt.*` keys). You may reorder them freely to fit natural grammar.
- **Plural forms (`Theme.tp`)**:
  - Pluralized keys use CLDR category suffixes (`<base>_one`, `<base>_few`, `<base>_many`, `<base>_other`):
    - All 9 locales must define `<base>_other`;
    - `en`, `de`, `es`, `fr`, `pt-BR`, and `ru` must also define `<base>_one`;
    - `ru` must additionally define `<base>_few` and `<base>_many`.
- **Sample preview text (`qt.sample.default`)**:
  - `qt.sample.default` is the default specimen preview text shown in the font preview views. Use a natural, culturally appropriate pangram or typography sample for your language.
- **Do not translate technical terms & proper nouns**:
  - Keep `FontManager`, `FontManager-Qt`, `Qt 6`, `Rust`, `MCP`, `OpenType`, `PostScript`, `SHA-256`, `OTF`, `TTF`, `WOFF`, `WOFF2`, `VAR`, and URLs untranslated.
- **Keep UI labels concise**:
  - Buttons, tabs, and toolbar pills have limited horizontal space. Prefer concise phrasing so labels do not clip or wrap awkwardly.

---

## Verifying Your Changes

```powershell
# Validates JSON syntax for all locales and runs inv_15_qml_i18n_keys_exist_in_all_locales:
# - Every QML Theme.t(...) key and Theme.tp(...) CLDR plural suffix exists and is non-empty across all 9 locales
# - Every C++ QStringLiteral("qt.*") key (tray menus & backend toasts) exists across all 9 locales
# - All qt.* keys share identical {placeholder} sets across all 9 locales
cargo test --workspace --lib
```

To preview your translation live in the app, build `qt-ui` and switch languages in **Settings → General → Language** (takes effect immediately without restarting).
