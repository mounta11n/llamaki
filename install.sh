#!/bin/sh
set -eu

REPO="mounta11n/llamaki"
BINARY="llamaki"

github_curl() {
    token="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
    if [ -n "${token}" ]; then
        curl -fsSL \
            -H "Authorization: Bearer ${token}" \
            -H "Accept: application/vnd.github+json" \
            -H "User-Agent: llamaki-install" \
            "$@"
    else
        curl -fsSL \
            -H "Accept: application/vnd.github+json" \
            -H "User-Agent: llamaki-install" \
            "$@"
    fi
}

is_windows() {
    case "$(uname -s)" in
        MINGW*|MSYS*|CYGWIN*) return 0 ;;
        *) return 1 ;;
    esac
}

# Works for both pretty-printed and single-line GitHub API JSON.
latest_tag() {
    github_curl "https://api.github.com/repos/${REPO}/releases/latest" \
        | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
        | head -n 1
}

# Sets $checksum to the sha256 that a "sha256sum name" file $1 lists for $2.
# The name is matched literally, never as a glob, and only the marker forms
# sha256sum writes are accepted. Returns 1 with $checksum holding the message.
read_sha256() {
    sums="$1"
    name="$2"
    checksum=""
    while IFS= read -r line || [ -n "${line}" ]; do
        line="${line%"$(printf '\r')"}"
        hash="${line%%[[:space:]]*}"
        rest="${line#"${hash}"}"
        rest="${rest#"${rest%%[![:space:]]*}"}"
        case "${rest}" in
            "*${name}"|"${name}") ;;
            *) continue ;;
        esac
        [ -n "${checksum}" ] && { checksum="checksum file ${sums} lists ${name} more than once"; return 1; }
        checksum="${hash}"
    done < "${sums}"
    [ -n "${checksum}" ] || { checksum="checksum file ${sums} has no entry for ${name}"; return 1; }
    case "${checksum}" in
        *[!0-9a-fA-F]*)
            checksum="checksum file ${sums} has an invalid hash for ${name}: ${checksum}"
            return 1
            ;;
    esac
    [ "${#checksum}" -eq 64 ] || { checksum="checksum file ${sums} has an invalid hash for ${name}: ${checksum}"; return 1; }
    checksum="$(printf '%s\n' "${checksum}" | tr 'A-F' 'a-f')"
}

# Prints the sha256 of file $1 with whatever tool the platform ships.
file_sha256() {
    if command -v sha256sum > /dev/null 2>&1; then
        file_digest=$(sha256sum < "$1") || return 1
    elif command -v shasum > /dev/null 2>&1; then
        file_digest=$(shasum -a 256 < "$1") || return 1
    elif command -v openssl > /dev/null 2>&1; then
        file_digest=$(openssl dgst -sha256 < "$1") || return 1
    elif command -v sha256 > /dev/null 2>&1; then
        file_digest=$(sha256 -q "$1") || return 1
    else
        echo "need 'sha256sum', 'shasum', 'openssl' or 'sha256' to verify $1"
        return 1
    fi
    printf '%s\n' "${file_digest}" | tr 'A-F' 'a-f' | sed 's/.*=[[:space:]]*//; s/^[[:space:]]*//; s/[[:space:]].*$//'
}

verify_archive() {
    verify_path="$1"
    verify_sums="$2"
    verify_name="$3"
    read_sha256 "${verify_sums}" "${verify_name}" || err "${checksum}"
    verify_expected="${checksum}"
    verify_actual="$(file_sha256 "${verify_path}")" || err "${verify_actual}"
    [ "${verify_actual}" = "${verify_expected}" ] \
        || err "sha256 mismatch for ${verify_name}: expected ${verify_expected}, got ${verify_actual}"
    echo "verified ${verify_name} (sha256)"
}

default_install_dir() {
    if is_windows; then
        if [ -n "${LOCALAPPDATA:-}" ]; then
            printf '%s\n' "${LOCALAPPDATA}/llamaki"
        else
            printf '%s\n' "${HOME}/.local/bin"
        fi
    else
        printf '%s\n' "${HOME}/.local/bin"
    fi
}

path_has_dir() {
    dir="$1"
    case ":${PATH}:" in
        *":${dir}:"*) return 0 ;;
        *) return 1 ;;
    esac
}

warn_path() {
    dir="$1"
    if path_has_dir "${dir}"; then
        return 0
    fi
    echo "note: ${dir} is not in PATH; add it to your shell config, e.g.:"
    echo "  export PATH=\"${dir}:\$PATH\""
}

warn_shadowed() {
    dest="$1"
    resolved="$(command -v "${BINARY}" 2>/dev/null || true)"
    if [ -n "${resolved}" ] && [ "${resolved}" != "${dest}" ]; then
        echo "note: '${BINARY}' resolves to ${resolved}, which shadows ${dest};"
        echo "  remove it or reorder PATH so the new install comes first"
    fi
}

add_windows_user_path() {
    dir="$1"
    # Convert to Windows path when possible so PATH works outside Git Bash.
    if command -v cygpath > /dev/null 2>&1; then
        win_dir="$(cygpath -w "${dir}")"
    else
        win_dir="${dir}"
    fi
    powershell.exe -NoProfile -Command "
\$dir = '${win_dir}' -replace '/', '\\'
\$sep = [IO.Path]::PathSeparator
\$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (\$null -eq \$userPath) { \$userPath = '' }
\$entries = \$userPath -split [regex]::Escape(\$sep) | Where-Object { \$_ -ne '' }
\$already = \$entries | Where-Object { \$_.TrimEnd('\\') -ieq \$dir.TrimEnd('\\') }
if (\$already) { exit 0 }
\$newPath = if (\$userPath.Trim()) { \"\$userPath\$sep\$dir\" } else { \$dir }
[Environment]::SetEnvironmentVariable('Path', \$newPath, 'User')
Write-Host \"added \$dir to user PATH (restart terminal if llamaki is not found)\"
" || true
}

main() {
    need_cmd curl

    if is_windows; then
        # Only x86_64 Windows builds are published; ARM64 runs them under emulation.
        target="x86_64-pc-windows-msvc"
        archive_ext="zip"
        bin_name="${BINARY}.exe"
        need_cmd unzip
    else
        case "$(uname -s)" in
            Linux)   os="unknown-linux-musl" ;;
            Darwin)  os="apple-darwin" ;;
            FreeBSD) os="unknown-freebsd" ;;
            NetBSD)  os="unknown-netbsd" ;;
            *) err "unsupported OS: $(uname -s)" ;;
        esac

        # NetBSD arm64 reports the machine as evbarm, the cpu as aarch64
        machine="$(uname -m)"
        [ "$machine" = "evbarm" ] && machine="$(uname -p)"
        case "$machine" in
            x86_64|amd64)   arch="x86_64" ;;
            aarch64|arm64)  arch="aarch64" ;;
            *) err "unsupported architecture: $machine" ;;
        esac

        target="${arch}-${os}"
        archive_ext="tar.gz"
        bin_name="${BINARY}"
    fi

    INSTALL_DIR="${LLAMAKI_INSTALL_DIR:-${MAKI_INSTALL_DIR:-$(default_install_dir)}}"

    tag="${1:-$(latest_tag)}"
    [ -n "${tag}" ] || err "failed to determine latest release tag"
    case "${tag}" in
        *[!A-Za-z0-9._+-]*) err "invalid release tag: ${tag}" ;;
    esac

    archive="${BINARY}-${tag}-${target}.${archive_ext}"
    base_url="https://github.com/${REPO}/releases/download/${tag}"
    tmp="$(mktemp -d)"
    trap 'rm -rf "${tmp}"' EXIT

    echo "downloading ${BINARY} ${tag} for ${target}..."
    github_curl "${base_url}/${archive}" -o "${tmp}/${archive}"
    github_curl "${base_url}/sha256sums.txt" -o "${tmp}/sha256sums.txt"
    verify_archive "${tmp}/${archive}" "${tmp}/sha256sums.txt" "${archive}"

    if [ "${archive_ext}" = "zip" ]; then
        unzip -qo "${tmp}/${archive}" -d "${tmp}"
    else
        tar xzf "${tmp}/${archive}" -C "${tmp}"
    fi

    [ -f "${tmp}/${bin_name}" ] || err "archive did not contain ${bin_name}"

    dest="${INSTALL_DIR}/${bin_name}"

    if mkdir -p "${INSTALL_DIR}" 2>/dev/null && [ -w "${INSTALL_DIR}" ]; then
        mv "${tmp}/${bin_name}" "${dest}"
        chmod +x "${dest}"
    elif command -v sudo > /dev/null 2>&1; then
        echo "installing to ${INSTALL_DIR} (requires sudo)..."
        sudo sh -c '
            set -e
            mkdir -p "$1"
            mv "$2" "$3"
            chmod +x "$3"
        ' llamaki-install "${INSTALL_DIR}" "${tmp}/${bin_name}" "${dest}"
    else
        err "cannot write to ${INSTALL_DIR} (set LLAMAKI_INSTALL_DIR to a writable directory)"
    fi

    echo "${BINARY} ${tag} installed to ${dest}"

    if is_windows; then
        add_windows_user_path "${INSTALL_DIR}"
    else
        warn_path "${INSTALL_DIR}"
        warn_shadowed "${dest}"
    fi
    echo ""
}

need_cmd() {
    command -v "$1" > /dev/null 2>&1 || err "need '$1' (not found)"
}

err() {
    echo "error: $1" >&2
    exit 1
}

main "$@"
