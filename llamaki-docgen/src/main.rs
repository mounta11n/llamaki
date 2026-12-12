mod gen_commands;
mod gen_config;
mod gen_folder_trust;
mod gen_keybindings;
mod gen_lua_api;
mod gen_luau;
mod gen_plugins;
mod gen_providers;
mod gen_tools;
mod lua_util;

use std::collections::BTreeSet;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::thread;

use tokio::runtime::Runtime;

const CONTENT_DIR: &str = "site/docs/content";
const DEFINITIONS_PATH: &str = "plugins/llamaki.d.luau";
const LEGACY_DEFINITIONS_PATH: &str = "plugins/maki.d.luau";
const FALLIBLE_PATH: &str = "plugins/lint/dropped_maki_error/fallible.luau";

type Page = (&'static str, fn() -> String);

/// One entry per generated page. Every generator is a slow, self-contained
/// string build (it boots a Lua host, walks the tool registry, and so on), so
/// they each get a thread.
const PAGES: [Page; 8] = [
    ("tools", gen_tools::generate),
    ("plugins", gen_plugins::generate),
    ("providers", gen_providers::generate),
    ("configuration", gen_config::generate),
    ("lua-api", gen_lua_api::generate),
    ("keybindings", gen_keybindings::generate),
    ("commands", gen_commands::generate),
    ("folder-trust", gen_folder_trust::generate),
];

/// Every path below is relative to the repo root, which is this crate's
/// parent dir: the CWD is wherever `cargo run` was invoked from.
fn repo_path(relative: &str) -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .expect("llamaki-docgen lives inside the workspace")
        .join(relative)
}

/// The path as the repo-relative one the user knows.
fn display(path: &Path) -> String {
    path.strip_prefix(repo_path(""))
        .unwrap_or(path)
        .display()
        .to_string()
}

fn page_path(section: &str) -> PathBuf {
    repo_path(CONTENT_DIR).join(section).join("_index.md")
}

fn write_file(path: &Path, content: &str) {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).unwrap();
    }
    fs::write(path, content).unwrap();
    println!("wrote {}", path.display());
}

fn check_file(path: &Path, expected: &str) -> bool {
    match fs::read_to_string(path) {
        Ok(existing) if existing == expected => {
            println!("ok {}", display(path));
            true
        }
        Ok(_) => {
            println!("mismatch {}", display(path));
            false
        }
        Err(_) => {
            println!("missing {}", display(path));
            false
        }
    }
}

/// A Markdown link into another page of the site, `](/docs/<section>/#<id>)`.
const DOC_LINK_PREFIX: &str = "](/docs/";
const ANCHOR_PREFIX: &str = "{#";

/// Links between pages, checked so a rename that moves a heading fails
/// `gen-docs-check` instead of the website.
///
/// `generated` carries the pages built this run, hand-written ones are read
/// from disk: a generated page may link into a hand-written section and back.
///
/// A page's ids are its explicit `{#id}`s, plus the tail of every `##`/`###`
/// heading, which the site falls back to when a heading carries no id.
fn broken_page_anchors(generated: &[(PathBuf, String)]) -> Vec<String> {
    let pages: Vec<(PathBuf, String)> = generated
        .iter()
        .cloned()
        .chain(hand_written_pages(generated))
        .collect();
    broken_page_anchors_in(&pages)
}

/// `pages` is every page of the site: the generated ones and the hand-written
/// ones. A page's ids are its explicit `{#id}`s plus the site's slug for every
/// `##`/`###`/`####` heading.
fn broken_page_anchors_in(pages: &[(PathBuf, String)]) -> Vec<String> {
    let anchors: Vec<(String, BTreeSet<String>)> = pages
        .iter()
        .map(|(path, body)| (section_name(path), page_anchors(body)))
        .collect();
    let mut broken = Vec::new();
    for (path, body) in pages {
        for (section, id) in page_links(body) {
            let Some((_, ids)) = anchors.iter().find(|(name, _)| name == section) else {
                continue;
            };
            if !ids.contains(id) {
                broken.push(format!("{} -> /docs/{section}/#{id}", display(path)));
            }
        }
    }
    broken
}

/// The URL section a page's `_index.md` lives under.
fn section_name(path: &Path) -> String {
    path.parent()
        .and_then(Path::file_name)
        .and_then(|name| name.to_str())
        .unwrap_or_default()
        .to_owned()
}

/// Every hand-written page beside the generated ones, as `(<path>, <body>)`.
/// A page that cannot be read fails the check: a silently skipped page would
/// let its links rot.
fn hand_written_pages(generated: &[(PathBuf, String)]) -> Vec<(PathBuf, String)> {
    let content_dir = repo_path(CONTENT_DIR);
    let entries = fs::read_dir(&content_dir).unwrap_or_else(|error| {
        panic!("failed to read {}: {error}", display(&content_dir));
    });
    entries
        .map(|entry| {
            entry
                .expect("failed to read a content dir entry")
                .path()
                .join("_index.md")
        })
        .filter(|path| path.exists())
        .filter(|path| !generated.iter().any(|(generated, _)| generated == path))
        .map(|path| {
            let body = fs::read_to_string(&path).unwrap_or_else(|error| {
                panic!("failed to read {}: {error}", display(&path));
            });
            (path, body)
        })
        .collect()
}

/// Every `](/docs/<section>/#<id>)` in `body`, as `(<section>, <id>)`.
fn page_links(body: &str) -> Vec<(&str, &str)> {
    body.match_indices("/#")
        .filter_map(|(hash, _)| {
            let start = body[..hash].rfind(DOC_LINK_PREFIX)?;
            let rest = body[start + DOC_LINK_PREFIX.len()..hash].trim_end_matches('/');
            let id = body[hash + 2..].split(')').next()?;
            Some((rest, id))
        })
        .collect()
}

fn page_anchors(body: &str) -> BTreeSet<String> {
    let ids = body
        .match_indices(ANCHOR_PREFIX)
        .filter_map(|(at, _)| body[at + ANCHOR_PREFIX.len()..].split_once('}'));
    ids.map(|(id, _)| id.to_owned())
        .chain(headings(body).map(|(heading, _)| slug(heading)))
        .collect()
}

/// Every `##`/`###`/`####` heading, as `(<text>, <explicit id>)`.
fn headings(body: &str) -> impl Iterator<Item = (&str, Option<&str>)> {
    body.lines()
        .filter(|line| {
            let level = line.chars().take_while(|&ch| ch == '#').count();
            (2..=4).contains(&level) && line[level..].starts_with(' ')
        })
        .map(|line| {
            let heading = line.trim_start_matches('#').trim();
            match heading.rsplit_once(ANCHOR_PREFIX) {
                Some((text, rest)) => (text.trim_end(), rest.split('}').next()),
                None => (heading, None),
            }
        })
}

/// The id the site gives a heading that carries none: lowercased alphanumerics
/// plus `_` and `-`, every other character dropped, spaces joined with `-`.
fn slug(heading: &str) -> String {
    heading
        .to_lowercase()
        .chars()
        .filter_map(|ch| match ch {
            ' ' => Some('-'),
            ch if ch.is_alphanumeric() || matches!(ch, '_' | '-') => Some(ch),
            _ => None,
        })
        .collect()
}

fn main() -> ExitCode {
    let check = std::env::args().any(|a| a == "--check");
    // The plugin hosts the pages load run on it, one per generator thread.
    let runtime = Runtime::new().expect("failed to start the async runtime");
    let _guard = runtime.enter();

    let mut outputs = Vec::from(thread::scope(|scope| {
        let running = PAGES.map(|(section, generate)| {
            let runtime = &runtime;
            let page = scope.spawn(move || {
                let _guard = runtime.enter();
                generate()
            });
            (page_path(section), page)
        });
        running.map(|(path, page)| (path, page.join().unwrap()))
    }));
    let pages = outputs.len();
    outputs.push((repo_path(DEFINITIONS_PATH), gen_luau::generate()));
    outputs.push((repo_path(LEGACY_DEFINITIONS_PATH), gen_luau::legacy()));
    outputs.push((repo_path(FALLIBLE_PATH), gen_luau::fallible()));
    let broken = broken_page_anchors(&outputs[..pages]);
    if !check {
        for (path, content) in &outputs {
            write_file(path, content);
        }
        return ExitCode::SUCCESS;
    }
    let mut failures = broken.len();
    for line in &broken {
        eprintln!("broken anchor {line}");
    }
    failures += outputs
        .iter()
        .filter(|(path, content)| !check_file(path, content))
        .count();
    if failures > 0 {
        eprintln!("docs out of date, run `just gen-docs` to update");
        ExitCode::FAILURE
    } else {
        ExitCode::SUCCESS
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const PAGE: &str = "tools/_index.md";
    const LINK: &str = "](/docs/tools/#there)";

    fn page(link: &str) -> Vec<(PathBuf, String)> {
        vec![(PAGE.into(), format!("{{#there}} see [There]{link}\n"))]
    }

    #[test]
    fn a_link_to_an_existing_anchor_passes() {
        assert!(broken_page_anchors_in(&page(LINK)).is_empty());
    }

    #[test]
    fn a_link_to_a_missing_anchor_is_reported() {
        let broken = broken_page_anchors_in(&page("](/docs/tools/#gone)"));

        assert_eq!(broken, [format!("{PAGE} -> /docs/tools/#gone")]);
    }

    #[test_case::test_case("Plugin egress: net_hosts", "plugin-egress-net_hosts")]
    #[test_case::test_case("plugins.bash", "pluginsbash")]
    #[test_case::test_case("Flags by run path", "flags-by-run-path")]
    #[test_case::test_case("Shared flags (detail)", "shared-flags-detail")]
    fn a_heading_slugs_the_way_the_site_does(heading: &str, expected: &str) {
        assert_eq!(slug(heading), expected);
    }

    #[test]
    fn a_heading_with_an_explicit_id_is_found_by_that_id_alone() {
        let body = "## Rules {#rules}\n### Composing keys\n";
        let ids = page_anchors(body);

        assert!(ids.contains("rules"));
        assert!(ids.contains("composing-keys"));
        assert!(!ids.contains("#rules"));
    }
}
