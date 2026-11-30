//! ember-gen: render theme/palette.toml into every config that needs colour.
//!
//! Templates live in theme/templates/, the template → output map in
//! theme/targets.toml. Placeholders are `{{ token }}` or `{{ token | filter[:arg] }}`;
//! tokens are the keys of [colors] and [ansi], plus `meta.<key>` for plain strings.
//!
//!   ember-gen            write every output that changed
//!   ember-gen --check    exit 1 if any output differs from its template (drift or hand edit)
//!   ember-gen --root DIR repo root (default: two levels above this crate)

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::ExitCode;

const BEGIN: &str = "ember:begin";
const END: &str = "ember:end";

#[derive(Clone, Copy)]
struct Rgb(u8, u8, u8);

impl Rgb {
    fn parse(s: &str) -> Result<Rgb, String> {
        let h = s.strip_prefix('#').ok_or_else(|| format!("{s:?}: colours start with #"))?;
        if h.len() != 6 || !h.bytes().all(|b| b.is_ascii_hexdigit()) {
            return Err(format!("{s:?}: expected #rrggbb"));
        }
        let c = |i| u8::from_str_radix(&h[i..i + 2], 16).unwrap();
        Ok(Rgb(c(0), c(2), c(4)))
    }

    fn bare(self) -> String {
        format!("{:02x}{:02x}{:02x}", self.0, self.1, self.2)
    }
}

enum Value {
    Color(Rgb),
    Text(String),
}

struct Palette(BTreeMap<String, Value>);

impl Palette {
    fn load(path: &Path) -> Result<Palette, String> {
        let src = fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
        let doc: toml::Table = src.parse().map_err(|e| format!("{}: {e}", path.display()))?;
        let mut map = BTreeMap::new();
        for (section, table) in &doc {
            // [check] holds the accent rules, not tokens
            if section == "check" {
                continue;
            }
            let table = table.as_table().ok_or_else(|| format!("[{section}] must be a table"))?;
            for (key, v) in table {
                // Arrays become indexed tokens: wallpaper.sky.0, wallpaper.sky.1, …
                let items: Vec<(String, &toml::Value)> = match v.as_array() {
                    Some(a) => a.iter().enumerate().map(|(i, x)| (format!("{key}.{i}"), x)).collect(),
                    None => vec![(key.clone(), v)],
                };
                for (key, v) in items {
                    let s = v.as_str().ok_or_else(|| format!("{section}.{key} must be a string"))?;
                    let (name, value) = match section.as_str() {
                        "colors" | "ansi" => (key.clone(), Value::Color(Rgb::parse(s).map_err(|e| format!("{section}.{key}: {e}"))?)),
                        // Other sections: hex strings are colours (filters work), the rest text
                        _ => (format!("{section}.{key}"), Rgb::parse(s).map_or_else(|_| Value::Text(s.to_string()), Value::Color)),
                    };
                    if map.insert(name.clone(), value).is_some() {
                        return Err(format!("token {name} is defined twice"));
                    }
                }
            }
        }
        Ok(Palette(map))
    }

    fn render(&self, expr: &str) -> Result<String, String> {
        let (token, filter) = match expr.split_once('|') {
            Some((t, f)) => (t.trim(), Some(f.trim())),
            None => (expr.trim(), None),
        };
        let value = self.0.get(token).ok_or_else(|| format!("unknown token {token:?}"))?;
        let c = match value {
            Value::Text(s) if filter.is_none() => return Ok(s.clone()),
            Value::Text(_) => return Err(format!("{token} is text; filters only apply to colours")),
            Value::Color(c) => *c,
        };
        let (name, arg) = match filter {
            Some(f) => match f.split_once(':') {
                Some((n, a)) => (n.trim(), Some(a.trim())),
                None => (f, None),
            },
            None => ("hex", None),
        };
        let alpha_hex = |a: Option<&str>| -> Result<String, String> {
            let a = a.ok_or_else(|| format!("{name} needs an alpha, e.g. {name}:ee"))?;
            if a.len() == 2 && a.bytes().all(|b| b.is_ascii_hexdigit()) {
                Ok(a.to_ascii_lowercase())
            } else {
                Err(format!("{name}:{a}: alpha is two hex digits"))
            }
        };
        Ok(match (name, arg) {
            ("hex", None) => format!("#{}", c.bare()),
            ("bare", None) => c.bare(),
            ("rgb", None) => format!("{}, {}, {}", c.0, c.1, c.2),
            // CSS rgba(r, g, b, a) with a as 0..1
            ("rgba", Some(a)) => {
                let f: f32 = a.parse().map_err(|_| format!("rgba:{a}: alpha is 0..1"))?;
                format!("rgba({}, {}, {}, {f})", c.0, c.1, c.2)
            }
            ("hexa", a) => format!("#{}{}", c.bare(), alpha_hex(a)?),
            ("hypr", None) => format!("rgb({})", c.bare()),
            ("hypr", a) => format!("rgba({}{})", c.bare(), alpha_hex(a)?),
            // mix:<token>:<amount>: this colour laid over <token> at <amount> (0..1), as #rrggbb.
            // For tints the palette doesn't name, e.g. a diff background {{ green | mix:base:0.2 }}
            ("mix", Some(a)) => {
                let (other, amount) = a.split_once(':').ok_or_else(|| format!("mix:{a}: expected mix:<token>:<0..1>"))?;
                let amount: f32 = amount.trim().parse().map_err(|_| format!("mix:{a}: amount is 0..1"))?;
                let o = match self.0.get(other.trim()) {
                    Some(Value::Color(o)) => *o,
                    _ => return Err(format!("mix: {other:?} is not a colour token")),
                };
                let ch = |x: u8, y: u8| (x as f32 * amount + y as f32 * (1.0 - amount)).round() as u8;
                format!("#{}", Rgb(ch(c.0, o.0), ch(c.1, o.1), ch(c.2, o.2)).bare())
            }
            _ => return Err(format!("unknown filter {:?}", filter.unwrap_or(""))),
        })
    }

    fn fill(&self, template: &str) -> Result<String, String> {
        let mut out = String::with_capacity(template.len());
        let mut rest = template;
        while let Some(start) = rest.find("{{") {
            out.push_str(&rest[..start]);
            let after = &rest[start + 2..];
            let end = after.find("}}").ok_or("unclosed {{")?;
            out.push_str(&self.render(&after[..end])?);
            rest = &after[end + 2..];
        }
        out.push_str(rest);
        Ok(out)
    }
}

impl Rgb {
    /// WCAG relative luminance.
    fn luminance(self) -> f64 {
        let (r, g, b) = self.linear();
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    fn linear(self) -> (f64, f64, f64) {
        let f = |c: u8| {
            let c = c as f64 / 255.0;
            if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) }
        };
        (f(self.0), f(self.1), f(self.2))
    }

    fn contrast(self, other: Rgb) -> f64 {
        let (a, b) = (self.luminance(), other.luminance());
        (a.max(b) + 0.05) / (a.min(b) + 0.05)
    }

    /// CIE LCh(uv) chroma, D65.
    fn chroma(self) -> f64 {
        let (r, g, b) = self.linear();
        let x = 0.4124 * r + 0.3576 * g + 0.1805 * b;
        let y = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        let z = 0.0193 * r + 0.1192 * g + 0.9505 * b;
        let d = x + 15.0 * y + 3.0 * z;
        if d == 0.0 {
            return 0.0;
        }
        let l = if y > 0.008856 { 116.0 * y.cbrt() - 16.0 } else { 903.3 * y };
        let (u, v) = (13.0 * l * (4.0 * x / d - 0.19784), 13.0 * l * (9.0 * y / d - 0.46834));
        u.hypot(v)
    }
}

/// Enforce palette.toml [check]: every listed accent keeps min_contrast and
/// min_chroma against the `against` token. A failing palette writes nothing.
fn check_accents(path: &Path, palette: &Palette) -> Result<(), String> {
    let src = fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
    let doc: toml::Table = src.parse().map_err(|e| format!("{}: {e}", path.display()))?;
    let Some(check) = doc.get("check").and_then(|c| c.as_table()) else { return Ok(()) };
    let num = |k: &str| check.get(k).and_then(|v| v.as_float().or(v.as_integer().map(|i| i as f64)));
    let color = |name: &str| match palette.0.get(name) {
        Some(Value::Color(c)) => Ok(*c),
        _ => Err(format!("[check]: {name:?} is not a colour token")),
    };
    let bg = color(check.get("against").and_then(|v| v.as_str()).ok_or("[check] needs `against`")?)?;
    let (min_contrast, min_chroma) = (num("min_contrast").unwrap_or(0.0), num("min_chroma").unwrap_or(0.0));
    let mut bad = Vec::new();
    for name in check.get("accents").and_then(|v| v.as_array()).into_iter().flatten() {
        let name = name.as_str().ok_or("[check] accents are token names")?;
        let c = color(name)?;
        let (cr, ch) = (c.contrast(bg), c.chroma());
        if cr < min_contrast || ch < min_chroma {
            bad.push(format!("  {name} #{}: contrast {cr:.2} (min {min_contrast}), chroma {ch:.1} (min {min_chroma})", c.bare()));
        }
    }
    if bad.is_empty() { Ok(()) } else { Err(format!("accents fail [check]:\n{}", bad.join("\n"))) }
}

struct Target {
    template: String,
    output: String,
    comment: String,
    region: bool,
}

fn load_targets(path: &Path) -> Result<Vec<Target>, String> {
    let src = fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
    let doc: toml::Table = src.parse().map_err(|e| format!("{}: {e}", path.display()))?;
    let list = doc.get("target").and_then(|t| t.as_array()).ok_or("targets.toml needs [[target]] entries")?;
    list.iter()
        .map(|t| {
            let s = |k: &str| t.get(k).and_then(|v| v.as_str()).map(str::to_string);
            Ok(Target {
                template: s("template").ok_or("target without template")?,
                output: s("output").ok_or("target without output")?,
                comment: s("comment").unwrap_or_default(),
                region: t.get("region").and_then(|v| v.as_bool()).unwrap_or(false),
            })
        })
        .collect()
}

/// The full text the output file should contain.
fn expected(root: &Path, palette: &Palette, t: &Target) -> Result<String, String> {
    let tpl_path = root.join("theme/templates").join(&t.template);
    let tpl = fs::read_to_string(&tpl_path).map_err(|e| format!("{}: {e}", tpl_path.display()))?;
    let body = palette.fill(&tpl).map_err(|e| format!("{}: {e}", t.template))?;
    let c = &t.comment;
    // Block comments ("/*") need closing
    let close = if c == "/*" { " */" } else { "" };
    let header = format!("{c} generated by theme/gen from theme/palette.toml (template: theme/templates/{}); edit those, not this{close}", t.template);

    if !t.region {
        return Ok(if c.is_empty() { body } else { format!("{header}\n{body}") });
    }
    // Region mode: keep the hand-written file, swap only the marked block
    let out_path = root.join(&t.output);
    let current = fs::read_to_string(&out_path).map_err(|e| format!("{}: {e}", out_path.display()))?;
    let begin = format!("{c} {BEGIN}");
    let end = format!("{c} {END}");
    let b = current.find(&begin).ok_or_else(|| format!("{}: missing `{begin}` marker", t.output))?;
    let line_end = current[b..].find('\n').map_or(current.len(), |i| b + i + 1);
    let e = current[line_end..].find(&end).ok_or_else(|| format!("{}: missing `{end}` marker", t.output))? + line_end;
    Ok(format!("{}{header}\n{body}{}", &current[..line_end], &current[e..]))
}

fn main() -> ExitCode {
    let mut args = std::env::args().skip(1);
    let mut check = false;
    let mut root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..");
    while let Some(a) = args.next() {
        match a.as_str() {
            "--check" => check = true,
            "--root" => root = args.next().map(PathBuf::from).unwrap_or(root),
            "-h" | "--help" => {
                println!("usage: ember-gen [--check] [--root DIR]");
                return ExitCode::SUCCESS;
            }
            _ => {
                eprintln!("ember-gen: unknown argument {a:?}");
                return ExitCode::from(2);
            }
        }
    }
    match run(&root, check) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::FAILURE,
        Err(e) => {
            eprintln!("ember-gen: {e}");
            ExitCode::from(2)
        }
    }
}

fn run(root: &Path, check: bool) -> Result<bool, String> {
    let palette = Palette::load(&root.join("theme/palette.toml"))?;
    check_accents(&root.join("theme/palette.toml"), &palette)?;
    let targets = load_targets(&root.join("theme/targets.toml"))?;
    // render everything first so a bad template leaves no half-themed tree
    let mut stale = Vec::new();
    for t in &targets {
        let want = expected(root, &palette, t)?;
        let path = root.join(&t.output);
        if fs::read_to_string(&path).ok().as_deref() != Some(want.as_str()) {
            stale.push((t, path, want));
        }
    }
    let clean = stale.is_empty();
    for (t, path, want) in &stale {
        if check {
            println!("stale  {}", t.output);
            continue;
        }
        if let Some(dir) = path.parent() {
            fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
        }
        // rename over the old file so a reader never sees a partial write
        let tmp = path.with_extension("ember-tmp");
        let err = |e: std::io::Error| format!("{}: {e}", path.display());
        fs::write(&tmp, want).map_err(err)?;
        if let Ok(meta) = fs::metadata(path) {
            fs::set_permissions(&tmp, meta.permissions()).map_err(err)?;
        }
        fs::rename(&tmp, path).map_err(err)?;
        println!("wrote  {}", t.output);
    }
    if check && clean {
        println!("all {} outputs match theme/palette.toml", targets.len());
    }
    Ok(clean)
}
