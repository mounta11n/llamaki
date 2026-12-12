#Requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"

$Repo = "mounta11n/llamaki"
$Binary = "llamaki"
$InstallDir = if ($env:LLAMAKI_INSTALL_DIR) {
    $env:LLAMAKI_INSTALL_DIR
} elseif ($env:MAKI_INSTALL_DIR) {
    $env:MAKI_INSTALL_DIR
} else {
    Join-Path $env:LOCALAPPDATA "llamaki"
}

function Write-Err([string]$Message) {
    [Console]::Error.WriteLine("error: $Message")
    exit 1
}

function Get-GitHubHeaders {
    $headers = @{
        "User-Agent" = "llamaki-install"
        "Accept"     = "application/vnd.github+json"
    }
    $token = $env:GITHUB_TOKEN
    if (-not $token) {
        $token = $env:GH_TOKEN
    }
    if ($token) {
        $headers["Authorization"] = "Bearer $token"
    }
    return $headers
}

function Get-Target {
    $arch = $env:PROCESSOR_ARCHITECTURE
    switch -Regex ($arch) {
        "^(AMD64|x86_64)$" { return "x86_64-pc-windows-msvc" }
        "^ARM64$" {
            # No native ARM64 release yet; x64 runs under emulation on Windows ARM.
            return "x86_64-pc-windows-msvc"
        }
        default { Write-Err "unsupported architecture: $arch" }
    }
}

function Get-LatestTag {
    $headers = Get-GitHubHeaders
    try {
        $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers
    } catch {
        Write-Err "failed to determine latest release tag: $_"
    }
    $tag = $release.tag_name
    if (-not $tag) {
        Write-Err "failed to determine latest release tag"
    }
    return $tag
}

# `sha256sum *` writes one `<64 hex><optional space or *><name>` line per asset, so
# parse the columns instead of regex-matching a filename that may hold regex chars.
function Assert-Checksum([string]$ChecksumsPath, [string]$ArchiveName, [string]$ArchivePath) {
    $hashes = @(foreach ($line in Get-Content -LiteralPath $ChecksumsPath -Encoding UTF8) {
            $hash, $name = $line.Trim() -split '\s+', 2
            if (-not $name) { continue }
            if ($hash -notmatch '^[0-9a-fA-F]{64}$') { continue }
            if ($name.TrimStart('*') -cne $ArchiveName) { continue }
            $hash
        })
    if ($hashes.Count -eq 0) {
        Write-Err "no SHA-256 entry for $ArchiveName in sha256sums.txt"
    }
    if ($hashes.Count -gt 1) {
        Write-Err "ambiguous SHA-256 entries for $ArchiveName in sha256sums.txt"
    }

    $actual = (Get-FileHash -LiteralPath $ArchivePath -Algorithm SHA256).Hash
    if ($actual -ne $hashes[0].ToUpperInvariant()) {
        Write-Err "SHA-256 mismatch for ${ArchiveName}: expected $($hashes[0].ToLowerInvariant()), got $($actual.ToLowerInvariant())"
    }
}

function Install-Llamaki([string]$Tag) {
    $target = Get-Target
    if (-not $Tag) {
        $Tag = Get-LatestTag
    }

    if ($Tag -notmatch '^[A-Za-z0-9._+-]+$') {
        Write-Err "invalid release tag: $Tag"
    }

    $archiveName = "$Binary-$Tag-$target.zip"
    $checksumsName = "sha256sums.txt"
    $url = "https://github.com/$Repo/releases/download/$Tag/$archiveName"
    $checksumsUrl = "https://github.com/$Repo/releases/download/$Tag/$checksumsName"
    $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("llamaki-install-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $tmp | Out-Null

    try {
        $zipPath = Join-Path $tmp $archiveName
        Write-Host "downloading $Binary $Tag for $target..."
        Invoke-WebRequest -Uri $url -OutFile $zipPath -Headers (Get-GitHubHeaders)

        $checksumsPath = Join-Path $tmp $checksumsName
        Write-Host "verifying $archiveName checksum..."
        try {
            Invoke-WebRequest -Uri $checksumsUrl -OutFile $checksumsPath -Headers (Get-GitHubHeaders)
        } catch {
            Write-Err "failed to download ${checksumsName}: $_"
        }
        Assert-Checksum -ChecksumsPath $checksumsPath -ArchiveName $archiveName -ArchivePath $zipPath

        Expand-Archive -Path $zipPath -DestinationPath $tmp -Force

        $exeName = "$Binary.exe"
        $src = Join-Path $tmp $exeName
        if (-not (Test-Path -LiteralPath $src)) {
            Write-Err "archive did not contain $exeName"
        }

        if (-not (Test-Path -LiteralPath $InstallDir)) {
            New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
        }

        $dest = Join-Path $InstallDir $exeName
        # `llamaki update` runs this script while llamaki.exe is still running. Windows
        # won't let us overwrite a running exe, but it does let us rename it, so we
        # park the old one as llamaki.exe.old and put it back if the install fails.
        $oldDest = "$dest.old"
        $movedAside = $false
        try {
            if (Test-Path -LiteralPath $dest) {
                Remove-Item -LiteralPath $oldDest -Force -ErrorAction SilentlyContinue
                Move-Item -LiteralPath $dest -Destination $oldDest -Force
                $movedAside = $true
            }
            Move-Item -LiteralPath $src -Destination $dest -Force
        } catch {
            if ($movedAside) {
                Move-Item -LiteralPath $oldDest -Destination $dest -Force -ErrorAction SilentlyContinue
            }
            Write-Err "failed to install to $dest (try running as Administrator or set LLAMAKI_INSTALL_DIR): $_"
        }

        Write-Host "$Binary $Tag installed to $dest"
        Add-ToUserPath -Dir $InstallDir
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Add-ToUserPath([string]$Dir) {
    $sep = [IO.Path]::PathSeparator
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($null -eq $userPath) {
        $userPath = ""
    }
    $entries = $userPath -split [regex]::Escape($sep) | Where-Object { $_ -ne "" }
    $already = $entries | Where-Object { $_.TrimEnd('\') -ieq $Dir.TrimEnd('\') }
    if ($already) {
        return
    }

    $newPath = if ($userPath.Trim()) { "$userPath$sep$Dir" } else { $Dir }
    [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
    $env:Path = "$env:Path$sep$Dir"
    Write-Host "added $Dir to user PATH (restart terminal if llamaki is not found)"
}

$tag = if ($args.Count -ge 1) { $args[0] } else { $null }
Install-Llamaki -Tag $tag
