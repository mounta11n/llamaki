use std::path::Path;
use std::sync::Arc;

use llamaki_agent::tools::ToolRegistry;
use llamaki_lua::PluginHost;

const SPEC_FILE: &str = "tests/spec.lua";

const PLUGINS_ROOT: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/../plugins");

/// A spec `require`s the modules of the plugin it covers, so it loads from
/// inside that plugin's own directory: the embedded one for a bundled plugin,
/// the checkout for `lib`, which never loads on its own.
fn plugin_path(plugin: &str) -> std::path::PathBuf {
    Path::new(PLUGINS_ROOT).join(plugin)
}

const PLUGINS: [&str; 13] = [
    "completion",
    "edit",
    "index",
    "lib",
    "list",
    "memory",
    "question",
    "skill",
    "task",
    "thinking",
    "view_image",
    "websearch",
    "write",
];

#[test]
fn every_plugin_spec_passes() {
    for plugin in PLUGINS {
        let reg = Arc::new(ToolRegistry::new());
        let host = PluginHost::new(Arc::clone(&reg)).unwrap();
        host.load_plugin_file_as(&plugin_path(plugin).join(SPEC_FILE), plugin)
            .unwrap_or_else(|e| panic!("{plugin} spec failed:\n{e}"));
    }
}

/// During the rename the global answers to both names, as the same table, so
/// old plugins and user configs keep working next to new `llamaki` code.
#[test]
fn the_global_answers_to_both_names() {
    let reg = Arc::new(ToolRegistry::new());
    let host = PluginHost::new(reg).unwrap();
    host.load_source(
        "alias_spec",
        "assert(llamaki == maki, 'the alias must be the same table')\n\
         assert(type(llamaki.api) == 'table')\n\
         assert(llamaki.version == maki.version)",
    )
    .unwrap();
}
