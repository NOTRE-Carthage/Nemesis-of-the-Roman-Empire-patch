# Nemesis launcher - starter. Downloads the newest launcher files from GitHub, then runs launcher.ps1.
# This file rarely changes; launcher.ps1 can replace it when needed.
param([string]$Mode = '')
$ErrorActionPreference = 'Stop'
$Repo = 'NOTRE-Carthage/Nemesis-of-the-Roman-Empire-patch'
$Base = "https://raw.githubusercontent.com/$Repo/main/launcher/"
$L = $PSScriptRoot
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

function Get-Text([string]$url) {
    $req = [Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'NemesisLauncher'; $req.Timeout = 15000; $req.ReadWriteTimeout = 15000
    $resp = $req.GetResponse()
    try { $sr = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8); return $sr.ReadToEnd() }
    finally { $resp.Close() }
}
function Get-File([string]$url, [string]$dest) {
    $req = [Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'NemesisLauncher'; $req.Timeout = 30000; $req.ReadWriteTimeout = 30000
    $resp = $req.GetResponse()
    $dir = Split-Path -Parent $dest
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $tmp = "$dest.part"
    $out = [IO.File]::Create($tmp)
    try { $resp.GetResponseStream().CopyTo($out) } finally { $out.Close(); $resp.Close() }
    Move-Item -LiteralPath $tmp -Destination $dest -Force
}
function Get-Sha([string]$path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($path)
    try { return ([BitConverter]::ToString($sha.ComputeHash($fs)) -replace '-', '').ToLower() } finally { $fs.Close() }
}

$online = $false
try {
    $list = Get-Text ($Base + 'files.txt?t=' + [DateTime]::UtcNow.Ticks)
    foreach ($line in ($list -split "`r?`n")) {
        $line = $line.Trim()
        if (-not $line -or $line.StartsWith('#')) { continue }
        $parts = $line -split '\s+', 2
        if ($parts.Count -lt 2) { continue }
        $rel = $parts[1].Trim()
        if ($rel -match '\.\.' -or $rel -match '^[\\/]' -or $rel -match ':') { continue }
        $local = Join-Path $L ($rel -replace '/', '\')
        if ((Test-Path -LiteralPath $local) -and ((Get-Sha $local) -eq $parts[0].ToLower())) { continue }
        Get-File ($Base + $rel + '?t=' + [DateTime]::UtcNow.Ticks) $local
    }
    $online = $true
} catch { }

$main = Join-Path $L 'launcher.ps1'
if (Test-Path -LiteralPath $main) {
    & $main -Mode $Mode -Online:$online
} else {
    Add-Type -AssemblyName PresentationFramework
    [void][Windows.MessageBox]::Show("The launcher could not be downloaded. Check your internet connection and try again.`n`nLauncher-ът не може да се изтегли. Провери интернет връзката и опитай пак.", 'Nemesis')
}
