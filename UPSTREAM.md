# Upstream and releases

llamaki is Yazan's standalone fork of [tontinton/maki](https://github.com/tontinton/maki).
It has its own name, its own version line and its own release channel. It is not
a contribution branch, and nothing here is meant to become an upstream PR.

## Fork point

- Upstream base: maki **0.7.4**, commit `86dcaac7fbe8503999213bd15a8d4d68594c85c9`.
- Own version line starts at **0.1.0** (`Cargo.toml`, `workspace.package.version`).
- `origin` = `mounta11n/llamaki` (own repo, formerly `mounta11n/maki`; GitHub
  redirects the old URL). `upstream` = `tontinton/maki`.
- `custom` is the GitHub default branch. `origin/main` mirrors upstream and stays
  untouched. Work happens on `custom`, releases are tagged from `custom`.

## Upstream sync policy

Selective, not a merge. Once a month, or right away when a provider breaks:

```sh
git fetch upstream
git log --oneline <last-sync-sha>..upstream/main
```

- **Take** (cherry-pick `-x`, so the upstream SHA stays in the message): fixes in
  `llamaki-providers` (API changes, auth), security fixes, agent-loop and storage
  bug fixes.
- **Skip**: UI/layout/theme changes. The status bar, tool rows and thinking
  blocks are deliberately different here; taking upstream's side in a conflict
  silently deletes fork behavior. Expect conflicts in
  `llamaki-ui/src/components/status_bar.rs`, `tool_display.rs`, `theme.rs`,
  `llamaki-config/src/lib.rs` and the generated docs.
- Record the last reviewed upstream SHA here after each sync, and note skipped
  commits that are worth a second look.

Last reviewed upstream SHA: `ebe6ca2fa307a4a1cedac18908b01fefba70f20b`.

Skipped for a second look:

- `065a7532` (MCP image results): needs a serde/API-compatible fork design.
- `092ad4c8` (monty 1.7 and `WriteBytesAt`): take with the next deliberate monty bump.
- `7c625b5a` (provider-wide usage accounting): check the session-format invariant first.
- `37b9eaf8` (Go declaration names): currently entangled in the large index query refactor.
- `fs-state-guard` (closed, unmerged WIP): design reference only for protecting
  auth/state dirs; port deliberately for both llamaki/maki paths, never wholesale.
- Bedrock: #1397's AWS SDK auth was reverted by #1476. Do not resurrect
  `bedrock-sdk-auth` without a new upstream decision.

Open PRs deliberately deferred to separate batches: #1871 (persistent code
execution), #1853 (worktree trust), #1860 (list sizes), #1599 (pulldown-cmark),
and #1566 (Codex import).

## Releases

Self-update (`maki update`, `llamaki update` once renamed) reads the latest
GitHub release of **mounta11n/llamaki**, never upstream. The installer comes
from `raw.githubusercontent.com/mounta11n/llamaki/custom/`, not from maki.sh.

```sh
# 1. bump workspace.package.version in Cargo.toml
# 2. cargo metadata --format-version 1 > /dev/null   # refreshes Cargo.lock
# 3. commit, then:
git tag vX.Y.Z
git push origin custom vX.Y.Z
```

The release workflow refuses tags that do not match the Cargo version, builds
musl/macOS/Windows/BSD assets and publishes `sha256sums.txt`. Both installers
verify the downloaded archive against that file before unpacking. Normal release
tags stay plain `X.Y.Z`. The update check uses SemVer precedence, including
prereleases and ignoring build metadata. `/releases/latest` remains the stable
channel; there is no automatic prerelease channel.

Two fork gotchas, both handled once:

- The fork inherited all 83 upstream tags (`v0.1.0`…`v0.7.4`), which would
  collide with our own version line. They were deleted on origin and locally;
  upstream keeps its own. Run `git config remote.upstream.tagOpt --no-tags` once
  and keep `--no-tags` on manual fetches so they do not come back.
- GitHub forks run no Actions until the owner clicks **"I understand my
  workflows, go ahead and enable them"** once in the Actions tab
  (https://github.com/mounta11n/llamaki/actions). There is no API for that
  click. Until then a tag push triggers nothing; re-push the tag afterwards.

## Rename roadmap (maki → llamaki)

1. Done: own version line, own update channel, tag/version check.
2. Done: identity. Binary `llamaki`, config/state dirs with legacy fallback
   (existing maki dirs keep being used, nothing moves), `.llamaki/` with
   `.maki/` dual-read and a deny-only-tightens permission merge, Lua global
   under both names, `LLAMAKI_*` env with `MAKI_*` fallback, splash/docs/README.
   Provider identifiers (`originator=maki`, xAI client id, Copilot editor
   version, referers) and OTel metric/event names intentionally unchanged.
   The README banner and static website were migrated separately from this step;
   the generated lua-api/`maki.d.luau` names moved in step 3.
3. Done: crates and the Lua surface. Crate dirs and package names are
   `llamaki-*` (`llamaki-lua`, `llamaki-ui`, …), and the binary is `llamaki`.
   The Lua side is now primary-llamaki with the old names as working aliases:
   - The shared modules live in `plugins/lib/llamaki`, the only copy, and
     `require("llamaki.x")` is canonicalized to `require("maki.x")` before the
     cache, so both spellings are one instance
     (`canonical_bundled_module` in `llamaki-lua/src/runtime.rs`).
   - `min_llamaki_version` is the manifest field; `min_maki_version` is still
     read when the new one is absent, and the new field wins when both are set.
   - The builtin skill is `llamaki-plugin-dev`, and `maki-plugin-dev` resolves
     to the same skill (listed once, alias in parentheses).
   - `plugins/llamaki.d.luau` (`declare llamaki`) is generated next to
     `plugins/maki.d.luau`; both are registered in `plugins/.config.luau`.
   - Generated lua-api docs, their anchors (`#llamaki-…`) and every generated
     page link to them. The lint rule `dropped_maki_error` keeps its id and
     recognizes both `maki.*` and `llamaki.*`. `gen-docs-check` also fails on a
     link to an anchor the Lua API page does not carry.
   - The README banner and standalone website use llamaki branding. The site
     uses `https://llamaki.1o.si/` and identifies llamaki as a standalone fork.
4. Done: installers verify `sha256sums.txt` before unpacking; update comparison
   uses SemVer for prereleases and ignores build metadata.

## Static website

The landing page, Zola docs and plugin gallery use `https://llamaki.1o.si/`.
`site/build.sh` assembles them and the custom-domain `CNAME` into `site/_build/`.
GitHub Pages is configured for Actions with that custom domain. DNS is verified,
the certificate is approved and HTTPS is enforced. Pages deploys on site-affecting
pushes to `custom` and by manual dispatch; `main` remains the upstream mirror.
