# Nemesis of the Roman Empire - launcher.
# Downloaded fresh from GitHub on every start by boot.ps1, so it can be changed at any time.
#
#   Update  - a newer version is on GitHub: download Nemesis_update.zip and unpack it.
#   Repair  - the files do not match the official list (manifest.txt): unpack the update again,
#             move extra/override files to _removed\, then check again.
#   Play    - everything matches: write a one-time ticket and start tpw.exe (the game refuses
#             to start without it).
#
# Owner mode (Nemesis.bat owner): applies the newest release and writes manifest.txt for upload.
param([string]$Mode = '', [switch]$Online)
$ErrorActionPreference = 'Stop'

$Repo    = 'NOTRE-Carthage/Nemesis-of-the-Roman-Empire-patch'
$Raw     = "https://raw.githubusercontent.com/$Repo/main/"
$ZipUrl  = "https://github.com/$Repo/releases/latest/download/Nemesis_update.zip"
$Secret  = 'NOTRE-Carthage/Nemesis:ticket:v1'
$L       = $PSScriptRoot
$Game    = Split-Path -Parent $L
$Checked = @('Packs', 'data', 'local')    # folders where every file must be on the list
$Roots   = @('tpw.exe')                   # single files in the game folder that must match
$SkipRx  = '\.(log|tmp|part)$'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

$UI = $null
$script:Busy = $false

# ---------------------------------------------------------------- helpers
function Pump {
    if (-not $UI) { return }
    $frame = New-Object System.Windows.Threading.DispatcherFrame
    $cb = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; return $null }
    [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke(
        [System.Windows.Threading.DispatcherPriority]::Background, $cb, $frame)
    [System.Windows.Threading.Dispatcher]::PushFrame($frame)
}
function Say([string]$text, [double]$pct = -1) {
    if ($UI) {
        $UI.Status.Text = $text
        if ($pct -ge 0) { $UI.Progress.Value = [Math]::Min(100, $pct) }
        Pump
    } else { Write-Host $text }
}
function Ask([string]$text, [string]$title = 'Nemesis') {
    Add-Type -AssemblyName PresentationFramework
    [void][Windows.MessageBox]::Show($text, $title)
}

function Get-Text([string]$url) {
    $req = [Net.HttpWebRequest]::Create($url + '?t=' + [DateTime]::UtcNow.Ticks)
    $req.UserAgent = 'NemesisLauncher'; $req.Timeout = 15000; $req.ReadWriteTimeout = 15000
    $resp = $req.GetResponse()
    try { return (New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd() }
    finally { $resp.Close() }
}
function Get-Download([string]$url, [string]$dest, [string]$what) {
    $req = [Net.HttpWebRequest]::Create($url)
    $req.UserAgent = 'NemesisLauncher'; $req.Timeout = 30000; $req.ReadWriteTimeout = 60000
    $resp = $req.GetResponse()
    $total = $resp.ContentLength
    $in = $resp.GetResponseStream()
    $tmp = "$dest.part"
    $out = [IO.File]::Create($tmp)
    try {
        $buf = New-Object byte[] 262144
        $done = 0L
        while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
            $out.Write($buf, 0, $n); $done += $n
            if ($total -gt 0) { Say ("$what  {0:N1} / {1:N1} MB" -f ($done / 1MB), ($total / 1MB)) (100.0 * $done / $total) }
        }
    } finally { $out.Close(); $resp.Close() }
    Move-Item -LiteralPath $tmp -Destination $dest -Force
}

function Rel([string]$full) { return $full.Substring($Game.Length).TrimStart('\', '/') }

function Get-GameFiles {
    $list = New-Object System.Collections.Generic.List[System.IO.FileInfo]
    foreach ($r in $Roots) {
        $p = Join-Path $Game $r
        if (Test-Path -LiteralPath $p) { $list.Add((Get-Item -LiteralPath $p -Force)) }
    }
    foreach ($d in $Checked) {
        $p = Join-Path $Game $d
        if (Test-Path -LiteralPath $p) {
            foreach ($f in (Get-ChildItem -LiteralPath $p -Recurse -File -Force)) {
                if ($f.Name -notmatch $SkipRx) { $list.Add($f) }
            }
        }
    }
    return ,$list
}

# SHA-256 with a cache (size + date) so only changed files are read again
$CacheFile = Join-Path $L 'hashcache.txt'
$script:Cache = @{}
function Load-Cache {
    $script:Cache = @{}
    if (Test-Path -LiteralPath $CacheFile) {
        foreach ($line in [IO.File]::ReadAllLines($CacheFile)) {
            $p = $line -split '\|'
            if ($p.Count -eq 4) { $script:Cache[$p[0]] = $p }
        }
    }
}
function Save-Cache {
    $lines = foreach ($v in $script:Cache.Values) { $v -join '|' }
    [IO.File]::WriteAllLines($CacheFile, [string[]]$lines)
}
function Get-Sha([System.IO.FileInfo]$f, [string]$label) {
    $key = (Rel $f.FullName).ToLower()
    $c = $script:Cache[$key]
    if ($c -and $c[1] -eq [string]$f.Length -and $c[2] -eq [string]$f.LastWriteTimeUtc.Ticks) { return $c[3] }
    $sha = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::OpenRead($f.FullName)
    try {
        $buf = New-Object byte[] 4194304
        $done = 0L
        while (($n = $fs.Read($buf, 0, $buf.Length)) -gt 0) {
            [void]$sha.TransformBlock($buf, 0, $n, $null, 0); $done += $n
            if ($f.Length -gt 16MB) { Say "$label  $([int](100 * $done / $f.Length))%" }
        }
        [void]$sha.TransformFinalBlock($buf, 0, 0)
    } finally { $fs.Close() }
    $h = ([BitConverter]::ToString($sha.Hash) -replace '-', '').ToLower()
    $script:Cache[$key] = @($key, [string]$f.Length, [string]$f.LastWriteTimeUtc.Ticks, $h)
    return $h
}

# manifest.txt: "sha256<TAB>size<TAB>path" per line
function Read-Manifest([string]$text) {
    $m = @{}
    foreach ($line in ($text -split "`r?`n")) {
        if (-not $line -or $line.StartsWith('#')) { continue }
        $p = $line -split "`t"
        if ($p.Count -ge 3) { $m[$p[2].ToLower()] = @($p[0].ToLower(), $p[1], $p[2]) }
    }
    return $m
}

function Check-Files($manifest) {
    Load-Cache
    $files = Get-GameFiles
    $seen = @{}
    $bad = New-Object System.Collections.Generic.List[string]
    $extra = New-Object System.Collections.Generic.List[string]
    $i = 0
    foreach ($f in $files) {
        $i++
        $rel = Rel $f.FullName
        $key = $rel.ToLower()
        Say "Checking files... $i / $($files.Count)   $rel" (100.0 * $i / [Math]::Max(1, $files.Count))
        $e = $manifest[$key]
        if (-not $e) { $extra.Add($rel); continue }
        $seen[$key] = $true
        if ([string]$f.Length -ne $e[1] -or (Get-Sha $f "Checking $rel") -ne $e[0]) { $bad.Add($rel) }
    }
    foreach ($k in $manifest.Keys) { if (-not $seen[$k]) { $bad.Add($manifest[$k][2]) } }
    Save-Cache
    return @{ Bad = $bad; Extra = $extra }
}

function Unpack-Update([string]$zip) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $n = 0
        foreach ($e in $z.Entries) {
            $n++
            if (-not $e.Name) { continue }                     # folder entry
            $rel = $e.FullName -replace '/', '\'
            if ($rel -match '\.\.' -or $rel -match ':' -or $rel.StartsWith('\')) { continue }
            $dest = Join-Path $Game $rel
            $dir = Split-Path -Parent $dest
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            Say "Installing $rel" (100.0 * $n / $z.Entries.Count)
            [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $dest, $true)
        }
    } finally { $z.Dispose() }
}

function Move-Extras($extra) {
    if ($extra.Count -eq 0) { return }
    $to = Join-Path $Game ('_removed\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    foreach ($rel in $extra) {
        $src = Join-Path $Game $rel
        $dst = Join-Path $to $rel
        $dir = Split-Path -Parent $dst
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Move-Item -LiteralPath $src -Destination $dst -Force
    }
}

function New-Ticket {
    $rnd = New-Object byte[] 16
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($rnd)
    $hex = ([BitConverter]::ToString($rnd) -replace '-', '').ToLower()
    [uint64]$h = 2166136261
    foreach ($b in ([Text.Encoding]::ASCII.GetBytes($Secret + $hex))) {
        $h = (($h -bxor [uint64]$b) * [uint64]16777619) % [uint64]4294967296
    }
    $text = 'NEMESIS1 ' + $hex + ' ' + ('{0:x8}' -f $h) + "`r`n"
    [IO.File]::WriteAllText((Join-Path $Game 'nemesis.ticket'), $text, [Text.Encoding]::ASCII)
}

function Game-Running { return [bool](Get-Process -Name 'tpw' -ErrorAction SilentlyContinue) }

# ---------------------------------------------------------------- state
$VerFile   = Join-Path $L 'installed.txt'
$ManFile   = Join-Path $L 'manifest.txt'
$RemVerFile = Join-Path $L 'remote_version.txt'
$StampFile = Join-Path $L 'installed_manifest.txt'   # hash of the official list the game files last matched
$NewsFile  = Join-Path $L 'news.txt'
$script:Remote = [decimal]0
$script:Local = [decimal]0
$script:Manifest = $null
$script:State = ''

# Versions are written like 0.027 (v0.027). An old plain number N (e.g. 27) means 0.0NN.
$Inv = [Globalization.CultureInfo]::InvariantCulture
function To-Ver([string]$t) {
    $t = $t.Trim().TrimStart('v', 'V')
    if ($t -match '^\d+$') { return [decimal]::Parse($t, $Inv) / 1000 }
    if ($t -match '^\d+\.\d+$') { return [decimal]::Parse($t, $Inv) }
    return [decimal]0
}
function Ver-Text([decimal]$v) { return 'v' + $v.ToString('0.000', $Inv) }
function Read-Ver([string]$path) {
    if (Test-Path -LiteralPath $path) { return To-Ver ([IO.File]::ReadAllText($path)) }
    return [decimal]0
}

function Refresh-Remote {
    try {
        $v = (Get-Text ($Raw + 'version.txt')).Trim()
        $m = Get-Text ($Raw + 'manifest.txt')
        if ((To-Ver $v) -gt 0) { [IO.File]::WriteAllText($RemVerFile, $v) }
        [IO.File]::WriteAllText($ManFile, $m, [Text.Encoding]::UTF8)
        try { [IO.File]::WriteAllText($NewsFile, (Get-Text ($Raw + 'news.txt')), [Text.Encoding]::UTF8) } catch {}
        return $true
    } catch { return $false }
}

# Hash of the official list (comment lines ignored). A new list under the same version = a fix of that version.
function Man-Hash([string]$text) {
    $lines = @($text -split "`r?`n" | Where-Object { $_ -and -not $_.StartsWith('#') })
    $sha = [Security.Cryptography.SHA256]::Create()
    $h = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($lines -join "`n")))
    return ([BitConverter]::ToString($h) -replace '-', '').ToLower()
}
function Read-Stamp {
    if (Test-Path -LiteralPath $StampFile) { return ([IO.File]::ReadAllText($StampFile)).Trim() }
    return ''
}

function Decide {
    $script:Remote = Read-Ver $RemVerFile
    $script:Local = Read-Ver $VerFile
    if ($UI) {
        $UI.Version.Text = "Installed version: $(if ($script:Local -gt 0) { Ver-Text $script:Local } else { '-' })     Newest version: $(Ver-Text $script:Remote)"
        if (Test-Path -LiteralPath $NewsFile) { $UI.News.Text = [IO.File]::ReadAllText($NewsFile, [Text.Encoding]::UTF8) }
    }
    if (-not (Test-Path -LiteralPath $ManFile)) {
        Set-State 'Offline' 'The launcher needs the internet the first time. Connect and start it again.'
        return
    }
    if ($script:Remote -gt $script:Local) {
        Set-State 'Update' "Version $(Ver-Text $script:Remote) is available. Press Update."
        return
    }
    $manText = [IO.File]::ReadAllText($ManFile, [Text.Encoding]::UTF8)
    $script:Manifest = Read-Manifest $manText
    $script:ManHash = Man-Hash $manText
    $r = Check-Files $script:Manifest
    $script:LastCheck = $r
    if ($r.Bad.Count -eq 0 -and $r.Extra.Count -eq 0) {
        if ((Read-Stamp) -ne $script:ManHash) { [IO.File]::WriteAllText($StampFile, $script:ManHash) }
    } elseif ($script:Local -gt 0 -and (Read-Stamp) -ne $script:ManHash) {
        # same version number, but the official list changed since this game was last correct: a fix
        Set-State 'Update' "A fix for $(Ver-Text $script:Remote) is available. Press Update."
        return
    }
    if ($r.Bad.Count -gt 0 -or $r.Extra.Count -gt 0) {
        $msg = "Your game files do not match the official version ($($r.Bad.Count) changed or missing, $($r.Extra.Count) extra). Press Repair."
        Set-State 'Repair' $msg
        return
    }
    Set-State 'Play' ('Ready.' + $(if (-not $script:IsOnline) { '  (offline - using the last downloaded list)' } else { '' }))
}

function Set-State([string]$state, [string]$msg) {
    $script:State = $state
    if ($UI) {
        $UI.Main.Content = $(switch ($state) { 'Play' { 'PLAY' } 'Update' { 'UPDATE' } 'Repair' { 'REPAIR' } default { '...' } })
        $UI.Main.IsEnabled = ($state -in 'Play', 'Update', 'Repair')
        $UI.Progress.Value = $(if ($state -eq 'Play') { 100 } else { 0 })
    }
    Say $msg
}

function Do-Update([bool]$repair) {
    if (Game-Running) { Ask "Close the game first.`nЗатвори играта първо."; return }
    $zip = Join-Path $L 'Nemesis_update.zip'
    $zipVer = Read-Ver (Join-Path $L 'zip_version.txt')
    $fresh = $false
    if (-not (Test-Path -LiteralPath $zip) -or $zipVer -ne $script:Remote -or -not $repair) {
        Get-Download $ZipUrl $zip 'Downloading update'
        [IO.File]::WriteAllText((Join-Path $L 'zip_version.txt'), $script:Remote.ToString('0.000', $Inv))
        $fresh = $true
    }
    Unpack-Update $zip
    [IO.File]::WriteAllText($VerFile, $script:Remote.ToString('0.000', $Inv))
    if ($repair -and $script:LastCheck) { Move-Extras $script:LastCheck.Extra }
    Decide
    if ($script:State -in 'Repair', 'Update' -and -not $fresh) {
        # the saved zip did not help (a fix of the same version was uploaded): download it again
        Get-Download $ZipUrl $zip 'Downloading update'
        Unpack-Update $zip
        Decide
    }
    if ($repair -and $script:State -eq 'Repair') {
        $r = $script:LastCheck
        $names = ($r.Bad + $r.Extra | Select-Object -First 15) -join "`n"
        Ask ("These files still do not match the official version:`n`n$names`n`n" +
             "They are files of the original game. Reinstall the game (Kartagen 1.01 BG) or copy these files from the host, then press Repair again.")
    }
}

function Do-Play {
    if (Game-Running) { Ask "The game is already running.`nИграта вече е пусната."; return }
    # check again right before starting (fast: only changed files are read)
    $r = Check-Files $script:Manifest
    if ($r.Bad.Count -gt 0 -or $r.Extra.Count -gt 0) { $script:LastCheck = $r; Set-State 'Repair' 'Files changed. Press Repair.'; return }
    New-Ticket
    Start-Process -FilePath (Join-Path $Game 'tpw.exe') -WorkingDirectory $Game
    $UI.Window.Close()
}

# ---------------------------------------------------------------- desktop shortcut
# Makes "Nemesis of the Roman Empire" on the desktop and in the game folder, with the Nemesis icon.
# Made once (and again if the game folder moves); existing shortcuts are refreshed so a new icon shows.
function Ensure-Shortcut {
    try {
        $ico = Join-Path $L 'Nemesis.ico'
        $bat = Join-Path $Game 'Nemesis.bat'
        if (-not (Test-Path -LiteralPath $bat)) { return }
        $mark = Join-Path $L 'shortcut.txt'
        $made = $(if (Test-Path -LiteralPath $mark) { ([IO.File]::ReadAllText($mark)).Trim() } else { '' })
        $name = 'Nemesis of the Roman Empire.lnk'
        $places = @((Join-Path ([Environment]::GetFolderPath('Desktop')) $name), (Join-Path $Game $name))
        $sh = New-Object -ComObject WScript.Shell
        foreach ($lnk in $places) {
            if ($made -eq $Game -and -not (Test-Path -LiteralPath $lnk)) { continue }   # player deleted it: leave it
            $s = $sh.CreateShortcut($lnk)
            $s.TargetPath = $bat
            $s.WorkingDirectory = $Game
            $s.WindowStyle = 7
            $s.Description = 'Nemesis of the Roman Empire'
            if (Test-Path -LiteralPath $ico) { $s.IconLocation = "$ico,0" }
            $s.Save()
        }
        [IO.File]::WriteAllText($mark, $Game)
    } catch { }
}

# ---------------------------------------------------------------- owner mode
if ($Mode -eq 'owner') {
    Write-Host 'Owner mode: downloading the newest release and making manifest.txt'
    $zip = Join-Path $L 'Nemesis_update.zip'
    Get-Download $ZipUrl $zip 'Downloading update'
    Unpack-Update $zip
    $files = Get-GameFiles
    $out = New-Object System.Collections.Generic.List[string]
    $out.Add('# Nemesis manifest ' + (Get-Date -Format 'yyyy-MM-dd HH:mm'))
    Load-Cache
    foreach ($f in $files) { $out.Add((Get-Sha $f 'hash') + "`t" + $f.Length + "`t" + (Rel $f.FullName)) }
    Save-Cache
    $dest = Join-Path $Game 'manifest.txt'
    [IO.File]::WriteAllLines($dest, [string[]]$out, (New-Object Text.UTF8Encoding($false)))
    Ask ("manifest.txt was created in the game folder ($($files.Count) files).`n`nUpload it to GitHub (replace the old one), then change version.txt.")
    return
}
if ($Mode -eq 'nogui') { $script:IsOnline = Refresh-Remote; Decide; return }

# ---------------------------------------------------------------- window
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Ensure-Shortcut
[xml]$xaml = [IO.File]::ReadAllText((Join-Path $L 'launcher.xaml'), [Text.Encoding]::UTF8)
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$UI = @{ Window = $win }
$wico = Join-Path $L 'Nemesis.ico'
if (Test-Path -LiteralPath $wico) { try { $win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri($wico))) } catch {} }
foreach ($n in 'News', 'Status', 'Progress', 'Version', 'Main', 'Root') { $UI[$n] = $win.FindName($n) }

$bg = Join-Path $L 'background.jpg'
if (Test-Path -LiteralPath $bg) {
    $img = New-Object Windows.Media.Imaging.BitmapImage
    $img.BeginInit(); $img.CacheOption = 'OnLoad'; $img.UriSource = New-Object Uri($bg); $img.EndInit()
    $brush = New-Object Windows.Media.ImageBrush $img
    $brush.Stretch = 'UniformToFill'
    $UI.Root.Background = $brush
}

$UI.Main.Add_Click({
    if ($script:Busy) { return }
    $script:Busy = $true
    $UI.Main.IsEnabled = $false
    try {
        switch ($script:State) {
            'Update' { Do-Update $false }
            'Repair' { Do-Update $true }
            'Play'   { Do-Play }
        }
    } catch {
        Set-State $script:State ("Error: " + $_.Exception.Message)
        $UI.Main.IsEnabled = $true
    } finally { $script:Busy = $false }
})

$win.Add_ContentRendered({
    $script:Busy = $true
    try {
        Say 'Connecting...'
        $script:IsOnline = Refresh-Remote
        Decide
    } catch {
        Set-State 'Offline' ("Error: " + $_.Exception.Message)
    } finally { $script:Busy = $false }
})

[void]$win.ShowDialog()
