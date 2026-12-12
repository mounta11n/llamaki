//! Drives a Lua picker plugin against a fake `llamaki` global, pressing
//! scripted keys, so its key handling is tested without a terminal.

use mlua::{Function, Lua};

pub(crate) const DOWN: &str = "<Down>";
pub(crate) const UP: &str = "<Up>";
pub(crate) const PAGE_DOWN: &str = "<PageDown>";
pub(crate) const ESC: &str = "<Esc>";

/// The namespace the bundled helpers are stored under; the fake `require`
/// answers to [`LLAMAKI_PREFIX`] for each of them too.
const MAKI_PREFIX: &str = "maki.";
const LLAMAKI_PREFIX: &str = "llamaki.";
const PICKER_LIBS: [(&str, &str); 4] = [
    (
        "maki.list_nav",
        include_str!("../../../../plugins/lib/llamaki/list_nav.lua"),
    ),
    (
        "maki.text_input",
        include_str!("../../../../plugins/lib/llamaki/text_input.lua"),
    ),
    (
        "maki.color",
        include_str!("../../../../plugins/lib/llamaki/color.lua"),
    ),
    (
        "maki.list_picker",
        include_str!("../../../../plugins/lib/llamaki/list_picker.lua"),
    ),
];
const PICKER_PRELUDE: &str = "
    local modules = {}
    function require(name) return assert(modules[name], name) end
    function install_module(name, source) modules[name] = assert(loadstring(source))() end
    function fake_win(keys)
        local win = {width = 80, height = 20}
        function win:set_config(_) end
        function win:set_cursor(_) end
        function win:close() end
        function win:recv(_)
            return {type = 'key', key = assert(table.remove(keys, 1), 'picker did not close')}
        end
        return win
    end
";

/// Installs the shared picker libraries and {modules} behind a fake
/// `require`, runs {fake_maki} to define the global, then loads
/// {plugin}. `fake_win(picker_keys)` hands {fake_maki} a window that
/// answers {keys} in order and fails once they run out.
pub(crate) fn load_picker(
    lua: &Lua,
    keys: &[&str],
    fake_maki: &str,
    modules: &[(&str, &str)],
    plugin: &str,
) {
    let globals = lua.globals();
    globals
        .set(
            "picker_keys",
            lua.create_sequence_from(keys.iter().copied()).unwrap(),
        )
        .unwrap();
    lua.load(PICKER_PRELUDE).exec().unwrap();
    lua.load(fake_maki).exec().unwrap();
    let install: Function = globals.get("install_module").unwrap();
    // The fake `require` has no aliases, so a shared module answers to both
    // namespaces it can be asked for by.
    for (name, source) in PICKER_LIBS.iter().chain(modules) {
        if let Some(rest) = name.strip_prefix(MAKI_PREFIX) {
            let primary = format!("{LLAMAKI_PREFIX}{rest}");
            install.call::<()>((primary.as_str(), *source)).unwrap();
        }
        install.call::<()>((*name, *source)).unwrap();
    }
    lua.load(plugin).exec().unwrap();
}
