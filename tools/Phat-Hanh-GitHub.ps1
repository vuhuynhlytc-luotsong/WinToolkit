<#
    PHÁT HÀNH BẢN MỚI LÊN GITHUB - PC Toolkit Kỹ Thuật (tác giả Huỳnh Vũ)
    Repo: https://github.com/vuhuynhlytc-luotsong/WinToolkit

    Script tự làm:
      1. (Tùy chọn) đổi số phiên bản + ngày cập nhật trong PCToolkit.ps1
      2. Tính mã SHA-256, ghi version.json + SHA256.txt, sửa số phiên bản trong README
      3. git add / commit / push lên GitHub
    Các máy bấm "Kiểm tra cập nhật" trong tool sẽ nhận bản mới.

    Cách dùng (mở PowerShell trong thư mục repo, hoặc bấm đúp tools\Phat-Hanh-GitHub.bat):
      .\tools\Phat-Hanh-GitHub.ps1                       -> hỏi số phiên bản và ghi chú
      .\tools\Phat-Hanh-GitHub.ps1 -Version 2.3 -Notes "Sửa lỗi A","Thêm tính năng B"
#>
param(
    [string]$Version,
    [string[]]$Notes,
    [switch]$Yes
)
$ErrorActionPreference = 'Continue'
$RepoUrl = 'https://github.com/vuhuynhlytc-luotsong/WinToolkit.git'
$RawVer  = 'https://raw.githubusercontent.com/vuhuynhlytc-luotsong/WinToolkit/main/version.json'
$Branch  = 'main'

function Say([string]$t, [string]$c = 'Gray') { Write-Host $t -ForegroundColor $c }
function Fail([string]$t) { Say ('LỖI: ' + $t) 'Red'; Read-Host 'Bấm Enter để thoát'; exit 1 }
function Run-Git { & git.exe @args; if ($LASTEXITCODE -ne 0) { Fail ('lệnh git ' + ($args -join ' ') + ' bị lỗi') } }

$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$utf8 = New-Object System.Text.UTF8Encoding($false)

# --- Thư mục repo = thư mục chứa PCToolkit.ps1 ---
$root = $PSScriptRoot
if (-not (Test-Path (Join-Path $root 'PCToolkit.ps1'))) { $root = Split-Path -Parent $PSScriptRoot }
$ps1 = Join-Path $root 'PCToolkit.ps1'
if (-not (Test-Path $ps1)) { Fail 'Không tìm thấy PCToolkit.ps1. Hãy để script này trong thư mục repo hoặc thư mục tools.' }
Set-Location $root
Say "=== PHÁT HÀNH PC TOOLKIT LÊN GITHUB ===" 'Cyan'
Say "Thư mục repo: $root"

# --- Kiểm tra Git ---
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Say 'Máy chưa cài Git.' 'Yellow'
    if ((Read-Host 'Cài Git bằng winget ngay? (y/n)') -eq 'y') {
        winget install --id Git.Git -e --source winget
        Fail 'Cài xong Git. Hãy ĐÓNG cửa sổ này, mở lại rồi chạy lại script.'
    }
    Fail 'Cần cài Git: https://git-scm.com/download/win'
}

# --- Đọc / đổi phiên bản trong PCToolkit.ps1 ---
$txt = [System.IO.File]::ReadAllText($ps1, [System.Text.Encoding]::UTF8)
$curVer = [regex]::Match($txt, "\`$AppVersion\s*=\s*'([^']+)'").Groups[1].Value
$curDate = [regex]::Match($txt, "\`$AppDate\s*=\s*'([^']+)'").Groups[1].Value
if (-not $curVer) { Fail 'Không đọc được $AppVersion trong PCToolkit.ps1' }

$remoteVer = $null
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
foreach ($u in @('https://api.github.com/repos/vuhuynhlytc-luotsong/WinToolkit/contents/version.json?ref=main', $RawVer)) {
    try {
        $wc = New-Object System.Net.WebClient; $wc.Encoding = [System.Text.Encoding]::UTF8
        $wc.Headers.Add('User-Agent', 'PCToolkit')
        if ($u -like '*api.github.com*') { $wc.Headers.Add('Accept', 'application/vnd.github.raw') }
        $remoteVer = (($wc.DownloadString($u)).TrimStart([char]0xFEFF) | ConvertFrom-Json).version
        if ($remoteVer) { break }
    } catch {}
}
Say ('Phiên bản trong file: v{0} ({1})   |   Trên GitHub: v{2}' -f $curVer, $curDate, $(if ($remoteVer) { $remoteVer } else { 'chưa có' }))

if (-not $Version) {
    $suggest = $curVer
    if ($remoteVer -and ([version]$curVer -le [version]$remoteVer)) {
        $p = ([version]$remoteVer)
        $suggest = '{0}.{1}' -f $p.Major, ($p.Minor + 1)
    }
    $in = Read-Host ('Số phiên bản phát hành [Enter = {0}]' -f $suggest)
    $Version = $in.Trim(); if (-not $Version) { $Version = $suggest }
}
try { [void][version]$Version } catch { Fail "Số phiên bản không hợp lệ: $Version (ví dụ đúng: 2.3)" }
if ($remoteVer -and ([version]$Version -le [version]$remoteVer)) {
    Say ('CẢNH BÁO: v{0} không lớn hơn bản trên GitHub (v{1}) - các máy sẽ KHÔNG thấy cập nhật.' -f $Version, $remoteVer) 'Yellow'
    if ((Read-Host 'Vẫn tiếp tục? (y/n)') -ne 'y') { exit 0 }
}

$today = (Get-Date).ToString('dd/MM/yyyy')
if ($Version -ne $curVer -or $curDate -ne $today) {
    $txt = [regex]::Replace($txt, "\`$AppVersion\s*=\s*'[^']+'", "`$AppVersion = '$Version'")
    $txt = [regex]::Replace($txt, "\`$AppDate\s*=\s*'[^']+'", "`$AppDate    = '$today'")
    $txt = [regex]::Replace($txt, 'PC TOOLKIT KỸ THUẬT  -  v[\d\.]+  \(cập nhật [\d/]+\)', ('PC TOOLKIT KỸ THUẬT  -  v{0}  (cập nhật {1})' -f $Version, $today))
    [System.IO.File]::WriteAllText($ps1, $txt, $utf8Bom)
    Say ('Đã đổi PCToolkit.ps1 thành v{0} (cập nhật {1})' -f $Version, $today) 'Green'
}

if (-not $Notes) {
    $line = Read-Host 'Ghi chú thay đổi (nhiều ý cách nhau bằng dấu ;)'
    $Notes = @($line.Split(';') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
if ($Notes.Count -eq 0) { $Notes = @('Cập nhật phiên bản ' + $Version) }

# --- version.json + SHA256.txt + README ---
$hash = (Get-FileHash -Path $ps1 -Algorithm SHA256).Hash
$obj = [ordered]@{ version = $Version; date = $today; file = 'PCToolkit.ps1'; sha256 = $hash; notes = @($Notes) }
[System.IO.File]::WriteAllText((Join-Path $root 'version.json'), ($obj | ConvertTo-Json -Depth 3), $utf8)
$lines = @("SHA-256 - PC Toolkit Ky Thuat v$Version (cap nhat $today) - Tac gia: Huynh Vu", '')
foreach ($f in @('PCToolkit.ps1', 'Chay-PCToolkit.bat', 'Chay-Che-Do-Kiem-Loi.bat')) {
    $p = Join-Path $root $f
    if (Test-Path $p) { $lines += ('{0}  {1}' -f (Get-FileHash -Path $p -Algorithm SHA256).Hash, $f) }
}
[System.IO.File]::WriteAllText((Join-Path $root 'SHA256.txt'), (($lines -join "`r`n") + "`r`n"), $utf8)
$readme = Join-Path $root 'README.md'
if (Test-Path $readme) {
    $r = [System.IO.File]::ReadAllText($readme, [System.Text.Encoding]::UTF8)
    $r = [regex]::Replace($r, 'Phiên bản hiện tại: \*\*v[\d\.]+\*\* \(cập nhật [\d/]+\)', ('Phiên bản hiện tại: **v{0}** (cập nhật {1})' -f $Version, $today))
    [System.IO.File]::WriteAllText($readme, $r, $utf8)
}
Say ('SHA-256 PCToolkit.ps1 = {0}' -f $hash) 'Green'

# --- Git: nối thư mục với repo GitHub (lần đầu) ---
if (-not (Test-Path (Join-Path $root '.git'))) {
    Say 'Lần đầu: nối thư mục này với repo GitHub...' 'Cyan'
    Run-Git init -q
    Run-Git checkout -q -B $Branch
    Run-Git remote add origin $RepoUrl
    Run-Git fetch -q origin $Branch
    & git.exe reset -q "origin/$Branch"    # giữ nguyên file trong thư mục, chỉ lấy lịch sử từ GitHub
}
Run-Git config core.autocrlf false
if (-not (& git.exe config user.name)) { Run-Git config user.name 'Huynh Vu' }
if (-not (& git.exe config user.email)) { Run-Git config user.email 'vuhuynhlytc-luotsong@users.noreply.github.com' }

# Có ai sửa trên web trước đó? Lấy về trước khi đẩy lên
Run-Git fetch -q origin $Branch
$behind = [int](& git.exe rev-list --count "HEAD..origin/$Branch")
if ($behind -gt 0) {
    Say "GitHub có $behind thay đổi mới hơn, đang lấy về..." 'Yellow'
    Run-Git pull -q --rebase --autostash origin $Branch
}

Run-Git add -A
Say ''
Say 'Các file sẽ đẩy lên:' 'Cyan'
& git.exe status --short
$changed = @(& git.exe status --porcelain)
if ($changed.Count -eq 0) { Say 'Không có gì thay đổi để đẩy lên.' 'Yellow'; Read-Host 'Bấm Enter để thoát'; exit 0 }
if (-not $Yes) {
    if ((Read-Host ('Đẩy v{0} lên GitHub? (y/n)' -f $Version)) -ne 'y') { Say 'Đã hủy (chưa đẩy gì).' 'Yellow'; exit 0 }
}
$msg = 'v{0} - {1}' -f $Version, ($Notes -join '; ')
Run-Git commit -q -m $msg
Say 'Đang đẩy lên GitHub (lần đầu có thể hiện cửa sổ đăng nhập GitHub)...' 'Cyan'
Run-Git push -u origin $Branch

Say ''
Say ('XONG! Đã phát hành v{0} lên GitHub.' -f $Version) 'Green'
Say 'Các máy bấm "Kiểm tra cập nhật" trong tool sẽ nhận bản mới (bản 2.4 trở lên: nhận ngay; bản cũ hơn: sau khoảng 5 phút).' 'Green'
Say $RawVer 'DarkGray'
if (-not $Yes) { Read-Host 'Bấm Enter để thoát' }
