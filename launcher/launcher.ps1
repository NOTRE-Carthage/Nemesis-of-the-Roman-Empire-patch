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
$RelUrl  = "https://github.com/$Repo/releases/download/"
$Secret  = 'NOTRE-Carthage/Nemesis:ticket:v1'
$L       = $PSScriptRoot
$Game    = Split-Path -Parent $L
$Checked = @('Packs', 'data', 'local')    # folders where every file must be on the list
$Roots   = @('tpw.exe')                   # single files in the game folder that must match
$SkipRx  = '\.(log|tmp|part)$'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

$UI = $null
$script:Busy = $false

# ---------------------------------------------------------------- language (launcher texts; flags top-right)
$LangFile = Join-Path $L 'language.txt'
$script:Lang = 'bg'
if (Test-Path -LiteralPath $LangFile) { $t = ([IO.File]::ReadAllText($LangFile)).Trim(); if ($t -in 'en', 'ru') { $script:Lang = $t } }
# the game's own language names (Settings.ini [Language] Default=..., packs local\<name>.pak)
$GameLang = @{ bg = 'Bulgarian'; en = 'US'; ru = 'Russian' }
$Txt = @{
  bg = @{
    Ready = 'Готово.'; OfflineNote = '  (без интернет - използва се последният изтеглен списък)'
    Play = 'ИГРАЙ'; Update = 'ОБНОВИ'; Repair = 'ПОПРАВИ'; Install = 'ИНСТАЛИРАЙ'
    Installed = 'Инсталирана версия'; Newest = 'Най-нова версия'; Notes = 'Актуализации'
    Connecting = 'Свързване...'; Checking = 'Проверка на файловете... {0} / {1}   {2}'; Downloading = 'Изтегляне на обновлението'
    Installing = 'Инсталиране на {0}'; Hashing = 'Проверка на {0}'
    NeedNet = 'Първият път launcher-ът има нужда от интернет. Свържи се и го пусни отново.'
    LegacyNone = 'КАРТАГЕН Legacy все още не е излязла. Избери КАРТАГЕН Classic.'
    LegacySoonNews = 'КАРТАГЕН Legacy идва скоро: нов баланс на статистиките, цените, уменията и ефектите.'
    Switch = 'Играта е с файловете на {0}. Натисни Инсталирай, за да минеш на {1}.'
    NewVer = 'Има нова версия {0}. Натисни Обнови.'; Fix = 'Има поправка за {0}. Натисни Обнови.'
    Mismatch = 'Файловете на играта не съвпадат с официалната версия ({0} променени или липсващи, {1} излишни). Натисни Поправи.'
    Changed = 'Файловете са променени. Натисни Поправи.'; Error = 'Грешка: '
    CloseGame = 'Затвори играта първо.'; Running = 'Играта вече е пусната.'
    StillBad = "Тези файлове все още не съвпадат с официалната версия:`n`n{0}`n`nТова са файлове от оригиналната игра. Инсталирай играта отново (Картаген 1.01 BG) или копирай тези файлове от host-а, после натисни Поправи пак."
    EvDesc = 'Оригиналната игра с quality of life подобрения.'
    LgDesc = 'Нов баланс: статистики на единиците, цена, умения, ефекти и други.'
    Soon = 'очаквайте скоро'
    LangNote = 'Език на играта: български'
  }
  en = @{
    Ready = 'Ready.'; OfflineNote = '  (offline - using the last downloaded list)'
    Play = 'PLAY'; Update = 'UPDATE'; Repair = 'REPAIR'; Install = 'INSTALL'
    Installed = 'Installed version'; Newest = 'Newest version'; Notes = 'Patch notes'
    Connecting = 'Connecting...'; Checking = 'Checking files... {0} / {1}   {2}'; Downloading = 'Downloading update'
    Installing = 'Installing {0}'; Hashing = 'Checking {0}'
    NeedNet = 'The launcher needs the internet the first time. Connect and start it again.'
    LegacyNone = 'NOTRE Legacy is not available yet. Choose NOTRE Classic.'
    LegacySoonNews = 'NOTRE Legacy is coming soon: new balance of stats, costs, abilities and effects.'
    Switch = 'The game has the files of {0}. Press Install to switch to {1}.'
    NewVer = 'Version {0} is available. Press Update.'; Fix = 'A fix for {0} is available. Press Update.'
    Mismatch = 'Your game files do not match the official version ({0} changed or missing, {1} extra). Press Repair.'
    Changed = 'Files changed. Press Repair.'; Error = 'Error: '
    CloseGame = 'Close the game first.'; Running = 'The game is already running.'
    StillBad = "These files still do not match the official version:`n`n{0}`n`nThey are files of the original game. Reinstall the game (Kartagen 1.01 BG) or copy these files from the host, then press Repair again."
    EvDesc = 'The original game with quality-of-life improvements.'
    LgDesc = 'New balance: unit stats, costs, abilities, effects and more.'
    Soon = 'coming soon'
    LangNote = 'Game language: English'
  }
  ru = @{
    Ready = 'Готово.'; OfflineNote = '  (нет интернета - используется последний загруженный список)'
    Play = 'ИГРАТЬ'; Update = 'ОБНОВИТЬ'; Repair = 'ИСПРАВИТЬ'; Install = 'УСТАНОВИТЬ'
    Installed = 'Установленная версия'; Newest = 'Новейшая версия'; Notes = 'Обновления'
    Connecting = 'Подключение...'; Checking = 'Проверка файлов... {0} / {1}   {2}'; Downloading = 'Загрузка обновления'
    Installing = 'Установка {0}'; Hashing = 'Проверка {0}'
    NeedNet = 'При первом запуске лаунчеру нужен интернет. Подключитесь и запустите его снова.'
    LegacyNone = 'NOTRE Legacy ещё не вышла. Выберите NOTRE Classic.'
    LegacySoonNews = 'NOTRE Legacy скоро: новый баланс характеристик, цен, умений и эффектов.'
    Switch = 'В игре установлены файлы {0}. Нажмите «Установить», чтобы перейти на {1}.'
    NewVer = 'Доступна версия {0}. Нажмите «Обновить».'; Fix = 'Доступно исправление для {0}. Нажмите «Обновить».'
    Mismatch = 'Файлы игры не совпадают с официальной версией ({0} изменено или отсутствует, {1} лишних). Нажмите «Исправить».'
    Changed = 'Файлы изменены. Нажмите «Исправить».'; Error = 'Ошибка: '
    CloseGame = 'Сначала закройте игру.'; Running = 'Игра уже запущена.'
    StillBad = "Эти файлы всё ещё не совпадают с официальной версией:`n`n{0}`n`nЭто файлы оригинальной игры. Переустановите игру (Kartagen 1.01 BG) или скопируйте эти файлы у хоста, затем снова нажмите «Исправить»."
    EvDesc = 'Оригинальная игра с улучшениями удобства.'
    LgDesc = 'Новый баланс: характеристики юнитов, цены, умения, эффекты и другое.'
    Soon = 'скоро'
    LangNote = 'Язык игры: русский'
  }
}
function T([string]$k) { $v = $Txt[$script:Lang][$k]; if ($null -eq $v) { $v = $Txt['en'][$k] }; return $v }
function Ed-Title([string]$name) { if ($script:Lang -eq 'bg') { return "КАРТАГЕН $name" } else { return "NOTRE $name" } }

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
        Say ((T 'Checking') -f $i, $files.Count, $rel) (100.0 * $i / [Math]::Max(1, $files.Count))
        $e = $manifest[$key]
        if (-not $e) { $extra.Add($rel); continue }
        $seen[$key] = $true
        if ([string]$f.Length -ne $e[1] -or (Get-Sha $f ((T 'Hashing') -f $rel)) -ne $e[0]) { $bad.Add($rel) }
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
            Say ((T 'Installing') -f $rel) (100.0 * $n / $z.Entries.Count)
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

# ---------------------------------------------------------------- editions
# Two editions share one game folder. Classic = the original game + quality of life (files in the repo root,
# as before, so old launchers keep working). Legacy = gameplay changes (files in legacy/ of the repo).
# Each edition keeps its own state in the launcher folder (Classic: the old files, Legacy: legacy\).
$Editions = [ordered]@{
    'Classic' = @{ Name = 'Classic'; Raw = $Raw;              Dir = $L;                       Zip = 'Nemesis_update.zip'; Tag = 'v' }
    'Legacy'  = @{ Name = 'Legacy';  Raw = ($Raw + 'legacy/'); Dir = (Join-Path $L 'legacy'); Zip = 'Legacy_update.zip';  Tag = 'legacy-v' }
}
$SelFile   = Join-Path $L 'edition.txt'           # the edition the player chose
$ActFile   = Join-Path $L 'edition_installed.txt' # the edition whose files are in the game folder now
function Read-Small([string]$path, [string]$def) {
    if (Test-Path -LiteralPath $path) { $t = ([IO.File]::ReadAllText($path)).Trim(); if ($t) { return $t } }
    return $def
}
function Use-Edition([string]$name) {
    if (-not $Editions.Contains($name)) { $name = 'Classic' }
    $e = $Editions[$name]
    if (-not (Test-Path -LiteralPath $e.Dir)) { New-Item -ItemType Directory -Path $e.Dir -Force | Out-Null }
    $script:Ed         = $e
    $script:VerFile    = Join-Path $e.Dir 'installed.txt'
    $script:ManFile    = Join-Path $e.Dir 'manifest.txt'
    $script:RemVerFile = Join-Path $e.Dir 'remote_version.txt'
    $script:StampFile  = Join-Path $e.Dir 'installed_manifest.txt'   # hash of the official list the files last matched
    $script:NewsFile   = Join-Path $e.Dir 'news.txt'
    $script:NewsEnFile = Join-Path $e.Dir 'news_en.txt'
    $script:NewsRuFile = Join-Path $e.Dir 'news_ru.txt'
    $script:ZipFile    = Join-Path $e.Dir $e.Zip
    $script:ZipVerFile = Join-Path $e.Dir 'zip_version.txt'
    [IO.File]::WriteAllText($SelFile, $name)
}
# the other edition's newest version (for its card)
function Refresh-Others {
    foreach ($e in $Editions.Values) {
        if ($e.Name -eq $script:Ed.Name) { continue }
        try {
            $v = (Get-Text ($e.Raw + 'version.txt')).Trim()
            if ((To-Ver $v) -gt 0) {
                if (-not (Test-Path -LiteralPath $e.Dir)) { New-Item -ItemType Directory -Path $e.Dir -Force | Out-Null }
                [IO.File]::WriteAllText((Join-Path $e.Dir 'remote_version.txt'), $v)
            }
        } catch {}
    }
}
function Zip-Url { return $RelUrl + $script:Ed.Tag + $script:Remote.ToString('0.000', $Inv) + '/' + $script:Ed.Zip }
function Edition-Installed { return (Read-Small $ActFile 'Classic') }

# ---------------------------------------------------------------- state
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
        $v = (Get-Text ($script:Ed.Raw + 'version.txt')).Trim()
        $m = Get-Text ($script:Ed.Raw + 'manifest.txt')
        if ((To-Ver $v) -gt 0) { [IO.File]::WriteAllText($script:RemVerFile, $v) }
        [IO.File]::WriteAllText($script:ManFile, $m, [Text.Encoding]::UTF8)
        try { [IO.File]::WriteAllText($script:NewsFile, (Get-Text ($script:Ed.Raw + 'news.txt')), [Text.Encoding]::UTF8) } catch {}
        try { [IO.File]::WriteAllText($script:NewsEnFile, (Get-Text ($script:Ed.Raw + 'news_en.txt')), [Text.Encoding]::UTF8) } catch {}
        try { [IO.File]::WriteAllText($script:NewsRuFile, (Get-Text ($script:Ed.Raw + 'news_ru.txt')), [Text.Encoding]::UTF8) } catch {}
        Refresh-Others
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
        $UI.Version.Text = "$(T 'Installed'): $(if ($script:Local -gt 0) { Ver-Text $script:Local } else { '-' })     $(T 'Newest'): $(if ($script:Remote -gt 0) { Ver-Text $script:Remote } else { '-' })"
        Show-News
        Show-Cards
    }
    if (-not (Test-Path -LiteralPath $ManFile)) {
        if ($script:Ed.Name -eq 'Legacy') {
            if ($UI) { $UI.News.Text = (T 'LegacySoonNews') }
            Set-State 'None' (T 'LegacyNone')
        }
        else { Set-State 'Offline' (T 'NeedNet') }
        return
    }
    if ((Edition-Installed) -ne $script:Ed.Name) {
        Set-State 'Switch' ((T 'Switch') -f (Ed-Title (Edition-Installed)), (Ed-Title $script:Ed.Name))
        return
    }
    if ($script:Remote -gt $script:Local) {
        Set-State 'Update' ((T 'NewVer') -f (Ver-Text $script:Remote))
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
        Set-State 'Update' ((T 'Fix') -f (Ver-Text $script:Remote))
        return
    }
    if ($r.Bad.Count -gt 0 -or $r.Extra.Count -gt 0) {
        $msg = (T 'Mismatch') -f $r.Bad.Count, $r.Extra.Count
        Set-State 'Repair' $msg
        return
    }
    Set-State 'Play' ((T 'Ready') + $(if (-not $script:IsOnline) { (T 'OfflineNote') } else { '' }))
}

function Btn-Text([string]$state) {
    switch ($state) { 'Play' { return (T 'Play') } 'Update' { return (T 'Update') } 'Repair' { return (T 'Repair') } 'Switch' { return (T 'Install') } default { return '...' } }
}
# patch notes: news.txt (Bulgarian) / news_en.txt (English, falls back to Bulgarian); the old welcome line is not shown
function Show-News {
    if (-not $UI) { return }
    $f = $script:NewsFile
    if ($script:Lang -eq 'ru' -and (Test-Path -LiteralPath $script:NewsRuFile)) { $f = $script:NewsRuFile }
    elseif ($script:Lang -in 'en', 'ru' -and (Test-Path -LiteralPath $script:NewsEnFile)) { $f = $script:NewsEnFile }
    if (-not (Test-Path -LiteralPath $f)) { return }
    $t = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) -replace "`r", ''
    $t = $t -replace '^\s*(Добре дошли|Welcome|Добро пожаловать)[^\n]*\n+', ''
    $UI.News.Text = $t.Trim()
}
function Set-State([string]$state, [string]$msg) {
    $script:State = $state
    if ($UI) {
        $UI.Main.Content = (Btn-Text $state)
        $UI.Main.IsEnabled = ($state -in 'Play', 'Update', 'Repair', 'Switch')
        $UI.Progress.Value = $(if ($state -eq 'Play') { 100 } else { 0 })
    }
    Say $msg
}

# Switching editions: files that only the other edition has are taken out (they come back from its saved zip).
function Remove-OtherEdition {
    $other = $Editions[(Edition-Installed)]
    $om = Join-Path $other.Dir 'manifest.txt'
    if ($other.Name -eq $script:Ed.Name -or -not (Test-Path -LiteralPath $om)) { return }
    $mine = Read-Manifest ([IO.File]::ReadAllText($script:ManFile, [Text.Encoding]::UTF8))
    $theirs = Read-Manifest ([IO.File]::ReadAllText($om, [Text.Encoding]::UTF8))
    foreach ($k in $theirs.Keys) {
        if ($mine[$k]) { continue }
        $p = Join-Path $Game $theirs[$k][2]
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
    }
}
function Do-Update([bool]$repair) {
    if (Game-Running) { Ask (T 'CloseGame'); return }
    $zip = $script:ZipFile
    $zipVer = Read-Ver $script:ZipVerFile
    $fresh = $false
    $switch = ((Edition-Installed) -ne $script:Ed.Name)
    if (-not (Test-Path -LiteralPath $zip) -or $zipVer -ne $script:Remote -or (-not $repair -and -not $switch)) {
        Get-Download (Zip-Url) $zip (T 'Downloading')
        [IO.File]::WriteAllText($script:ZipVerFile, $script:Remote.ToString('0.000', $Inv))
        $fresh = $true
    }
    if ($switch) { Remove-OtherEdition }
    Unpack-Update $zip
    [IO.File]::WriteAllText($VerFile, $script:Remote.ToString('0.000', $Inv))
    [IO.File]::WriteAllText($ActFile, $script:Ed.Name)
    if ($repair -and $script:LastCheck) { Move-Extras $script:LastCheck.Extra }
    Decide
    if ($script:State -in 'Repair', 'Update' -and -not $fresh) {
        # the saved zip did not help (a fix of the same version was uploaded): download it again
        Get-Download (Zip-Url) $zip (T 'Downloading')
        Unpack-Update $zip
        Decide
    }
    if ($repair -and $script:State -eq 'Repair') {
        $r = $script:LastCheck
        $names = ($r.Bad + $r.Extra | Select-Object -First 15) -join "`n"
        Ask ((T 'StillBad') -f $names)
    }
}

# Settings.ini [Language] Default=Bulgarian / US / Russian (the pack local\<name>.pak must be installed)
function Set-GameLang {
    $name = $GameLang[$script:Lang]
    if (-not (Test-Path -LiteralPath (Join-Path $Game "local\$name.pak"))) { $name = 'Bulgarian' }
    $ini = Join-Path $Game 'Settings.ini'
    $lines = New-Object System.Collections.Generic.List[string]
    if (Test-Path -LiteralPath $ini) { foreach ($l in [IO.File]::ReadAllLines($ini, [Text.Encoding]::Default)) { $lines.Add($l) } }
    $sec = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -ieq '[Language]') { $sec = $i; break } }
    if ($sec -lt 0) { if ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim()) { $lines.Add('') }; $lines.Add('[Language]'); $lines.Add("Default=$name") }
    else {
        $done = $false
        for ($i = $sec + 1; $i -lt $lines.Count -and -not $lines[$i].Trim().StartsWith('['); $i++) {
            if ($lines[$i] -match '^\s*Default\s*=') { $lines[$i] = "Default=$name"; $done = $true; break }
        }
        if (-not $done) { $lines.Insert($sec + 1, "Default=$name") }
    }
    [IO.File]::WriteAllLines($ini, [string[]]$lines, [Text.Encoding]::Default)
}
function Do-Play {
    if (Game-Running) { Ask (T 'Running'); return }
    # check again right before starting (fast: only changed files are read)
    $r = Check-Files $script:Manifest
    if ($r.Bad.Count -gt 0 -or $r.Extra.Count -gt 0) { $script:LastCheck = $r; Set-State 'Repair' (T 'Changed'); return }
    New-Ticket
    try { Set-GameLang } catch {}
    Start-Process -FilePath (Join-Path $Game 'tpw.exe') -WorkingDirectory $Game
    $UI.Window.Close()
}

# ---------------------------------------------------------------- desktop shortcut
# Makes "Nemesis of the Roman Empire" on the desktop and in the game folder, with the Nemesis icon.
# Made once (and again if the game folder moves); existing shortcuts are refreshed so a new icon shows.
function Ensure-Shortcut {
    try {
        $ico = Join-Path $L 'NOTRE.ico'                      # the gold elephant coin
        if (-not (Test-Path -LiteralPath $ico)) { $ico = Join-Path $L 'Nemesis.ico' }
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
    Use-Edition (Read-Small $SelFile 'Classic')
    try { $script:Remote = To-Ver (Get-Text ($script:Ed.Raw + 'version.txt')) } catch {}
    $zip = $script:ZipFile
    Get-Download (Zip-Url) $zip 'Downloading update'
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
if ($Mode -ne 'owner') { Use-Edition (Read-Small $SelFile 'Classic') }
if ($Mode -eq 'nogui') { $script:IsOnline = Refresh-Remote; Decide; return }

# ---------------------------------------------------------------- window
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Ensure-Shortcut
[xml]$xaml = [IO.File]::ReadAllText((Join-Path $L 'launcher.xaml'), [Text.Encoding]::UTF8)
$win = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$UI = @{ Window = $win }
# taskbar: own identity (otherwise Windows groups the window under PowerShell and may show its icon)
try {
    Add-Type -Namespace Nemesis -Name Shell -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);' -ErrorAction Stop
    [void][Nemesis.Shell]::SetCurrentProcessExplicitAppUserModelID('NOTRE.Carthage.Launcher')
} catch {}
$wico = Join-Path $L 'NOTRE.ico'
if (-not (Test-Path -LiteralPath $wico)) { $wico = Join-Path $L 'Nemesis.ico' }
if (Test-Path -LiteralPath $wico) { try { $win.Icon = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object Uri($wico))) } catch {} }
foreach ($n in 'News', 'NewsHead', 'Status', 'Progress', 'Version', 'Main', 'Root', 'Coin', 'HeadBg', 'HeadEn', 'EdBg', 'EdEn',
             'FlagBg', 'FlagEn', 'FlagRu', 'FlagBgFrame', 'FlagEnFrame', 'FlagRuFrame', 'LangNote', 'TitleEn', 'CardClassic', 'CardLegacy',
             'CardClassicBox', 'CardClassicName', 'CardClassicDesc', 'CardClassicVer',
             'CardLegacyBox', 'CardLegacyName', 'CardLegacyDesc', 'CardLegacyVer') { $UI[$n] = $win.FindName($n) }

function Brush([string]$c) { return (New-Object Windows.Media.BrushConverter).ConvertFromString($c) }
function Spaced([string]$t) { return (($t.ToUpper().ToCharArray()) -join [string][char]0x200A) }
$script:Coins = @{}
foreach ($en in 'Classic', 'Legacy') {
    $cp = Join-Path $L ('coin_' + $en.ToLower() + '.png')
    if (Test-Path -LiteralPath $cp) {
        try { $bi = New-Object Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.CacheOption = 'OnLoad'; $bi.UriSource = New-Object Uri($cp); $bi.EndInit(); $script:Coins[$en] = $bi } catch {}
    }
}
# cards: the chosen edition is highlighted (gold left edge), the other is dim
function Show-Cards {
    if (-not $UI) { return }
    foreach ($en in 'Classic', 'Legacy') {
        $on = ($en -eq $script:Ed.Name)
        $box = $UI["Card${en}Box"]
        $box.Background = (Brush $(if ($on) { '#8C3C2D14' } else { '#B0120E0A' }))
        if ($on) {
            # gold left edge, darker gold for the other three sides
            $g = New-Object Windows.Media.LinearGradientBrush
            $g.StartPoint = New-Object Windows.Point(0, 0); $g.EndPoint = New-Object Windows.Point(1, 0)
            foreach ($st in @(@('#FFE0B85A', 0.0), @('#FFE0B85A', 0.019), @('#FF8A6A2E', 0.02), @('#FF8A6A2E', 1.0))) {
                $g.GradientStops.Add((New-Object Windows.Media.GradientStop(([Windows.Media.ColorConverter]::ConvertFromString($st[0])), $st[1])))
            }
            $box.BorderBrush = $g
        } else { $box.BorderBrush = (Brush '#5A4524') }
        $UI["Card${en}Name"].Text = (Ed-Title $en)
        $UI["Card${en}Name"].Foreground = (Brush $(if ($on) { '#E8C878' } else { '#C9B58A' }))
        $UI["Card${en}Desc"].Text = $(if ($en -eq 'Classic') { T 'EvDesc' } else { T 'LgDesc' })
        $UI["Card${en}Desc"].Foreground = (Brush $(if ($on) { '#C9B58A' } else { '#8F8068' }))
        $v = Read-Ver (Join-Path $Editions[$en].Dir 'remote_version.txt')
        $UI["Card${en}Ver"].Text = $(if ($v -gt 0) { Ver-Text $v } else { T 'Soon' })
        $UI["Card${en}Ver"].Foreground = (Brush $(if ($on) { '#E0B85A' } else { '#8F8068' }))
    }
}
# header, coin, flags and texts that depend on the edition and the language
function Show-Edition {
    $bg = ($script:Lang -eq 'bg')
    $UI.Window.Title = $(switch ($script:Lang) { 'bg' { "КАРТАГЕН $($script:Ed.Name)" } 'ru' { "NOTRE $($script:Ed.Name) - Темная звезда Римской империи" } default { "NOTRE $($script:Ed.Name) - Nemesis of the Roman Empire" } })
    $UI.TitleEn.Text = $(if ($script:Lang -eq 'ru') { 'Темная звезда Римской империи' } else { 'Nemesis of the Roman Empire' })
    $UI.TitleEn.FontSize = $(if ($script:Lang -eq 'ru') { 28 } else { 34 })
    $UI.LangNote.Text = (T 'LangNote')
    if ($script:Coins[$script:Ed.Name]) { $UI.Coin.Source = $script:Coins[$script:Ed.Name] }
    $UI.HeadBg.Visibility = $(if ($bg) { 'Visible' } else { 'Collapsed' })
    $UI.HeadEn.Visibility = $(if ($bg) { 'Collapsed' } else { 'Visible' })
    $UI.EdBg.Text = (Spaced $script:Ed.Name); $UI.EdEn.Text = (Spaced $script:Ed.Name)
    foreach ($lg in 'bg', 'en', 'ru') {
        $fr = $UI[@{ bg = 'FlagBgFrame'; en = 'FlagEnFrame'; ru = 'FlagRuFrame' }[$lg]]
        $on = ($lg -eq $script:Lang)
        $fr.BorderBrush = (Brush $(if ($on) { '#E0B85A' } else { '#00000000' })); $fr.Opacity = $(if ($on) { 1 } else { 0.45 })
    }
    $UI.NewsHead.Text = (T 'Notes')
    $UI.Main.Content = (Btn-Text $script:State)
    Show-Cards
}
function Pick-Edition([string]$name) {
    if ($script:Busy -or $name -eq $script:Ed.Name) { return }
    $script:Busy = $true
    try {
        Use-Edition $name
        $UI.News.Text = ''
        Show-Edition
        Say (T 'Connecting')
        $script:IsOnline = Refresh-Remote
        Decide
    } catch { Set-State 'Offline' ((T 'Error') + $_.Exception.Message) }
    finally { $script:Busy = $false }
}
function Pick-Lang([string]$lang) {
    if ($script:Busy -or $lang -eq $script:Lang) { return }
    $script:Lang = $lang
    [IO.File]::WriteAllText($LangFile, $lang)
    Show-Edition
    $script:Busy = $true
    try { Decide } catch { Set-State 'Offline' ((T 'Error') + $_.Exception.Message) } finally { $script:Busy = $false }
}
$UI.CardClassic.Add_Click({ Pick-Edition 'Classic' })
$UI.CardLegacy.Add_Click({ Pick-Edition 'Legacy' })
$UI.FlagBg.Add_Click({ Pick-Lang 'bg' })
$UI.FlagEn.Add_Click({ Pick-Lang 'en' })
$UI.FlagRu.Add_Click({ Pick-Lang 'ru' })
Show-Edition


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
            'Switch' { Do-Update $false }
            'Play'   { Do-Play }
        }
    } catch {
        Set-State $script:State ((T 'Error') + $_.Exception.Message)
        $UI.Main.IsEnabled = $true
    } finally { $script:Busy = $false }
})

$win.Add_ContentRendered({
    $script:Busy = $true
    try {
        Say (T 'Connecting')
        $script:IsOnline = Refresh-Remote
        Decide
    } catch {
        Set-State 'Offline' ((T 'Error') + $_.Exception.Message)
    } finally { $script:Busy = $false }
})

[void]$win.ShowDialog()
