#Requires -Version 5.1
<#
    PC TOOLKIT KỸ THUẬT  -  v3.0  (cập nhật 08/12/2026)
    https://github.com/vuhuynhlytc-luotsong/WinToolkit
    Tác giả: Huỳnh Vũ - Bản quyền (c) 2026 Huỳnh Vũ. Bảo lưu mọi quyền.
    Giấy phép: xem file LICENSE. Phần mềm cung cấp NGUYÊN TRẠNG, không bảo hành.

    Bộ công cụ cho kỹ thuật viên: kiểm tra máy, test thiết bị, driver,
    gỡ ứng dụng, mạng/IP, máy in LAN, tường lửa.

    - Mã nguồn dạng văn bản, đọc được toàn bộ bằng Notepad.
    - Chỉ kết nối Internet khi bạn bấm "Kiểm tra cập nhật" (GitHub) hoặc "Tìm driver" (Windows Update).
    - Bản cập nhật được kiểm tra mã SHA-256 trước khi thay, bản cũ được sao lưu để quay lại.
    - Không gửi dữ liệu đi đâu, không cài dịch vụ, không chạy ngầm.
    - Mọi thay đổi registry / IP / tường lửa đều được sao lưu tại C:\ProgramData\PCToolkit\Backup để hoàn tác.
#>
param([switch]$DebugMode)

# ============================================================
#  KHỞI ĐỘNG: cần quyền Administrator + Windows PowerShell 5.1 (STA)
# ============================================================
$__isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$__isSTA = ([System.Threading.Thread]::CurrentThread.GetApartmentState() -eq 'STA')
$__isDesktopPS = ($PSVersionTable.PSEdition -ne 'Core')
if (-not ($__isAdmin -and $__isSTA -and $__isDesktopPS)) {
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if ($DebugMode) { $argList = '-NoProfile -NoExit -ExecutionPolicy Bypass -STA -File "{0}" -DebugMode' -f $PSCommandPath }
    else { $argList = '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -STA -File "{0}"' -f $PSCommandPath }
    try {
        if ($__isAdmin) { Start-Process -FilePath $psExe -ArgumentList $argList }
        else { Start-Process -FilePath $psExe -ArgumentList $argList -Verb RunAs }
    } catch {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show('Tool cần quyền Administrator. Hãy chạy lại và bấm "Yes" khi Windows hỏi.', 'PC Toolkit')
    }
    exit
}

if (-not ('PCTK.Native' -as [type])) {
    Add-Type -Namespace PCTK -Name Native -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vKey);
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
[DllImport("winmm.dll", CharSet = CharSet.Unicode)] public static extern int mciSendString(string command, System.Text.StringBuilder buffer, int bufferSize, IntPtr hwndCallback);
'@
}
# Hiển thị nét trên màn hình đặt tỷ lệ 125% / 150% (bản 1 bị mờ)
try { [void][PCTK.Native]::SetProcessDPIAware() } catch {}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()

trap {
    $msg = "Lỗi không mong muốn:`r`n`r`n" + $_.Exception.Message + "`r`n`r`nDòng: " + $_.InvocationInfo.ScriptLineNumber + "`r`n" + $_.InvocationInfo.Line
    try { Add-Content -Path (Join-Path $env:ProgramData 'PCToolkit\Logs\crash.txt') -Value ((Get-Date -Format s) + ' ' + $msg) -Encoding UTF8 } catch {}
    [void][System.Windows.Forms.MessageBox]::Show($msg, 'PC Toolkit - Lỗi', 'OK', 'Error')
    continue
}

if (-not $DebugMode) { try { [void][PCTK.Native]::ShowWindow([PCTK.Native]::GetConsoleWindow(), 0) } catch {} }

# ============================================================
#  CẤU HÌNH CHUNG
# ============================================================
$AppName    = 'PC Toolkit Kỹ Thuật'
$AppVersion = '3.0'
$AppDate    = '08/12/2026'
$AppAuthor  = 'Huỳnh Vũ'
$RepoOwner  = 'vuhuynhlytc-luotsong'
$RepoName   = 'WinToolkit'
$RepoBranch = 'main'
$RepoRaw    = 'https://raw.githubusercontent.com/{0}/{1}/{2}/' -f $RepoOwner, $RepoName, $RepoBranch
$RepoWeb    = 'https://github.com/{0}/{1}' -f $RepoOwner, $RepoName
$RepoApi    = 'https://api.github.com/repos/{0}/{1}/contents/' -f $RepoOwner, $RepoName
$DataDir    = Join-Path $env:ProgramData 'PCToolkit'
$BackupDir  = Join-Path $DataDir 'Backup'
$ReportDir  = Join-Path $DataDir 'Reports'
$LogDir     = Join-Path $DataDir 'Logs'
foreach ($d in @($DataDir, $BackupDir, $ReportDir, $LogDir)) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}
# Chỉ Administrator và SYSTEM được đọc/ghi thư mục dữ liệu (sao lưu, nhật ký, vùng cách ly)
try { & icacls.exe $DataDir /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' /C /Q 2>&1 | Out-Null } catch {}
$LogFile       = Join-Path $LogDir ('log_{0}.txt' -f (Get-Date -Format 'yyyyMMdd'))
$SettingsFile  = Join-Path $DataDir 'settings.json'
$RegBackupFile = Join-Path $BackupDir 'registry-changes.json'
$MicFile       = Join-Path $DataDir 'mic_test.wav'

$__g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
$script:Scale = $__g.DpiX / 96.0
$__g.Dispose()
if ($script:Scale -lt 1) { $script:Scale = 1 }

$script:LogBox     = $null
$script:InfoRows   = @()
$script:Jobs       = New-Object System.Collections.ArrayList
$script:FwBackedUp = $false

# ============================================================
#  MÀU SẮC (theo bản thiết kế v2)
# ============================================================
function Hex([string]$h) { return [System.Drawing.ColorTranslator]::FromHtml($h) }
$UI = @{
    Bg = Hex '#F1F5F9'; Card = [System.Drawing.Color]::White; Border = Hex '#E2E8F0'; Input = Hex '#CBD5E1'
    Text = Hex '#0F172A'; Muted = Hex '#475569'; Soft = Hex '#F8FAFC'
    Side = Hex '#0F172A'; SideHover = Hex '#1E293B'; SideText = Hex '#CBD5E1'; SideMuted = Hex '#94A3B8'
    Accent = Hex '#1D4ED8'; Green = Hex '#15803D'; Red = Hex '#B91C1C'; Amber = Hex '#B45309'; Log = Hex '#0B1220'
}
$Badge = @{
    ok   = @((Hex '#DCFCE7'), (Hex '#166534'))
    warn = @((Hex '#FEF3C7'), (Hex '#78350F'))
    bad  = @((Hex '#FEE2E2'), (Hex '#991B1B'))
    info = @((Hex '#DBEAFE'), (Hex '#1E3A8A'))
    none = @((Hex '#F1F5F9'), (Hex '#334155'))
}
$FontUI    = New-Object System.Drawing.Font('Segoe UI', 9)
$FontBold  = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$FontSmall = New-Object System.Drawing.Font('Segoe UI', 8.5)
$FontH1    = New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold)
$FontMono  = New-Object System.Drawing.Font('Consolas', 9)
$FontIcon  = New-Object System.Drawing.Font('Segoe MDL2 Assets', 11)
$script:BorderPen = New-Object System.Drawing.Pen($UI.Border, 1)

# ============================================================
#  HÀM TIỆN ÍCH GIAO DIỆN
# ============================================================
function S([double]$v) { [int][Math]::Round($v * $script:Scale) }

function Add-Ctl($parent, $ctl, $x, $y, $w, $h) {
    $ctl.Location = New-Object System.Drawing.Point((S $x), (S $y))
    $ctl.Size = New-Object System.Drawing.Size((S $w), (S $h))
    $parent.Controls.Add($ctl)
    return $ctl
}

function Set-BtnKind($b, [string]$kind) {
    $b.FlatAppearance.BorderSize = 1
    switch ($kind) {
        'primary' { $b.BackColor = $UI.Accent; $b.ForeColor = [System.Drawing.Color]::White; $b.FlatAppearance.BorderColor = $UI.Accent; $b.Font = $FontBold }
        'danger'  { $b.BackColor = $UI.Red;    $b.ForeColor = [System.Drawing.Color]::White; $b.FlatAppearance.BorderColor = $UI.Red;    $b.Font = $FontBold }
        'success' { $b.BackColor = $UI.Green;  $b.ForeColor = [System.Drawing.Color]::White; $b.FlatAppearance.BorderColor = $UI.Green;  $b.Font = $FontBold }
        default   { $b.BackColor = [System.Drawing.Color]::White; $b.ForeColor = $UI.Text; $b.FlatAppearance.BorderColor = $UI.Input; $b.Font = $FontUI }
    }
}

function New-Button($parent, [string]$text, $x, $y, $w, $h, [scriptblock]$onClick, [string]$Kind = 'normal') {
    $b = New-Object System.Windows.Forms.Button
    $b.UseMnemonic = $false
    $b.Text = $text
    $b.FlatStyle = 'Flat'
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.UseVisualStyleBackColor = $false
    Set-BtnKind $b $Kind
    [void](Add-Ctl $parent $b $x $y $w $h)
    if ($onClick) { $b.Add_Click($onClick) }
    return $b
}

function New-Label($parent, [string]$text, $x, $y, $w, $h, [switch]$Bold, [switch]$Muted, [System.Drawing.Font]$Font = $null) {
    $l = New-Object System.Windows.Forms.Label
    $l.UseMnemonic = $false
    $l.Text = $text
    $l.TextAlign = 'MiddleLeft'
    $l.BackColor = [System.Drawing.Color]::Transparent
    $l.ForeColor = $UI.Text
    if ($Bold) { $l.Font = $FontBold }
    if ($Muted) { $l.ForeColor = $UI.Muted }
    if ($Font) { $l.Font = $Font }
    [void](Add-Ctl $parent $l $x $y $w $h)
    return $l
}

function New-TextBox($parent, $x, $y, $w, $h, [string]$text = '', [switch]$Multi, [switch]$ReadOnly) {
    $t = New-Object System.Windows.Forms.TextBox
    $t.Text = $text
    $t.BorderStyle = 'FixedSingle'
    if ($Multi) { $t.Multiline = $true; $t.ScrollBars = 'Vertical' }
    if ($ReadOnly) { $t.ReadOnly = $true; $t.BackColor = $UI.Soft }
    [void](Add-Ctl $parent $t $x $y $w $h)
    return $t
}

function New-Combo($parent, $x, $y, $w, [string[]]$items, [switch]$Editable) {
    $c = New-Object System.Windows.Forms.ComboBox
    if (-not $Editable) { $c.DropDownStyle = 'DropDownList' }
    $c.FlatStyle = 'Flat'
    foreach ($i in $items) { [void]$c.Items.Add($i) }
    if ($c.Items.Count -gt 0) { $c.SelectedIndex = 0 }
    [void](Add-Ctl $parent $c $x $y $w 24)
    return $c
}

function New-Card($parent, $x, $y, $w, $h, [string]$title = '') {
    $p = New-Object System.Windows.Forms.Panel
    $p.BackColor = $UI.Card
    $p.Add_Paint({ param($s, $e)
        $r = $s.ClientRectangle; $r.Width -= 1; $r.Height -= 1
        $e.Graphics.DrawRectangle($script:BorderPen, $r)
    })
    [void](Add-Ctl $parent $p $x $y $w $h)
    if ($title) {
        $tl = New-Label $p $title 14 6 ($w - 28) 28 -Bold
        $tl.AutoSize = $true
        $tl.Top = (S 12)
        $line = New-Object System.Windows.Forms.Panel
        $line.BackColor = $UI.Border
        [void](Add-Ctl $p $line 1 39 ($w - 2) 1)
    }
    return $p
}

function New-ListView($parent, $x, $y, $w, $h, [string[]]$cols, [switch]$Check) {
    $lv = New-Object System.Windows.Forms.ListView
    $lv.View = 'Details'
    $lv.FullRowSelect = $true
    $lv.GridLines = $false
    $lv.HideSelection = $false
    $lv.BorderStyle = 'None'
    $lv.CheckBoxes = [bool]$Check
    foreach ($c in $cols) {
        $p = $c.Split(':')
        [void]$lv.Columns.Add($p[0], (S ([int]$p[1])))
    }
    [void](Add-Ctl $parent $lv $x $y $w $h)
    return $lv
}

function Add-LVRow($lv, [object[]]$vals, $tag = $null, $group = $null) {
    $it = New-Object System.Windows.Forms.ListViewItem([string]$vals[0])
    for ($i = 1; $i -lt $vals.Count; $i++) { [void]$it.SubItems.Add([string]$vals[$i]) }
    if ($null -ne $tag) { $it.Tag = $tag }
    if ($null -ne $group) { $it.Group = $group }
    [void]$lv.Items.Add($it)
    return $it
}

function Set-Badge($lbl, [string]$text, [string]$kind) {
    $k = $Badge[$kind]; if (-not $k) { $k = $Badge['none'] }
    $lbl.Text = $text
    $lbl.BackColor = $k[0]
    $lbl.ForeColor = $k[1]
}

function New-Badge($parent, [string]$text, $x, $y, $w, [string]$kind = 'none') {
    $l = New-Object System.Windows.Forms.Label
    $l.UseMnemonic = $false
    $l.TextAlign = 'MiddleCenter'
    $l.Font = New-Object System.Drawing.Font('Segoe UI', 7.5, [System.Drawing.FontStyle]::Bold)
    [void](Add-Ctl $parent $l $x $y $w 20)
    Set-Badge $l $text $kind
    return $l
}

function New-Toggle($parent, $x, $y, [scriptblock]$onClick) {
    # Công tắc bật/tắt: nút nhỏ đổi màu
    $b = New-Object System.Windows.Forms.Button
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.Font = New-Object System.Drawing.Font('Segoe UI', 8, [System.Drawing.FontStyle]::Bold)
    [void](Add-Ctl $parent $b $x $y 64 26)
    Set-Toggle $b $false
    if ($onClick) { $b.Add_Click($onClick) }
    return $b
}
function Set-Toggle($b, [bool]$on) {
    if ($on) { $b.Text = 'BẬT'; $b.BackColor = $UI.Green; $b.ForeColor = [System.Drawing.Color]::White }
    else { $b.Text = 'TẮT'; $b.BackColor = Hex '#CBD5E1'; $b.ForeColor = $UI.Text }
}

function New-FlatBtn($parent, [string]$text, $x, $y, $w, $h, [scriptblock]$onClick) {
    # Nút dạng Label: không chiếm focus bàn phím (dùng trong cửa sổ test)
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.TextAlign = 'MiddleCenter'
    $l.BorderStyle = 'FixedSingle'
    $l.BackColor = [System.Drawing.Color]::FromArgb(230, 230, 230)
    $l.ForeColor = [System.Drawing.Color]::Black
    $l.Cursor = [System.Windows.Forms.Cursors]::Hand
    [void](Add-Ctl $parent $l $x $y $w $h)
    if ($onClick) { $l.Add_Click($onClick) }
    return $l
}

function HE($t) { [System.Net.WebUtility]::HtmlEncode([string]$t) }

function Confirm-Action([string]$msg) {
    return ([System.Windows.Forms.MessageBox]::Show($msg, $AppName, 'YesNo', 'Warning') -eq 'Yes')
}

function Show-Info([string]$msg) { [void][System.Windows.Forms.MessageBox]::Show($msg, $AppName, 'OK', 'Information') }

# ============================================================
#  NHẬT KÝ
# ============================================================
function Write-Log([string]$msg, [string]$level = 'INFO') {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $msg
    try { Add-Content -Path $LogFile -Value ('{0} [{1}] {2}' -f (Get-Date -Format s), $level, $msg) -Encoding UTF8 } catch {}
    if ($script:LogBox) {
        $color = Hex '#CBD5E1'
        if ($level -eq 'OK')    { $color = Hex '#86EFAC' }
        if ($level -eq 'WARN')  { $color = Hex '#FCD34D' }
        if ($level -eq 'ERROR') { $color = Hex '#FCA5A5' }
        $script:LogBox.SelectionStart = $script:LogBox.TextLength
        $script:LogBox.SelectionLength = 0
        $script:LogBox.SelectionColor = $color
        $script:LogBox.AppendText($line + "`r`n")
        $script:LogBox.ScrollToCaret()
    }
}

function Write-CmdOutput($out) {
    foreach ($l in (($out | Out-String) -split "`r?`n")) { if ($l.Trim()) { Write-Log ('   ' + $l.TrimEnd()) } }
}

# ============================================================
#  CHẠY NỀN (không treo giao diện)
# ============================================================
function Set-Busy([bool]$on, [string]$text = '') {
    if (-not $script:StatusLbl) { return }
    if ($on) {
        $script:Prog.Visible = $true
        $script:StatusDot.ForeColor = Hex '#F59E0B'
        $script:StatusLbl.Text = "Đang xử lý: $text ..."
    } else {
        $script:Prog.Visible = $false
        $script:StatusDot.ForeColor = Hex '#16A34A'
        $script:StatusLbl.Text = 'Sẵn sàng'
    }
}

function Start-Bg {
    param([scriptblock]$Script, [object[]]$ArgList = @(), [scriptblock]$OnDone, [string]$Title = 'tác vụ', [switch]$Quiet)
    $ps = [powershell]::Create()
    [void]$ps.AddScript($Script.ToString())
    foreach ($a in $ArgList) { [void]$ps.AddArgument($a) }
    $h = $ps.BeginInvoke()
    [void]$script:Jobs.Add([pscustomobject]@{ PS = $ps; Handle = $h; OnDone = $OnDone; Title = $Title })
    if (-not $Quiet) { Write-Log "Bắt đầu: $Title" }
    Set-Busy $true $Title
}

$script:JobTimer = New-Object System.Windows.Forms.Timer
$script:JobTimer.Interval = 250
$script:JobTimer.Add_Tick({
    if ($script:Jobs.Count -eq 0) { return }
    $done = @($script:Jobs | Where-Object { $_.Handle.IsCompleted })
    foreach ($j in $done) {
        [void]$script:Jobs.Remove($j)
        $result = $null
        try { $result = $j.PS.EndInvoke($j.Handle) } catch { Write-Log ('Lỗi khi chạy "' + $j.Title + '": ' + $_.Exception.Message) 'ERROR' }
        try { foreach ($e in $j.PS.Streams.Error) { Write-Log ('   ! ' + $e.ToString()) 'WARN' } } catch {}
        $j.PS.Dispose()
        try { if ($j.OnDone) { & $j.OnDone @($result) } } catch { Write-Log ('Lỗi xử lý kết quả: ' + $_.Exception.Message) 'ERROR' }
    }
    if ($script:Jobs.Count -eq 0) { Set-Busy $false } else { Set-Busy $true $script:Jobs[0].Title }
})

# ============================================================
#  SAO LƯU / HOÀN TÁC REGISTRY
# ============================================================
function Get-RegBackups {
    if (Test-Path $RegBackupFile) {
        try { return @(Get-Content -Path $RegBackupFile -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return @() }
    }
    return @()
}

function Save-RegBackups($list) {
    ConvertTo-Json -InputObject @($list) -Depth 5 | Set-Content -Path $RegBackupFile -Encoding UTF8
}

function Get-RegValue([string]$Path, [string]$Name) {
    try {
        if (-not (Test-Path $Path)) { return $null }
        $k = Get-Item -Path $Path
        if ($k.GetValueNames() -contains $Name) { return $k.GetValue($Name) }
    } catch {}
    return $null
}

function Set-RegValueSafe([string]$Path, [string]$Name, $Value, [string]$Type = 'DWord', [string]$Tag = 'chung') {
    $existed = $false; $old = $null; $oldType = $null
    if (Test-Path $Path) {
        $key = Get-Item -Path $Path
        if ($key.GetValueNames() -contains $Name) {
            $existed = $true
            $old = $key.GetValue($Name)
            $oldType = $key.GetValueKind($Name).ToString()
        }
    } else {
        New-Item -Path $Path -Force | Out-Null
    }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
    $list = New-Object System.Collections.ArrayList
    foreach ($b in (Get-RegBackups)) { [void]$list.Add($b) }
    [void]$list.Add([pscustomobject]@{ Time = (Get-Date -Format s); Tag = $Tag; Path = $Path; Name = $Name; Existed = $existed; OldValue = $old; OldType = $oldType; NewValue = $Value })
    Save-RegBackups $list
    Write-Log ('Registry: {0} \ {1} = {2}  (cũ: {3})' -f $Path, $Name, $Value, $(if ($existed) { $old } else { 'chưa có' }))
}

function Restore-RegBackup([string]$Tag) {
    $all = @(Get-RegBackups)
    $mine = @($all | Where-Object { $_.Tag -eq $Tag })
    if ($mine.Count -eq 0) { Write-Log "Không có thay đổi registry nào ($Tag) để hoàn tác." 'WARN'; return $false }
    [array]::Reverse($mine)
    foreach ($b in $mine) {
        try {
            if ($b.Existed) {
                if (-not (Test-Path $b.Path)) { New-Item -Path $b.Path -Force | Out-Null }
                New-ItemProperty -Path $b.Path -Name $b.Name -Value $b.OldValue -PropertyType $b.OldType -Force | Out-Null
                Write-Log ('Hoàn tác: {0} \ {1} = {2}' -f $b.Path, $b.Name, $b.OldValue) 'OK'
            } else {
                Remove-ItemProperty -Path $b.Path -Name $b.Name -ErrorAction SilentlyContinue
                Write-Log ('Hoàn tác: xóa {0} \ {1}' -f $b.Path, $b.Name) 'OK'
            }
        } catch { Write-Log ('Không hoàn tác được {0}: {1}' -f $b.Name, $_.Exception.Message) 'ERROR' }
    }
    Save-RegBackups @($all | Where-Object { $_.Tag -ne $Tag })
    return $true
}

# ============================================================
#  CÀI ĐẶT (tên cửa hàng, KTV...)
# ============================================================
$script:Settings = [pscustomobject]@{ TermsAccepted = '' }
if (Test-Path $SettingsFile) {
    try {
        $tmp = Get-Content -Path $SettingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($tmp.TermsAccepted) { $script:Settings.TermsAccepted = [string]$tmp.TermsAccepted }
    } catch {}
}
function Save-Settings { $script:Settings | ConvertTo-Json | Set-Content -Path $SettingsFile -Encoding UTF8 }

# ============================================================
#  GIẤY PHÉP & MIỄN TRỪ TRÁCH NHIỆM
# ============================================================
$TermsVersion = '1'
$LicenseText = @'
PC TOOLKIT KỸ THUẬT - GIẤY PHÉP SỬ DỤNG
Bản quyền (c) 2026 Huỳnh Vũ. Bảo lưu mọi quyền.
Kho chính thức: https://github.com/vuhuynhlytc-luotsong/WinToolkit

Phần mềm "PC Toolkit Kỹ Thuật" (sau đây gọi là "Phần mềm") được tác giả Huỳnh Vũ
cung cấp MIỄN PHÍ theo các điều khoản dưới đây. Khi tải về, sao chép hoặc sử dụng
Phần mềm, bạn đồng ý với toàn bộ các điều khoản này.

1. BẠN ĐƯỢC PHÉP
   a) Sử dụng Phần mềm miễn phí, cho mục đích cá nhân hoặc trong công việc
      (kể cả khi sửa chữa, bảo trì máy tính cho khách hàng).
   b) Xem toàn bộ mã nguồn để kiểm tra tính an toàn.
   c) Chia sẻ đường link kho chính thức ở trên.
   d) Chia sẻ lại bản gốc NGUYÊN VẸN (không chỉnh sửa bất kỳ file nào),
      miễn phí, và phải kèm theo file LICENSE này.
   e) Tự chỉnh sửa Phần mềm để dùng riêng trong nội bộ, KHÔNG được phát tán
      bản đã chỉnh sửa.

2. BẠN KHÔNG ĐƯỢC
   a) Phát hành, đăng tải, chia sẻ bản đã chỉnh sửa của Phần mềm.
   b) Bán, cho thuê, thu phí tải về, hoặc đóng gói Phần mềm vào sản phẩm khác.
   c) Xóa, sửa thông tin tác giả, tên Phần mềm, giấy phép này.
   d) Phát hành phần mềm khác dưới tên "PC Toolkit Kỹ Thuật" hoặc mạo danh tác giả.
   e) Chèn thêm mã, file hoặc chương trình khác vào Phần mềm rồi phát tán.
   f) Dùng Phần mềm để truy cập, thay đổi máy tính mà không được chủ máy cho phép.

3. MIỄN TRỪ TRÁCH NHIỆM
   Phần mềm được cung cấp "NGUYÊN TRẠNG" (AS IS), KHÔNG KÈM BẤT KỲ BẢO HÀNH NÀO,
   dù rõ ràng hay ngụ ý, bao gồm nhưng không giới hạn ở bảo đảm về tính phù hợp
   cho một mục đích cụ thể. Phần mềm thực hiện các thay đổi hệ thống (registry,
   cấu hình mạng, tường lửa, máy in, driver, gỡ phần mềm). Người sử dụng tự chịu
   trách nhiệm về việc sử dụng Phần mềm và nên sao lưu dữ liệu quan trọng trước
   khi thực hiện thay đổi. Trong mọi trường hợp, tác giả không chịu trách nhiệm
   về bất kỳ mất mát dữ liệu, hư hỏng, gián đoạn hoặc thiệt hại nào, trực tiếp
   hay gián tiếp, phát sinh từ việc sử dụng hoặc không thể sử dụng Phần mềm.

4. PHẦN MỀM VÀ NHÃN HIỆU CỦA BÊN THỨ BA
   Tên các sản phẩm, công ty (Microsoft, Windows và các phần mềm khác) thuộc về
   chủ sở hữu tương ứng và chỉ được nhắc đến để nhận diện. Các ghi chú như
   "thường cài kèm", "dùng thử", "bị xếp loại PUP" trong Phần mềm chỉ mang tính
   tham khảo cho kỹ thuật viên, không phải đánh giá chính thức về sản phẩm đó.

5. CHẤM DỨT
   Nếu vi phạm bất kỳ điều khoản nào ở trên, quyền sử dụng Phần mềm của bạn tự
   động chấm dứt, và bạn phải xóa toàn bộ bản sao Phần mềm.

6. NGÔN NGỮ
   Giấy phép này có bản tiếng Việt và tiếng Anh. Khi có khác biệt, bản tiếng
   Việt được ưu tiên áp dụng.

Liên hệ tác giả: https://github.com/vuhuynhlytc-luotsong/WinToolkit
'@

function Show-Terms([switch]$FirstRun) {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'Giấy phép sử dụng và miễn trừ trách nhiệm - ' + $AppName
    $d.StartPosition = 'CenterScreen'
    $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.Font = $FontUI; $d.BackColor = [System.Drawing.Color]::White
    $d.ClientSize = New-Object System.Drawing.Size((S 760), (S 560))
    try { $d.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon((Join-Path $env:SystemRoot 'System32\msinfo32.exe')) } catch {}
    $t1 = New-Label $d 'Vui lòng đọc kỹ trước khi sử dụng' 18 12 720 26 -Font (New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold))
    $tb = New-TextBox $d 18 44 724 410 ($LicenseText -replace "`r?`n", "`r`n") -Multi -ReadOnly
    $tb.BackColor = [System.Drawing.Color]::White
    $tb.Select(0, 0)
    if ($FirstRun) {
        $ck = New-Object System.Windows.Forms.CheckBox
        $ck.Text = 'Tôi đã đọc, hiểu và đồng ý với giấy phép và miễn trừ trách nhiệm ở trên'
        [void](Add-Ctl $d $ck 18 464 724 26)
        $ok = New-Button $d 'Đồng ý và tiếp tục' 476 504 150 36 { $this.FindForm().DialogResult = 'OK' } 'primary'
        $ok.Enabled = $false
        $ck.Tag = $ok
        $ck.Add_CheckedChanged({ $this.Tag.Enabled = $this.Checked })
        $no = New-Button $d 'Thoát' 636 504 106 36 { $this.FindForm().DialogResult = 'Cancel' }
        $d.CancelButton = $no
        $res = $d.ShowDialog()
    } else {
        $cl = New-Button $d 'Đóng' 636 504 106 36 { $this.FindForm().DialogResult = 'OK' } 'primary'
        $d.CancelButton = $cl
        $res = $d.ShowDialog($form)
    }
    $d.Dispose()
    return ($res -eq 'OK')
}

# ============================================================
#  CỬA SỔ CHÍNH: thanh tiêu đề - menu trái - nội dung - nhật ký - thanh trạng thái
# ============================================================
$form = New-Object System.Windows.Forms.Form
$form.Text = "$AppName  v$AppVersion"
$form.Font = $FontUI
$form.AutoScaleMode = 'None'
$form.ClientSize = New-Object System.Drawing.Size((S 1260), (S 820))
$form.MinimumSize = New-Object System.Drawing.Size((S 900), (S 600))
$form.StartPosition = 'CenterScreen'
$form.BackColor = $UI.Bg
try { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon((Join-Path $env:SystemRoot 'System32\msinfo32.exe')) } catch {}
$__wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
if ($form.Width -gt $__wa.Width -or $form.Height -gt $__wa.Height) { $form.WindowState = 'Maximized' }

# --- Khung chính (thêm vùng Fill trước, các vùng bám cạnh sau) ---
$mainArea = New-Object System.Windows.Forms.Panel
$mainArea.Dock = 'Fill'
$form.Controls.Add($mainArea)

$sidebar = New-Object System.Windows.Forms.Panel
$sidebar.Dock = 'Left'
$sidebar.Width = (S 228)
$sidebar.BackColor = $UI.Side
$form.Controls.Add($sidebar)

$statusBar = New-Object System.Windows.Forms.Panel
$statusBar.Dock = 'Bottom'
$statusBar.Height = (S 30)
$statusBar.BackColor = $UI.Card
$form.Controls.Add($statusBar)

$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'
$header.Height = (S 58)
$header.BackColor = $UI.Card
$form.Controls.Add($header)
$form.PerformLayout()

# --- Thanh tiêu đề ---
$logo = New-Object System.Windows.Forms.Label
$logo.BackColor = $UI.Accent
$logo.ForeColor = [System.Drawing.Color]::White
$logo.Font = New-Object System.Drawing.Font('Segoe MDL2 Assets', 14)
$logo.Text = [string][char]0xE7F8
$logo.TextAlign = 'MiddleCenter'
[void](Add-Ctl $header $logo 18 12 34 34)
[void](New-Label $header $AppName 62 9 260 22 -Font (New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)))
[void](New-Label $header 'Bộ công cụ cho kỹ thuật viên máy tính' 62 30 260 18 -Muted -Font $FontSmall)
$verBadge = New-Badge $header ('v{0} · cập nhật {1}' -f $AppVersion, $AppDate) 326 19 160 'info'
$verBadge.Height = (S 22)

$hdrRight = New-Object System.Windows.Forms.FlowLayoutPanel
$hdrRight.FlowDirection = 'RightToLeft'
$hdrRight.WrapContents = $false
$hdrRight.BackColor = [System.Drawing.Color]::Transparent
$hdrRight.Anchor = 'Top,Right'
[void](Add-Ctl $header $hdrRight 560 13 680 34)
$hdrRight.Left = $header.Width - $hdrRight.Width - (S 18)
$adminLbl = New-Object System.Windows.Forms.Label
$adminLbl.AutoSize = $false
$adminLbl.Size = New-Object System.Drawing.Size((S 120), (S 30))
$adminLbl.TextAlign = 'MiddleCenter'
$adminLbl.Font = New-Object System.Drawing.Font('Segoe UI', 8, [System.Drawing.FontStyle]::Bold)
Set-Badge $adminLbl 'ADMINISTRATOR' 'ok'
$machineLbl = New-Object System.Windows.Forms.Label
$machineLbl.AutoSize = $false
$machineLbl.Size = New-Object System.Drawing.Size((S 330), (S 30))
$machineLbl.TextAlign = 'MiddleRight'
$machineLbl.ForeColor = $UI.Text
$machineLbl.Text = $env:COMPUTERNAME
$btnUpdTop = New-Object System.Windows.Forms.Button
$btnUpdTop.Text = 'Kiểm tra cập nhật'
$btnUpdTop.FlatStyle = 'Flat'
$btnUpdTop.Cursor = [System.Windows.Forms.Cursors]::Hand
Set-BtnKind $btnUpdTop 'normal'
$btnUpdTop.Size = New-Object System.Drawing.Size((S 130), (S 30))
$btnUpdTop.Add_Click({ Invoke-UpdateCheck })
[void]$hdrRight.Controls.Add($adminLbl)
[void]$hdrRight.Controls.Add($btnUpdTop)
[void]$hdrRight.Controls.Add($machineLbl)
$hdrLine = New-Object System.Windows.Forms.Panel
$hdrLine.BackColor = $UI.Border
$hdrLine.Dock = 'Bottom'
$hdrLine.Height = 1
$header.Controls.Add($hdrLine)

# --- Thanh trạng thái ---
$stLine = New-Object System.Windows.Forms.Panel
$stLine.BackColor = $UI.Border
$stLine.Dock = 'Top'
$stLine.Height = 1
$statusBar.Controls.Add($stLine)
$script:StatusDot = New-Label $statusBar ([string][char]0x25CF) 14 5 16 20
$script:StatusDot.ForeColor = Hex '#16A34A'
$script:StatusLbl = New-Label $statusBar 'Sẵn sàng' 32 5 520 20
$script:Prog = New-Object System.Windows.Forms.ProgressBar
$script:Prog.Style = 'Marquee'
$script:Prog.MarqueeAnimationSpeed = 30
$script:Prog.Visible = $false
[void](Add-Ctl $statusBar $script:Prog 560 11 160 8)
$stRight = New-Label $statusBar ('Dữ liệu: {0}     © {1}' -f $DataDir, $AppAuthor) 700 5 330 20 -Muted
$stRight.TextAlign = 'MiddleRight'
$stRight.Anchor = 'Top,Right'
$stRight.Left = $statusBar.Width - $stRight.Width - (S 14)

# --- Vùng nội dung + nhật ký ---
$contentHost = New-Object System.Windows.Forms.Panel
$contentHost.Dock = 'Fill'
$contentHost.BackColor = $UI.Bg
$mainArea.Controls.Add($contentHost)
$logHost = New-Object System.Windows.Forms.Panel
$logHost.Dock = 'Bottom'
$logHost.Height = (S 104)
$logHost.BackColor = $UI.Log
$logHost.Padding = New-Object System.Windows.Forms.Padding((S 14), (S 6), (S 6), (S 4))
$mainArea.Controls.Add($logHost)
$script:LogBox = New-Object System.Windows.Forms.RichTextBox
$script:LogBox.Dock = 'Fill'
$script:LogBox.ReadOnly = $true
$script:LogBox.BorderStyle = 'None'
$script:LogBox.BackColor = $UI.Log
$script:LogBox.ForeColor = Hex '#CBD5E1'
$script:LogBox.Font = $FontMono
$logHost.Controls.Add($script:LogBox)

# --- Menu trái ---
$navTitle = New-Label $sidebar 'CÔNG CỤ' 22 12 180 22 -Font (New-Object System.Drawing.Font('Segoe UI', 8, [System.Drawing.FontStyle]::Bold))
$navTitle.ForeColor = $UI.SideMuted
$script:Pages = [ordered]@{}
$script:Nav = @{}
$script:CurrentPage = ''

function Select-Page([string]$key) {
    foreach ($k in $script:Pages.Keys) {
        $isMe = ($k -eq $key)
        $script:Pages[$k].Visible = $isMe
        $n = $script:Nav[$k]
        if ($isMe) { $n.Panel.BackColor = $UI.Accent; $n.Text.ForeColor = [System.Drawing.Color]::White; $n.Icon.ForeColor = [System.Drawing.Color]::White; $n.Text.Font = $FontBold }
        else { $n.Panel.BackColor = $UI.Side; $n.Text.ForeColor = $UI.SideText; $n.Icon.ForeColor = $UI.SideText; $n.Text.Font = $FontUI }
    }
    $script:CurrentPage = $key
    if ($key -eq 'bloat' -and -not $script:BloatScanned) { $script:BloatScanned = $true; Start-W32Scan; Start-BloatScan }
    $script:Pages[$key].Focus() | Out-Null
}

$navY = 40
function New-Page([string]$key, [string]$title, [int]$glyph, [string]$subtitle) {
    $pg = New-Object System.Windows.Forms.Panel
    $pg.Dock = 'Fill'
    $pg.AutoScroll = $true
    $pg.BackColor = $UI.Bg
    $pg.Visible = $false
    $contentHost.Controls.Add($pg)
    $script:Pages[$key] = $pg
    $h1 = New-Label $pg $title 20 12 600 32 -Font $FontH1
    $h1.AutoSize = $true
    $h2 = New-Label $pg $subtitle 20 46 760 20 -Muted
    $h2.AutoSize = $true

    $np = New-Object System.Windows.Forms.Panel
    $np.BackColor = $UI.Side
    $np.Cursor = [System.Windows.Forms.Cursors]::Hand
    [void](Add-Ctl $sidebar $np 10 $script:navY 208 40)
    $ic = New-Object System.Windows.Forms.Label
    $ic.Font = $FontIcon; $ic.Text = [string][char]$glyph; $ic.TextAlign = 'MiddleCenter'
    $ic.ForeColor = $UI.SideText; $ic.BackColor = [System.Drawing.Color]::Transparent; $ic.Cursor = [System.Windows.Forms.Cursors]::Hand
    [void](Add-Ctl $np $ic 8 0 28 40)
    $tx = New-Object System.Windows.Forms.Label
    $tx.UseMnemonic = $false
    $tx.Text = $title; $tx.TextAlign = 'MiddleLeft'
    $tx.ForeColor = $UI.SideText; $tx.BackColor = [System.Drawing.Color]::Transparent; $tx.Cursor = [System.Windows.Forms.Cursors]::Hand
    [void](Add-Ctl $np $tx 42 0 160 40)
    foreach ($c in @($np, $ic, $tx)) {
        $c.Tag = $key
        $c.Add_Click({ Select-Page ([string]$this.Tag) })
        $c.Add_MouseEnter({ $n = $script:Nav[[string]$this.Tag]; if ($script:CurrentPage -ne [string]$this.Tag) { $n.Panel.BackColor = $UI.SideHover } })
        $c.Add_MouseLeave({
            $n = $script:Nav[[string]$this.Tag]
            $pt = $n.Panel.PointToClient([System.Windows.Forms.Cursor]::Position)
            if (-not $n.Panel.ClientRectangle.Contains($pt) -and $script:CurrentPage -ne [string]$this.Tag) { $n.Panel.BackColor = $UI.Side }
        })
    }
    $script:Nav[$key] = [pscustomobject]@{ Panel = $np; Icon = $ic; Text = $tx }
    $script:navY += 44
    return $pg
}

# Nút góc phải của tiêu đề trang (xếp từ phải sang trái)
function New-HeaderButtons($page, [object[]]$defs) {
    $x = 1012
    foreach ($d in $defs) {
        $w = [int]$d[1]
        $x -= $w
        $kind = 'normal'; if ($d.Count -gt 3) { $kind = $d[3] }
        $b = New-Button $page $d[0] $x 18 $w 34 $d[2] $kind
        $b.BringToFront()
        if ($d.Count -gt 4) { Set-Variable -Name $d[4] -Value $b -Scope Script }
        $x -= 8
    }
}

# Khung "Phát triển bởi" ở chân menu
$credit = New-Object System.Windows.Forms.Panel
$credit.BackColor = $UI.SideHover
$credit.Anchor = 'Bottom,Left'
[void](Add-Ctl $sidebar $credit 10 0 208 62)
$credit.Top = $sidebar.Height - $credit.Height - (S 12)
$cl2 = New-Label $credit $AppAuthor 12 8 180 24 -Font (New-Object System.Drawing.Font('Segoe UI', 11, [System.Drawing.FontStyle]::Bold)); $cl2.ForeColor = [System.Drawing.Color]::White
$cl3 = New-Label $credit ('Phiên bản {0} · cập nhật {1}' -f $AppVersion, $AppDate) 12 34 190 20 -Font $FontSmall; $cl3.ForeColor = $UI.SideMuted

$CollectInfo = {
    $rows = New-Object System.Collections.ArrayList
    function Add-R([string]$g, [string]$n, $v) { [void]$rows.Add([pscustomobject]@{ Group = $g; Name = $n; Value = [string]$v }) }
    function Fmt-Size([double]$b) {
        if ($b -ge 1TB) { return ('{0:N2} TB' -f ($b / 1TB)) }
        if ($b -ge 1GB) { return ('{0:N1} GB' -f ($b / 1GB)) }
        return ('{0:N0} MB' -f ($b / 1MB))
    }

    # ---------- Hệ thống ----------
    try {
        $cs = Get-CimInstance Win32_ComputerSystem
        $os = Get-CimInstance Win32_OperatingSystem
        $bios = Get-CimInstance Win32_BIOS
        $bb = Get-CimInstance Win32_BaseBoard
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
        $g = 'Hệ thống'
        Add-R $g 'Tên máy' $env:COMPUTERNAME
        Add-R $g 'Hãng / Model' ('{0} {1}' -f $cs.Manufacturer, $cs.Model)
        Add-R $g 'Serial máy' $bios.SerialNumber
        Add-R $g 'Mainboard' ('{0} {1}' -f $bb.Manufacturer, $bb.Product)
        $bd = ''; if ($bios.ReleaseDate) { $bd = $bios.ReleaseDate.ToString('dd/MM/yyyy') }
        Add-R $g 'BIOS' ('{0} ({1})' -f $bios.SMBIOSBIOSVersion, $bd)
        Add-R $g 'Hệ điều hành' ('{0} {1} - build {2}.{3} ({4})' -f $os.Caption, $cv.DisplayVersion, $os.BuildNumber, $cv.UBR, $os.OSArchitecture)
        if ($os.InstallDate) { Add-R $g 'Ngày cài Windows' $os.InstallDate.ToString('dd/MM/yyyy') }
        $up = (Get-Date) - $os.LastBootUpTime
        Add-R $g 'Đã chạy liên tục' ('{0} ngày {1} giờ {2} phút' -f $up.Days, $up.Hours, $up.Minutes)
        $wg = $cs.Domain; if (-not $cs.PartOfDomain) { $wg = 'Workgroup: ' + $cs.Workgroup }
        Add-R $g 'Domain / Workgroup' $wg
        $fw = $env:firmware_type; if (-not $fw) { $fw = 'Không rõ' }
        $sbt = 'Không hỗ trợ (Legacy BIOS)'
        try { if (Confirm-SecureBootUEFI -ErrorAction Stop) { $sbt = 'Bật' } else { $sbt = 'Tắt' } } catch {}
        Add-R $g 'Chuẩn khởi động / Secure Boot' ('{0} / {1}' -f $fw, $sbt)
        try {
            $tpm = Get-CimInstance -Namespace 'root\cimv2\security\microsofttpm' -ClassName Win32_Tpm -ErrorAction Stop
            if ($tpm) {
                $ver = ([string]$tpm.SpecVersion).Split(',')[0]
                $en = 'đang tắt'; if ($tpm.IsEnabled_InitialValue) { $en = 'đang bật' }
                Add-R $g 'TPM' ('Có - phiên bản {0} ({1})' -f $ver, $en)
            } else { Add-R $g 'TPM' 'Không phát hiện' }
        } catch { Add-R $g 'TPM' 'Không phát hiện' }
    } catch { Add-R 'Hệ thống' 'Lỗi đọc' $_.Exception.Message }

    # ---------- CPU ----------
    try {
        $cpus = @(Get-CimInstance Win32_Processor)
        $ci = 0
        foreach ($c in $cpus) {
            $ci++
            $lbl = 'Tên CPU'; if ($cpus.Count -gt 1) { $lbl = 'CPU {0} / {1}' -f $ci, $cpus.Count }
            Add-R 'CPU' $lbl ($c.Name.Trim())
            Add-R 'CPU' 'Nhân / Luồng' ('{0} nhân / {1} luồng - xung gốc {2:N2} GHz' -f $c.NumberOfCores, $c.NumberOfLogicalProcessors, ($c.MaxClockSpeed / 1000))
            Add-R 'CPU' 'Tải hiện tại' ('{0}%' -f $c.LoadPercentage)
        }
        try {
            $tz = @(Get-CimInstance -Namespace root\wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop)
            if ($tz.Count -gt 0) {
                $t = ($tz | Measure-Object -Property CurrentTemperature -Maximum).Maximum / 10 - 273.15
                if ($t -gt 0 -and $t -lt 120) { Add-R 'CPU' 'Nhiệt độ (cảm biến ACPI)' ('{0:N0} °C (tham khảo)' -f $t) }
            }
        } catch {}
    } catch { Add-R 'CPU' 'Lỗi đọc' $_.Exception.Message }

    # ---------- RAM ----------
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        $total = [double]$os.TotalVisibleMemorySize * 1KB
        $free = [double]$os.FreePhysicalMemory * 1KB
        Add-R 'RAM' 'Tổng dung lượng' ('{0} (đang dùng {1:N0}%)' -f (Fmt-Size $total), (($total - $free) / $total * 100))
        $mods = @(Get-CimInstance Win32_PhysicalMemory)
        $slots = 0; foreach ($a in @(Get-CimInstance Win32_PhysicalMemoryArray)) { $slots += [int]$a.MemoryDevices }
        Add-R 'RAM' 'Khe cắm' ('Đã dùng {0} / {1} khe' -f $mods.Count, $slots)
        $types = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
        foreach ($m in $mods) {
            $tp = ''; if ($types.ContainsKey([int]$m.SMBIOSMemoryType)) { $tp = $types[[int]$m.SMBIOSMemoryType] }
            $sp = $m.ConfiguredClockSpeed; if (-not $sp) { $sp = $m.Speed }
            Add-R 'RAM' ([string]$m.DeviceLocator) ('{0} {1} {2} MHz - {3} {4}' -f (Fmt-Size ([double]$m.Capacity)), $tp, $sp, ([string]$m.Manufacturer).Trim(), ([string]$m.PartNumber).Trim())
        }
    } catch { Add-R 'RAM' 'Lỗi đọc' $_.Exception.Message }

    # ---------- Đồ họa / màn hình ----------
    try {
        $classKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
        $gpuKeys = @(Get-ChildItem $classKey -ErrorAction SilentlyContinue | ForEach-Object { Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue })
        foreach ($v in @(Get-CimInstance Win32_VideoController)) {
            $vram = ''
            foreach ($k in $gpuKeys) {
                if ($k.DriverDesc -eq $v.Name) {
                    $q = $k.'HardwareInformation.qwMemorySize'
                    if ($q) { $vram = Fmt-Size ([double]$q) }
                }
            }
            if (-not $vram -and $v.AdapterRAM -gt 0) { $vram = Fmt-Size ([double]$v.AdapterRAM) }
            $res = ''
            if ($v.CurrentHorizontalResolution) { $res = ' - {0}x{1} @{2}Hz' -f $v.CurrentHorizontalResolution, $v.CurrentVerticalResolution, $v.CurrentRefreshRate }
            Add-R 'Đồ họa / Màn hình' 'Card đồ họa' ('{0} {1} - driver {2}{3}' -f $v.Name, $vram, $v.DriverVersion, $res)
        }
        foreach ($m in @(Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorID -ErrorAction SilentlyContinue)) {
            $nm = (($m.UserFriendlyName | Where-Object { $_ -ne 0 } | ForEach-Object { [char]$_ }) -join '')
            $mf = (($m.ManufacturerName | Where-Object { $_ -ne 0 } | ForEach-Object { [char]$_ }) -join '')
            if ($nm -or $mf) { Add-R 'Đồ họa / Màn hình' 'Màn hình' ('{0} {1}' -f $mf, $nm) }
        }
    } catch {}

    # ---------- Ổ cứng: đọc thẳng SMART như CrystalDiskInfo ----------
    $DiskHealth = @{}
    try {
        if (-not ('PctkNvme' -as [type])) {
            Add-Type -ErrorAction SilentlyContinue -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class PctkNvme {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern IntPtr CreateFile(string name, uint access, uint share, IntPtr sec, uint disp, uint flags, IntPtr tmpl);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(IntPtr h, uint code, byte[] inBuf, int inSize, byte[] outBuf, int outSize, out int ret, IntPtr ov);
    [DllImport("kernel32.dll")]
    static extern bool CloseHandle(IntPtr h);
    // Đọc NVMe SMART / Health Information Log (log page 0x02) - giống CrystalDiskInfo
    public static byte[] GetHealthLog(int drive) {
        IntPtr h = CreateFile("\\\\.\\PhysicalDrive" + drive, 0xC0000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
        if (h == IntPtr.Zero || h == new IntPtr(-1)) return null;
        try {
            int dataLen = 512; int size = 8 + 40 + dataLen;
            byte[] buf = new byte[size];
            BitConverter.GetBytes(50).CopyTo(buf, 0);      // StorageDeviceProtocolSpecificProperty
            BitConverter.GetBytes(0).CopyTo(buf, 4);       // PropertyStandardQuery
            BitConverter.GetBytes(3).CopyTo(buf, 8);       // ProtocolTypeNvme
            BitConverter.GetBytes(2).CopyTo(buf, 12);      // NVMeDataTypeLogPage
            BitConverter.GetBytes(2).CopyTo(buf, 16);      // SMART / Health log
            BitConverter.GetBytes(0).CopyTo(buf, 20);
            BitConverter.GetBytes(40).CopyTo(buf, 24);     // ProtocolDataOffset
            BitConverter.GetBytes(dataLen).CopyTo(buf, 28);// ProtocolDataLength
            byte[] outBuf = new byte[size]; int ret;
            if (!DeviceIoControl(h, 0x002D1400, buf, size, outBuf, size, out ret, IntPtr.Zero)) return null;
            int off = BitConverter.ToInt32(outBuf, 24);
            if (off <= 0 || 8 + off + 192 > outBuf.Length) return null;
            byte[] log = new byte[512];
            Array.Copy(outBuf, 8 + off, log, 0, Math.Min(512, outBuf.Length - 8 - off));
            return log;
        } finally { CloseHandle(h); }
    }
}
'@
        }

        # SMART của ổ SATA (HDD / SSD SATA): giá trị + ngưỡng nhà sản xuất
        $smart = @{}; $thr = @{}
        try {
            $dd = @(Get-CimInstance Win32_DiskDrive -ErrorAction Stop)
            foreach ($f in @(Get-CimInstance -Namespace root\wmi -ClassName MSStorageDriver_FailurePredictData -ErrorAction Stop)) {
                $inst = ([string]$f.InstanceName) -replace '_\d+$', ''
                $drv = $dd | Where-Object { $_.PNPDeviceID -and ([string]$_.PNPDeviceID -ieq $inst) } | Select-Object -First 1
                if (-not $drv) { continue }
                $v = [byte[]]$f.VendorSpecific
                $attrs = @{}
                for ($i = 2; $i + 12 -le $v.Length; $i += 12) {
                    $id = [int]$v[$i]; if ($id -eq 0) { continue }
                    $raw = [long]0
                    for ($bb = 0; $bb -lt 6; $bb++) { $raw = $raw + ([long]$v[$i + 5 + $bb] -shl (8 * $bb)) }
                    $attrs[$id] = [pscustomobject]@{ Cur = [int]$v[$i + 3]; Raw = $raw }
                }
                $smart[[string]$drv.Index] = $attrs
                $smart['inst:' + $inst] = [string]$drv.Index
            }
            foreach ($f in @(Get-CimInstance -Namespace root\wmi -ClassName MSStorageDriver_FailurePredictThresholds -ErrorAction SilentlyContinue)) {
                $inst = ([string]$f.InstanceName) -replace '_\d+$', ''
                $idx = $smart['inst:' + $inst]; if ($null -eq $idx) { continue }
                $v = [byte[]]$f.VendorSpecific
                $t = @{}
                for ($i = 2; $i + 12 -le $v.Length; $i += 12) { $id = [int]$v[$i]; if ($id -ne 0) { $t[$id] = [int]$v[$i + 1] } }
                $thr[$idx] = $t
            }
        } catch {}

        function Fmt-Bytes([double]$b) {
            # Đơn vị giống CrystalDiskInfo (1 GB = 1024^3 byte)
            if ($b -ge 1TB) { return ('{0:N1} TB ({1:N0} GB)' -f ($b / 1TB), ($b / 1GB)) }
            return ('{0:N0} GB' -f ($b / 1GB))
        }

        foreach ($d in @(Get-PhysicalDisk | Sort-Object DeviceId)) {
            $key = [string]$d.DeviceId
            $mt = [string]$d.MediaType; if ($mt -eq 'Unspecified') { $mt = '' }
            $model = [string]$d.FriendlyName
            $pctH = $null; $written = $null; $hours = $null; $cycles = $null; $temp = $null
            $kind = 'ok'; $verdict = 'TỐT'; $notes = @(); $src = ''

            $log = $null
            if ([string]$d.BusType -eq 'NVMe') { try { $log = [PctkNvme]::GetHealthLog([int]$key) } catch {} }
            if ($log) {
                # ---- NVMe: chuẩn NVMe SMART/Health Log ----
                $src = 'SMART NVMe'
                $cw = [int]$log[0]; $spare = [int]$log[3]; $spareTh = [int]$log[4]; $used = [int]$log[5]
                $pctH = [Math]::Max(0, 100 - $used)
                $written = [double][BitConverter]::ToUInt64($log, 48) * 512000
                $cycles = [BitConverter]::ToUInt64($log, 112)
                $hours = [BitConverter]::ToUInt64($log, 128)
                $media = [BitConverter]::ToUInt64($log, 160)
                $k = [BitConverter]::ToUInt16($log, 1); if ($k -gt 273) { $temp = $k - 273 }
                if ($spare -lt $spareTh) { $kind = 'warn'; $verdict = 'CẢNH BÁO'; $notes += ('vùng dự phòng còn {0}% (dưới ngưỡng {1}%)' -f $spare, $spareTh) }
                if ($media -gt 0) { $kind = 'warn'; $verdict = 'CẢNH BÁO'; $notes += ('{0} lỗi dữ liệu' -f $media) }
                if ($cw -ne 0) { $kind = 'bad'; $verdict = 'NGUY HIỂM'; $notes += 'ổ tự báo cảnh báo nghiêm trọng' }
            } elseif ($smart.ContainsKey($key)) {
                # ---- SATA: bảng thuộc tính SMART ----
                $src = 'SMART SATA'
                $at = $smart[$key]; $th = $thr[$key]
                if (-not ($mt -eq 'HDD')) {
                    foreach ($aid in @(231, 233, 202, 177, 169, 173)) {
                        if ($at.ContainsKey($aid) -and $at[$aid].Cur -gt 0 -and $at[$aid].Cur -le 100) { $pctH = $at[$aid].Cur; break }
                    }
                }
                if ($at.ContainsKey(9)) { $hours = $at[9].Raw -band 0xFFFFFFFFL }
                if ($at.ContainsKey(12)) { $cycles = $at[12].Raw }
                if ($at.ContainsKey(194)) { $temp = $at[194].Raw -band 0xFF }
                # Tổng dữ liệu đã ghi: mỗi hãng ghi một kiểu đơn vị
                if ($at.ContainsKey(246) -and $model -match 'Crucial|Micron|^CT\d') { $written = [double]$at[246].Raw * 512 }
                elseif ($at.ContainsKey(241)) {
                    $r = [double]$at[241].Raw
                    if ($model -match 'INTEL') { $written = $r * 32MB }
                    elseif ($model -match 'Kingston|SandForce|SanDisk|ADATA|Transcend|Apacer|Lexar|Netac|Gloway|KingSpec|Colorful|Hikvision|Kingdian|Goldenfir') { $written = $r * 1GB }
                    else { $written = $r * 512 }
                }
                $realloc = 0; $pend = 0; $unc = 0
                if ($at.ContainsKey(5)) { $realloc = $at[5].Raw }
                if ($at.ContainsKey(197)) { $pend = $at[197].Raw }
                if ($at.ContainsKey(198)) { $unc = $at[198].Raw }
                if ($realloc -gt 0 -or $pend -gt 0 -or $unc -gt 0) {
                    $kind = 'warn'; $verdict = 'CẢNH BÁO'
                    $notes += ('sector lỗi: đã thay {0}, chờ xử lý {1}, không sửa được {2}' -f $realloc, $pend, $unc)
                }
                if ($th) {
                    foreach ($aid in $at.Keys) {
                        if ($th.ContainsKey($aid) -and $th[$aid] -gt 0 -and $at[$aid].Cur -gt 0 -and $at[$aid].Cur -le $th[$aid]) {
                            $kind = 'bad'; $verdict = 'NGUY HIỂM'; $notes += ('thuộc tính {0:X2} dưới ngưỡng nhà sản xuất' -f $aid)
                        }
                    }
                }
            } else {
                # ---- Không đọc được SMART trực tiếp (RAID / USB): dùng số liệu của Windows ----
                $src = 'Windows (ước tính)'
                try {
                    $rc = $d | Get-StorageReliabilityCounter -ErrorAction Stop
                    if ($null -ne $rc.Wear) { $pctH = [Math]::Max(0, 100 - [int]$rc.Wear) }
                    $hours = $rc.PowerOnHours; $temp = $rc.Temperature; $cycles = $rc.StartStopCycleCount
                } catch {}
            }
            if ($null -ne $pctH -and $pctH -le 10 -and $kind -eq 'ok') { $kind = 'warn'; $verdict = 'SẮP HẾT TUỔI THỌ' }
            if ([string]$d.HealthStatus -eq 'Unhealthy') { $kind = 'bad'; $verdict = 'HỎNG' }

            $hText = 'Sức khỏe: ' + $verdict
            if ($null -ne $pctH) { $hText = 'Sức khỏe: {0}% - {1}' -f $pctH, $verdict }
            Add-R 'Ổ cứng' ('Ổ ' + $key) ('{0} | {1} {2} | {3} | {4}' -f $model, $mt, $d.BusType, (Fmt-Size ([double]$d.Size)), $hText)
            $sm = @()
            if ($null -ne $written -and $written -gt 0) { $sm += ('Tổng dữ liệu đã ghi: {0}' -f (Fmt-Bytes $written)) }
            if ($null -ne $hours) { $sm += ('Số giờ chạy: {0:N0} giờ' -f [double]$hours) }
            if ($null -ne $cycles) { $sm += ('Số lần bật/tắt: {0:N0} lần' -f [double]$cycles) }
            if ($sm.Count -gt 0) { Add-R 'Ổ cứng' ('   Ổ {0} - SMART' -f $key) ($sm -join ' | ') }
            $ex = @()
            if ($temp) { $ex += ('Nhiệt độ {0}°C' -f $temp) }
            foreach ($n in $notes) { $ex += $n }
            $ex += ('nguồn: ' + $src)
            Add-R 'Ổ cứng' ('   Ổ {0} - chi tiết' -f $key) ($ex -join ' | ')

            $DiskHealth[$key] = [pscustomobject]@{ Pct = $pctH; Kind = $kind; Verdict = $verdict; Written = $written; Hours = $hours; Temp = $temp }
        }
        foreach ($v in @(Get-Volume | Where-Object { $_.DriveLetter -and $_.Size -gt 0 } | Sort-Object DriveLetter)) {
            $pct = ($v.Size - $v.SizeRemaining) / $v.Size * 100
            $warn = ''; if ($pct -ge 90) { $warn = '  <- SẮP ĐẦY' }
            Add-R 'Ổ cứng' ('Phân vùng {0}:' -f $v.DriveLetter) ('{0} - trống {1} / {2} (đã dùng {3:N0}%){4}' -f $v.FileSystem, (Fmt-Size ([double]$v.SizeRemaining)), (Fmt-Size ([double]$v.Size)), $pct, $warn)
        }
    } catch { Add-R 'Ổ cứng' 'Lỗi đọc' $_.Exception.Message }

    # ---------- Pin ----------
    try {
        $bat = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue)
        if ($bat.Count -eq 0) {
            Add-R 'Pin' 'Pin' 'Không có pin (máy bàn) hoặc không đọc được'
        } else {
            $st = @{ 1 = 'Đang dùng pin'; 2 = 'Đang cắm sạc'; 3 = 'Đầy'; 4 = 'Yếu'; 5 = 'Rất yếu'; 6 = 'Đang sạc'; 7 = 'Đang sạc'; 8 = 'Đang sạc'; 9 = 'Đang sạc'; 11 = 'Sạc một phần' }
            $b = $bat[0]
            $s = [string]$b.BatteryStatus; if ($st.ContainsKey([int]$b.BatteryStatus)) { $s = $st[[int]$b.BatteryStatus] }
            Add-R 'Pin' 'Pin hiện tại' ('{0}% - {1}' -f $b.EstimatedChargeRemaining, $s)
            $sd = Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction SilentlyContinue | Select-Object -First 1
            $fc = Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction SilentlyContinue | Select-Object -First 1
            $cc = Get-CimInstance -Namespace root\wmi -ClassName BatteryCycleCount -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($sd -and $fc -and $sd.DesignedCapacity -gt 0) {
                $health = $fc.FullChargedCapacity / $sd.DesignedCapacity * 100
                $lv = 'Tốt'; if ($health -lt 80) { $lv = 'Đã chai' }; if ($health -lt 60) { $lv = 'Chai nhiều - nên thay' }
                Add-R 'Pin' 'Độ chai pin' ('Còn {0:N0}% so với lúc mới ({1:N0} / {2:N0} mWh) - {3}' -f $health, $fc.FullChargedCapacity, $sd.DesignedCapacity, $lv)
            }
            if ($cc -and $cc.CycleCount -gt 0) { Add-R 'Pin' 'Số lần sạc (cycle)' $cc.CycleCount }
        }
    } catch {}

    # ---------- Bản quyền ----------
    try {
        $stMap = @{ 0 = 'CHƯA KÍCH HOẠT'; 1 = 'ĐÃ KÍCH HOẠT'; 2 = 'Thời gian dùng thử (OOB)'; 3 = 'Hết hạn dùng thử (OOT)'; 4 = 'KHÔNG CHÍNH HÃNG (Non-genuine)'; 5 = 'Thông báo (chưa kích hoạt)'; 6 = 'Gia hạn thêm' }
        $prods = @(Get-CimInstance SoftwareLicensingProduct -Filter 'PartialProductKey IS NOT NULL' -ErrorAction Stop)
        $svc = Get-CimInstance SoftwareLicensingService -ErrorAction SilentlyContinue
        $win = @($prods | Where-Object { $_.ApplicationID -eq '55c92734-d682-4d71-983e-d6ec3f16059f' })
        if ($win.Count -eq 0) { Add-R 'Bản quyền' 'Windows' 'CHƯA CÓ KEY / CHƯA KÍCH HOẠT' }
        foreach ($l in $win) {
            $s = [string]$l.LicenseStatus; if ($stMap.ContainsKey([int]$l.LicenseStatus)) { $s = $stMap[[int]$l.LicenseStatus] }
            $ch = 'Khác'
            $desc = [string]$l.Description
            if ($desc -match 'RETAIL') { $ch = 'Retail (key lẻ / bản quyền số)' }
            elseif ($desc -match 'OEM') { $ch = 'OEM (theo máy)' }
            elseif ($desc -match 'KMSCLIENT') { $ch = 'Volume KMS' }
            elseif ($desc -match 'MAK') { $ch = 'Volume MAK' }
            Add-R 'Bản quyền' 'Windows' ('{0} - {1} - key ...{2}' -f $s, $ch, $l.PartialProductKey)
            if ($l.GracePeriodRemaining -gt 0) { Add-R 'Bản quyền' '   Thời hạn còn lại' ('{0:N0} ngày' -f ($l.GracePeriodRemaining / 1440)) }
            if ($desc -match 'KMSCLIENT') {
                $kms = $l.KeyManagementServiceMachine
                if (-not $kms -and $svc) { $kms = $svc.KeyManagementServiceMachine }
                if (-not $kms) { $kms = $l.DiscoveredKeyManagementServiceMachineName }
                if ($kms) { Add-R 'Bản quyền' '   Máy chủ KMS' ('{0}  (nếu không phải máy chủ của công ty, cần kiểm tra lại nguồn gốc)' -f $kms) }
            }
        }
        if ($svc -and $svc.OA3xOriginalProductKey) {
            $k = [string]$svc.OA3xOriginalProductKey
            Add-R 'Bản quyền' 'Key OEM gắn trong BIOS' ('Có (...{0})' -f $k.Substring($k.Length - 5))
        }
        $off = @($prods | Where-Object { $_.Name -like '*Office*' })
        foreach ($l in $off) {
            $s = [string]$l.LicenseStatus; if ($stMap.ContainsKey([int]$l.LicenseStatus)) { $s = $stMap[[int]$l.LicenseStatus] }
            $nm = ([string]$l.Name) -replace '^Office\s*', '' -replace ' edition$', ''
            Add-R 'Bản quyền' 'Office' ('{0} - {1} - key ...{2}' -f $s, $nm, $l.PartialProductKey)
        }
        if ($off.Count -eq 0) {
            $c2r = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction SilentlyContinue
            if ($c2r -and $c2r.ProductReleaseIds) { Add-R 'Bản quyền' 'Office' ('Đã cài {0} - kích hoạt bằng tài khoản (Microsoft 365) nên không đọc được ở đây' -f $c2r.ProductReleaseIds) }
            else { Add-R 'Bản quyền' 'Office' 'Không phát hiện Office có key' }
        }
    } catch { Add-R 'Bản quyền' 'Lỗi đọc' $_.Exception.Message }

    # ---------- Bảo mật ----------
    try {
        $av = @(Get-CimInstance -Namespace root\SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue | ForEach-Object { $_.displayName } | Sort-Object -Unique)
        if ($av.Count -gt 0) { Add-R 'Bảo mật' 'Phần mềm diệt virus' ($av -join ', ') }
        $mp = Get-MpComputerStatus -ErrorAction SilentlyContinue
        if ($mp) {
            $rt = 'TẮT'; if ($mp.RealTimeProtectionEnabled) { $rt = 'Bật' }
            Add-R 'Bảo mật' 'Windows Defender' ('Bảo vệ thời gian thực: {0} - cập nhật mẫu: {1}' -f $rt, $mp.AntivirusSignatureLastUpdated)
        }
    } catch {}

    # ---------- Mạng ----------
    try {
        foreach ($a in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Sort-Object Status, Name)) {
            $ip = @(Get-NetIPAddress -InterfaceIndex $a.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.IPAddress }) -join ', '
            $st = 'Đã kết nối'; if ($a.Status -ne 'Up') { $st = 'Không kết nối' }
            $txt = '{0} | {1} {2} | MAC {3}' -f $a.InterfaceDescription, $st, $a.LinkSpeed, $a.MacAddress
            if ($ip) { $txt += ' | IP ' + $ip }
            Add-R 'Mạng' $a.Name $txt
        }
    } catch {}

    # ---------- Tóm tắt cho 4 ô đầu trang ----------
    function Add-K([string]$key, [string]$main, [string]$sub, [string]$badge, [string]$kind, [double]$pct) {
        [void]$rows.Add([pscustomobject]@{ Group = '_kpi'; Name = $key; Value = ''; Main = $main; Sub = $sub; Badge = $badge; Kind = $kind; Pct = $pct })
    }
    try {
        $cpus = @(Get-CimInstance Win32_Processor)
        $c = $cpus[0]
        $nm = (([string]$c.Name) -replace '\(R\)|\(TM\)|CPU|@.*$|\d+(th|nd|rd|st) Gen ', '' -replace '\s+', ' ').Trim()
        if ($cpus.Count -gt 1) { $nm = '{0} x {1}' -f $cpus.Count, $nm }
        $load = [double](($cpus | Measure-Object -Property LoadPercentage -Average).Average)
        $cores = ($cpus | Measure-Object -Property NumberOfCores -Sum).Sum
        $threads = ($cpus | Measure-Object -Property NumberOfLogicalProcessors -Sum).Sum
        $k = 'ok'; $bd = 'TỐT'; if ($load -ge 85) { $k = 'warn'; $bd = 'TẢI CAO' }
        $sub = '{0} nhân / {1} luồng · {2:N1} GHz · tải {3:N0}%' -f $cores, $threads, ($c.MaxClockSpeed / 1000), $load
        Add-K 'CPU' $nm $sub $bd $k $load
    } catch { Add-K 'CPU' 'Không đọc được' '' '—' 'none' 0 }
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        $total = [double]$os.TotalVisibleMemorySize * 1KB; $free = [double]$os.FreePhysicalMemory * 1KB
        $use = ($total - $free) / $total * 100
        $mods = @(Get-CimInstance Win32_PhysicalMemory)
        $slots = 0; foreach ($a in @(Get-CimInstance Win32_PhysicalMemoryArray)) { $slots += [int]$a.MemoryDevices }
        $types = @{ 20 = 'DDR'; 21 = 'DDR2'; 24 = 'DDR3'; 26 = 'DDR4'; 29 = 'LPDDR3'; 30 = 'LPDDR4'; 34 = 'DDR5'; 35 = 'LPDDR5' }
        $tp = ''; $sp = ''
        if ($mods.Count -gt 0) {
            if ($types.ContainsKey([int]$mods[0].SMBIOSMemoryType)) { $tp = $types[[int]$mods[0].SMBIOSMemoryType] }
            $sp = $mods[0].ConfiguredClockSpeed; if (-not $sp) { $sp = $mods[0].Speed }
        }
        $k = 'ok'; $bd = 'TỐT'; if ($use -ge 85) { $k = 'warn'; $bd = 'GẦN ĐẦY' }
        $ramMain = ('{0:N0} GB {1} {2}' -f ($total / 1GB), $tp, $sp).Trim()
        Add-K 'RAM' $ramMain ('Dùng {0}/{1} khe · đang dùng {2:N0}%' -f $mods.Count, $slots, $use) $bd $k $use
    } catch { Add-K 'RAM' 'Không đọc được' '' '—' 'none' 0 }
    try {
        $sysNum = $null
        try { $sysNum = (Get-Partition -DriveLetter C -ErrorAction Stop).DiskNumber } catch {}
        $disks = @(Get-PhysicalDisk)
        $d = $disks | Where-Object { [string]$_.DeviceId -eq [string]$sysNum } | Select-Object -First 1
        if (-not $d) { $d = $disks | Sort-Object DeviceId | Select-Object -First 1 }
        $cv = Get-Volume -DriveLetter C -ErrorAction SilentlyContinue
        $free = ''
        if ($cv -and $cv.Size -gt 0) { $free = ' · C: trống {0:N0} GB' -f ($cv.SizeRemaining / 1GB) }
        $h = $DiskHealth[[string]$d.DeviceId]
        # Ô tóm tắt lấy ổ hệ thống; nếu ổ khác xấu hơn thì báo theo ổ xấu nhất
        $rank = @{ ok = 0; warn = 1; bad = 2 }
        $worstH = $h
        foreach ($k2 in $DiskHealth.Keys) { $x = $DiskHealth[$k2]; if (-not $worstH -or $rank[$x.Kind] -gt $rank[$worstH.Kind]) { $worstH = $x } }
        if (-not $h) { $h = [pscustomobject]@{ Pct = $null; Kind = 'ok'; Verdict = 'TỐT'; Written = $null; Hours = $null; Temp = $null } }
        $sub = ''
        if ($null -ne $h.Pct) { $sub = 'Sức khỏe {0}%' -f $h.Pct } else { $sub = 'Sức khỏe ' + $h.Verdict.ToLower() }
        if ($h.Written -gt 0) { if ($h.Written -ge 1TB) { $sub += (' · đã ghi {0:N1} TB' -f ($h.Written / 1TB)) } else { $sub += (' · đã ghi {0:N0} GB' -f ($h.Written / 1GB)) } }
        if ($null -ne $h.Hours) { $sub += (' · {0:N0} giờ' -f [double]$h.Hours) }
        $sub += $free
        $kind = $h.Kind; $bd = $h.Verdict
        if ($worstH -and $rank[$worstH.Kind] -gt $rank[$kind]) { $kind = $worstH.Kind; $bd = 'XEM Ổ KHÁC' }
        $bar = 100; if ($null -ne $h.Pct) { $bar = $h.Pct }
        Add-K 'DISK' ('{0} {1:N0}GB' -f $d.FriendlyName, ($d.Size / 1GB)) $sub $bd $kind $bar
    } catch { Add-K 'DISK' 'Không đọc được' '' '—' 'none' 0 }
    try {
        $bat = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue)
        if ($bat.Count -eq 0) { Add-K 'BAT' 'Không có pin' 'Máy bàn hoặc không đọc được pin' '—' 'none' 0 }
        else {
            $sd = Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction SilentlyContinue | Select-Object -First 1
            $fc = Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction SilentlyContinue | Select-Object -First 1
            $cc = Get-CimInstance -Namespace root\wmi -ClassName BatteryCycleCount -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($sd -and $fc -and $sd.DesignedCapacity -gt 0) {
                $h = $fc.FullChargedCapacity / $sd.DesignedCapacity * 100
                $k = 'ok'; $bd = 'TỐT'; if ($h -lt 80) { $k = 'warn'; $bd = 'ĐÃ CHAI' }; if ($h -lt 60) { $k = 'bad'; $bd = 'NÊN THAY' }
                $sub = '{0:N1} / {1:N1} Wh' -f ($fc.FullChargedCapacity / 1000), ($sd.DesignedCapacity / 1000)
                if ($cc -and $cc.CycleCount -gt 0) { $sub += (' · {0} lần sạc' -f $cc.CycleCount) }
                Add-K 'BAT' ('Còn {0:N0}% so với lúc mới' -f $h) $sub $bd $k $h
            } else { Add-K 'BAT' ('Pin đang {0}%' -f $bat[0].EstimatedChargeRemaining) 'Không đọc được độ chai' '—' 'none' ([double]$bat[0].EstimatedChargeRemaining) }
        }
    } catch { Add-K 'BAT' 'Không đọc được' '' '—' 'none' 0 }

    return $rows
}
function Show-KeyboardTest {
    $kf = New-Object System.Windows.Forms.Form
    $kf.Text = 'Test bàn phím - bấm lần lượt từng phím, phím đã bấm sẽ chuyển màu xanh'
    $kf.StartPosition = 'CenterScreen'
    $kf.FormBorderStyle = 'FixedDialog'
    $kf.MaximizeBox = $false; $kf.MinimizeBox = $false
    $kf.BackColor = [System.Drawing.Color]::FromArgb(40, 44, 52)
    $kf.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
    $kf.ClientSize = New-Object System.Drawing.Size((S 1032), (S 380))
    $u = 44
    $rows = @(
        'Esc|Escape |gap|1 F1|F1 F2|F2 F3|F3 F4|F4 |gap|0.5 F5|F5 F6|F6 F7|F7 F8|F8 |gap|0.5 F9|F9 F10|F10 F11|F11 F12|F12 |gap|0.3 PrtSc|Snapshot ScrLk|Scroll Pause|Pause',
        '~|Oemtilde 1|D1 2|D2 3|D3 4|D4 5|D5 6|D6 7|D7 8|D8 9|D9 0|D0 -|OemMinus =|Oemplus Back|Back|2 |gap|0.3 Ins|Insert Home|Home PgUp|PageUp |gap|0.3 Num|NumLock /|Divide *|Multiply -|Subtract',
        'Tab|Tab|1.5 Q|Q W|W E|E R|R T|T Y|Y U|U I|I O|O P|P [|OemOpenBrackets ]|Oem6 \|Oem5|1.5 |gap|0.3 Del|Delete End|End PgDn|PageDown |gap|0.3 7|NumPad7 8|NumPad8 9|NumPad9 +|Add',
        'Caps|CapsLock|1.75 A|A S|S D|D F|F G|G H|H J|J K|K L|L ;|Oem1 ''|Oem7 Enter|Return|2.25 |gap|3.6 4|NumPad4 5|NumPad5 6|NumPad6',
        'Shift|LShiftKey|2.25 Z|Z X|X C|C V|V B|B N|N M|M ,|Oemcomma .|OemPeriod /|OemQuestion Shift|RShiftKey|2.75 |gap|1.3 ↑|Up |gap|1.3 1|NumPad1 2|NumPad2 3|NumPad3',
        'Ctrl|LControlKey|1.5 Win|LWin|1.25 Alt|LMenu|1.25 Space|Space|6 Alt|RMenu|1.25 Win|RWin|1.25 Menu|Apps|1.25 Ctrl|RControlKey|1.25 |gap|0.3 ←|Left ↓|Down →|Right |gap|0.3 0|NumPad0|2 .|Decimal'
    )
    $map = @{}
    $pressed = @{}
    $all = New-Object System.Collections.ArrayList
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $y = 12
    $rowIdx = 0
    foreach ($row in $rows) {
        $x = 12.0
        foreach ($tok in $row.Split(' ', [System.StringSplitOptions]::RemoveEmptyEntries)) {
            $p = $tok.Split('|')
            $w = 1.0
            if ($p.Count -gt 2) { $w = [double]::Parse($p[2], $inv) }
            if ($p[1] -eq 'gap') { $x += $w * $u; continue }
            $lb = New-Object System.Windows.Forms.Label
            $lb.Text = $p[0]
            $lb.TextAlign = 'MiddleCenter'
            $lb.BorderStyle = 'FixedSingle'
            $lb.BackColor = [System.Drawing.Color]::FromArgb(75, 80, 92)
            $lb.ForeColor = [System.Drawing.Color]::White
            $lb.Location = New-Object System.Drawing.Point((S $x), (S $y))
            $lb.Size = New-Object System.Drawing.Size((S ($w * $u - 4)), (S ($u - 4)))
            $kf.Controls.Add($lb)
            $code = [int]([System.Windows.Forms.Keys]$p[1])
            if (-not $map.ContainsKey($code)) { $map[$code] = New-Object System.Collections.ArrayList }
            [void]$map[$code].Add($lb)
            [void]$all.Add($lb)
            $x += $w * $u
        }
        $y += $u
        if ($rowIdx -eq 0) { $y += 10 }
        $rowIdx++
    }
    $info = New-Object System.Windows.Forms.Label
    $info.ForeColor = [System.Drawing.Color]::White
    $info.Font = New-Object System.Drawing.Font('Segoe UI', 11)
    $info.Text = 'Hãy bấm phím bất kỳ...'
    [void](Add-Ctl $kf $info 12 296 760 30)
    $note = New-Object System.Windows.Forms.Label
    $note.ForeColor = [System.Drawing.Color]::Silver
    $note.Text = 'Phím Fn không gửi tín hiệu cho Windows nên không test được. Phím Enter ở bàn phím số sáng chung với Enter chính.'
    [void](Add-Ctl $kf $note 12 328 760 40)

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Multiline = $true; $tb.AcceptsTab = $true; $tb.AcceptsReturn = $true
    $tb.Location = New-Object System.Drawing.Point(-500, -500)
    $tb.Size = New-Object System.Drawing.Size(10, 10)
    $kf.Controls.Add($tb)

    $markKey = {
        param([int]$code, [string]$name)
        $codes = @($code)
        if ($code -eq 16) { $codes = @(); if ([PCTK.Native]::GetAsyncKeyState(0xA0) -band 0x8000) { $codes += 160 }; if ([PCTK.Native]::GetAsyncKeyState(0xA1) -band 0x8000) { $codes += 161 }; if ($codes.Count -eq 0) { $codes = @(160) } }
        if ($code -eq 17) { $codes = @(); if ([PCTK.Native]::GetAsyncKeyState(0xA2) -band 0x8000) { $codes += 162 }; if ([PCTK.Native]::GetAsyncKeyState(0xA3) -band 0x8000) { $codes += 163 }; if ($codes.Count -eq 0) { $codes = @(162) } }
        if ($code -eq 18) { $codes = @(); if ([PCTK.Native]::GetAsyncKeyState(0xA4) -band 0x8000) { $codes += 164 }; if ([PCTK.Native]::GetAsyncKeyState(0xA5) -band 0x8000) { $codes += 165 }; if ($codes.Count -eq 0) { $codes = @(164) } }
        foreach ($c in $codes) {
            if ($map.ContainsKey($c)) {
                foreach ($l in $map[$c]) { $l.BackColor = [System.Drawing.Color]::FromArgb(46, 160, 67); $pressed[$l] = 1 }
            }
        }
        $info.Text = 'Phím vừa bấm: {0} (mã {1})      Đã test: {2} / {3} phím' -f $name, $code, $pressed.Count, $all.Count
    }
    $tb.Add_PreviewKeyDown({ param($s, $e) $e.IsInputKey = $true })
    $tb.Add_KeyDown({ param($s, $e) & $markKey ([int]$e.KeyCode) ($e.KeyCode.ToString()); $e.SuppressKeyPress = $true; $e.Handled = $true })
    $tb.Add_KeyUp({ param($s, $e) if ([int]$e.KeyCode -eq 44) { & $markKey 44 'PrintScreen' }; $e.Handled = $true })
    [void](New-FlatBtn $kf 'Làm lại' 800 300 100 32 { foreach ($l in $all) { $l.BackColor = [System.Drawing.Color]::FromArgb(75, 80, 92) }; $pressed.Clear(); $info.Text = 'Đã làm lại. Hãy bấm phím...'; $tb.Focus() })
    [void](New-FlatBtn $kf 'Đóng' 910 300 100 32 { $kf.Close() })
    $kf.Add_Shown({ $tb.Focus() })
    $kf.Add_Activated({ $tb.Focus() })
    [void]$kf.ShowDialog($form)
    $kf.Dispose()
}

function Show-MouseTest {
    $mf = New-Object System.Windows.Forms.Form
    $mf.Text = 'Test chuột / touchpad - bấm các nút, lăn chuột, giữ chuột để vẽ'
    $mf.StartPosition = 'CenterScreen'
    $mf.FormBorderStyle = 'FixedDialog'
    $mf.MaximizeBox = $false; $mf.MinimizeBox = $false
    $mf.ClientSize = New-Object System.Drawing.Size((S 760), (S 520))
    $mf.BackColor = [System.Drawing.Color]::White
    $names = [ordered]@{ 'Left' = 'Nút TRÁI'; 'Middle' = 'Nút GIỮA'; 'Right' = 'Nút PHẢI'; 'XButton1' = 'Nút lùi (X1)'; 'XButton2' = 'Nút tiến (X2)' }
    $ind = @{}
    $x = 10
    foreach ($k in $names.Keys) {
        $l = New-Object System.Windows.Forms.Label
        $l.Text = $names[$k]; $l.TextAlign = 'MiddleCenter'; $l.BorderStyle = 'FixedSingle'
        $l.BackColor = [System.Drawing.Color]::Gainsboro
        [void](Add-Ctl $mf $l $x 10 104 40)
        $ind[$k] = $l
        $x += 110
    }
    $st = @{ Up = 0; Down = 0; Dbl = 0; Last = $null }
    $lWheel = New-Object System.Windows.Forms.Label
    $lWheel.TextAlign = 'MiddleCenter'; $lWheel.BorderStyle = 'FixedSingle'; $lWheel.BackColor = [System.Drawing.Color]::Gainsboro
    $lWheel.Text = "Lăn lên: 0`r`nLăn xuống: 0"
    [void](Add-Ctl $mf $lWheel 560 10 190 40)

    $pb = New-Object System.Windows.Forms.PictureBox
    $pb.BorderStyle = 'FixedSingle'
    $pb.BackColor = [System.Drawing.Color]::White
    [void](Add-Ctl $mf $pb 10 60 740 400)
    $bmp = New-Object System.Drawing.Bitmap((S 740), (S 400))
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    $gfx.Clear([System.Drawing.Color]::White)
    $gfx.SmoothingMode = 'AntiAlias'
    $pb.Image = $bmp
    $penL = New-Object System.Drawing.Pen([System.Drawing.Color]::DodgerBlue, 3)
    $penR = New-Object System.Drawing.Pen([System.Drawing.Color]::Crimson, 3)

    $lPos = New-Object System.Windows.Forms.Label
    $lPos.Text = 'Vị trí: -      Double-click: 0'
    [void](Add-Ctl $mf $lPos 10 470 460 30)

    $pb.Add_MouseDown({ param($s, $e)
        $k = $e.Button.ToString()
        if ($ind.ContainsKey($k)) { $ind[$k].BackColor = [System.Drawing.Color]::LimeGreen }
        $st.Last = $e.Location
    })
    $pb.Add_MouseUp({ param($s, $e)
        $k = $e.Button.ToString()
        if ($ind.ContainsKey($k)) { $ind[$k].BackColor = [System.Drawing.Color]::FromArgb(170, 235, 170) }
        $st.Last = $null
    })
    $pb.Add_MouseMove({ param($s, $e)
        $lPos.Text = 'Vị trí: X={0} Y={1}      Double-click: {2}' -f $e.X, $e.Y, $st.Dbl
        if ($null -ne $st.Last -and $e.Button.ToString() -ne 'None') {
            $pen = $penL; if ($e.Button.ToString() -eq 'Right') { $pen = $penR }
            $gfx.DrawLine($pen, $st.Last, $e.Location)
            $st.Last = $e.Location
            $pb.Invalidate()
        }
    })
    $pb.Add_DoubleClick({ $st.Dbl++; $lPos.Text = 'Double-click: {0}' -f $st.Dbl })
    $wheel = { param($s, $e)
        if ($e.Delta -gt 0) { $st.Up++ } else { $st.Down++ }
        $lWheel.Text = "Lăn lên: {0}`r`nLăn xuống: {1}" -f $st.Up, $st.Down
        $lWheel.BackColor = [System.Drawing.Color]::FromArgb(170, 235, 170)
    }
    $mf.Add_MouseWheel($wheel)
    $pb.Add_MouseWheel($wheel)
    [void](New-FlatBtn $mf 'Xóa nét vẽ' 530 468 105 34 { $gfx.Clear([System.Drawing.Color]::White); $pb.Invalidate() })
    [void](New-FlatBtn $mf 'Đóng' 645 468 105 34 { $mf.Close() })
    [void]$mf.ShowDialog($form)
    $gfx.Dispose(); $bmp.Dispose(); $mf.Dispose()
}

function Show-ScreenTest {
    $colors = @([System.Drawing.Color]::Black, [System.Drawing.Color]::White, [System.Drawing.Color]::Red, [System.Drawing.Color]::Lime,
        [System.Drawing.Color]::Blue, [System.Drawing.Color]::FromArgb(128, 128, 128), [System.Drawing.Color]::Yellow, [System.Drawing.Color]::Cyan, [System.Drawing.Color]::Magenta)
    $sf = New-Object System.Windows.Forms.Form
    $sf.FormBorderStyle = 'None'
    $sf.StartPosition = 'Manual'
    $sf.Bounds = ([System.Windows.Forms.Screen]::FromControl($form)).Bounds
    $sf.TopMost = $true
    $sf.KeyPreview = $true
    $sf.BackColor = $colors[0]
    $st = @{ I = 0 }
    $hint = New-Object System.Windows.Forms.Label
    $hint.AutoSize = $false
    $hint.TextAlign = 'MiddleCenter'
    $hint.Font = New-Object System.Drawing.Font('Segoe UI', 16)
    $hint.ForeColor = [System.Drawing.Color]::White
    $hint.BackColor = [System.Drawing.Color]::FromArgb(60, 60, 60)
    $hint.Text = "TEST MÀN HÌNH (điểm chết, hở sáng, sọc màu)`r`nClick chuột / Space / mũi tên phải: màu tiếp theo   -   mũi tên trái: màu trước   -   Esc: thoát"
    $hint.Size = New-Object System.Drawing.Size((S 900), (S 110))
    $hint.Location = New-Object System.Drawing.Point([int](($sf.Width - $hint.Width) / 2), [int](($sf.Height - $hint.Height) / 2))
    $sf.Controls.Add($hint)
    $go = { param([int]$step)
        $st.I += $step
        if ($st.I -ge $colors.Count) { $sf.Close(); return }
        if ($st.I -lt 0) { $st.I = 0 }
        $sf.BackColor = $colors[$st.I]
        $hint.Visible = $false
    }
    $sf.Add_Click({ & $go 1 })
    $hint.Add_Click({ & $go 1 })
    $sf.Add_KeyDown({ param($s, $e)
        $k = $e.KeyCode.ToString()
        if ($k -eq 'Escape') { $sf.Close() }
        elseif ($k -eq 'Left') { & $go -1 }
        elseif ($k -eq 'Space' -or $k -eq 'Right' -or $k -eq 'Return') { & $go 1 }
    })
    [System.Windows.Forms.Cursor]::Hide()
    [void]$sf.ShowDialog($form)
    [System.Windows.Forms.Cursor]::Show()
    $sf.Dispose()
}

function New-ToneStream([double]$freq, [double]$sec, [int]$mode) {
    # mode: 0 = cả hai loa, 1 = loa trái, 2 = loa phải
    $sr = 44100
    $n = [int]($sr * $sec)
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    $dataLen = $n * 4
    $bw.Write([System.Text.Encoding]::ASCII.GetBytes('RIFF'))
    $bw.Write([int](36 + $dataLen))
    $bw.Write([System.Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
    $bw.Write([int]16); $bw.Write([int16]1); $bw.Write([int16]2)
    $bw.Write([int]$sr); $bw.Write([int]($sr * 4)); $bw.Write([int16]4); $bw.Write([int16]16)
    $bw.Write([System.Text.Encoding]::ASCII.GetBytes('data'))
    $bw.Write([int]$dataLen)
    $fade = [int]($sr * 0.03)
    $k = 2 * [Math]::PI * $freq / $sr
    $zero = [int16]0
    for ($i = 0; $i -lt $n; $i++) {
        $a = 0.45
        if ($i -lt $fade) { $a = $a * $i / $fade } elseif ($i -gt ($n - $fade)) { $a = $a * ($n - $i) / $fade }
        $v = [int16]([Math]::Sin($k * $i) * 32000 * $a)
        if ($mode -eq 2) { $bw.Write($zero) } else { $bw.Write($v) }
        if ($mode -eq 1) { $bw.Write($zero) } else { $bw.Write($v) }
    }
    $bw.Flush()
    $ms.Position = 0
    return $ms
}

$script:Tones = @{}
function Play-Tone([int]$mode) {
    $names = @('cả hai loa', 'loa TRÁI', 'loa PHẢI')
    if (-not $script:Tones.ContainsKey($mode)) { $script:Tones[$mode] = New-ToneStream 440 1.5 $mode }
    $ms = $script:Tones[$mode]
    $ms.Position = 0
    $script:Player = New-Object System.Media.SoundPlayer($ms)
    $script:Player.Play()
    Write-Log ('Đang phát âm thanh thử ở {0}...' -f $names[$mode])
}

function Invoke-Mci([string]$cmd, [switch]$Quiet) {
    $sbuf = New-Object System.Text.StringBuilder 256
    $r = [PCTK.Native]::mciSendString($cmd, $sbuf, 256, [IntPtr]::Zero)
    if ($r -ne 0 -and -not $Quiet) { Write-Log ('Lỗi ghi âm (mã {0}) khi chạy: {1}' -f $r, $cmd) 'WARN' }
    return $r
}

$script:MicTimer = New-Object System.Windows.Forms.Timer
$script:MicTimer.Interval = 1000
$script:MicLeft = 0
$script:MicTimer.Add_Tick({
    $script:MicLeft--
    if ($script:MicLeft -gt 0) { $script:StatusLbl.Text = ('Đang ghi âm... còn {0} giây - hãy nói vào micro' -f $script:MicLeft); return }
    $script:MicTimer.Stop()
    [void](Invoke-Mci 'stop pctkmic')
    if (Test-Path $MicFile) { Remove-Item $MicFile -Force -ErrorAction SilentlyContinue }
    [void](Invoke-Mci ('save pctkmic "{0}"' -f $MicFile))
    [void](Invoke-Mci 'close pctkmic')
    Set-Busy $false
    if (Test-Path $MicFile) {
        Write-Log 'Ghi âm xong, đang phát lại. Nếu nghe được giọng mình là micro OK.' 'OK'
        $script:Player = New-Object System.Media.SoundPlayer($MicFile)
        $script:Player.Play()
    } else {
        Write-Log 'Không ghi được âm. Kiểm tra micro có bị tắt, hoặc quyền micro cho ứng dụng desktop trong Cài đặt > Quyền riêng tư > Micro.' 'ERROR'
    }
})
function Start-MicTest {
    if ($script:MicTimer.Enabled) { return }
    [void](Invoke-Mci 'close pctkmic' -Quiet)
    if ((Invoke-Mci 'open new type waveaudio alias pctkmic') -ne 0) { Write-Log 'Không mở được thiết bị ghi âm (không có micro hoặc bị chặn quyền).' 'ERROR'; return }
    [void](Invoke-Mci 'set pctkmic bitspersample 16 channels 1 samplespersec 44100' -Quiet)
    if ((Invoke-Mci 'record pctkmic') -ne 0) { [void](Invoke-Mci 'close pctkmic' -Quiet); return }
    $script:MicLeft = 5
    Set-Busy $true 'ghi âm micro 5 giây'
    Write-Log 'Đang ghi âm 5 giây - hãy nói vào micro...'
    $script:MicTimer.Start()
}


# ============================================================
#  TRANG 1: KIỂM TRA MÁY
# ============================================================
$pgCheck = New-Page 'check' 'Kiểm tra máy' 0xE9D9 'Cấu hình, sức khỏe phần cứng, bản quyền Windows / Office'

function Open-BatteryReport {
    $f = Join-Path $env:TEMP ('PCToolkit_battery_{0}.html' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
    $out = & powercfg.exe /batteryreport /output "$f" 2>&1
    if (Test-Path $f) { Start-Process $f; Write-Log "Đã tạo báo cáo pin: $f" 'OK' } else { Write-Log 'Máy không có pin hoặc không tạo được báo cáo.' 'WARN'; Write-CmdOutput $out }
}

# 4 ô tóm tắt
$script:Kpi = @{}
$kx = 20
foreach ($kd in @(@('CPU', 'CPU'), @('RAM', 'RAM'), @('DISK', 'Ổ cứng'), @('BAT', 'Pin'))) {
    $t = New-Card $pgCheck $kx 76 239 96
    $tl = New-Label $t $kd[1] 14 8 120 20 -Bold; $tl.ForeColor = $UI.Muted
    $bdg = New-Badge $t '...' 145 10 80 'none'
    $mn = New-Label $t 'Đang đọc...' 14 30 211 24 -Font (New-Object System.Drawing.Font('Segoe UI', 10.5, [System.Drawing.FontStyle]::Bold))
    $mn.AutoEllipsis = $true
    $sb = New-Label $t '' 14 54 211 18 -Muted -Font $FontSmall
    $sb.AutoEllipsis = $true
    $barBg = New-Object System.Windows.Forms.Panel; $barBg.BackColor = Hex '#EEF2F6'
    [void](Add-Ctl $t $barBg 14 78 211 6)
    $bar = New-Object System.Windows.Forms.Panel; $bar.BackColor = $UI.Green
    [void](Add-Ctl $barBg $bar 0 0 0 6)
    $script:Kpi[$kd[0]] = [pscustomobject]@{ Badge = $bdg; Main = $mn; Sub = $sb; BarBg = $barBg; Bar = $bar }
    $kx += 251
}
function Set-Kpi($k) {
    $t = $script:Kpi[[string]$k.Name]; if (-not $t) { return }
    Set-Badge $t.Badge $k.Badge $k.Kind
    $t.Main.Text = $k.Main
    $t.Sub.Text = $k.Sub
    $pct = [Math]::Max(0, [Math]::Min(100, [double]$k.Pct))
    $t.Bar.Width = [int]($t.BarBg.Width * $pct / 100)
    $col = $UI.Green
    if ($k.Kind -eq 'warn') { $col = $UI.Amber } elseif ($k.Kind -eq 'bad') { $col = $UI.Red } elseif ($k.Kind -eq 'none') { $col = Hex '#94A3B8' }
    $t.Bar.BackColor = $col
    $tip = New-Object System.Windows.Forms.ToolTip
    $tip.SetToolTip($t.Main, $k.Main); $tip.SetToolTip($t.Sub, $k.Sub)
}

$cardInfo = New-Card $pgCheck 20 184 992 432 'Thông tin chi tiết'
$lvInfo = New-ListView $cardInfo 1 41 990 389 @('Mục:250', 'Thông tin:715')

function Start-InfoScan {
    $lvInfo.Items.Clear(); $lvInfo.Groups.Clear()
    foreach ($k in $script:Kpi.Values) { $k.Main.Text = 'Đang đọc...'; $k.Sub.Text = ''; Set-Badge $k.Badge '...' 'none'; $k.Bar.Width = 0 }
    Start-Bg -Script $CollectInfo -Title 'quét thông tin máy' -OnDone {
        param($r)
        $all = @($r)
        $script:InfoRows = @($all | Where-Object { $_.Group -ne '_kpi' })
        foreach ($k in @($all | Where-Object { $_.Group -eq '_kpi' })) { Set-Kpi $k }
        $lvInfo.BeginUpdate()
        $groups = @{}
        $nWarn = 0
        foreach ($row in $script:InfoRows) {
            if (-not $groups.ContainsKey($row.Group)) {
                $grp = New-Object System.Windows.Forms.ListViewGroup($row.Group, $row.Group)
                [void]$lvInfo.Groups.Add($grp); $groups[$row.Group] = $grp
            }
            $it = Add-LVRow $lvInfo @($row.Name, $row.Value) $null $groups[$row.Group]
            if ($row.Value -cmatch 'CHƯA KÍCH HOẠT|KHÔNG CHÍNH HÃNG|CẢNH BÁO|HỎNG|SẮP ĐẦY|nên thay|NÊN THAY|NGUY HIỂM|NÓNG|Đã chai|: TẮT') { $it.ForeColor = $UI.Red; $nWarn++ }
        }
        $lvInfo.EndUpdate()
        $machine = $script:InfoRows | Where-Object { $_.Name -eq 'Hệ điều hành' } | Select-Object -First 1
        if ($machine) { $machineLbl.Text = $env:COMPUTERNAME + '  ·  ' + (($machine.Value -split ' - ')[0] -replace 'Microsoft ', '') }
        if ($nWarn -gt 0) { Write-Log ('Quét xong: {0} mục thông tin, {1} mục cần chú ý (chữ đỏ).' -f $script:InfoRows.Count, $nWarn) 'WARN' }
        else { Write-Log ('Quét xong: {0} mục thông tin, không có gì bất thường.' -f $script:InfoRows.Count) 'OK' }
    }
}

New-HeaderButtons $pgCheck @(
    @('Quét lại', 110, { Start-InfoScan }, 'primary'),
    @('Báo cáo pin', 110, { Open-BatteryReport }),
    @('Sao chép thông tin', 140, {
        if ($script:InfoRows.Count -eq 0) { Show-Info 'Hãy đợi quét thông tin xong.'; return }
        $txt = ($script:InfoRows | ForEach-Object { '[{0}] {1}: {2}' -f $_.Group, $_.Name.Trim(), $_.Value }) -join "`r`n"
        [System.Windows.Forms.Clipboard]::SetText($txt)
        Write-Log 'Đã sao chép thông tin máy vào clipboard.' 'OK'
    })
)

function New-Field($parent, [string]$label, $x, $y, $w, [string]$text = '', [int]$h = 26) {
    [void](New-Label $parent $label $x $y $w 18 -Muted -Font $FontSmall)
    if ($h -gt 26) { return (New-TextBox $parent $x ($y + 19) $w $h $text -Multi) }
    return (New-TextBox $parent $x ($y + 19) $w $h $text)
}

# ============================================================
#  TRANG: CHẨN ĐOÁN MÁY CHẬM / LAG
# ============================================================
$DiagScan = {
    $F = New-Object System.Collections.ArrayList
    function Add-F([string]$lv, [string]$area, [string]$res, [string]$fix) { [void]$F.Add([pscustomobject]@{ Level = $lv; Area = $area; Result = $res; Fix = $fix }) }
    $cores = [int]((Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors); if ($cores -lt 1) { $cores = 1 }
    $cpuInfo = @(Get-CimInstance Win32_Processor)

    # ---------- 1. Đo liên tục ~15 giây ----------
    $cpu = @(); $dpc = @(); $perf = @(); $avail = @(); $pages = @(); $commit = @(); $idle = @()
    $procAcc = @{}; $procMem = @{}
    $d1 = @(Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne '_Total' })
    for ($i = 0; $i -lt 9; $i++) {
        $p = Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -ErrorAction SilentlyContinue
        $pi = Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -Filter "Name='_Total'" -ErrorAction SilentlyContinue
        $m = Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory -ErrorAction SilentlyContinue
        $dk = Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -ErrorAction SilentlyContinue
        $pr = @(Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne '_Total' -and $_.Name -ne 'Idle' })
        if ($i -gt 0) {
            if ($p) { $cpu += [double]$p.PercentProcessorTime; $dpc += ([double]$p.PercentDPCTime + [double]$p.PercentInterruptTime) }
            if ($pi -and $pi.PercentProcessorPerformance) { $perf += [double]$pi.PercentProcessorPerformance }
            if ($m) { $avail += [double]$m.AvailableMBytes; $pages += [double]$m.PagesPersec; $commit += [double]$m.PercentCommittedBytesInUse }
            if ($dk) { $idle += [double]$dk.PercentIdleTime }
            foreach ($x in $pr) {
                $n = ($x.Name -replace '#\d+$', '')
                if (-not $procAcc.ContainsKey($n)) { $procAcc[$n] = 0.0; $procMem[$n] = 0.0 }
                $procAcc[$n] += [double]$x.PercentProcessorTime / $cores
                if ($i -eq 8) { $procMem[$n] += [double]$x.WorkingSetPrivate }
            }
        }
        Start-Sleep -Milliseconds 1500
    }
    $d2 = @(Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne '_Total' })
    function Avg($a) { if (@($a).Count -eq 0) { return $null }; return ($a | Measure-Object -Average).Average }
    function Mx($a) { if (@($a).Count -eq 0) { return $null }; return ($a | Measure-Object -Maximum).Maximum }
    $cpuAvg = Avg $cpu; $cpuMax = Mx $cpu; $dpcAvg = Avg $dpc; $dpcMax = Mx $dpc; $perfAvg = Avg $perf
    $availMin = ($avail | Measure-Object -Minimum).Minimum; $pagesAvg = Avg $pages; $commitMax = Mx $commit; $idleAvg = Avg $idle

    # Độ trễ ổ cứng (ms) từng ổ
    $diskLat = @()
    foreach ($a in $d1) {
        $b = $d2 | Where-Object { $_.Name -eq $a.Name } | Select-Object -First 1
        if (-not $b) { continue }
        $db = [double]$b.AvgDisksecPerTransfer_Base - [double]$a.AvgDisksecPerTransfer_Base
        $dt = [double]$b.AvgDisksecPerTransfer - [double]$a.AvgDisksecPerTransfer
        $fq = [double]$b.Frequency_PerfTime
        $ms = 0; if ($db -gt 0 -and $fq -gt 0) { $ms = ($dt / $fq) / $db * 1000 }
        $diskLat += [pscustomobject]@{ Name = $a.Name; Ms = [Math]::Round($ms, 1); Ops = $db }
    }
    $worstDisk = $diskLat | Sort-Object Ms -Descending | Select-Object -First 1

    # ---------- 2. Đánh giá số đo ----------
    $S = [ordered]@{}
    $S.Cpu = $cpuAvg; $S.Dpc = $dpcAvg; $S.DiskMs = $(if ($worstDisk) { $worstDisk.Ms } else { $null }); $S.AvailMB = $availMin
    $os = Get-CimInstance Win32_OperatingSystem
    $totalMB = [double]$os.TotalVisibleMemorySize / 1024
    $S.TotalMB = $totalMB

    if ($null -ne $cpuAvg) {
        if ($cpuAvg -ge 80) { Add-F 'bad' 'CPU' ('Trung bình {0:N0}%, cao nhất {1:N0}% - CPU quá tải' -f $cpuAvg, $cpuMax) 'Xem bảng tiến trình bên dưới, tắt hoặc gỡ phần mềm chiếm CPU' }
        elseif ($cpuAvg -ge 50) { Add-F 'warn' 'CPU' ('Trung bình {0:N0}%, cao nhất {1:N0}%' -f $cpuAvg, $cpuMax) 'Có phần mềm chạy nền tốn CPU - xem bảng tiến trình' }
        else { Add-F 'ok' 'CPU' ('Trung bình {0:N0}%, cao nhất {1:N0}%' -f $cpuAvg, $cpuMax) '' }
    }
    if ($null -ne $dpcAvg) {
        $t = 'Trung bình {0:N1}%, cao nhất {1:N1}% thời gian CPU dành cho xử lý ngắt phần cứng / driver' -f $dpcAvg, $dpcMax
        if ($dpcAvg -ge 5 -or $dpcMax -ge 15) { Add-F 'bad' 'Độ trễ driver (DPC / ngắt)' $t 'Driver lỗi hoặc thiếu (thường là chipset, card mạng, âm thanh, đồ họa) gây giật, lag dù CPU thấp. Cài đủ driver chipset + card mạng + đồ họa từ trang hãng' }
        elseif ($dpcAvg -ge 2 -or $dpcMax -ge 8) { Add-F 'warn' 'Độ trễ driver (DPC / ngắt)' $t 'Hơi cao: kiểm tra driver chipset, card mạng, âm thanh' }
        else { Add-F 'ok' 'Độ trễ driver (DPC / ngắt)' $t '' }
    }
    if ($null -ne $perfAvg) {
        $base = [double]$cpuInfo[0].MaxClockSpeed
        $t = 'CPU chạy trung bình {0:N0}% xung gốc ({1:N2} GHz)' -f $perfAvg, ($base / 1000 * $perfAvg / 100)
        if ($perfAvg -lt 50) { Add-F 'bad' 'Xung CPU' $t 'CPU bị hạ xung: chế độ nguồn tiết kiệm, quá nhiệt, hoặc thiếu driver chipset. Bật chế độ Hiệu suất cao, vệ sinh tản nhiệt' }
        elseif ($perfAvg -lt 80) { Add-F 'warn' 'Xung CPU' $t 'CPU chưa chạy hết xung - thử chế độ nguồn Hiệu suất cao' }
        else { Add-F 'ok' 'Xung CPU' $t '' }
    }
    $maxClk = ($cpuInfo | Measure-Object -Property MaxClockSpeed -Maximum).Maximum
    if ($maxClk -and $maxClk -le 2800 -and $cores -ge 16) {
        Add-F 'warn' 'Loại CPU' ('{0} - nhiều nhân nhưng xung mỗi nhân thấp ({1:N1} GHz)' -f ($cpuInfo[0].Name.Trim()), ($maxClk / 1000)) 'CPU máy chủ (Xeon...) mạnh khi chạy nhiều việc cùng lúc, nhưng thao tác thường ngày (mở app, Windows, trình duyệt) dựa vào tốc độ 1 nhân nên có cảm giác chậm hơn CPU desktop. Đây là đặc điểm phần cứng, không phải lỗi'
    }
    if ($worstDisk) {
        $t = 'Ổ chậm nhất: {0} - độ trễ trung bình {1} ms' -f $worstDisk.Name, $worstDisk.Ms
        if ($null -ne $idleAvg) { $t += (' | ổ rảnh {0:N0}% thời gian' -f $idleAvg) }
        if ($worstDisk.Ms -ge 50) { Add-F 'bad' 'Ổ cứng' $t 'Ổ phản hồi rất chậm: ổ sắp hỏng, ổ HDD quá tải, hoặc SSD quá nóng. Xem sức khỏe ổ ở trang Kiểm tra máy' }
        elseif ($worstDisk.Ms -ge 20) { Add-F 'warn' 'Ổ cứng' $t 'Ổ hơi chậm - kiểm tra phần mềm đọc/ghi liên tục (bảng tiến trình), dung lượng trống' }
        else { Add-F 'ok' 'Ổ cứng' $t '' }
    }
    if ($null -ne $availMin) {
        $pct = $availMin / $totalMB * 100
        $t = 'RAM trống thấp nhất {0:N0} MB ({1:N0}%) | phân trang {2:N0} trang/giây | đã cam kết {3:N0}%' -f $availMin, $pct, $pagesAvg, $commitMax
        if ($pct -lt 10 -or $commitMax -ge 90) { Add-F 'bad' 'RAM' $t 'Thiếu RAM: máy phải dùng ổ cứng thay RAM nên rất chậm. Tắt bớt phần mềm / tab trình duyệt hoặc nâng RAM' }
        elseif ($pct -lt 20 -or $pagesAvg -ge 1000) { Add-F 'warn' 'RAM' $t 'RAM gần đầy hoặc phân trang nhiều - tắt bớt phần mềm chạy nền' }
        else { Add-F 'ok' 'RAM' $t '' }
    }

    # ---------- 3. Cấu hình hệ thống ----------
    $schemeOut = (& powercfg.exe /getactivescheme 2>&1 | Out-String)
    $g = [regex]::Match($schemeOut, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}').Value
    $plans = @{ '381b4222-f694-41f0-9685-ff5bb260df2e' = 'Cân bằng (Balanced)'; '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' = 'Hiệu suất cao (High performance)'; 'a1841308-3541-4fab-bc81-f71556f20b4a' = 'Tiết kiệm điện (Power saver)'; 'e9a42b02-d5df-448d-aa00-03f14749eb61' = 'Hiệu suất tối đa (Ultimate)' }
    $pn = $plans[$g.ToLower()]; if (-not $pn) { $pn = ([regex]::Match($schemeOut, '\(([^)]+)\)').Groups[1].Value) }
    $isLaptop = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue).Count -gt 0
    if ($g -ieq 'a1841308-3541-4fab-bc81-f71556f20b4a') { Add-F 'bad' 'Chế độ nguồn' ('Đang dùng: ' + $pn) 'Chế độ tiết kiệm điện làm CPU chạy chậm. Bấm "Bật Hiệu suất cao" bên dưới' }
    elseif ($g -ieq '381b4222-f694-41f0-9685-ff5bb260df2e' -and -not $isLaptop) { Add-F 'warn' 'Chế độ nguồn' ('Đang dùng: ' + $pn + ' (máy bàn)') 'Máy bàn nên dùng Hiệu suất cao để CPU không hạ xung, phản hồi nhanh hơn. Bấm "Bật Hiệu suất cao" bên dưới' }
    else { Add-F 'ok' 'Chế độ nguồn' ('Đang dùng: ' + $pn) '' }

    try {
        $dg = Get-CimInstance -Namespace root\Microsoft\Windows\DeviceGuard -ClassName Win32_DeviceGuard -ErrorAction Stop
        if (@($dg.SecurityServicesRunning) -contains 2) { Add-F 'warn' 'Core isolation (Memory integrity)' 'Đang bật' 'Tính năng bảo mật này có thể làm chậm 5-25% trên CPU đời cũ (trước Intel thế hệ 8 / AMD Ryzen 2000). Tắt trong Windows Security > Device security > Core isolation nếu máy chậm (giảm bảo mật)' }
        elseif ([int]$dg.VirtualizationBasedSecurityStatus -eq 2) { Add-F 'ok' 'Ảo hóa (VBS)' 'VBS đang chạy (thường do Docker / WSL / Hyper-V), Memory integrity tắt' '' }
    } catch {}

    $bad = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction SilentlyContinue | Where-Object { $_.ConfigManagerErrorCode -ne 45 })
    if ($bad.Count -gt 0) { Add-F $(if ($bad.Count -ge 5) { 'bad' } else { 'warn' }) 'Driver' ('{0} thiết bị lỗi / thiếu driver' -f $bad.Count) 'Thiếu driver chipset làm CPU, PCIe, ổ cứng không quản lý điện năng đúng, dễ gây giật lag. Vào trang Driver > "Cập nhật tất cả driver thiếu" hoặc "Cài từ thư mục driver"' }
    else { Add-F 'ok' 'Driver' 'Đủ driver cho mọi thiết bị' '' }
    $gpu = @(Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name })
    if (($gpu -join ' ') -match 'Microsoft Basic Display') { Add-F 'bad' 'Card đồ họa' 'Đang dùng driver tạm "Microsoft Basic Display Adapter"' 'Chưa có driver đồ họa: màn hình giật, cửa sổ kéo lag. Cài driver card đồ họa từ trang NVIDIA / AMD / Intel' }

    try {
        $since = (Get-Date).AddDays(-7)
        $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = $since; Id = 7, 11, 51, 129, 153, 4101, 41 } -ErrorAction SilentlyContinue)
        $whea = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = $since; ProviderName = 'Microsoft-Windows-WHEA-Logger' } -ErrorAction SilentlyContinue)
        $diskEv = @($ev | Where-Object { $_.Id -in 7, 11, 51, 129, 153 })
        $tdr = @($ev | Where-Object { $_.Id -eq 4101 })
        $kp = @($ev | Where-Object { $_.Id -eq 41 -and $_.ProviderName -like '*Kernel-Power*' })
        if ($diskEv.Count -gt 0) { Add-F 'bad' 'Nhật ký: lỗi ổ cứng' ('{0} lỗi ổ cứng / bộ điều khiển trong 7 ngày (ví dụ: {1})' -f $diskEv.Count, $diskEv[0].ProviderName) 'Ổ cứng hoặc cáp / khe M.2 có vấn đề, gây đứng máy vài giây. Sao lưu dữ liệu, kiểm tra cáp, cập nhật driver lưu trữ' }
        if ($tdr.Count -gt 0) { Add-F 'bad' 'Nhật ký: driver đồ họa' ('Driver đồ họa bị treo và khởi động lại {0} lần trong 7 ngày' -f $tdr.Count) 'Cài lại driver card đồ họa bản mới nhất, kiểm tra nhiệt độ card' }
        if ($whea.Count -gt 0) { Add-F 'bad' 'Nhật ký: lỗi phần cứng (WHEA)' ('{0} lỗi phần cứng được ghi nhận trong 7 ngày' -f $whea.Count) 'Lỗi CPU / RAM / PCIe: kiểm tra RAM, tắt ép xung, cập nhật BIOS và driver chipset' }
        if ($kp.Count -gt 0) { Add-F 'warn' 'Nhật ký: mất nguồn đột ngột' ('{0} lần tắt máy không đúng cách trong 7 ngày' -f $kp.Count) 'Có thể do nguồn điện, PSU yếu, hoặc treo máy phải bấm nút nguồn' }
        if ($diskEv.Count + $tdr.Count + $whea.Count + $kp.Count -eq 0) { Add-F 'ok' 'Nhật ký hệ thống (7 ngày)' 'Không có lỗi ổ cứng, đồ họa, phần cứng hay mất nguồn' '' }
    } catch {}

    $up = (Get-Date) - $os.LastBootUpTime
    if ($up.TotalDays -ge 7) { Add-F 'warn' 'Thời gian chạy liên tục' ('{0:N0} ngày chưa khởi động lại' -f $up.TotalDays) 'Khởi động lại máy để giải phóng bộ nhớ, áp dụng bản cập nhật' }
    $cv = Get-Volume -DriveLetter C -ErrorAction SilentlyContinue
    if ($cv -and $cv.Size -gt 0) {
        $fp = $cv.SizeRemaining / $cv.Size * 100
        if ($fp -lt 10) { Add-F 'bad' 'Ổ C:' ('Chỉ còn trống {0:N0}%' -f $fp) 'Ổ C gần đầy làm Windows rất chậm: dọn rác (Disk Cleanup), chuyển dữ liệu sang ổ khác' }
        elseif ($fp -lt 15) { Add-F 'warn' 'Ổ C:' ('Còn trống {0:N0}%' -f $fp) 'Nên giữ ổ C trống ít nhất 15%' }
    }
    $st = @(Get-CimInstance Win32_StartupCommand -ErrorAction SilentlyContinue)
    if ($st.Count -ge 15) { Add-F 'warn' 'Khởi động cùng Windows' ('{0} chương trình tự chạy khi bật máy' -f $st.Count) 'Tắt bớt trong Cài đặt > Ứng dụng > Khởi động (nút bên dưới)' }
    try {
        foreach ($d in @(Get-PhysicalDisk)) {
            $rc = $d | Get-StorageReliabilityCounter -ErrorAction Stop
            if ($rc.Temperature -ge 70) { Add-F 'warn' 'Nhiệt độ ổ cứng' ('{0}: {1}°C' -f $d.FriendlyName, $rc.Temperature) 'SSD quá nóng sẽ tự giảm tốc độ: thêm tản nhiệt cho ổ M.2, kiểm tra luồng gió thùng máy' }
        }
    } catch {}

    # ---------- 4. Tiến trình tốn tài nguyên ----------
    $notes = @{ 'vmmem' = 'Máy ảo WSL / Docker'; 'vmmemWSL' = 'Máy ảo WSL / Docker'; 'MsMpEng' = 'Windows Defender đang quét'; 'SearchIndexer' = 'Windows Search lập chỉ mục';
        'TiWorker' = 'Windows Update đang cài'; 'TrustedInstaller' = 'Windows Update đang cài'; 'chrome' = 'Chrome - mỗi tab là 1 tiến trình'; 'msedge' = 'Edge - mỗi tab là 1 tiến trình';
        'System' = 'Nhân Windows - cao bất thường thường do driver'; 'dwm' = 'Hiển thị cửa sổ - cao bất thường do driver đồ họa'; 'Docker Desktop' = 'Docker Desktop';
        'com.docker.backend' = 'Docker Desktop'; 'svchost' = 'Dịch vụ Windows'; 'explorer' = 'Windows Explorer'; 'Memory Compression' = 'Windows nén RAM do thiếu RAM' }
    $samplesN = 8
    $top = foreach ($k in $procAcc.Keys) { [pscustomobject]@{ Name = $k; Cpu = [Math]::Round($procAcc[$k] / $samplesN, 1); MemMB = [Math]::Round($procMem[$k] / 1MB); Note = [string]$notes[$k] } }
    $topCpu = @($top | Sort-Object Cpu -Descending | Select-Object -First 8)
    $topMem = @($top | Sort-Object MemMB -Descending | Select-Object -First 8)
    $topList = @(($topCpu + $topMem) | Sort-Object Name -Unique | Sort-Object @{ Expression = { $_.Cpu } } -Descending)
    $vm = $top | Where-Object { $_.Name -like 'vmmem*' } | Select-Object -First 1
    if ($vm -and $vm.MemMB -ge 2048) { Add-F 'warn' 'Docker / WSL' ('Máy ảo đang giữ {0:N0} MB RAM' -f $vm.MemMB) 'Docker / WSL chiếm nhiều RAM và CPU nền. Tắt Docker Desktop khi không dùng, hoặc giới hạn RAM trong file .wslconfig' }

    $order = @{ bad = 0; warn = 1; ok = 2 }
    return [pscustomobject]@{ Summary = [pscustomobject]$S; Findings = @($F | Sort-Object @{ Expression = { $order[$_.Level] } }); Top = $topList; PlanGuid = $g }
}

$pgDiag = New-Page 'diag' 'Chẩn đoán máy chậm' 0xEC4A 'Đo máy liên tục ~15 giây để tìm nguyên nhân chậm, giật, lag - kể cả khi Task Manager trông bình thường'

# 4 ô số đo
$script:DiagTile = @{}
$dx = 20
foreach ($td in @(@('Cpu', 'CPU trung bình'), @('Dpc', 'Độ trễ driver (DPC/ngắt)'), @('Disk', 'Độ trễ ổ cứng'), @('Ram', 'RAM trống thấp nhất'))) {
    $dgc = New-Card $pgDiag $dx 76 239 70
    [void](New-Label $dgc $td[1] 14 8 211 18 -Muted -Font $FontSmall)
    $dgv = New-Label $dgc '—' 14 28 211 32 -Font (New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold))
    $script:DiagTile[$td[0]] = $dgv
    $dx += 251
}

$cardDiag = New-Card $pgDiag 20 158 992 288 'Kết quả chẩn đoán'
$lvDiag = New-ListView $cardDiag 1 41 990 245 @('Mức độ:80', 'Hạng mục:170', 'Kết quả đo:330', 'Cách xử lý:385')
$lvDiag.ShowItemToolTips = $true
$lblDiagHint = New-Label $cardDiag 'Bấm "Bắt đầu chẩn đoán". Trong lúc đo, hãy dùng máy như bình thường (mở app hay bị lag) để bắt được nguyên nhân.' 200 6 640 28 -Muted -Font $FontSmall

$cardTop = New-Card $pgDiag 20 456 600 160 'Tiến trình tốn tài nguyên nhất (trung bình khi đo)'
$lvTop = New-ListView $cardTop 1 41 598 117 @('Tiến trình:170', 'CPU %:60', 'RAM:80', 'Ghi chú:270')

function Set-DiagTile([string]$k, [string]$text, [string]$lv) {
    $l = $script:DiagTile[$k]; $l.Text = $text
    $l.ForeColor = $UI.Text
    if ($lv -eq 'bad') { $l.ForeColor = $UI.Red } elseif ($lv -eq 'warn') { $l.ForeColor = $UI.Amber } elseif ($lv -eq 'ok') { $l.ForeColor = $UI.Green }
}

function Start-Diag {
    $lvDiag.Items.Clear(); $lvTop.Items.Clear()
    foreach ($k in $script:DiagTile.Keys) { Set-DiagTile $k 'đang đo...' '' }
    $lblDiagHint.Text = 'Đang đo khoảng 15 giây... hãy dùng máy như bình thường.'
    Start-Bg -Script $DiagScan -Title 'chẩn đoán máy chậm (khoảng 15-20 giây)' -OnDone {
        param($r)
        $o = @($r)[0]; if (-not $o) { return }
        $s = $o.Summary
        $script:DiagPlanGuid = $o.PlanGuid
        if ($null -ne $s.Cpu) { $lv = 'ok'; if ($s.Cpu -ge 80) { $lv = 'bad' } elseif ($s.Cpu -ge 50) { $lv = 'warn' }; Set-DiagTile 'Cpu' ('{0:N0}%' -f $s.Cpu) $lv }
        if ($null -ne $s.Dpc) { $lv = 'ok'; if ($s.Dpc -ge 5) { $lv = 'bad' } elseif ($s.Dpc -ge 2) { $lv = 'warn' }; Set-DiagTile 'Dpc' ('{0:N1}%' -f $s.Dpc) $lv }
        if ($null -ne $s.DiskMs) { $lv = 'ok'; if ($s.DiskMs -ge 50) { $lv = 'bad' } elseif ($s.DiskMs -ge 20) { $lv = 'warn' }; Set-DiagTile 'Disk' ('{0} ms' -f $s.DiskMs) $lv }
        if ($null -ne $s.AvailMB) { $pct = $s.AvailMB / $s.TotalMB * 100; $lv = 'ok'; if ($pct -lt 10) { $lv = 'bad' } elseif ($pct -lt 20) { $lv = 'warn' }; Set-DiagTile 'Ram' ('{0:N1} GB' -f ($s.AvailMB / 1024)) $lv }
        $names = @{ bad = 'VẤN ĐỀ'; warn = 'CHÚ Ý'; ok = 'TỐT' }
        $nb = 0; $nw = 0
        $lvDiag.BeginUpdate()
        foreach ($f in $o.Findings) {
            $it = Add-LVRow $lvDiag @($names[$f.Level], $f.Area, $f.Result, $f.Fix)
            $it.ToolTipText = ('{0}: {1}{2}{3}' -f $f.Area, $f.Result, "`r`n", $f.Fix)
            if ($f.Level -eq 'bad') { $it.ForeColor = $UI.Red; $nb++ } elseif ($f.Level -eq 'warn') { $it.ForeColor = $UI.Amber; $nw++ } else { $it.ForeColor = $UI.Green }
        }
        $lvDiag.EndUpdate()
        $lvTop.BeginUpdate()
        foreach ($p in $o.Top) { [void](Add-LVRow $lvTop @($p.Name, ('{0:N1}' -f $p.Cpu), ('{0:N0} MB' -f $p.MemMB), $p.Note)) }
        $lvTop.EndUpdate()
        $lblDiagHint.Text = 'Rê chuột lên 1 dòng để đọc đầy đủ cách xử lý. Mục đỏ nên xử lý trước.'
        if ($nb + $nw -eq 0) { Write-Log 'Chẩn đoán xong: không thấy nguyên nhân gây chậm rõ ràng.' 'OK' }
        else { Write-Log ('Chẩn đoán xong: {0} vấn đề (đỏ), {1} mục cần chú ý (cam). Xem bảng Kết quả chẩn đoán.' -f $nb, $nw) 'WARN' }
    }
}

New-HeaderButtons $pgDiag @(
    @('Bắt đầu chẩn đoán', 170, { Start-Diag }, 'primary')
)

$cardFix = New-Card $pgDiag 632 456 380 160 'Sửa nhanh'
$HighPerf = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
[void](New-Button $cardFix 'Bật chế độ Hiệu suất cao' 14 48 170 32 {
    $cur = [regex]::Match((& powercfg.exe /getactivescheme 2>&1 | Out-String), '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}').Value
    if ($cur -ieq $HighPerf) { Show-Info 'Máy đang dùng chế độ Hiệu suất cao rồi.'; return }
    Set-Content -Path (Join-Path $BackupDir 'powerplan_truoc.txt') -Value $cur -Encoding ASCII
    $o = & powercfg.exe /setactive $HighPerf 2>&1
    if ($LASTEXITCODE -ne 0) {
        # Một số máy ẩn sẵn chế độ Hiệu suất cao: tạo lại từ mẫu của Windows
        $dup = (& powercfg.exe -duplicatescheme $HighPerf 2>&1 | Out-String)
        $ng = [regex]::Match($dup, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}').Value
        if ($ng) { & powercfg.exe /setactive $ng 2>&1 | Out-Null }
    }
    Write-Log ('Đã bật chế độ nguồn Hiệu suất cao (chế độ cũ đã lưu để hoàn tác: {0}).' -f $cur) 'OK'
})
[void](New-Button $cardFix 'Hoàn tác chế độ nguồn' 194 48 170 32 {
    $f = Join-Path $BackupDir 'powerplan_truoc.txt'
    if (-not (Test-Path $f)) { Show-Info 'Chưa có chế độ nguồn nào được lưu để hoàn tác.'; return }
    $g = (Get-Content $f -Raw).Trim()
    & powercfg.exe /setactive $g 2>&1 | Out-Null
    Write-Log ('Đã trả lại chế độ nguồn cũ: ' + $g) 'OK'
})
[void](New-Button $cardFix 'Ứng dụng khởi động' 14 86 170 32 { Start-Process 'ms-settings:startupapps' })
[void](New-Button $cardFix 'Core isolation' 194 86 170 32 { Start-Process 'windowsdefender://coreisolation' })
[void](New-Button $cardFix 'Task Manager' 14 124 170 28 { Start-Process taskmgr.exe })
[void](New-Button $cardFix 'Resource Monitor' 194 124 170 28 { Start-Process resmon.exe })


# ============================================================
#  TRANG 2: TEST THIẾT BỊ
# ============================================================
$pgTest = New-Page 'test' 'Test thiết bị' 0xE765 'Test xong chọn kết quả và ghi chú - bấm "Sao chép kết quả" để gửi qua Zalo / tin nhắn'
$script:TestRows = [ordered]@{}

function Set-TestResult([string]$name, [string]$val) {
    $r = $script:TestRows[$name]; if (-not $r) { return }
    $r.Value = $val
    $cols = @{ 'OK' = $UI.Green; 'Lỗi' = $UI.Red; 'Không có' = $UI.Muted }
    foreach ($b in $r.Buttons) {
        if ($b.Text -eq $val) { $b.BackColor = $cols[$b.Text]; $b.ForeColor = [System.Drawing.Color]::White }
        else { $b.BackColor = [System.Drawing.Color]::White; $b.ForeColor = $UI.Text }
    }
    $done = @($script:TestRows.Values | Where-Object { $_.Value }).Count
    $script:TestCount.Text = 'Đã test {0} / {1}' -f $done, $script:TestRows.Count
}

$script:TestCount = New-Label $pgTest 'Đã test 0 / 9' 480 18 120 34 -Bold
$script:TestCount.TextAlign = 'MiddleRight'
New-HeaderButtons $pgTest @(
    @('Tất cả còn lại: OK', 160, { foreach ($k in @($script:TestRows.Keys)) { if (-not $script:TestRows[$k].Value) { Set-TestResult $k 'OK' } } }, 'primary'),
    @('Đặt lại', 90, { foreach ($k in @($script:TestRows.Keys)) { $script:TestRows[$k].Value = ''; $script:TestRows[$k].Note.Text = ''; Set-TestResult $k '' } }),
    @('Sao chép kết quả', 130, {
        $lines = @(('Kết quả test máy {0} - {1}' -f $env:COMPUTERNAME, (Get-Date -Format 'dd/MM/yyyy HH:mm')))
        foreach ($k in $script:TestRows.Keys) {
            $r = $script:TestRows[$k]
            $v = $r.Value; if (-not $v) { $v = 'Chưa test' }
            $ln = '- {0}: {1}' -f $k, $v
            if ($r.Note.Text.Trim()) { $ln += ' (' + $r.Note.Text.Trim() + ')' }
            $lines += $ln
        }
        [System.Windows.Forms.Clipboard]::SetText(($lines -join "`r`n"))
        Write-Log 'Đã sao chép kết quả test vào clipboard - dán vào Zalo / tin nhắn.' 'OK'
    })
)

$cardTest = New-Card $pgTest 20 76 992 540
$hdrTest = New-Object System.Windows.Forms.Panel; $hdrTest.BackColor = $UI.Soft
[void](Add-Ctl $cardTest $hdrTest 1 1 990 32)
foreach ($h in @(@('THIẾT BỊ', 14), @('THAO TÁC TEST', 210), @('KẾT QUẢ', 560), @('GHI CHÚ', 790))) {
    $l = New-Label $hdrTest $h[0] $h[1] 6 220 20 -Muted -Font (New-Object System.Drawing.Font('Segoe UI', 8, [System.Drawing.FontStyle]::Bold))
}

$testDefs = @(
    @('Bàn phím', 'Sơ đồ phím sáng khi bấm', @(, @('Mở test bàn phím', { Show-KeyboardTest }))),
    @('Chuột / Touchpad', 'Nút, con lăn, double-click', @(, @('Mở test chuột', { Show-MouseTest }))),
    @('Màn hình', 'Điểm chết, hở sáng, sọc', @(, @('Test màu toàn màn hình', { Show-ScreenTest }))),
    @('Loa', 'Phát tiếng bíp từng bên', @(@('Loa trái', { Play-Tone 1 }), @('Loa phải', { Play-Tone 2 }), @('Cả hai', { Play-Tone 0 }))),
    @('Micro', 'Ghi 5 giây rồi phát lại', @(@('Ghi âm 5 giây', { Start-MicTest }), @('Cài đặt âm thanh', { Start-Process 'ms-settings:sound' }))),
    @('Webcam', 'Mở app Camera của Windows', @(@('Mở Camera', { Start-Process 'microsoft.windows.camera:' }), @('Quyền camera', { Start-Process 'ms-settings:privacy-webcam' }))),
    @('Wifi / Bluetooth', 'Sóng Wifi, bật Bluetooth', @(@('Xem Wifi', { Write-CmdOutput (& netsh.exe wlan show interfaces 2>&1) }), @('Bluetooth', { Start-Process 'ms-settings:bluetooth' }))),
    @('Cổng USB', 'Cắm USB vào từng cổng', @(, @('Liệt kê thiết bị USB', {
        $u = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -like 'USB\*' -and $_.Class -ne 'USB' })
        Write-Log ('Thiết bị USB đang cắm ({0}):' -f $u.Count)
        foreach ($d in $u) { Write-Log ('   - {0} [{1}] {2}' -f $d.FriendlyName, $d.Class, $d.Status) }
    }))),
    @('Pin / Sạc', 'Cắm sạc xem có nhận', @(, @('Báo cáo pin chi tiết', { Open-BatteryReport })))
)
$ty = 34
foreach ($def in $testDefs) {
    $nm = New-Label $cardTest $def[0] 14 ($ty + 8) 190 20 -Bold
    $ds = New-Label $cardTest $def[1] 14 ($ty + 27) 190 18 -Muted -Font $FontSmall
    $bx = 210
    foreach ($b in $def[2]) {
        $w = 100; if ($b[0].Length -gt 12) { $w = 160 }
        [void](New-Button $cardTest $b[0] $bx ($ty + 12) $w 30 $b[1])
        $bx += $w + 6
    }
    $btns = @()
    $sx = 560
    foreach ($opt in @(@('OK', 60), @('Lỗi', 60), @('Không có', 84))) {
        $rb = New-Button $cardTest $opt[0] $sx ($ty + 12) $opt[1] 30 { Set-TestResult ([string]$this.Tag) $this.Text }
        $rb.Tag = $def[0]
        $btns += $rb
        $sx += $opt[1] - 1
    }
    $note = New-TextBox $cardTest 790 ($ty + 14) 186 26
    $script:TestRows[$def[0]] = [pscustomobject]@{ Value = ''; Buttons = $btns; Note = $note }
    $sep = New-Object System.Windows.Forms.Panel; $sep.BackColor = Hex '#EEF2F6'
    [void](Add-Ctl $cardTest $sep 1 ($ty + 55) 990 1)
    $ty += 56
}

$HwScript = {
    param([bool]$problemsOnly)
    $out = New-Object System.Collections.ArrayList
    $codes = @{ 1 = 'Cấu hình sai (code 1)'; 3 = 'Driver hỏng (code 3)'; 10 = 'Không khởi động được (code 10)'; 12 = 'Xung đột tài nguyên (code 12)';
        18 = 'Cần cài lại driver (code 18)'; 19 = 'Lỗi registry (code 19)'; 22 = 'Đang bị tắt (code 22)'; 24 = 'Thiết bị không sẵn sàng (code 24)';
        28 = 'CHƯA CÓ DRIVER (code 28)'; 31 = 'Driver không tải được (code 31)'; 37 = 'Driver lỗi (code 37)'; 39 = 'Driver hỏng / thiếu (code 39)';
        43 = 'Thiết bị báo lỗi (code 43)'; 52 = 'Driver chưa được ký (code 52)' }
    $bad = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction SilentlyContinue | Where-Object { $_.ConfigManagerErrorCode -ne 45 })
    # Gộp các thiết bị lỗi giống nhau (cùng tên + cùng mã phần cứng) thành 1 dòng
    $grp = [ordered]@{}
    foreach ($d in $bad) {
        $c = [int]$d.ConfigManagerErrorCode
        $st = "Lỗi (code $c)"; if ($codes.ContainsKey($c)) { $st = $codes[$c] }
        $nm = $d.Name; if (-not $nm) { $nm = 'Thiết bị không xác định' }
        $hw = ''
        $ids = @($d.HardwareID)
        if ($ids.Count -gt 0 -and $ids[0]) {
            $hw = [string]$ids[0]
            $m = [regex]::Match($hw, '^(PCI\\VEN_[0-9A-Fa-f]{4}&DEV_[0-9A-Fa-f]{4}|USB\\VID_[0-9A-Fa-f]{4}&PID_[0-9A-Fa-f]{4}|ACPI\\[^\\]+|HID\\VID_[0-9A-Fa-f]{4}&PID_[0-9A-Fa-f]{4})')
            if ($m.Success) { $hw = $m.Groups[1].Value }
        } else { $hw = [string]$d.DeviceID }
        $key = $nm + '|' + $hw + '|' + $c
        if ($grp.Contains($key)) { $grp[$key].Count++ }
        else { $grp[$key] = [pscustomobject]@{ Name = $nm; Class = [string]$d.PNPClass; Maker = [string]$d.Manufacturer; Ver = ''; Date = ''; Status = $st; Bad = $true; Hw = $hw; Count = 1 } }
    }
    foreach ($g in $grp.Values) { [void]$out.Add($g) }
    if (-not $problemsOnly) {
        $badIds = @($bad | ForEach-Object { $_.DeviceID })
        $skip = @('VOLUME', 'VOLUMESNAPSHOT', 'LEGACYDRIVER', 'SOFTWAREDEVICE', 'PRINTQUEUE')
        $drv = @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue | Where-Object { $_.DeviceName -and ($skip -notcontains ([string]$_.DeviceClass).ToUpper()) })
        foreach ($x in ($drv | Sort-Object DeviceClass, DeviceName)) {
            if ($badIds -contains $x.DeviceID) { continue }
            $date = ''; if ($x.DriverDate) { $date = $x.DriverDate.ToString('dd/MM/yyyy') }
            [void]$out.Add([pscustomobject]@{ Name = $x.DeviceName; Class = [string]$x.DeviceClass; Maker = [string]$x.Manufacturer; Ver = [string]$x.DriverVersion; Date = $date; Status = 'OK'; Bad = $false; Hw = ''; Count = 1 })
        }
    }
    return $out
}

$WUSearch = {
    $session = New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID = 'PC Toolkit'
    $searcher = $session.CreateUpdateSearcher()
    $res = $searcher.Search("IsInstalled=0 and Type='Driver' and IsHidden=0")
    $out = New-Object System.Collections.ArrayList
    for ($i = 0; $i -lt $res.Updates.Count; $i++) {
        $u = $res.Updates.Item($i)
        $size = ''
        try { $size = '{0:N1} MB' -f ($u.MaxDownloadSize / 1MB) } catch {}
        $cls = ''; $model = ''
        try { $cls = $u.DriverClass; $model = $u.DriverModel } catch {}
        [void]$out.Add([pscustomobject]@{ Title = $u.Title; Id = $u.Identity.UpdateID; Size = $size; Class = $cls; Model = $model })
    }
    return $out
}

$WUInstall = {
    param([string[]]$ids)
    $session = New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID = 'PC Toolkit'
    $searcher = $session.CreateUpdateSearcher()
    $res = $searcher.Search("IsInstalled=0 and Type='Driver' and IsHidden=0")
    $coll = New-Object -ComObject Microsoft.Update.UpdateColl
    for ($i = 0; $i -lt $res.Updates.Count; $i++) {
        $u = $res.Updates.Item($i)
        if ($ids -contains $u.Identity.UpdateID) {
            if (-not $u.EulaAccepted) { $u.AcceptEula() }
            [void]$coll.Add($u)
        }
    }
    $out = New-Object System.Collections.ArrayList
    if ($coll.Count -eq 0) { [void]$out.Add('Không tìm thấy bản cập nhật đã chọn (có thể đã được cài).'); return $out }
    $dl = $session.CreateUpdateDownloader()
    $dl.Updates = $coll
    [void]$dl.Download()
    $inst = $session.CreateUpdateInstaller()
    $inst.Updates = $coll
    $ir = $inst.Install()
    $rc = @{ 2 = 'THÀNH CÔNG'; 3 = 'Thành công nhưng có lỗi'; 4 = 'THẤT BẠI'; 5 = 'Bị hủy' }
    for ($i = 0; $i -lt $coll.Count; $i++) {
        $r = [int]$ir.GetUpdateResult($i).ResultCode
        $t = "mã $r"; if ($rc.ContainsKey($r)) { $t = $rc[$r] }
        [void]$out.Add(('{0}: {1}' -f $t, $coll.Item($i).Title))
    }
    if ($ir.RebootRequired) { [void]$out.Add('CẦN KHỞI ĐỘNG LẠI MÁY để hoàn tất cài driver.') }
    return $out
}


# Danh sách: mẫu tên gói | tên dễ hiểu | 1 = khuyên gỡ, 0 = tùy khách
$BloatList = @(
    @('Microsoft.BingNews', 'Tin tức (Bing News)', 1), @('Microsoft.News', 'Microsoft News', 1),
    @('Microsoft.BingWeather', 'Thời tiết (Bing Weather)', 0), @('Microsoft.BingSearch', 'Bing Search', 1),
    @('Microsoft.BingTranslator', 'Bing Translator', 1), @('Microsoft.GetHelp', 'Get Help (Trợ giúp)', 1),
    @('Microsoft.Getstarted', 'Tips / Mẹo Windows', 1), @('Microsoft.MicrosoftSolitaireCollection', 'Solitaire (game bài)', 1),
    @('Microsoft.MicrosoftOfficeHub', 'Office Hub (giới thiệu Microsoft 365)', 1), @('Microsoft.People', 'People (Danh bạ)', 1),
    @('Microsoft.WindowsFeedbackHub', 'Feedback Hub', 1), @('Microsoft.ZuneVideo', 'Phim & TV', 1),
    @('Microsoft.ZuneMusic', 'Media Player / Groove Music', 0), @('Microsoft.SkypeApp', 'Skype', 1),
    @('Microsoft.Todos', 'Microsoft To Do', 0), @('Microsoft.PowerAutomateDesktop', 'Power Automate', 1),
    @('Microsoft.MixedReality.Portal', 'Mixed Reality Portal', 1), @('Microsoft.Microsoft3DViewer', '3D Viewer', 1),
    @('Microsoft.3DBuilder', '3D Builder', 1), @('Microsoft.Print3D', 'Print 3D', 1),
    @('Microsoft.WindowsMaps', 'Bản đồ (Maps)', 1), @('Microsoft.YourPhone', 'Phone Link (liên kết điện thoại)', 0),
    @('Microsoft.549981C3F5F10', 'Cortana', 1), @('Clipchamp.Clipchamp', 'Clipchamp (dựng video)', 1),
    @('Microsoft.OutlookForWindows', 'Outlook (new) miễn phí', 0), @('Microsoft.Windows.DevHome', 'Dev Home', 1),
    @('MicrosoftTeams', 'Teams cá nhân (bản cũ)', 1), @('MSTeams', 'Microsoft Teams (mới)', 0),
    @('Microsoft.GamingApp', 'Xbox App', 0), @('Microsoft.XboxApp', 'Xbox Console Companion', 1),
    @('Microsoft.XboxGamingOverlay', 'Xbox Game Bar (quay màn hình game)', 0), @('Microsoft.WindowsAlarms', 'Đồng hồ / Báo thức', 0),
    @('Microsoft.WindowsSoundRecorder', 'Ghi âm', 0), @('MicrosoftCorporationII.MicrosoftFamily', 'Microsoft Family Safety', 1),
    @('Microsoft.Wallet', 'Microsoft Wallet', 1), @('Microsoft.Messaging', 'Messaging', 1),
    @('Microsoft.OneConnect', 'Mobile Plans', 1), @('Microsoft.MicrosoftStickyNotes', 'Sticky Notes (ghi chú dán)', 0),
    @('Microsoft.Office.OneNote', 'OneNote (bản Store)', 0), @('Microsoft.Copilot', 'Copilot', 0),
    @('Microsoft.NetworkSpeedTest', 'Network Speed Test', 1), @('Microsoft.MicrosoftJournal', 'Microsoft Journal', 1),
    @('*CandyCrush*', 'Candy Crush (game cài sẵn)', 1), @('*BubbleWitch*', 'Bubble Witch (game cài sẵn)', 1),
    @('*MarchofEmpires*', 'March of Empires (game cài sẵn)', 1), @('*HiddenCity*', 'Hidden City (game cài sẵn)', 1),
    @('king.com.*', 'Game King.com (cài sẵn)', 1), @('*Disney*', 'Disney+ (cài sẵn)', 1),
    @('*SpotifyMusic*', 'Spotify (cài sẵn)', 0), @('*Netflix*', 'Netflix (cài sẵn)', 0),
    @('*TikTok*', 'TikTok (cài sẵn)', 1), @('*Facebook*', 'Facebook (cài sẵn)', 1),
    @('*Instagram*', 'Instagram (cài sẵn)', 1), @('*Twitter*', 'Twitter / X (cài sẵn)', 1),
    @('*LinkedIn*', 'LinkedIn (cài sẵn)', 1), @('*AmazonVideo*', 'Prime Video (cài sẵn)', 1),
    @('*Hulu*', 'Hulu (cài sẵn)', 1), @('*McAfee*', 'McAfee bản Store (dùng thử)', 1),
    @('*Booking*', 'Booking.com (cài sẵn)', 1), @('*ExpressVPN*', 'ExpressVPN (dùng thử)', 1),
    @('*WhatsApp*', 'WhatsApp (cài sẵn)', 0)
)

$BloatScan = {
    param($list)
    $pk = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue)
    if ($pk.Count -eq 0) { $pk = @(Get-AppxPackage -ErrorAction SilentlyContinue) }
    $prov = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)
    $res = @{}
    foreach ($e in $list) {
        $pat = [string]$e[0]
        foreach ($p in $pk) {
            if ($p.Name -like $pat -and -not $res.ContainsKey($p.Name)) {
                if ($p.IsFramework -or $p.NonRemovable) { continue }
                $res[$p.Name] = [pscustomobject]@{ Name = $p.Name; Label = [string]$e[1]; Rec = ([int]$e[2] -eq 1); Inst = $true; Prov = $false }
            }
        }
        foreach ($p in $prov) {
            if ($p.DisplayName -like $pat) {
                if ($res.ContainsKey($p.DisplayName)) { $res[$p.DisplayName].Prov = $true }
                else { $res[$p.DisplayName] = [pscustomobject]@{ Name = $p.DisplayName; Label = [string]$e[1]; Rec = ([int]$e[2] -eq 1); Inst = $false; Prov = $true } }
            }
        }
    }
    return @($res.Values | Sort-Object @{ Expression = { -not $_.Rec } }, Label)
}

$BloatRemove = {
    param([string[]]$names)
    $log = New-Object System.Collections.ArrayList
    $prov = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue)
    foreach ($n in $names) {
        foreach ($p in @(Get-AppxPackage -AllUsers -Name $n -ErrorAction SilentlyContinue)) {
            try { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop; [void]$log.Add('OK|Đã gỡ: ' + $p.Name) }
            catch {
                try { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop; [void]$log.Add('OK|Đã gỡ (tài khoản hiện tại): ' + $p.Name) }
                catch { [void]$log.Add('ERROR|Không gỡ được ' + $p.Name + ' - ' + $_.Exception.Message) }
            }
        }
        foreach ($pp in @($prov | Where-Object { $_.DisplayName -eq $n })) {
            try { Remove-AppxProvisionedPackage -Online -PackageName $pp.PackageName -ErrorAction Stop | Out-Null; [void]$log.Add('OK|Đã bỏ cài sẵn cho tài khoản mới: ' + $n) }
            catch { [void]$log.Add('WARN|Không bỏ được bản cài sẵn ' + $n + ' - ' + $_.Exception.Message) }
        }
    }
    return $log
}


# ============================================================
#  DANH SÁCH PHẦN MỀM THƯỜNG CÀI KÈM (tham khảo cho kỹ thuật viên)
#  Name   = nhận diện theo tên trong Apps & features
#  Proc   = tên tiến trình / dịch vụ / lệnh khởi động liên quan
#  Folder = tên thư mục cài đặt / dữ liệu cần dọn
#  Task   = tên tác vụ hẹn giờ (Task Scheduler)
#  Level  = bad (bị xếp loại PUP) / warn (thường cài kèm, tùy khách)
# ============================================================
$JunkDefs = @(
    [pscustomobject]@{ Name = '360 Total Security|360 Security|360\s*Safe|360安全'; Label = '360 Total Security - thường cài kèm, khó gỡ'; Level = 'warn'
        Proc = '^(360.*|QH.*|ZhuDongFangYu|LiveUpdate360|SoftMgr.*)$'; Folder = '^(360.*|Qihoo.*)$'; Task = '360'
        Hint = '360: mở 360 > Cài đặt > tắt "Tự bảo vệ" (Self-protection) trước, rồi gỡ cài đặt. Nếu vẫn kẹt, vào Safe Mode và bấm "Dọn sạch tàn dư".' }
    [pscustomobject]@{ Name = '^Opera( GX)?( Stable| Browser)?|Opera Browser Assistant'; Label = 'Trình duyệt Opera - thường cài kèm'; Level = 'warn'
        Proc = '^(opera|opera_gx|opera_crashreporter|opera_autoupdate|browser_assistant)$'; Folder = '^(Opera|Opera GX|Opera Software|Opera Stable)$'; Task = '^Opera'
        Hint = 'Opera: gỡ cài đặt (tick "Xóa dữ liệu người dùng" nếu khách không dùng), sau đó "Dọn sạch tàn dư" để xóa Browser Assistant và tác vụ tự cập nhật.' }
    [pscustomobject]@{ Name = 'Avast Free Antivirus|Avast Secure Browser|Avast One|AVG AntiVirus|AVG Secure Browser|AVG Internet Security'; Label = 'Avast / AVG - bản miễn phí, thường cài kèm'; Level = 'warn'
        Proc = '^(Avast.*|AVG.*|asw.*|aswbIDSAgent|wsc_proxy|afwServ|AvastSvc|AVGSvc)$'; Folder = '^(Avast.*|AVAST Software|AVG.*)$'; Task = 'Avast|AVG'
        Hint = 'Avast/AVG có tự bảo vệ: nên dùng công cụ gỡ chính hãng "Avast Clear" / "AVG Clear" (chạy trong Safe Mode). Windows Defender sẽ tự bật lại sau khi gỡ.' }
    [pscustomobject]@{ Name = '^McAfee|WebAdvisor by McAfee'; Label = 'McAfee - bản dùng thử cài sẵn'; Level = 'warn'
        Proc = '^(McAfee.*|mc-.*|mfe.*|McAPExe|ModuleCoreService|PEFService|MMSSHOST|McUICnt)$'; Folder = '^(McAfee.*)$'; Task = 'McAfee'
        Hint = 'McAfee: nếu trình gỡ bị lỗi, dùng công cụ chính hãng "MCPR" (McAfee Consumer Product Removal).' }
    [pscustomobject]@{ Name = '^Norton'; Label = 'Norton - bản dùng thử cài sẵn'; Level = 'warn'
        Proc = '^(Norton.*|NortonSecurity|nsWscSvc)$'; Folder = '^(Norton.*|NortonInstaller)$'; Task = 'Norton'
        Hint = 'Norton: nếu trình gỡ bị lỗi, dùng công cụ chính hãng "Norton Remove and Reinstall".' }
    [pscustomobject]@{ Name = 'Baidu'; Label = 'Phần mềm Baidu - thường cài kèm'; Level = 'warn'
        Proc = '^(Baidu.*|BD.*Svc)$'; Folder = '^(Baidu.*)$'; Task = 'Baidu'; Hint = '' }
    [pscustomobject]@{ Name = 'Tencent PC Manager|QQPCMgr|QQ PC Manager|腾讯电脑管家'; Label = 'Tencent PC Manager - thường cài kèm'; Level = 'warn'
        Proc = '^(QQPC.*|Tencent.*|QMDL.*)$'; Folder = '^(Tencent|QQPCMgr)$'; Task = 'Tencent|QQPC'; Hint = '' }
    [pscustomobject]@{ Name = 'Kingsoft Antivirus|Cheetah|Clean Master|Kingsoft PC Doctor'; Label = 'Kingsoft / Cheetah - thường cài kèm'; Level = 'warn'
        Proc = '^(kxe.*|ksafe.*|Kingsoft.*|Cheetah.*|CleanMaster.*|cmtray)$'; Folder = '^(Kingsoft.*|kingsoft antivirus|Cheetah.*|Clean Master)$'; Task = 'Kingsoft|Cheetah|CleanMaster'; Hint = '' }
    [pscustomobject]@{ Name = 'Yandex'; Label = 'Yandex - thường cài kèm'; Level = 'warn'
        Proc = '^(Yandex.*)$'; Folder = '^(Yandex.*)$'; Task = 'Yandex'; Hint = '' }
    [pscustomobject]@{ Name = 'UC Browser|UCBrowser'; Label = 'UC Browser - thường cài kèm'; Level = 'warn'
        Proc = '^(UCBrowser.*|UCService)$'; Folder = '^(UCBrowser|UCWeb)$'; Task = 'UCBrowser'; Hint = '' }
    [pscustomobject]@{ Name = 'Wave Browser'; Label = 'Wave Browser - bị nhiều hãng bảo mật xếp loại PUP'; Level = 'bad'
        Proc = '^(wavebrowser|Wave.*|SWUpdater.*)$'; Folder = '^(WaveBrowser|Wavesor.*)$'; Task = 'Wave'; Hint = '' }
    [pscustomobject]@{ Name = 'OneLaunch'; Label = 'OneLaunch - bị nhiều hãng bảo mật xếp loại PUP'; Level = 'bad'
        Proc = '^(OneLaunch.*|onelaunchtray)$'; Folder = '^(OneLaunch)$'; Task = 'OneLaunch'; Hint = '' }
    [pscustomobject]@{ Name = 'Shift Browser|^Shift$'; Label = 'Shift Browser - bị nhiều hãng bảo mật xếp loại PUP'; Level = 'bad'
        Proc = '^(ShiftBrowser.*)$'; Folder = '^(Shift|ShiftBrowser)$'; Task = 'Shift'; Hint = '' }
    [pscustomobject]@{ Name = 'WebDiscover|Web Navigator|WebNavigatorBrowser|PDFSpark|PC App Store'; Label = 'Bị nhiều hãng bảo mật xếp loại PUP'; Level = 'bad'
        Proc = '^(WebDiscover.*|WebNavigator.*|PDFSpark.*|PCAppStore.*)$'; Folder = '^(WebDiscover.*|WebNavigator.*|PDFSpark|PCAppStore)$'; Task = 'WebDiscover|WebNavigator|PDFSpark|PCAppStore'; Hint = '' }
    [pscustomobject]@{ Name = 'Segurazo|SAntivirus|ByteFence|Search Protect|Hola'; Label = 'Bị nhiều hãng bảo mật xếp loại PUP'; Level = 'bad'
        Proc = '^(Segurazo.*|SAntivirus.*|ByteFence.*|SearchProtect.*|cltmng.*|hola.*)$'; Folder = '^(Segurazo|SAntivirus|ByteFence|SearchProtect|Hola)$'; Task = 'Segurazo|SAntivirus|ByteFence|Hola'; Hint = '' }
    [pscustomobject]@{ Name = 'Reimage|Restoro|Fortect|PC Accelerate|PC Optimizer|Advanced PC Cleaner|Driver Support|Driver Reviver|DriverMax|DriverPack|DriverEasy|Driver Easy'; Label = 'Tiện ích dọn máy / driver bên thứ ba - thường không cần thiết'; Level = 'warn'
        Proc = '^(Reimage.*|Restoro.*|Fortect.*|PCAccelerate.*|DriverSupport.*|DriverReviver.*|DriverMax.*|DrvPack.*|DriverEasy.*)$'; Folder = '^(Reimage.*|Restoro|Fortect|PC Accelerate.*|Driver Support|Driver Reviver|DriverMax|DriverPack.*|Easeware|DriverEasy.*)$'; Task = 'Reimage|Restoro|Fortect|Driver'; Hint = '' }
    [pscustomobject]@{ Name = 'Driver Booster|Advanced SystemCare|IObit|Smart Defrag'; Label = 'Tiện ích IObit - thường cài kèm'; Level = 'warn'
        Proc = '^(DriverBooster|ASC|IObit.*|SmartDefrag|ProductHelper|ASCService)$'; Folder = '^(IObit.*|Driver Booster.*|Advanced SystemCare.*)$'; Task = 'IObit|Driver Booster|Advanced SystemCare'; Hint = '' }
    [pscustomobject]@{ Name = '^CCleaner'; Label = 'CCleaner - tiện ích dọn dẹp, thường cài kèm'; Level = 'warn'
        Proc = '^(CCleaner.*)$'; Folder = '^(CCleaner)$'; Task = 'CCleaner'; Hint = '' }
    [pscustomobject]@{ Name = 'WildTangent'; Label = 'Game cài sẵn của hãng máy'; Level = 'warn'
        Proc = '^(WildTangent.*|GameConsole)$'; Folder = '^(WildTangent.*)$'; Task = 'WildTangent'; Hint = '' }
    [pscustomobject]@{ Name = 'ExpressVPN|Booking\.com|Dropbox Promotion|Amazon Assistant'; Label = 'Ứng dụng cài sẵn của hãng máy'; Level = 'warn'
        Proc = '^(ExpressVPN.*|AmazonAssistant.*)$'; Folder = '^(ExpressVPN|Amazon Assistant)$'; Task = 'ExpressVPN|Amazon'; Hint = '' }
)

# ---------- Quét: phần mềm đã cài + đang chạy ngầm ----------
$JunkScan = {
    param($defs)
    function Get-Dir([string]$s) {
        if (-not $s) { return '' }
        $m = [regex]::Match($s, '^\s*"([^"]+)"')
        $p = ''
        if ($m.Success) { $p = $m.Groups[1].Value } else { $p = ($s -split '\s+/|,')[0].Trim() }
        if ($p -match '(?i)\\(msiexec|rundll32)\.exe') { return '' }
        try { if ($p -match '\.\w{2,4}$') { $p = [System.IO.Path]::GetDirectoryName($p) } } catch { return '' }
        return $p.TrimEnd('\')
    }
    function Test-SafeDir([string]$d) {
        if (-not $d -or $d.Length -lt 8) { return $false }
        $bad = @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData, "$env:SystemDrive\Users", "$env:SystemDrive\")
        foreach ($b in $bad) { if ($b -and $d.TrimEnd('\') -ieq $b.TrimEnd('\')) { return $false } }
        if ($d -like "$env:SystemRoot*") { return $false }
        # Không đụng thư mục dùng chung, thư mục hồ sơ người dùng, thư mục chỉ có 1 cấp (vd D:\Games)
        if ($d -match '\\(Common Files|WindowsApps|Windows Kits|Windows Defender|Windows NT|Microsoft Office)(\\|$)') { return $false }
        if ($d -match '^[A-Za-z]:\\Users\\[^\\]+(\\AppData(\\(Local|Roaming|LocalLow)(\\Programs)?)?)?\\?$') { return $false }
        if (@($d.TrimEnd('\').Split('\') | Where-Object { $_ }).Count -lt 3) { return $false }
        $leaf = Split-Path $d -Leaf
        if ($leaf -match '^(Microsoft.*|Windows.*|Common Files|Intel|NVIDIA.*|AMD|Realtek|Programs|Local|Roaming|AppData|Users)$') { return $false }
        return $true
    }
    $paths = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*')
    $items = foreach ($p in $paths) { Get-ItemProperty -Path $p -ErrorAction SilentlyContinue }
    $apps = @($items | Where-Object { $_.DisplayName -and $_.UninstallString -and $_.SystemComponent -ne 1 -and -not $_.ParentKeyName } | Sort-Object DisplayName -Unique)

    $procs = @(Get-Process -ErrorAction SilentlyContinue | ForEach-Object { $pp = ''; try { $pp = $_.Path } catch {}; [pscustomobject]@{ Name = $_.ProcessName; Path = [string]$pp; Mem = [double]$_.WorkingSet64 } })
    $svcs = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Select-Object Name, DisplayName, PathName)
    $runs = New-Object System.Collections.ArrayList
    foreach ($rk in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run')) {
        $k = Get-Item -Path $rk -ErrorAction SilentlyContinue
        if ($k) { foreach ($n in $k.GetValueNames()) { [void]$runs.Add([pscustomobject]@{ Name = $n; Data = [string]$k.GetValue($n) }) } }
    }
    $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ Name = $_.TaskName; Exec = (@($_.Actions | ForEach-Object { $_.Execute }) -join ' ') } })

    $out = New-Object System.Collections.ArrayList
    foreach ($a in $apps) {
        $j = $null
        foreach ($d in $defs) { if ($a.DisplayName -match $d.Name) { $j = $d; break } }
        $dir = [string]$a.InstallLocation
        if (-not $dir) { $dir = Get-Dir ([string]$a.DisplayIcon) }
        if (-not $dir) { $dir = Get-Dir ([string]$a.UninstallString) }
        $dir = $dir.TrimEnd('\')
        if (-not (Test-SafeDir $dir)) { $dir = '' }
        $pm = @($procs | Where-Object { ($dir -and $_.Path -and $_.Path.StartsWith($dir + '\', [StringComparison]::OrdinalIgnoreCase)) -or ($j -and $_.Name -match $j.Proc) })
        $sm = @($svcs | Where-Object { ($dir -and $_.PathName -and $_.PathName.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0) -or ($j -and $_.Name -match $j.Proc) })
        $rm = @($runs | Where-Object { ($dir -and $_.Data.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0) -or ($j -and ($_.Name -match $j.Folder -or $_.Name -match $j.Proc)) })
        $tm = @($tasks | Where-Object { ($dir -and $_.Exec.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0) -or ($j -and $_.Name -match $j.Task) })
        $mem = ($pm | Measure-Object -Property Mem -Sum).Sum
        [void]$out.Add([pscustomobject]@{
            Name = [string]$a.DisplayName; Publisher = [string]$a.Publisher; Version = [string]$a.DisplayVersion
            Uninstall = [string]$a.UninstallString; Quiet = [string]$a.QuietUninstallString; RegKey = [string]$a.PSPath
            Dir = $dir; Junk = $j; Procs = $pm.Count; MemMB = [Math]::Round($mem / 1MB); Svcs = $sm.Count; Runs = $rm.Count; Tasks = $tm.Count
        })
    }
    return $out
}

# ---------- Lập kế hoạch dọn sạch tàn dư ----------
$JunkPlan = {
    param($app)
    $j = $app.Junk
    $dir = [string]$app.Dir
    $plan = [ordered]@{ Procs = @(); Svcs = @(); Tasks = @(); Runs = @(); Dirs = @(); Files = @(); Keys = @() }
    $plan.Procs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $pp = ''; try { $pp = $_.Path } catch {}
        ($dir -and $pp -and $pp.StartsWith($dir + '\', [StringComparison]::OrdinalIgnoreCase)) -or ($j -and $_.ProcessName -match $j.Proc)
    } | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Name = $_.ProcessName } })
    $plan.Svcs = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object {
        ($dir -and $_.PathName -and $_.PathName.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0) -or ($j -and $_.Name -match $j.Proc)
    } | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Display = $_.DisplayName } })
    $plan.Tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object {
        $ex = (@($_.Actions | ForEach-Object { $_.Execute }) -join ' ')
        ($dir -and $ex.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0) -or ($j -and $_.TaskName -match $j.Task)
    } | ForEach-Object { [pscustomobject]@{ Name = $_.TaskName; Path = $_.TaskPath } })
    foreach ($rk in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run')) {
        $k = Get-Item -Path $rk -ErrorAction SilentlyContinue
        if (-not $k) { continue }
        foreach ($n in $k.GetValueNames()) {
            $data = [string]$k.GetValue($n)
            if (($dir -and $data.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0) -or ($j -and ($n -match $j.Folder -or $n -match $j.Proc))) {
                $plan.Runs += [pscustomobject]@{ Key = $rk; Name = $n; Data = $data }
            }
        }
    }
    $dirs = New-Object System.Collections.ArrayList
    if ($dir -and (Test-Path $dir)) { [void]$dirs.Add($dir) }
    if ($j) {
        $bases = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramData)
        foreach ($u in @(Get-ChildItem -Path "$env:SystemDrive\Users" -Directory -ErrorAction SilentlyContinue)) {
            foreach ($sub in @('AppData\Local', 'AppData\Roaming', 'AppData\LocalLow', 'AppData\Local\Programs')) { $bases += (Join-Path $u.FullName $sub) }
        }
        foreach ($b in $bases) {
            if (-not $b -or -not (Test-Path $b)) { continue }
            foreach ($d in @(Get-ChildItem -Path $b -Directory -ErrorAction SilentlyContinue)) {
                if ($d.Name -match $j.Folder -and -not ($dirs -contains $d.FullName)) { [void]$dirs.Add($d.FullName) }
            }
        }
        $lnkBases = @("$env:ProgramData\Microsoft\Windows\Start Menu\Programs", "$env:SystemDrive\Users\Public\Desktop")
        foreach ($u in @(Get-ChildItem -Path "$env:SystemDrive\Users" -Directory -ErrorAction SilentlyContinue)) {
            $lnkBases += (Join-Path $u.FullName 'Desktop'); $lnkBases += (Join-Path $u.FullName 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs')
        }
        foreach ($b in $lnkBases) {
            if (-not (Test-Path $b)) { continue }
            foreach ($f in @(Get-ChildItem -Path $b -ErrorAction SilentlyContinue)) {
                $nm = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
                if ($nm -match $j.Name -or $nm -match $j.Folder) {
                    if ($f.PSIsContainer) { if (-not ($dirs -contains $f.FullName)) { [void]$dirs.Add($f.FullName) } } else { $plan.Files += $f.FullName }
                }
            }
        }
    }
    # Không đụng thư mục hệ thống
    $plan.Dirs = @($dirs | Where-Object { $_ -and $_.Length -gt 8 -and $_ -notlike "$env:SystemRoot*" -and (Split-Path $_ -Leaf) -notmatch '^(Microsoft.*|Windows.*|Common Files|Programs|Desktop)$' })
    if ($app.RegKey) { $plan.Keys = @($app.RegKey) }
    return [pscustomobject]$plan
}

# ---------- Thực hiện dọn sạch (có sao lưu + cách ly) ----------
$JunkExec = {
    param($plan, [string]$backupDir, [string]$stamp, [string]$appName)
    $log = New-Object System.Collections.ArrayList
    function L([string]$lv, [string]$m) { [void]$log.Add($lv + '|' + $m) }
    function To-RegExe([string]$ps) { return ($ps -replace '^Microsoft\.PowerShell\.Core\\Registry::', '' -replace '^HKLM:\\', 'HKEY_LOCAL_MACHINE\' -replace '^HKCU:\\', 'HKEY_CURRENT_USER\') }
    $bk = Join-Path $backupDir ('dondep_{0}' -f $stamp)
    New-Item -ItemType Directory -Path $bk -Force | Out-Null

    foreach ($p in $plan.Procs) { try { Stop-Process -Id $p.Id -Force -ErrorAction Stop; L 'OK' ('Đã tắt tiến trình ' + $p.Name) } catch { L 'WARN' ('Không tắt được tiến trình ' + $p.Name + ' (có thể bị tự bảo vệ)') } }
    Start-Sleep -Milliseconds 800
    foreach ($s in $plan.Svcs) {
        $key = 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\' + $s.Name
        & reg.exe export $key (Join-Path $bk ('service_' + $s.Name + '.reg')) /y 2>&1 | Out-Null
        try { Stop-Service -Name $s.Name -Force -ErrorAction Stop } catch {}
        $o = & sc.exe delete $s.Name 2>&1
        if ($LASTEXITCODE -eq 0) { L 'OK' ('Đã xóa dịch vụ ' + $s.Name) } else { L 'WARN' ('Không xóa được dịch vụ ' + $s.Name + ': ' + ($o -join ' ')) }
    }
    foreach ($t in $plan.Tasks) {
        try {
            Export-ScheduledTask -TaskName $t.Name -TaskPath $t.Path -ErrorAction Stop | Set-Content -Path (Join-Path $bk ('task_' + ($t.Name -replace '[\\/:*?"<>|]', '_') + '.xml')) -Encoding Unicode
            Unregister-ScheduledTask -TaskName $t.Name -TaskPath $t.Path -Confirm:$false -ErrorAction Stop
            L 'OK' ('Đã xóa tác vụ hẹn giờ ' + $t.Name)
        } catch { L 'WARN' ('Không xóa được tác vụ ' + $t.Name) }
    }
    $doneKeys = @{}
    foreach ($r in $plan.Runs) {
        if (-not $doneKeys.ContainsKey($r.Key)) {
            & reg.exe export (To-RegExe $r.Key) (Join-Path $bk ('run_' + ($doneKeys.Count + 1) + '.reg')) /y 2>&1 | Out-Null
            $doneKeys[$r.Key] = 1
        }
        try { Remove-ItemProperty -Path $r.Key -Name $r.Name -ErrorAction Stop; L 'OK' ('Đã bỏ khởi động cùng Windows: ' + $r.Name) } catch { L 'WARN' ('Không bỏ được mục khởi động ' + $r.Name) }
    }
    foreach ($d in $plan.Dirs) {
        if (-not (Test-Path $d)) { continue }
        $drive = [System.IO.Path]::GetPathRoot($d)
        if ($drive -ieq ($env:SystemDrive + '\')) { $qroot = Join-Path $env:ProgramData ('PCToolkit\Quarantine\' + $stamp) }
        else {
            $qroot = Join-Path $drive ('PCToolkit_Quarantine\' + $stamp)
            New-Item -ItemType Directory -Path $qroot -Force | Out-Null
            & icacls.exe (Join-Path $drive 'PCToolkit_Quarantine') /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' /C /Q 2>&1 | Out-Null
        }
        New-Item -ItemType Directory -Path $qroot -Force | Out-Null
        $dest = Join-Path $qroot (($d -replace '^[A-Za-z]:\\', '') -replace '[\\/:]', '_')
        try { Move-Item -LiteralPath $d -Destination $dest -Force -ErrorAction Stop; L 'OK' ('Đã chuyển vào vùng cách ly: ' + $d) }
        catch { L 'WARN' ('Thư mục đang bị khóa, chưa dọn được: ' + $d + ' - khởi động lại máy (hoặc Safe Mode) rồi dọn lại') }
    }
    foreach ($f in $plan.Files) {
        $qroot = Join-Path $env:ProgramData ('PCToolkit\Quarantine\' + $stamp)
        New-Item -ItemType Directory -Path $qroot -Force | Out-Null
        try { Move-Item -LiteralPath $f -Destination (Join-Path $qroot ([System.IO.Path]::GetFileName($f))) -Force -ErrorAction Stop; L 'OK' ('Đã bỏ lối tắt: ' + $f) } catch {}
    }
    foreach ($k in $plan.Keys) {
        $rk = To-RegExe $k
        & reg.exe export $rk (Join-Path $bk 'uninstall_key.reg') /y 2>&1 | Out-Null
        try { Remove-Item -Path $k -Recurse -Force -ErrorAction Stop; L 'OK' ('Đã xóa mục "' + $appName + '" khỏi Apps & features') } catch { L 'WARN' 'Không xóa được mục trong Apps & features' }
    }
    L 'INFO' ('Sao lưu (file .reg / .xml để khôi phục): ' + $bk)
    return $log
}

# ============================================================
#  TRANG 3: DRIVER WINDOWS
# ============================================================
$pgDrv = New-Page 'driver' 'Driver Windows' 0xE896 'Thiết bị thiếu driver, cập nhật driver, cài driver từ thư mục'
$script:HwBadOnly = $false

function New-StatTile($parent, $x, $y, $w, [string]$title) {
    $t = New-Card $parent $x $y $w 66
    $l = New-Label $t $title 14 8 ($w - 28) 18 -Muted -Font $FontSmall
    $v = New-Label $t '—' 14 28 ($w - 28) 30 -Font (New-Object System.Drawing.Font('Segoe UI', 15, [System.Drawing.FontStyle]::Bold))
    return $v
}
$stHw  = New-StatTile $pgDrv 20 76 322 'Thiết bị nhận diện'
$stBad = New-StatTile $pgDrv 355 76 322 'Thiết bị lỗi / thiếu driver'
$stWu  = New-StatTile $pgDrv 690 76 322 'Driver mới trên Windows Update'

$cardHw = New-Card $pgDrv 20 154 992 250 'Phần cứng và driver đang dùng'
$lvHw = New-ListView $cardHw 1 41 990 207 @('Thiết bị:270', 'Loại:80', 'Hãng driver:130', 'Phiên bản:110', 'Ngày:75', 'Trạng thái:150', 'Mã phần cứng:160')
$lvHw.ShowItemToolTips = $true
$lvHw.MultiSelect = $false
$fillHw = {
    param($r)
    $lvHw.BeginUpdate(); $lvHw.Items.Clear()
    $nBad = 0; $n = 0
    foreach ($d in $r) {
        $n += [int]$d.Count
        $nm = $d.Name; if ($d.Count -gt 1) { $nm = '{0} (×{1})' -f $d.Name, $d.Count }
        $it = Add-LVRow $lvHw @($nm, $d.Class, $d.Maker, $d.Ver, $d.Date, $d.Status, $d.Hw) $d.Hw
        if ($d.Bad) {
            $it.ForeColor = $UI.Red; $nBad += [int]$d.Count
            $it.ToolTipText = ('{0}{1}Mã phần cứng: {2}{1}Chọn dòng rồi bấm "Tìm driver trên mạng".' -f $nm, "`r`n", $d.Hw)
        }
    }
    $lvHw.EndUpdate()
    if (-not $script:HwBadOnly) { $stHw.Text = [string]$n }
    $stBad.Text = [string]$nBad
    $stBad.ForeColor = $UI.Green; if ($nBad -gt 0) { $stBad.ForeColor = $UI.Red }
    if ($nBad -gt 0) { Write-Log ('Có {0} thiết bị lỗi / thiếu driver (dòng màu đỏ, thiết bị giống nhau đã gộp). Bấm "Cập nhật tất cả driver thiếu".' -f $nBad) 'WARN' }
    else { Write-Log 'Không có thiết bị nào lỗi hoặc thiếu driver.' 'OK' }
}
function Start-HwScan { Start-Bg -Script $HwScript -ArgList @([bool]$script:HwBadOnly) -Title 'đọc danh sách phần cứng' -OnDone $fillHw }

[void](New-Button $cardHw 'Device Manager' 712 6 110 28 { Start-Process devmgmt.msc })
[void](New-Button $cardHw 'Tìm driver trên mạng' 828 6 150 28 {
    $it = $null
    if ($lvHw.SelectedItems.Count -gt 0) { $it = $lvHw.SelectedItems[0] }
    else { foreach ($x in $lvHw.Items) { if ($x.Tag) { $it = $x; break } } }
    if (-not $it -or -not $it.Tag) { Show-Info 'Hãy chọn 1 thiết bị lỗi (dòng màu đỏ) trong danh sách.'; return }
    $q = [System.Uri]::EscapeDataString(([string]$it.Tag) + ' driver')
    Start-Process ('https://www.google.com/search?q=' + $q)
    Write-Log ('Đã mở trình duyệt tìm driver cho mã phần cứng: ' + $it.Tag) 'OK'
})

New-HeaderButtons $pgDrv @(
    @('Cài từ thư mục driver...', 170, {
        $fb = New-Object System.Windows.Forms.FolderBrowserDialog
        $fb.Description = 'Chọn thư mục driver đã giải nén (gói tải từ trang hãng, Intel Chipset, hoặc bản sao lưu driver). Tool cài cho tất cả thiết bị khớp.'
        if ($fb.ShowDialog() -ne 'OK') { return }
        $p = $fb.SelectedPath
        if (-not @(Get-ChildItem -Path $p -Filter '*.inf' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1).Count) { Show-Info 'Thư mục này không có file driver (.inf). Nếu driver ở dạng .exe hoặc .zip, hãy giải nén trước, hoặc chạy file .exe của hãng.'; return }
        if (-not (Confirm-Action ("Cài tất cả driver (.inf) trong:`r`n{0}`r`n(kể cả thư mục con) cho mọi thiết bị khớp?`r`n`r`nChỉ dùng driver tải từ trang chính hãng." -f $p))) { return }
        Start-Bg -Script { param($p) $o = & pnputil.exe /add-driver (Join-Path $p '*.inf') /subdirs /install 2>&1; $code = $LASTEXITCODE; (@($o) | Select-Object -Last 8 | Out-String) + "`nEXIT=$code" } -ArgList @($p) -Title 'cài driver từ thư mục cho tất cả thiết bị khớp' -OnDone {
            param($r)
            $txt = [string]@($r)[0]
            Write-CmdOutput ($txt -replace 'EXIT=\d+', '')
            if ($txt -match 'EXIT=3010') { Write-Log 'Đã cài driver. CẦN KHỞI ĐỘNG LẠI MÁY để hoàn tất.' 'WARN' } else { Write-Log 'Đã cài xong driver từ thư mục, đang quét lại phần cứng...' 'OK' }
            Start-HwScan
        }
    }),
    @('Quét lại phần cứng', 140, {
        Start-Bg -Script { & pnputil.exe /scan-devices 2>&1 | Out-String } -Title 'quét lại phần cứng' -OnDone { param($r) Write-CmdOutput $r; Start-HwScan }
    }),
    @('Sao lưu driver', 120, {
        $fb = New-Object System.Windows.Forms.FolderBrowserDialog
        $fb.Description = 'Chọn thư mục để sao lưu driver (nên chọn ổ khác ổ C hoặc USB)'
        if ($fb.ShowDialog() -ne 'OK') { return }
        $dest = Join-Path $fb.SelectedPath ('DriverBackup_{0}_{1}' -f $env:COMPUTERNAME, (Get-Date -Format 'yyyyMMdd'))
        New-Item -ItemType Directory -Path $dest -Force | Out-Null
        $script:DrvDest = $dest
        Start-Bg -Script { param($d) & pnputil.exe /export-driver * "$d" 2>&1 | Select-Object -Last 3 | Out-String } -ArgList @($dest) -Title 'sao lưu driver' -OnDone {
            param($r) Write-CmdOutput $r; Write-Log ('Đã sao lưu driver vào: ' + $script:DrvDest) 'OK'; Start-Process explorer.exe $script:DrvDest
        }
    }),
    @('Chỉ thiết bị lỗi', 130, {
        $script:HwBadOnly = -not $script:HwBadOnly
        if ($script:HwBadOnly) { $this.Text = 'Hiện tất cả' } else { $this.Text = 'Chỉ thiết bị lỗi' }
        Start-HwScan
    })
)

$cardWu = New-Card $pgDrv 20 416 992 200 'Cập nhật driver qua Windows Update'
$lvWu = New-ListView $cardWu 1 41 990 157 @('Bản cập nhật driver:500', 'Loại:110', 'Model:180', 'Dung lượng:80', 'Trạng thái:100') -Check

function Fill-WuList($r) {
    $lvWu.BeginUpdate(); $lvWu.Items.Clear()
    foreach ($u in $r) { $it = Add-LVRow $lvWu @($u.Title, $u.Class, $u.Model, $u.Size, 'Chờ cài') $u.Id; $it.Checked = $true }
    $lvWu.EndUpdate()
    $stWu.Text = [string]$lvWu.Items.Count
}
function Install-WuIds([string[]]$ids) {
    foreach ($it in $lvWu.Items) { if ($ids -contains [string]$it.Tag) { $it.SubItems[4].Text = 'Đang cài...' } }
    Start-Bg -Script $WUInstall -ArgList @(, [string[]]$ids) -Title ('tải và cài {0} driver' -f $ids.Count) -OnDone {
        param($r)
        foreach ($l in $r) { $lv = 'OK'; if ($l -match 'THẤT BẠI|lỗi|KHỞI ĐỘNG LẠI') { $lv = 'WARN' }; Write-Log $l $lv }
        foreach ($it in $lvWu.Items) { if ($it.SubItems[4].Text -eq 'Đang cài...') { $it.SubItems[4].Text = 'Đã xử lý' } }
        Start-HwScan
    }
}

[void](New-Button $cardWu 'Mở Settings' 434 6 96 28 { Start-Process 'ms-settings:windowsupdate-optionalupdates' })
[void](New-Button $cardWu 'Tìm driver mới' 536 6 110 28 {
    $lvWu.Items.Clear()
    Start-Bg -Script $WUSearch -Title 'tìm driver trên Windows Update (có thể mất 1-3 phút)' -OnDone {
        param($r)
        Fill-WuList $r
        if ($lvWu.Items.Count -eq 0) { Write-Log 'Windows Update: không có driver mới cho máy này.' 'OK' }
        else { Write-Log ('Windows Update: tìm thấy {0} driver mới (đã chọn sẵn tất cả).' -f $lvWu.Items.Count) 'OK' }
    }
})
[void](New-Button $cardWu 'Cài đã chọn' 652 6 120 28 {
    $ids = @($lvWu.CheckedItems | ForEach-Object { [string]$_.Tag })
    if ($ids.Count -eq 0) { Show-Info 'Chưa chọn driver nào (bấm "Tìm driver mới" trước).'; return }
    if (-not (Confirm-Action ('Tải và cài {0} driver đã chọn? Không tắt máy trong lúc cài.' -f $ids.Count))) { return }
    Install-WuIds $ids
})
[void](New-Button $cardWu 'Cập nhật tất cả driver thiếu' 778 6 200 28 {
    $lvWu.Items.Clear()
    Start-Bg -Script $WUSearch -Title 'tìm tất cả driver trên Windows Update (có thể mất 1-3 phút)' -OnDone {
        param($r)
        Fill-WuList $r
        if ($lvWu.Items.Count -eq 0) {
            Write-Log 'Windows Update không có driver nào cho các thiết bị còn thiếu.' 'WARN'
            Show-Info ('Windows Update không có driver cho các thiết bị còn thiếu.' + "`r`n`r`n" +
                'Cách tiếp theo:' + "`r`n" +
                '1. Chọn dòng màu đỏ, bấm "Tìm driver trên mạng" để biết thiết bị là gì.' + "`r`n" +
                '2. Tải driver từ trang hãng (main, laptop, Intel Chipset...), giải nén,' + "`r`n" +
                '   rồi bấm "Cài từ thư mục driver..." để cài cho tất cả thiết bị một lần.')
            return
        }
        $ids = @($lvWu.Items | ForEach-Object { [string]$_.Tag })
        if (-not (Confirm-Action ('Windows Update có {0} driver cho máy này. Tải và cài TẤT CẢ ngay? Không tắt máy trong lúc cài.' -f $ids.Count))) { return }
        Install-WuIds $ids
    }
} 'primary')

# ============================================================
#  TRANG 4: GỠ ỨNG DỤNG RÁC
# ============================================================
$pgBloat = New-Page 'bloat' 'Gỡ ứng dụng' 0xE74D 'Gỡ app cài sẵn và phần mềm thường cài kèm - không đụng Store, Photos, Edge, Defender, driver'

function Update-BloatCount { $script:BtnRemoveBloat.Text = ('Gỡ {0} ứng dụng đã chọn' -f $lvAppx.CheckedItems.Count) }
function Update-AdsButton {
    $on = ((Get-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures') -eq 1)
    if ($on) { $script:BtnAds.Text = 'Bỏ chặn tự cài app' } else { $script:BtnAds.Text = 'Chặn Windows tự cài app gợi ý' }
}

New-HeaderButtons $pgBloat @(
    @('Gỡ 0 ứng dụng đã chọn', 190, {
        $names = @($lvAppx.CheckedItems | ForEach-Object { [string]$_.Tag })
        if ($names.Count -eq 0) { Show-Info 'Chưa chọn ứng dụng nào (bấm "Quét" trước).'; return }
        $msg = ("Gỡ {0} ứng dụng đã chọn cho mọi tài khoản trên máy?`r`n`r`n" -f $names.Count) + ($names -join "`r`n")
        if (-not (Confirm-Action $msg)) { return }
        Start-Bg -Script $BloatRemove -ArgList @(, [string[]]$names) -Title 'gỡ ứng dụng' -OnDone {
            param($r) foreach ($l in $r) { $p = ([string]$l).Split('|', 2); Write-Log $p[1] $p[0] }
            Write-Log 'Gỡ xong, đang quét lại danh sách...' 'OK'
            Start-BloatScan
        }
    }, 'danger', 'BtnRemoveBloat'),
    @('Chặn Windows tự cài app gợi ý', 250, {
        $on = ((Get-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures') -eq 1)
        if ($on) {
            if (Restore-RegBackup 'bloat') { Write-Log 'Đã hoàn tác: cho phép Windows gợi ý app như cũ.' 'OK' }
        } else {
            Set-RegValueSafe 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1 'DWord' 'bloat'
            $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
            Set-RegValueSafe $cdm 'SilentInstalledAppsEnabled' 0 'DWord' 'bloat'
            Set-RegValueSafe $cdm 'SystemPaneSuggestionsEnabled' 0 'DWord' 'bloat'
            Set-RegValueSafe $cdm 'SoftLandingEnabled' 0 'DWord' 'bloat'
            Write-Log 'Đã chặn Windows tự cài ứng dụng gợi ý (có sao lưu để hoàn tác).' 'OK'
        }
        Update-AdsButton
    }, 'normal', 'BtnAds')
)

$cardAppx = New-Card $pgBloat 20 76 380 540 'Ứng dụng Store cài sẵn'
$lvAppx = New-ListView $cardAppx 1 41 378 497 @('Ứng dụng:225', 'Ghi chú:120') -Check
$lvAppx.ShowItemToolTips = $true
$lvAppx.Add_ItemChecked({ Update-BloatCount })
function Start-BloatScan {
    $lvAppx.Items.Clear()
    Start-Bg -Script $BloatScan -ArgList @(, $BloatList) -Title 'quét ứng dụng Store cài sẵn' -OnDone {
        param($r)
        $lvAppx.BeginUpdate()
        foreach ($a in $r) {
            $danh = 'Tùy khách'; if ($a.Rec) { $danh = 'Đề xuất gỡ' }
            if (-not $a.Inst) { $danh += ' (cài sẵn)' }
            $it = Add-LVRow $lvAppx @($a.Label, $danh) $a.Name
            $it.ToolTipText = $a.Name
            $it.Checked = $a.Rec
            if ($a.Rec) { $it.ForeColor = $UI.Red }
        }
        $lvAppx.EndUpdate()
        Update-BloatCount
        Write-Log ('Store: {0} ứng dụng cài sẵn, mục "Đề xuất gỡ" đã chọn sẵn.' -f $lvAppx.Items.Count) 'OK'
    }
}
[void](New-Button $cardAppx 'Quét' 168 6 56 28 { Start-BloatScan })
[void](New-Button $cardAppx 'Đề xuất gỡ' 230 6 84 28 { foreach ($it in $lvAppx.Items) { $it.Checked = ($it.SubItems[1].Text -like 'Đề xuất gỡ*') } })
[void](New-Button $cardAppx 'Bỏ' 320 6 46 28 { foreach ($it in $lvAppx.Items) { $it.Checked = $false } })

# ---------- Phần mềm Win32: phần mềm thường cài kèm + đang chạy ngầm ----------
$cardW32 = New-Card $pgBloat 412 76 600 540 'Phần mềm đã cài (Win32)'
$chkJunkOnly = New-Object System.Windows.Forms.CheckBox
$chkJunkOnly.Text = 'Chỉ hiện phần mềm cài kèm'
$chkJunkOnly.BackColor = [System.Drawing.Color]::Transparent
[void](Add-Ctl $cardW32 $chkJunkOnly 224 10 170 22)
$chkJunkOnly.Add_CheckedChanged({ Fill-Win32 })
$lvW32 = New-ListView $cardW32 1 41 598 407 @('Phần mềm:185', 'Ghi chú:165', 'Đang chạy ngầm:160', 'Phiên bản:62')
$lvW32.MultiSelect = $false
$lvW32.ShowItemToolTips = $true
$script:W32Apps = @()

function Fill-Win32 {
    $lvW32.BeginUpdate(); $lvW32.Items.Clear()
    foreach ($a in $script:W32Apps) {
        if ($chkJunkOnly.Checked -and -not $a.Junk) { continue }
        $danh = ''; if ($a.Junk) { $danh = $a.Junk.Label }
        $run = @()
        if ($a.Procs -gt 0) { $run += ('{0} tiến trình · {1} MB' -f $a.Procs, $a.MemMB) }
        if ($a.Runs -gt 0 -or $a.Tasks -gt 0) { $run += 'tự chạy' }
        if ($a.Svcs -gt 0) { $run += ('{0} dịch vụ' -f $a.Svcs) }
        $it = Add-LVRow $lvW32 @($a.Name, $danh, ($run -join ' · '), $a.Version) $a
        $it.ToolTipText = ('{0}{1}Hãng: {2}{1}Thư mục: {3}' -f $a.Name, "`r`n", $a.Publisher, $a.Dir)
        if ($a.Junk) {
            if ($a.Junk.Level -eq 'bad') { $it.ForeColor = $UI.Red } else { $it.ForeColor = $UI.Amber }
        }
    }
    $lvW32.EndUpdate()
}

function Start-W32Scan {
    $lvW32.Items.Clear()
    Start-Bg -Script $JunkScan -ArgList @(, $JunkDefs) -Title 'quét phần mềm cài kèm và tiến trình chạy ngầm' -OnDone {
        param($r)
        $all = @($r)
        $junk = @($all | Where-Object { $_.Junk } | Sort-Object @{ Expression = { $_.Junk.Level -ne 'bad' } }, @{ Expression = { -$_.MemMB } })
        $rest = @($all | Where-Object { -not $_.Junk } | Sort-Object @{ Expression = { -$_.MemMB } }, Name)
        $script:W32Apps = @($junk + $rest)
        Fill-Win32
        $mem = ($junk | Measure-Object -Property MemMB -Sum).Sum
        if ($junk.Count -gt 0) { Write-Log ('Có {0} phần mềm thường cài kèm (chữ đỏ, cam), đang chiếm khoảng {1} MB RAM.' -f $junk.Count, $mem) 'WARN' }
        else { Write-Log ('Có {0} phần mềm, không thấy phần mềm nào trong danh sách thường cài kèm.' -f $all.Count) 'OK' }
    }
}

function Get-SelW32 {
    if ($lvW32.SelectedItems.Count -eq 0) { Show-Info 'Hãy chọn 1 phần mềm trong danh sách.'; return $null }
    return $lvW32.SelectedItems[0].Tag
}

$lblJunkHint = New-Label $cardW32 'Cách gỡ phần mềm khó gỡ: bấm 1 để chạy trình gỡ của phần mềm, xong bấm 2 để dọn sạch phần còn sót (tiến trình, dịch vụ, khởi động cùng Windows, thư mục).' 14 494 572 40 -Muted -Font $FontSmall
$lblJunkHint.TextAlign = 'TopLeft'
$lvW32.Add_SelectedIndexChanged({
    if ($lvW32.SelectedItems.Count -eq 0) { return }
    $a = $lvW32.SelectedItems[0].Tag
    if ($a.Junk -and $a.Junk.Hint) { $lblJunkHint.Text = $a.Junk.Hint; $lblJunkHint.ForeColor = $UI.Amber }
    else { $lblJunkHint.Text = 'Bấm 1 để chạy trình gỡ của phần mềm, xong bấm 2 để dọn sạch phần còn sót (tiến trình, dịch vụ, khởi động cùng Windows, thư mục).'; $lblJunkHint.ForeColor = $UI.Muted }
})

[void](New-Button $cardW32 '1. Gỡ cài đặt' 14 456 130 32 {
    $a = Get-SelW32; if (-not $a) { return }
    if (-not (Confirm-Action ('Chạy trình gỡ cài đặt của: {0}?{1}Làm theo cửa sổ gỡ. Xong quay lại bấm "2. Dọn sạch tàn dư" để dọn phần còn sót.' -f $a.Name, "`r`n"))) { return }
    $u = $a.Uninstall
    if ($u -match '(?i)msiexec(\.exe)?\s+/[IX]\s*(\{[0-9A-F\-]+\})') { $u = 'MsiExec.exe /X' + $Matches[2] }
    $script:W32Uninstalling = $a.Name
    Start-Bg -Script { param($u) $p = Start-Process -FilePath 'cmd.exe' -ArgumentList ('/c "' + $u + '"') -WindowStyle Hidden -PassThru; $p.WaitForExit(); Start-Sleep -Seconds 3 } -ArgList @($u) -Title ('gỡ cài đặt ' + $a.Name) -OnDone {
        Write-Log ('Trình gỡ "{0}" đã đóng, đang quét lại...' -f $script:W32Uninstalling) 'OK'
        Start-W32Scan
    }
} 'primary')

[void](New-Button $cardW32 '2. Dọn sạch tàn dư' 150 456 150 32 {
    $a = Get-SelW32; if (-not $a) { return }
    $script:JunkApp = $a
    Start-Bg -Script $JunkPlan -ArgList @(, $a) -Title ('tìm tàn dư của ' + $a.Name) -OnDone {
        param($r)
        $plan = @($r)[0]; $a = $script:JunkApp
        $lines = New-Object System.Collections.ArrayList
        foreach ($p in $plan.Procs) { [void]$lines.Add('Tắt tiến trình:      ' + $p.Name) }
        foreach ($s in $plan.Svcs) { [void]$lines.Add('Xóa dịch vụ:         ' + $s.Name + '  (' + $s.Display + ')') }
        foreach ($t in $plan.Tasks) { [void]$lines.Add('Xóa tác vụ hẹn giờ:  ' + $t.Path + $t.Name) }
        foreach ($x in $plan.Runs) { [void]$lines.Add('Bỏ tự khởi động:     ' + $x.Name) }
        foreach ($d in $plan.Dirs) { [void]$lines.Add('Cách ly thư mục:     ' + $d) }
        foreach ($f in $plan.Files) { [void]$lines.Add('Cách ly lối tắt:     ' + $f) }
        foreach ($k in $plan.Keys) { [void]$lines.Add('Xóa khỏi Apps & features (sao lưu .reg trước)') }
        if ($lines.Count -eq 0) { Write-Log ('Không tìm thấy tàn dư nào của "{0}".' -f $a.Name) 'OK'; return }
        if (Show-PlanDialog $a.Name $lines) {
            $script:JunkPlanObj = $plan
            Start-Bg -Script $JunkExec -ArgList @($plan, $BackupDir, (Get-Date -Format 'yyyyMMdd_HHmmss'), $a.Name) -Title ('dọn sạch ' + $a.Name) -OnDone {
                param($r)
                foreach ($l in $r) { $p = ([string]$l).Split('|', 2); Write-Log $p[1] $p[0] }
                Write-Log 'Dọn xong. Thư mục đã chuyển vào vùng cách ly (bấm "Vùng cách ly" để xem, khôi phục được). Nên khởi động lại máy.' 'OK'
                Start-W32Scan
            }
        }
    }
} 'danger')
[void](New-Button $cardW32 'Vùng cách ly' 306 456 110 32 {
    $q = Join-Path $DataDir 'Quarantine'
    if (-not (Test-Path $q)) { New-Item -ItemType Directory -Path $q -Force | Out-Null }
    Start-Process explorer.exe $q
})
[void](New-Button $cardW32 'Xóa hẳn vùng cách ly' 422 456 164 32 {
    $roots = @(Join-Path $DataDir 'Quarantine')
    foreach ($dv in @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady })) { $roots += (Join-Path $dv.RootDirectory.FullName 'PCToolkit_Quarantine') }
    $roots = @($roots | Select-Object -Unique | Where-Object { Test-Path $_ })
    if ($roots.Count -eq 0) { Show-Info 'Vùng cách ly đang trống.'; return }
    $size = 0; foreach ($r in $roots) { $size += (Get-ChildItem -Path $r -Recurse -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum }
    if (-not (Confirm-Action ("XÓA VĨNH VIỄN toàn bộ vùng cách ly ({0:N0} MB)? Sau khi xóa sẽ KHÔNG khôi phục được các thư mục đã dọn.`r`n`r`n{1}" -f ($size / 1MB), ($roots -join "`r`n")))) { return }
    foreach ($r in $roots) { try { Remove-Item -Path $r -Recurse -Force -ErrorAction Stop; Write-Log ('Đã xóa hẳn: ' + $r) 'OK' } catch { Write-Log ('Chưa xóa hết (file đang bị khóa, thử lại sau khi khởi động lại): ' + $r) 'WARN' } }
})
[void](New-Button $cardW32 'Quét lại' 400 6 80 28 { Start-W32Scan })
[void](New-Button $cardW32 'Apps & features' 486 6 100 28 { Start-Process 'ms-settings:appsfeatures' })

function Show-PlanDialog([string]$name, $lines) {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = 'Dọn sạch tàn dư: ' + $name
    $d.StartPosition = 'CenterParent'
    $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false
    $d.Font = $FontUI; $d.BackColor = $UI.Card
    $d.ClientSize = New-Object System.Drawing.Size((S 720), (S 440))
    $l1 = New-Label $d ('Tool sẽ làm các việc sau với "' + $name + '":') 16 12 690 22 -Bold
    $tb = New-TextBox $d 16 40 688 290 (($lines -join "`r`n")) -Multi -ReadOnly
    $tb.Font = $FontMono; $tb.ScrollBars = 'Both'; $tb.WordWrap = $false
    $l2 = New-Label $d ('An toàn: thư mục được CHUYỂN vào vùng cách ly (không xóa ngay), dịch vụ / tác vụ / khởi động / mục Apps & features được sao lưu ra file .reg / .xml trong ' + $BackupDir + '. Chỉ bấm Dọn sạch khi đã chọn ĐÚNG phần mềm.') 16 336 688 48 -Muted -Font $FontSmall
    $l2.TextAlign = 'TopLeft'
    $ok = New-Button $d 'Dọn sạch' 470 392 110 34 { $this.FindForm().DialogResult = 'OK' } 'danger'
    $no = New-Button $d 'Hủy' 594 392 110 34 { $this.FindForm().DialogResult = 'Cancel' }
    $d.CancelButton = $no
    $res = $d.ShowDialog($form)
    $d.Dispose()
    return ($res -eq 'OK')
}

function ConvertTo-Mask([int]$prefix) {
    $bits = ('1' * $prefix).PadRight(32, '0')
    return ((0..3 | ForEach-Object { [Convert]::ToInt32($bits.Substring($_ * 8, 8), 2) }) -join '.')
}
function ConvertTo-Prefix([string]$t) {
    $t = $t.Trim().TrimStart('/')
    if ($t -match '^\d{1,2}$') { return [int]$t }
    $n = 0
    foreach ($o in $t.Split('.')) { $n += ([Convert]::ToString([int]$o, 2) -replace '0', '').Length }
    return $n
}
function Test-IPv4([string]$ip) {
    $a = $null
    return ($ip -match '^\d{1,3}(\.\d{1,3}){3}$' -and [System.Net.IPAddress]::TryParse($ip, [ref]$a))
}

$script:Adapters = @()
function Get-SelectedAdapter {
    $i = $cbAdapter.SelectedIndex
    if ($i -lt 0 -or $i -ge $script:Adapters.Count) { return $null }
    return $script:Adapters[$i]
}

function Get-NetSnapshot([int]$ifIndex) {
    $a = Get-NetAdapter -InterfaceIndex $ifIndex -ErrorAction SilentlyContinue
    $ipif = Get-NetIPInterface -InterfaceIndex $ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
    $ips = @(Get-NetIPAddress -InterfaceIndex $ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.PrefixOrigin -ne 'WellKnown' -and $_.IPAddress -notlike '169.254.*' })
    $gw = Get-NetRoute -InterfaceIndex $ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty NextHop
    $dns = @((Get-DnsClientServerAddress -InterfaceIndex $ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)
    $ns = ''
    if ($a) { $ns = (Get-ItemProperty ('HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\' + $a.InterfaceGuid) -ErrorAction SilentlyContinue).NameServer }
    return [pscustomobject]@{
        Time = (Get-Date -Format 's'); AdapterName = $a.Name; InterfaceIndex = $ifIndex; Mac = $a.MacAddress
        Dhcp = ([string]$ipif.Dhcp -eq 'Enabled')
        IPs = @($ips | ForEach-Object { '{0}/{1}' -f $_.IPAddress, $_.PrefixLength })
        Gateway = [string]$gw; DnsStatic = [bool]$ns; Dns = $dns
    }
}

function Backup-NetConfig([int]$ifIndex) {
    $snap = Get-NetSnapshot $ifIndex
    $f = Join-Path $BackupDir ('net_{0}_{1}.json' -f (Get-Date -Format 'yyyyMMdd_HHmmss'), $ifIndex)
    $snap | ConvertTo-Json -Depth 4 | Set-Content -Path $f -Encoding UTF8
    Write-Log ('Đã sao lưu cấu hình mạng "{0}" trước khi đổi.' -f $snap.AdapterName)
    Refresh-NetBackups
}

function Refresh-Adapters {
    $cbAdapter.Items.Clear()
    $script:Adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'Not Present' } | Sort-Object @{ Expression = { $_.Status -ne 'Up' } }, Name)
    foreach ($a in $script:Adapters) {
        $st = 'đã kết nối'; if ($a.Status -ne 'Up') { $st = 'không kết nối' }
        [void]$cbAdapter.Items.Add(('{0}  -  {1}  [{2}]' -f $a.Name, $a.InterfaceDescription, $st))
    }
    if ($cbAdapter.Items.Count -gt 0) { $cbAdapter.SelectedIndex = 0 }
}

function Set-AdapterDhcp([int]$idx) {
    Write-CmdOutput (& netsh.exe interface ipv4 set address ("name=$idx") source=dhcp 2>&1)
    Set-DnsClientServerAddress -InterfaceIndex $idx -ResetServerAddresses -ErrorAction SilentlyContinue
}

function Set-AdapterDns([int]$idx, [string[]]$servers) {
    $servers = @($servers | Where-Object { $_ })
    if ($servers.Count -eq 0) { Set-DnsClientServerAddress -InterfaceIndex $idx -ResetServerAddresses }
    else { Set-DnsClientServerAddress -InterfaceIndex $idx -ServerAddresses $servers }
}

$LanScan = {
    param([string[]]$ips, [int[]]$ports)
    $pingTasks = @{}
    foreach ($ip in $ips) { $p = New-Object System.Net.NetworkInformation.Ping; $pingTasks[$ip] = $p.SendPingAsync($ip, 900) }
    try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]@($pingTasks.Values), 6000) } catch {}
    $alive = @{}
    foreach ($ip in $ips) {
        $t = $pingTasks[$ip]
        if ($t.Status -eq 'RanToCompletion' -and $t.Result.Status -eq 'Success') { $alive[$ip] = [string]$t.Result.RoundtripTime + ' ms' }
    }
    Start-Sleep -Milliseconds 300
    foreach ($n in @(Get-NetNeighbor -AddressFamily IPv4 -ErrorAction SilentlyContinue)) {
        if ($ips -contains $n.IPAddress -and -not $alive.ContainsKey($n.IPAddress) -and ($n.State -eq 'Reachable' -or $n.State -eq 'Stale' -or $n.State -eq 'Delay' -or $n.State -eq 'Permanent') -and $n.LinkLayerAddress -and $n.LinkLayerAddress -ne '00-00-00-00-00-00' -and $n.LinkLayerAddress -ne 'FF-FF-FF-FF-FF-FF') {
            $alive[$n.IPAddress] = 'chặn ping'
        }
    }
    $hostTasks = @{}; $portTasks = New-Object System.Collections.ArrayList
    foreach ($ip in $alive.Keys) {
        try { $hostTasks[$ip] = [System.Net.Dns]::GetHostEntryAsync($ip) } catch {}
        foreach ($port in $ports) {
            $c = New-Object System.Net.Sockets.TcpClient
            try { [void]$portTasks.Add([pscustomobject]@{ Ip = $ip; Port = $port; Client = $c; Task = $c.ConnectAsync($ip, $port) }) } catch {}
        }
    }
    $all = @($hostTasks.Values) + @($portTasks | ForEach-Object { $_.Task })
    if ($all.Count -gt 0) { try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$all, 2500) } catch {} }
    $neigh = @{}
    foreach ($n in @(Get-NetNeighbor -AddressFamily IPv4 -ErrorAction SilentlyContinue)) { if ($n.LinkLayerAddress) { $neigh[$n.IPAddress] = $n.LinkLayerAddress } }
    $portNames = @{ 80 = 'Web'; 443 = 'HTTPS'; 445 = 'Chia sẻ file'; 3389 = 'Remote Desktop'; 9100 = 'MÁY IN'; 515 = 'Máy in LPD'; 631 = 'Máy in IPP'; 554 = 'Camera RTSP'; 8080 = 'Web 8080' }
    $out = New-Object System.Collections.ArrayList
    foreach ($ip in $alive.Keys) {
        $hn = ''
        $ht = $hostTasks[$ip]
        if ($ht -and $ht.Status -eq 'RanToCompletion') { $hn = $ht.Result.HostName }
        $open = @()
        foreach ($pt in @($portTasks | Where-Object { $_.Ip -eq $ip })) {
            if ($pt.Task.Status -eq 'RanToCompletion' -and $pt.Client.Connected) { $open += ('{0} ({1})' -f $pt.Port, $portNames[$pt.Port]) }
            try { $pt.Client.Close() } catch {}
        }
        $mac = ''; if ($neigh.ContainsKey($ip)) { $mac = $neigh[$ip] }
        [void]$out.Add([pscustomobject]@{ IP = $ip; Host = $hn; MAC = $mac; Ping = $alive[$ip]; Ports = ($open -join ', ') })
    }
    return @($out | Sort-Object { [version]$_.IP })
}


# ============================================================
#  TRANG 5: MẠNG & IP
# ============================================================
$pgNet = New-Page 'net' 'Mạng & IP' 0xE701 'Đổi IP / DNS có sao lưu để hoàn tác · quét thiết bị trong mạng LAN'
$script:AutoRange = ''

function Test-StaticApplied([int]$idx, [string]$ip) {
    $s = Get-NetSnapshot $idx
    return ((-not $s.Dhcp) -and (@($s.IPs | ForEach-Object { $_.Split('/')[0] }) -contains $ip))
}

function Set-AdapterStatic([int]$idx, [string]$ip, [int]$prefix, [string]$gw) {
    $mask = ConvertTo-Mask $prefix
    if ($gw) { $out = & netsh.exe interface ipv4 set address ("name=$idx") source=static ("address=$ip") ("mask=$mask") ("gateway=$gw") gwmetric=1 2>&1 }
    else { $out = & netsh.exe interface ipv4 set address ("name=$idx") source=static ("address=$ip") ("mask=$mask") gateway=none 2>&1 }
    Write-CmdOutput $out
    Start-Sleep -Milliseconds 1500
    if (Test-StaticApplied $idx $ip) { return $true }
    # Cách 2: dùng lệnh PowerShell nếu netsh không áp dụng được
    Write-Log 'Cách 1 (netsh) chưa áp dụng được, thử cách 2 (PowerShell)...' 'WARN'
    try {
        Set-NetIPInterface -InterfaceIndex $idx -AddressFamily IPv4 -Dhcp Disabled -ErrorAction Stop
        Get-NetIPAddress -InterfaceIndex $idx -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
        Get-NetRoute -InterfaceIndex $idx -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
        $p = @{ InterfaceIndex = $idx; IPAddress = $ip; PrefixLength = $prefix; AddressFamily = 'IPv4'; ErrorAction = 'Stop' }
        if ($gw) { $p.DefaultGateway = $gw }
        New-NetIPAddress @p | Out-Null
        Start-Sleep -Milliseconds 1000
    } catch { Write-Log ('Cách 2 lỗi: ' + $_.Exception.Message) 'ERROR' }
    return (Test-StaticApplied $idx $ip)
}

function Restore-NetBackupFile([string]$file) {
    $b = Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json
    $idx = [int]$b.InterfaceIndex
    $cur = Get-NetAdapter -InterfaceIndex $idx -ErrorAction SilentlyContinue
    if (-not $cur) { $cur = Get-NetAdapter -Name $b.AdapterName -ErrorAction SilentlyContinue; if ($cur) { $idx = $cur.ifIndex } }
    if (-not $cur) { Show-Info ('Không tìm thấy card mạng "{0}" trên máy.' -f $b.AdapterName); return }
    if ($b.Dhcp -or @($b.IPs).Count -eq 0) { Set-AdapterDhcp $idx }
    else {
        $first = ([string]@($b.IPs)[0]).Split('/')
        [void](Set-AdapterStatic $idx $first[0] ([int]$first[1]) ([string]$b.Gateway))
        foreach ($extra in @($b.IPs | Select-Object -Skip 1)) {
            $p = ([string]$extra).Split('/')
            Write-CmdOutput (& netsh.exe interface ipv4 add address ("name=$idx") ("address=" + $p[0]) ("mask=" + (ConvertTo-Mask ([int]$p[1]))) 2>&1)
        }
    }
    if ($b.DnsStatic) { Set-AdapterDns $idx @($b.Dns) } else { Set-AdapterDns $idx @() }
    Write-Log ('Đã khôi phục cấu hình mạng "{0}" về bản lúc {1}.' -f $b.AdapterName, ([datetime]$b.Time).ToString('dd/MM HH:mm:ss')) 'OK'
}

function Refresh-NetBackups {
    $lvBk.BeginUpdate(); $lvBk.Items.Clear()
    foreach ($f in @(Get-ChildItem -Path $BackupDir -Filter 'net_*.json' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 30)) {
        try {
            $b = Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $mode = 'DHCP tự động'; if (-not $b.Dhcp) { $mode = 'IP tĩnh ' + (@($b.IPs) -join ', ') }
            $dn = 'DNS tự động'; if ($b.DnsStatic) { $dn = 'DNS ' + (@($b.Dns) -join ', ') }
            [void](Add-LVRow $lvBk @(([datetime]$b.Time).ToString('dd/MM HH:mm'), ('{0} · {1} · {2}' -f $b.AdapterName, $mode, $dn)) $f.FullName)
        } catch {}
    }
    $lvBk.EndUpdate()
}

function Show-NetConfig {
    $a = Get-SelectedAdapter
    if (-not $a) { return }
    $s = Get-NetSnapshot $a.ifIndex
    $mode = 'DHCP (tự động)'; if (-not $s.Dhcp) { $mode = 'IP TĨNH (đặt tay)' }
    $dnsMode = ''; if ($s.DnsStatic) { $dnsMode = '  (đặt tay)' }
    $lnMode.Text = 'Chế độ:  ' + $mode
    $lnIp.Text = 'IP:  ' + (@($s.IPs) -join ', ')
    $lnGw.Text = 'Gateway:  ' + $s.Gateway
    $lnDns.Text = 'DNS:  ' + (@($s.Dns) -join ', ') + $dnsMode
    $lnMac.Text = 'MAC:  {0}   ·   Tốc độ: {1}   ·   {2}' -f $a.MacAddress, $a.LinkSpeed, $a.InterfaceDescription
    if ($s.IPs.Count -gt 0) {
        $parts = $s.IPs[0].Split('/')[0].Split('.')
        $auto = '{0}.{1}.{2}.1-254' -f $parts[0], $parts[1], $parts[2]
        # Chỉ tự điền khi người dùng chưa tự sửa dải IP
        if (-not $tbRange.Text -or $tbRange.Text -eq $script:AutoRange) { $tbRange.Text = $auto }
        $script:AutoRange = $auto
    }
}

# --- Card mạng ---
$cardAd = New-Card $pgNet 20 76 490 150 'Card mạng'
$cbAdapter = New-Combo $cardAd 14 48 462 @()
$cbAdapter.Add_SelectedIndexChanged({ Show-NetConfig })
$lnMode = New-Label $cardAd '' 14 80 230 20
$lnIp   = New-Label $cardAd '' 250 80 230 20
$lnGw   = New-Label $cardAd '' 14 102 230 20
$lnDns  = New-Label $cardAd '' 250 102 230 20
$lnMac  = New-Label $cardAd '' 14 124 462 20 -Muted -Font $FontSmall
foreach ($l in @($lnIp, $lnDns, $lnMac)) { $l.AutoEllipsis = $true }
[void](New-Button $cardAd 'Làm mới' 296 6 80 28 { Refresh-Adapters })
[void](New-Button $cardAd 'Mật khẩu Wifi' 382 6 94 28 {
    $if = (& netsh.exe wlan show interfaces 2>&1 | Out-String)
    $m = [regex]::Match($if, '(?m)^\s*SSID\s*:\s*(.+)$')
    if (-not $m.Success) { Write-Log 'Máy không kết nối Wifi.' 'WARN'; return }
    $ssid = $m.Groups[1].Value.Trim()
    # Xuất hồ sơ Wifi ra XML (định dạng không phụ thuộc ngôn ngữ Windows) rồi đọc mật khẩu
    $tmp = Join-Path $DataDir 'wifi_tmp'
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    & netsh.exe wlan export profile key=clear ("folder=$tmp") 2>&1 | Out-Null
    $found = $false
    foreach ($f in @(Get-ChildItem -Path $tmp -Filter '*.xml' -ErrorAction SilentlyContinue)) {
        try {
            [xml]$x = Get-Content -Path $f.FullName -Raw -Encoding UTF8
            $names = @($x.WLANProfile.name, $x.WLANProfile.SSIDConfig.SSID.name)
            if ($names -contains $ssid) {
                $key = $x.WLANProfile.MSM.security.sharedKey.keyMaterial
                if ($key) {
                    # Không ghi mật khẩu vào nhật ký - chỉ hiện trên màn hình
                    $r = [System.Windows.Forms.MessageBox]::Show(('Wifi: {0}{1}Mật khẩu: {2}{1}{1}Bấm Yes để sao chép mật khẩu.' -f $ssid, "`r`n", $key), $AppName, 'YesNo', 'Information')
                    if ($r -eq 'Yes') { [System.Windows.Forms.Clipboard]::SetText([string]$key) }
                    Write-Log ('Đã hiển thị mật khẩu Wifi "{0}" trên màn hình (không ghi vào nhật ký).' -f $ssid) 'OK'
                } else { Write-Log ('Wifi "{0}" không đặt mật khẩu (mạng mở) hoặc dùng tài khoản doanh nghiệp.' -f $ssid) 'WARN' }
                $found = $true
            }
        } catch {}
    }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    if (-not $found) { Write-Log ('Không đọc được hồ sơ Wifi "{0}".' -f $ssid) 'WARN' }
})

# --- Đặt IP / DNS ---
$cardIp = New-Card $pgNet 20 234 490 206 'Đặt IP / DNS  (tự sao lưu trước khi đổi)'
$tbIp   = New-Field $cardIp 'Địa chỉ IP' 14 46 146
$tbMask = New-Field $cardIp 'Subnet mask' 172 46 146 '255.255.255.0'
$tbGw   = New-Field $cardIp 'Gateway' 330 46 146
$tbDns1 = New-Field $cardIp 'DNS 1' 14 96 146
$tbDns2 = New-Field $cardIp 'DNS 2' 172 96 146
[void](New-Label $cardIp 'DNS nhanh' 330 96 146 18 -Muted -Font $FontSmall)
$DnsPresets = [ordered]@{
    'Chọn...' = @()
    'Google' = @('8.8.8.8', '8.8.4.4')
    'Cloudflare' = @('1.1.1.1', '1.0.0.1')
    'Quad9 (chặn web độc)' = @('9.9.9.9', '149.112.112.112')
    'OpenDNS' = @('208.67.222.222', '208.67.220.220')
    'AdGuard (chặn quảng cáo)' = @('94.140.14.14', '94.140.15.15')
    'VNPT' = @('203.162.4.191', '203.162.4.190')
    'Viettel' = @('203.113.131.1', '203.113.131.2')
    'FPT' = @('210.245.24.20', '210.245.24.22')
}
$cbDns = New-Combo $cardIp 330 115 146 @($DnsPresets.Keys)
$cbDns.Add_SelectedIndexChanged({
    $v = @($DnsPresets[[string]$cbDns.SelectedItem])
    if ($v.Count -ge 2) { $tbDns1.Text = $v[0]; $tbDns2.Text = $v[1] }
})

[void](New-Button $cardIp 'Áp dụng IP tĩnh' 14 158 120 32 {
    $a = Get-SelectedAdapter; if (-not $a) { return }
    $ip = $tbIp.Text.Trim(); $gw = $tbGw.Text.Trim()
    if (-not (Test-IPv4 $ip)) { Show-Info 'Địa chỉ IP không hợp lệ.'; return }
    if ($gw -and -not (Test-IPv4 $gw)) { Show-Info 'Gateway không hợp lệ.'; return }
    try { $pre = ConvertTo-Prefix $tbMask.Text } catch { Show-Info 'Subnet mask không hợp lệ.'; return }
    if ($pre -lt 8 -or $pre -gt 30) { Show-Info 'Subnet mask không hợp lệ.'; return }
    $d = @(@($tbDns1.Text.Trim(), $tbDns2.Text.Trim()) | Where-Object { $_ })
    foreach ($x in $d) { if (-not (Test-IPv4 $x)) { Show-Info "DNS không hợp lệ: $x"; return } }
    if (-not (Confirm-Action ("Đặt IP tĩnh cho card '{0}':`r`nIP {1} / {2}`r`nGateway {3}`r`nDNS {4}`r`n`r`nCấu hình cũ sẽ được sao lưu để hoàn tác." -f $a.Name, $ip, (ConvertTo-Mask $pre), $gw, ($d -join ', ')))) { return }
    Backup-NetConfig $a.ifIndex
    Refresh-NetBackups
    $bkFile = @(Get-ChildItem -Path $BackupDir -Filter 'net_*.json' | Sort-Object Name -Descending)[0].FullName
    $form.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
    $ok = Set-AdapterStatic $a.ifIndex $ip $pre $gw
    $form.Cursor = [System.Windows.Forms.Cursors]::Default
    if ($ok) {
        if ($d.Count -gt 0) { Set-AdapterDns $a.ifIndex $d }
        Write-Log ('Đã đặt và KIỂM TRA LẠI: card "{0}" đang dùng IP tĩnh {1}/{2}.' -f $a.Name, $ip, $pre) 'OK'
    } else {
        Write-Log 'Đặt IP tĩnh THẤT BẠI - IP trên card không đổi như mong muốn.' 'ERROR'
        if (Confirm-Action 'Đặt IP tĩnh không thành công. Khôi phục lại cấu hình mạng cũ ngay?') { Restore-NetBackupFile $bkFile }
    }
    Show-NetConfig
} 'primary')
[void](New-Button $cardIp 'Chỉ đổi DNS' 140 158 92 32 {
    $a = Get-SelectedAdapter; if (-not $a) { return }
    $d = @(@($tbDns1.Text.Trim(), $tbDns2.Text.Trim()) | Where-Object { $_ })
    foreach ($x in $d) { if (-not (Test-IPv4 $x)) { Show-Info "DNS không hợp lệ: $x"; return } }
    if ($d.Count -eq 0) { Show-Info 'Hãy nhập DNS hoặc chọn DNS nhanh.'; return }
    Backup-NetConfig $a.ifIndex; Refresh-NetBackups
    try { Set-AdapterDns $a.ifIndex $d; & ipconfig.exe /flushdns | Out-Null; Write-Log ('Đã đổi DNS thành: ' + ($d -join ', ')) 'OK' } catch { Write-Log $_.Exception.Message 'ERROR' }
    Show-NetConfig
})
[void](New-Button $cardIp 'Về DHCP' 238 158 92 32 {
    $a = Get-SelectedAdapter; if (-not $a) { return }
    if (-not (Confirm-Action ("Chuyển card '{0}' về nhận IP và DNS tự động?" -f $a.Name))) { return }
    Backup-NetConfig $a.ifIndex; Refresh-NetBackups
    Set-AdapterDhcp $a.ifIndex
    Write-Log 'Đã chuyển về DHCP. Đợi vài giây để nhận IP mới.' 'OK'
    Start-Sleep -Seconds 3; Show-NetConfig
})
[void](New-Button $cardIp 'Điền hiện tại' 336 158 140 32 {
    $a = Get-SelectedAdapter; if (-not $a) { return }
    $s = Get-NetSnapshot $a.ifIndex
    if ($s.IPs.Count -gt 0) { $p = $s.IPs[0].Split('/'); $tbIp.Text = $p[0]; $tbMask.Text = ConvertTo-Mask ([int]$p[1]) }
    $tbGw.Text = $s.Gateway
    $tbDns1.Text = ''; $tbDns2.Text = ''
    if ($s.Dns.Count -gt 0) { $tbDns1.Text = $s.Dns[0] }; if ($s.Dns.Count -gt 1) { $tbDns2.Text = $s.Dns[1] }
})

# --- Hoàn tác ---
$cardBk = New-Card $pgNet 20 448 490 168 'Hoàn tác - bản sao lưu cấu hình mạng'
$lvBk = New-ListView $cardBk 1 41 488 125 @('Lúc:80', 'Cấu hình đã sao lưu:385')
$lvBk.MultiSelect = $false
[void](New-Button $cardBk 'Khôi phục bản đang chọn' 296 6 180 28 {
    if ($lvBk.SelectedItems.Count -eq 0) { Show-Info 'Hãy chọn 1 bản sao lưu trong danh sách.'; return }
    $f = [string]$lvBk.SelectedItems[0].Tag
    if (-not (Confirm-Action ('Khôi phục cấu hình mạng về:{0}{1}' -f "`r`n", $lvBk.SelectedItems[0].SubItems[1].Text))) { return }
    $b = Get-Content $f -Raw -Encoding UTF8 | ConvertFrom-Json
    Backup-NetConfig ([int]$b.InterfaceIndex)
    Restore-NetBackupFile $f
    Refresh-NetBackups
    Start-Sleep -Seconds 2; Show-NetConfig
} 'primary')

# --- Quét LAN ---
$cardLan = New-Card $pgNet 522 76 490 540 'Quét IP trong mạng LAN'
$tbRange = New-TextBox $cardLan 196 9 140 24 ''
$tbRange.Font = $FontMono
$lvLan = New-ListView $cardLan 1 41 488 455 @('IP:100', 'Tên máy:125', 'MAC:120', 'Ping:62', 'Gợi ý:80')
$lvLan.ShowItemToolTips = $true
[void](New-Button $cardLan 'Quét' 342 6 64 28 {
    $m = [regex]::Match($tbRange.Text.Trim(), '^(\d{1,3}\.\d{1,3}\.\d{1,3})\.(\d{1,3})-(\d{1,3})$')
    if (-not $m.Success) { Show-Info 'Nhập dải IP dạng 192.168.1.1-254'; return }
    $from = [int]$m.Groups[2].Value; $to = [int]$m.Groups[3].Value
    if ($from -lt 1 -or $to -gt 254 -or $from -gt $to) { Show-Info 'Dải IP không hợp lệ (1-254).'; return }
    $ips = [string[]]@($from..$to | ForEach-Object { $m.Groups[1].Value + '.' + $_ })
    $lvLan.Items.Clear()
    Start-Bg -Script $LanScan -ArgList @($ips, [int[]]@(80, 445, 3389, 9100, 515, 631, 554, 8080)) -Title ('quét {0} địa chỉ IP' -f $ips.Count) -OnDone {
        param($r)
        $lvLan.BeginUpdate()
        foreach ($h in $r) {
            $tag = ''
            if ($h.Ports -match '9100|515|631') { $tag = 'MÁY IN' }
            elseif ($h.Ports -match '554') { $tag = 'Camera' }
            elseif ($h.Ports -match '3389') { $tag = 'Remote Desktop' }
            elseif ($h.Ports -match '445') { $tag = 'Chia sẻ file' }
            elseif ($h.Ports -match '80') { $tag = 'Web' }
            $it = Add-LVRow $lvLan @($h.IP, $h.Host, $h.MAC, $h.Ping, $tag) $h.IP
            $it.ToolTipText = 'Cổng mở: ' + $h.Ports
            if ($tag -eq 'MÁY IN') { $it.ForeColor = $UI.Accent }
        }
        $lvLan.EndUpdate()
        Write-Log ('Quét LAN xong: tìm thấy {0} thiết bị (rê chuột lên dòng để xem cổng mở).' -f $lvLan.Items.Count) 'OK'
    }
} 'primary')
[void](New-Button $cardLan 'CSV' 412 6 64 28 {
    if ($lvLan.Items.Count -eq 0) { return }
    $sd = New-Object System.Windows.Forms.SaveFileDialog
    $sd.Filter = 'CSV (*.csv)|*.csv'; $sd.FileName = 'quet_LAN_{0}.csv' -f (Get-Date -Format 'yyyyMMdd_HHmm')
    if ($sd.ShowDialog() -ne 'OK') { return }
    $rows = foreach ($it in $lvLan.Items) { [pscustomobject]@{ IP = $it.SubItems[0].Text; TenMay = $it.SubItems[1].Text; MAC = $it.SubItems[2].Text; Ping = $it.SubItems[3].Text; GoiY = $it.SubItems[4].Text; Cong = $it.ToolTipText } }
    $rows | Export-Csv -Path $sd.FileName -NoTypeInformation -Encoding UTF8
    Write-Log ('Đã xuất: ' + $sd.FileName) 'OK'
})
[void](New-Button $cardLan 'Mở \\IP' 14 502 90 30 { if ($lvLan.SelectedItems.Count -gt 0) { Start-Process explorer.exe ('\\' + $lvLan.SelectedItems[0].Tag) } })
[void](New-Button $cardLan 'Mở web' 110 502 90 30 { if ($lvLan.SelectedItems.Count -gt 0) { Start-Process ('http://' + $lvLan.SelectedItems[0].Tag) } })
[void](New-Label $cardLan 'Chọn 1 dòng rồi bấm mở' 210 504 260 26 -Muted -Font $FontSmall)

New-HeaderButtons $pgNet @(
    @('Kiểm tra Internet', 130, {
        $gw = ''
        $a = Get-SelectedAdapter; if ($a) { $gw = (Get-NetSnapshot $a.ifIndex).Gateway }
        Start-Bg -Script {
            param($gw)
            $o = New-Object System.Collections.ArrayList
            $p = New-Object System.Net.NetworkInformation.Ping
            $targets = @()
            if ($gw) { $targets += , @($gw, 'Modem / Gateway') }
            $targets += , @('8.8.8.8', 'Internet (Google DNS)')
            $targets += , @('1.1.1.1', 'Internet (Cloudflare)')
            foreach ($t in $targets) {
                try { $r = $p.Send($t[0], 1500); if ($r.Status -eq 'Success') { [void]$o.Add(('OK|{0} ({1}): {2} ms' -f $t[1], $t[0], $r.RoundtripTime)) } else { [void]$o.Add(('ERROR|{0} ({1}): không phản hồi' -f $t[1], $t[0])) } }
                catch { [void]$o.Add(('ERROR|{0} ({1}): lỗi' -f $t[1], $t[0])) }
            }
            try { $ip = [System.Net.Dns]::GetHostAddresses('www.google.com')[0]; [void]$o.Add('OK|Phân giải tên miền (DNS): www.google.com -> ' + $ip) }
            catch { [void]$o.Add('ERROR|Phân giải tên miền (DNS) LỖI - thử đổi DNS sang Google/Cloudflare') }
            return $o
        } -ArgList @($gw) -Title 'kiểm tra Internet' -OnDone { param($r) foreach ($l in $r) { $p = ([string]$l).Split('|', 2); Write-Log $p[1] $p[0] } }
    }),
    @('Reset Winsock + TCP/IP', 160, {
        if (-not (Confirm-Action 'Reset Winsock và TCP/IP? Cần khởi động lại máy sau khi chạy. IP tĩnh (nếu có) sẽ bị xóa - tool sẽ sao lưu trước để hoàn tác.')) { return }
        $a = Get-SelectedAdapter; if ($a) { Backup-NetConfig $a.ifIndex; Refresh-NetBackups }
        Write-CmdOutput (& netsh.exe winsock reset 2>&1)
        Write-CmdOutput (& netsh.exe int ip reset 2>&1)
        Write-Log 'Đã reset. Hãy KHỞI ĐỘNG LẠI MÁY.' 'WARN'
    }),
    @('Xin lại IP', 96, {
        Start-Bg -Script { & ipconfig.exe /renew 2>&1 | Out-String } -Title 'xin lại IP' -OnDone { param($r) Write-CmdOutput $r; Show-NetConfig }
    }),
    @('Xóa cache DNS', 112, { Write-CmdOutput (& ipconfig.exe /flushdns 2>&1); Write-Log 'Đã xóa cache DNS.' 'OK' })
)

# ============================================================
#  TRANG 6: MÁY IN
# ============================================================
$pgPr = New-Page 'printer' 'Máy in' 0xE749 'Sửa lỗi in qua LAN · chia sẻ · thêm máy in · xóa lệnh in kẹt'

function Restart-Spooler {
    try { Restart-Service -Name Spooler -Force -ErrorAction Stop; Write-Log 'Đã khởi động lại dịch vụ in (Print Spooler).' 'OK' }
    catch { Write-Log ('Không khởi động lại được Spooler: ' + $_.Exception.Message) 'ERROR' }
}

$PrinterScan = {
    $pr = @(Get-Printer -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
        [pscustomobject]@{ Kind = 'P'; Name = $_.Name; Driver = $_.DriverName; Port = $_.PortName; Shared = [bool]$_.Shared; ShareName = [string]$_.ShareName; Status = [string]$_.PrinterStatus }
    })
    $dr = @(Get-PrinterDriver -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name -Unique | Sort-Object | ForEach-Object { [pscustomobject]@{ Kind = 'D'; Name = $_ } })
    return @($pr + $dr)
}

function Refresh-Printers {
    Start-Bg -Script $PrinterScan -Title 'đọc danh sách máy in' -Quiet -OnDone {
        param($r)
        $lvPr.BeginUpdate(); $lvPr.Items.Clear()
        $cur = [string]$cbDrv.SelectedItem
        $cbDrv.Items.Clear()
        foreach ($x in $r) {
            if ($x.Kind -eq 'P') {
                $sh = 'Không'; if ($x.Shared) { $sh = '\\' + $env:COMPUTERNAME + '\' + $x.ShareName }
                $st = 'Sẵn sàng'; if ($x.Status -and $x.Status -ne 'Normal') { $st = $x.Status }
                [void](Add-LVRow $lvPr @($x.Name, $x.Driver, $x.Port, $sh, $st) $x.Name)
            } else { [void]$cbDrv.Items.Add($x.Name) }
        }
        $lvPr.EndUpdate()
        if ($cur -and $cbDrv.Items.Contains($cur)) { $cbDrv.SelectedItem = $cur } elseif ($cbDrv.Items.Count -gt 0) { $cbDrv.SelectedIndex = 0 }
        Refresh-FixStates
    }
}

function Get-SelPrinter {
    if ($lvPr.SelectedItems.Count -eq 0) { Show-Info 'Hãy chọn 1 máy in trong danh sách.'; return $null }
    return [string]$lvPr.SelectedItems[0].Tag
}

function Enable-SharingHost {
    Backup-Firewall
    foreach ($g in @('@FirewallAPI.dll,-28502', '@FirewallAPI.dll,-32752')) {
        try { Enable-NetFirewallRule -Group $g -ErrorAction Stop } catch { Write-Log ('Không bật được nhóm tường lửa ' + $g + ': ' + $_.Exception.Message) 'WARN' }
    }
    Write-Log 'Đã mở tường lửa: Chia sẻ file & máy in + Network Discovery.' 'OK'
    foreach ($c in @(Get-NetConnectionProfile -ErrorAction SilentlyContinue)) {
        if ([string]$c.NetworkCategory -eq 'Public') {
            try { Set-NetConnectionProfile -InterfaceIndex $c.InterfaceIndex -NetworkCategory Private -ErrorAction Stop; Write-Log ('Đã chuyển mạng "{0}" sang Private (Riêng tư).' -f $c.Name) 'OK' } catch { Write-Log $_.Exception.Message 'WARN' }
        }
    }
    foreach ($s in @('FDResPub', 'fdPHost', 'SSDPSRV', 'upnphost', 'LanmanServer', 'LanmanWorkstation', 'Spooler')) {
        try {
            if (@('FDResPub', 'LanmanServer', 'Spooler', 'LanmanWorkstation') -contains $s) { Set-Service -Name $s -StartupType Automatic -ErrorAction Stop }
            Start-Service -Name $s -ErrorAction Stop
        } catch { Write-Log ('Dịch vụ {0}: {1}' -f $s, $_.Exception.Message) 'WARN' }
    }
    Write-Log 'Đã bật các dịch vụ chia sẻ (Function Discovery, SSDP, UPnP, Server, Spooler).' 'OK'
}

$cardPr = New-Card $pgPr 20 76 992 196 'Máy in trên máy này'
$lvPr = New-ListView $cardPr 1 41 990 153 @('Máy in:240', 'Driver:250', 'Cổng:170', 'Chia sẻ:200', 'Trạng thái:100')
$lvPr.MultiSelect = $false
[void](New-Button $cardPr 'Làm mới' 490 6 80 28 { Refresh-Printers })
[void](New-Button $cardPr 'Chia sẻ / bỏ chia sẻ' 576 6 130 28 {
    $n = Get-SelPrinter; if (-not $n) { return }
    $p = Get-Printer -Name $n -ErrorAction SilentlyContinue
    if ($p -and $p.Shared) {
        try { Set-Printer -Name $n -Shared $false -ErrorAction Stop; Write-Log "Đã bỏ chia sẻ: $n" 'OK' } catch { Write-Log $_.Exception.Message 'ERROR' }
    } else {
        $def = ($n -replace '[^A-Za-z0-9_\-]', '')
        if ($def.Length -gt 20) { $def = $def.Substring(0, 20) }
        if (-not $def) { $def = 'MayIn' }
        $share = [Microsoft.VisualBasic.Interaction]::InputBox('Tên chia sẻ (không dấu, không khoảng trắng):', $AppName, $def)
        if (-not $share) { return }
        try { Set-Printer -Name $n -Shared $true -ShareName $share -ErrorAction Stop; Write-Log ('Đã chia sẻ "{0}" với tên \\{1}\{2}' -f $n, $env:COMPUTERNAME, $share) 'OK' } catch { Write-Log $_.Exception.Message 'ERROR' }
    }
    Refresh-Printers
})
[void](New-Button $cardPr 'Đặt mặc định' 712 6 110 28 {
    $n = Get-SelPrinter; if (-not $n) { return }
    try { $p = Get-CimInstance Win32_Printer | Where-Object { $_.Name -eq $n }; [void](Invoke-CimMethod -InputObject $p -MethodName SetDefaultPrinter); Write-Log "Đã đặt mặc định: $n" 'OK' } catch { Write-Log $_.Exception.Message 'ERROR' }
})
[void](New-Button $cardPr 'Devices and Printers' 828 6 150 28 { Start-Process control.exe -ArgumentList 'printers' })

New-HeaderButtons $pgPr @(
    @('Hoàn tác sửa lỗi', 130, {
        if (-not (Confirm-Action 'Khôi phục các giá trị registry máy in / chia sẻ về như trước khi sửa?')) { return }
        if (Restore-RegBackup 'printer') { Restart-Spooler }
        Refresh-FixStates
    }),
    @('Xóa lệnh in kẹt', 130, {
        try {
            Stop-Service -Name Spooler -Force -ErrorAction Stop
            Remove-Item -Path (Join-Path $env:SystemRoot 'System32\spool\PRINTERS\*') -Force -ErrorAction SilentlyContinue
            Start-Service -Name Spooler -ErrorAction Stop
            Write-Log 'Đã xóa hàng đợi in bị kẹt và khởi động lại Spooler.' 'OK'
        } catch { Write-Log $_.Exception.Message 'ERROR' }
        Refresh-Printers
    }),
    @('In trang thử', 110, { $n = Get-SelPrinter; if ($n) { Start-Process rundll32.exe -ArgumentList ('printui.dll,PrintUIEntry /k /n "{0}"' -f $n); Write-Log "Đã gửi trang in thử tới: $n" 'OK' } })
)

# --- Các nút sửa lỗi (trạng thái đọc trực tiếp từ registry) ---
$script:Fix = @{}
function New-FixButton($parent, $y, [string]$id, [string]$title, [string]$desc, [scriptblock]$run) {
    $b = New-Button $parent ($title + "`r`n" + $desc) 14 $y 294 58 $run
    $b.TextAlign = 'MiddleLeft'
    $b.Padding = New-Object System.Windows.Forms.Padding((S 6), 0, (S 86), 0)
    $bd = New-Badge $b '...' 206 6 82 'none'
    $bd.Cursor = [System.Windows.Forms.Cursors]::Hand
    $bd.Tag = $b
    $bd.Add_Click({ $this.Tag.PerformClick() })
    $script:Fix[$id] = $bd
}
function Refresh-FixStates {
    $st = @{
        '11b'   = ((Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Control\Print' 'RpcAuthnLevelPrivacyEnabled') -eq 0)
        'share' = ((Get-Service -Name FDResPub -ErrorAction SilentlyContinue).Status -eq 'Running')
        '709'   = ((Get-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\RPC' 'RpcUseNamedPipeProtocol') -eq 1)
        'smb'   = ((Get-RegValue 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters' 'AllowInsecureGuestAuth') -eq 1)
        'pnp'   = ((Get-RegValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint' 'RestrictDriverInstallationToAdministrators') -eq 0)
    }
    foreach ($k in $script:Fix.Keys) {
        if ($st[$k]) { Set-Badge $script:Fix[$k] 'ĐÃ ÁP DỤNG' 'ok' }
        elseif ($k -eq 'smb' -or $k -eq 'pnp') { Set-Badge $script:Fix[$k] 'GIẢM BẢO MẬT' 'warn' }
        else { Set-Badge $script:Fix[$k] 'CHƯA' 'none' }
    }
}

$cardSrv = New-Card $pgPr 20 284 322 332
[void](New-Badge $cardSrv 'MÁY CHỦ' 14 14 70 'info')
[void](New-Label $cardSrv 'máy cắm máy in và chia sẻ' 92 12 220 24 -Muted -Font $FontSmall)
New-FixButton $cardSrv 48 '11b' 'Sửa lỗi 0x0000011b' 'RpcAuthnLevelPrivacyEnabled = 0' {
    Set-RegValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Control\Print' 'RpcAuthnLevelPrivacyEnabled' 0 'DWord' 'printer'
    Restart-Spooler
    Write-Log 'Xong. Bên máy khách hãy kết nối lại. Windows cập nhật mới có thể bỏ qua cách này - khi đó dùng "Thêm qua Local Port".' 'OK'
    Refresh-FixStates
}
New-FixButton $cardSrv 114 'share' 'Bật chia sẻ máy in' 'Tường lửa, Network Discovery, Private, dịch vụ' { Enable-SharingHost; Refresh-FixStates }
[void](New-Label $cardSrv ('Lưu ý: từ các bản cập nhật Windows 2023 trở đi, Microsoft có thể bỏ qua cách sửa 0x11b bằng registry. ' +
    'Nếu vẫn lỗi, bên MÁY KHÁCH dùng "Thêm qua Local Port" - cách chắc ăn nhất.') 14 184 294 90 -Muted -Font $FontSmall)

$cardCli = New-Card $pgPr 355 284 322 332
[void](New-Badge $cardCli 'MÁY KHÁCH' 14 14 80 'warn')
[void](New-Label $cardCli 'máy in nhờ qua mạng LAN' 102 12 210 24 -Muted -Font $FontSmall)
New-FixButton $cardCli 48 '709' 'Sửa lỗi 0x00000709 / 0x11b' 'RPC qua Named Pipe (Win11)' {
    $p = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\RPC'
    Set-RegValueSafe $p 'RpcUseNamedPipeProtocol' 1 'DWord' 'printer'
    Set-RegValueSafe $p 'RpcProtocols' 7 'DWord' 'printer'
    Set-RegValueSafe $p 'ForceKerberosForRpc' 0 'DWord' 'printer'
    Set-RegValueSafe 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Windows' 'LegacyDefaultPrinterMode' 1 'DWord' 'printer'
    Restart-Spooler
    Write-Log 'Xong. Thử kết nối lại máy in. Nếu vẫn lỗi, dùng "Thêm qua Local Port".' 'OK'
    Refresh-FixStates
}
New-FixButton $cardCli 114 'smb' 'Vào máy chia sẻ không mật khẩu' 'SMB guest - Win11 24H2' {
    if (-not (Confirm-Action 'Cho phép truy cập máy chia sẻ kiểu khách (guest) và tắt bắt buộc ký SMB. Việc này GIẢM BẢO MẬT, chỉ nên dùng trong mạng nội bộ tin cậy. Tiếp tục?')) { return }
    Set-RegValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters' 'AllowInsecureGuestAuth' 1 'DWord' 'printer'
    Set-RegValueSafe 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\LanmanWorkstation' 'AllowInsecureGuestAuth' 1 'DWord' 'printer'
    Set-RegValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters' 'RequireSecuritySignature' 0 'DWord' 'printer'
    try { Restart-Service -Name LanmanWorkstation -Force -ErrorAction Stop; Write-Log 'Đã khởi động lại dịch vụ Workstation.' 'OK' } catch { Write-Log 'Hãy khởi động lại máy để áp dụng.' 'WARN' }
    Refresh-FixStates
}
New-FixButton $cardCli 180 'pnp' 'Cho cài driver từ máy chia sẻ' 'Point and Print - lỗi 0x00000bcb' {
    if (-not (Confirm-Action 'Cho phép người dùng thường cài driver từ máy in chia sẻ. Việc này GIẢM BẢO MẬT (lỗ hổng PrintNightmare). Chỉ dùng khi bị lỗi đòi quyền admin / 0x00000bcb. Tiếp tục?')) { return }
    Set-RegValueSafe 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint' 'RestrictDriverInstallationToAdministrators' 0 'DWord' 'printer'
    Restart-Spooler
    Refresh-FixStates
}
[void](New-Label $cardCli 'Mọi thay đổi đều sao lưu registry - bấm "Hoàn tác sửa lỗi" ở trên để trả lại như cũ.' 14 250 294 50 -Muted -Font $FontSmall)

$cardAdd = New-Card $pgPr 690 284 322 332 'Thêm máy in vào máy này'
[void](New-Label $cardAdd 'Driver (đã cài sẵn trên máy)' 14 46 294 18 -Muted -Font $FontSmall)
$cbDrv = New-Combo $cardAdd 14 65 294 @()
$tbPShare = New-Field $cardAdd 'Máy chia sẻ  (\\IP-máy-chủ\TênChiaSẻ)' 14 96 294 '\\192.168.1.10\TenChiaSe'
[void](New-Button $cardAdd 'Thêm qua Local Port (khuyên dùng)' 14 148 294 32 {
    $path = $tbPShare.Text.Trim()
    if ($path -notmatch '^\\\\[^\\]+\\.+') { Show-Info 'Nhập đường dẫn dạng \\IP-may-chu\TenChiaSe'; return }
    $drv = [string]$cbDrv.SelectedItem
    if (-not $drv) { Show-Info 'Chưa có driver. Hãy cài driver máy in (đúng hãng/model) trên máy này trước.'; return }
    $name = ($path.Split('\') | Select-Object -Last 1) + ' (LAN)'
    if (-not (Get-PrinterPort -Name $path -ErrorAction SilentlyContinue)) {
        New-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Ports' -Name $path -Value '' -PropertyType String -Force | Out-Null
        Restart-Spooler
        Start-Sleep -Seconds 2
    }
    try { Add-Printer -Name $name -DriverName $drv -PortName $path -ErrorAction Stop; Write-Log ('Đã thêm máy in "{0}" qua Local Port {1}. Hãy in trang thử.' -f $name, $path) 'OK' }
    catch { Write-Log ('Thêm máy in thất bại: ' + $_.Exception.Message) 'ERROR' }
    Refresh-Printers
} 'primary')
[void](New-Button $cardAdd 'Kết nối kiểu thường' 14 186 294 28 {
    $path = $tbPShare.Text.Trim()
    if ($path -notmatch '^\\\\[^\\]+\\.+') { Show-Info 'Nhập đường dẫn dạng \\IP-may-chu\TenChiaSe'; return }
    Start-Bg -Script { param($p) try { Add-Printer -ConnectionName $p -ErrorAction Stop; 'OK|Đã kết nối máy in ' + $p } catch { 'ERROR|Kết nối thất bại: ' + $_.Exception.Message + ' - hãy thử "Thêm qua Local Port".' } } -ArgList @($path) -Title 'kết nối máy in chia sẻ' -OnDone {
        param($r) foreach ($l in $r) { $p = ([string]$l).Split('|', 2); Write-Log $p[1] $p[0] }; Refresh-Printers
    }
})
$tbPIp = New-Field $cardAdd 'Hoặc IP máy in mạng (cổng 9100)' 14 224 180 '192.168.1.'
[void](New-Button $cardAdd 'Thêm qua IP' 200 243 108 26 {
    $ip = $tbPIp.Text.Trim()
    if (-not (Test-IPv4 $ip)) { Show-Info 'IP máy in không hợp lệ.'; return }
    $drv = [string]$cbDrv.SelectedItem
    if (-not $drv) { Show-Info 'Chưa có driver. Hãy cài driver máy in trên máy này trước.'; return }
    $name = 'May in ' + $ip
    $port = 'IP_' + $ip
    try {
        if (-not (Get-PrinterPort -Name $port -ErrorAction SilentlyContinue)) { Add-PrinterPort -Name $port -PrinterHostAddress $ip -ErrorAction Stop }
        Add-Printer -Name $name -DriverName $drv -PortName $port -ErrorAction Stop
        Write-Log ('Đã thêm máy in "{0}" qua IP {1}.' -f $name, $ip) 'OK'
    } catch { Write-Log ('Thêm máy in thất bại: ' + $_.Exception.Message) 'ERROR' }
    Refresh-Printers
})
[void](New-Label $cardAdd 'Driver phải cài sẵn, đúng hãng/model. Tìm IP máy in ở trang Mạng & IP > Quét LAN.' 14 280 294 44 -Muted -Font $FontSmall)


# ============================================================
#  TRANG 7: TƯỜNG LỬA
# ============================================================
$pgFw = New-Page 'fw' 'Tường lửa' 0xEA18 'Tự sao lưu trước lần thay đổi đầu tiên · nên dùng "Cho phép nhanh" thay vì tắt hẳn'

function Backup-Firewall([switch]$Force) {
    if ($script:FwBackedUp -and -not $Force) { return }
    $f = Join-Path $BackupDir ('firewall_{0}.wfw' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
    $out = & netsh.exe advfirewall export "$f" 2>&1
    if (Test-Path $f) { $script:FwBackedUp = $true; Write-Log ('Đã sao lưu cấu hình tường lửa: ' + $f) }
    else { Write-Log 'Không sao lưu được tường lửa:' 'WARN'; Write-CmdOutput $out }
}

$FwGroupIds = @{ share = '@FirewallAPI.dll,-28502'; disc = '@FirewallAPI.dll,-32752'; rdp = '@FirewallAPI.dll,-28752' }

$FwScan = {
    $o = @{}
    $o.Profiles = @(Get-NetFirewallProfile -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ Name = [string]$_.Name; On = ([string]$_.Enabled -eq 'True') } })
    $o.Cats = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ Alias = [string]$_.InterfaceAlias; Name = [string]$_.Name; Cat = [string]$_.NetworkCategory } })
    $g = @{}
    foreach ($grp in @('@FirewallAPI.dll,-28502', '@FirewallAPI.dll,-32752', '@FirewallAPI.dll,-28752')) {
        $rs = @(Get-NetFirewallRule -Group $grp -Direction Inbound -ErrorAction SilentlyContinue)
        $g[$grp] = (@($rs | Where-Object { [string]$_.Enabled -eq 'True' }).Count -gt 0)
    }
    $o.Groups = $g
    $o.Ping = [bool](Get-NetFirewallRule -Name 'PCToolkit-AllowPing' -ErrorAction SilentlyContinue)
    $o.Rules = @(Get-NetFirewallRule -Group 'PCToolkit' -ErrorAction SilentlyContinue | ForEach-Object {
        $pf = $_ | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue
        $af = $_ | Get-NetFirewallApplicationFilter -ErrorAction SilentlyContinue
        $target = ''
        if ($af -and $af.Program -and $af.Program -ne 'Any') { $target = $af.Program } elseif ($pf) { $target = (@($pf.LocalPort) -join ',') }
        $proto = ''; if ($pf) { $proto = [string]$pf.Protocol }
        [pscustomobject]@{ Id = [string]$_.Name; Name = [string]$_.DisplayName; Dir = [string]$_.Direction; Act = [string]$_.Action; Proto = $proto; Target = $target }
    })
    return [pscustomobject]$o
}

function Refresh-Firewall {
    Start-Bg -Script $FwScan -Title 'đọc cấu hình tường lửa' -Quiet -OnDone {
        param($r)
        $o = @($r)[0]; if (-not $o) { return }
        foreach ($p in $o.Profiles) {
            $t = $script:FwProf[$p.Name]; if (-not $t) { continue }
            Set-Toggle $t.Toggle $p.On
            if ($p.On) { $t.Status.Text = 'ĐANG BẬT'; $t.Status.ForeColor = $UI.Green } else { $t.Status.Text = 'ĐANG TẮT'; $t.Status.ForeColor = $UI.Red }
        }
        $cats = @{ 'Public' = 'Công cộng (Public) - máy khác KHÔNG thấy máy này'; 'Private' = 'Riêng tư (Private) - cho phép chia sẻ'; 'DomainAuthenticated' = 'Domain công ty' }
        $lines = @()
        foreach ($c in $o.Cats) { $t = $c.Cat; if ($cats.ContainsKey($t)) { $t = $cats[$t] }; $lines += ('{0}: {1}' -f $c.Alias, $t) }
        if ($lines.Count -eq 0) { $lines = @('Không có kết nối mạng.') }
        $lblNetCat.Text = $lines -join "`r`n"
        foreach ($k in @('share', 'disc', 'rdp')) { Set-Toggle $script:FwQuick[$k] ([bool]$o.Groups[$FwGroupIds[$k]]) }
        Set-Toggle $script:FwQuick['ping'] ([bool]$o.Ping)
        $lvFw.BeginUpdate(); $lvFw.Items.Clear()
        foreach ($x in $o.Rules) {
            $dir = 'Vào'; if ($x.Dir -eq 'Outbound') { $dir = 'Ra' }
            $act = 'Cho phép'; if ($x.Act -eq 'Block') { $act = 'CHẶN' }
            $it = Add-LVRow $lvFw @($x.Name, $dir, $act, $x.Proto, $x.Target) $x.Id
            if ($act -eq 'CHẶN') { $it.ForeColor = $UI.Red }
        }
        $lvFw.EndUpdate()
    }
}

# --- 3 loại mạng ---
$script:FwProf = @{}
$fx = 20
foreach ($pn in @(@('Domain', 'Mạng Domain (công ty)'), @('Private', 'Mạng Riêng tư (Private)'), @('Public', 'Mạng Công cộng (Public)'))) {
    $cd = New-Card $pgFw $fx 76 322 70
    [void](New-Label $cd $pn[1] 14 12 220 22 -Bold)
    $st = New-Label $cd '...' 14 36 200 20 -Font (New-Object System.Drawing.Font('Segoe UI', 8.5, [System.Drawing.FontStyle]::Bold))
    $tg = New-Toggle $cd 244 22 {
        $name = [string]$this.Tag
        if ($this.Text -eq 'BẬT') {
            if (-not (Confirm-Action ('Tắt tường lửa cho mạng {0}? Máy sẽ kém an toàn hơn. Nên dùng "Cho phép nhanh" bên dưới thay vì tắt hẳn.' -f $name))) { return }
            Backup-Firewall; Set-NetFirewallProfile -Profile $name -Enabled False; Write-Log ('Đã TẮT tường lửa ' + $name) 'WARN'
        } else {
            Backup-Firewall; Set-NetFirewallProfile -Profile $name -Enabled True; Write-Log ('Đã BẬT tường lửa ' + $name) 'OK'
        }
        Refresh-Firewall
    }
    $tg.Tag = $pn[0]
    $script:FwProf[$pn[0]] = [pscustomobject]@{ Toggle = $tg; Status = $st }
    $fx += 335
}

# --- Cho phép nhanh ---
$cardQ = New-Card $pgFw 20 158 440 458 'Cho phép nhanh'
$script:FwQuick = @{}
$qy = 48
foreach ($q in @(
        @('share', 'Chia sẻ file và máy in', 'Cho máy khác in nhờ / vào thư mục chia sẻ'),
        @('disc', 'Network Discovery', 'Thấy máy này trong mục Network'),
        @('rdp', 'Remote Desktop', 'Điều khiển từ xa (bản Home không làm máy chủ được)'),
        @('ping', 'Cho phép Ping', 'Máy khác ping được máy này'))) {
    [void](New-Label $cardQ $q[1] 14 $qy 330 22 -Bold)
    [void](New-Label $cardQ $q[2] 14 ($qy + 22) 330 20 -Muted -Font $FontSmall)
    $tg = New-Toggle $cardQ 362 ($qy + 8) {
        $k = [string]$this.Tag
        $turnOn = ($this.Text -ne 'BẬT')
        Backup-Firewall
        if ($k -eq 'ping') {
            if ($turnOn) {
                if (-not (Get-NetFirewallRule -Name 'PCToolkit-AllowPing' -ErrorAction SilentlyContinue)) {
                    New-NetFirewallRule -Name 'PCToolkit-AllowPing' -DisplayName 'PCToolkit - Cho phép Ping' -Group 'PCToolkit' -Direction Inbound -Protocol ICMPv4 -IcmpType 8 -Action Allow -Profile Any | Out-Null
                }
                Write-Log 'Đã cho phép Ping vào máy này.' 'OK'
            } else { Remove-NetFirewallRule -Name 'PCToolkit-AllowPing' -ErrorAction SilentlyContinue; Write-Log 'Đã bỏ cho phép Ping.' 'OK' }
        } else {
            $grp = $FwGroupIds[$k]
            try {
                if ($turnOn) { Enable-NetFirewallRule -Group $grp -ErrorAction Stop } else { Disable-NetFirewallRule -Group $grp -ErrorAction Stop }
                if ($k -eq 'rdp') {
                    if ($turnOn) { Set-RegValueSafe 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' 'fDenyTSConnections' 0 'DWord' 'rdp' }
                    else { [void](Restore-RegBackup 'rdp') }
                }
                $t = 'Đã CHẶN'; if ($turnOn) { $t = 'Đã CHO PHÉP' }
                Write-Log ('{0}: {1}' -f $t, $this.AccessibleDescription) 'OK'
            } catch { Write-Log $_.Exception.Message 'ERROR' }
        }
        Refresh-Firewall
    }
    $tg.Tag = $q[0]; $tg.AccessibleDescription = $q[1]
    $script:FwQuick[$q[0]] = $tg
    $sep = New-Object System.Windows.Forms.Panel; $sep.BackColor = Hex '#EEF2F6'
    [void](Add-Ctl $cardQ $sep 1 ($qy + 54) 438 1)
    $qy += 62
}
[void](New-Label $cardQ 'Loại mạng đang kết nối' 14 304 300 20 -Bold)
$lblNetCat = New-Label $cardQ '...' 14 326 412 44 -Muted
$lblNetCat.TextAlign = 'TopLeft'
[void](New-Button $cardQ 'Đặt mạng hiện tại là Private (Riêng tư)' 14 376 280 32 {
    foreach ($c in @(Get-NetConnectionProfile -ErrorAction SilentlyContinue)) {
        if ([string]$c.NetworkCategory -eq 'Public') {
            try { Set-NetConnectionProfile -InterfaceIndex $c.InterfaceIndex -NetworkCategory Private -ErrorAction Stop; Write-Log ('Đã chuyển "{0}" sang Private.' -f $c.Name) 'OK' } catch { Write-Log $_.Exception.Message 'ERROR' }
        }
    }
    Refresh-Firewall
})
[void](New-Label $cardQ 'Mạng Public sẽ chặn chia sẻ file / máy in dù đã cho phép.' 14 414 412 30 -Muted -Font $FontSmall)

# --- Luật riêng ---
$cardRule = New-Card $pgFw 472 158 540 458 'Luật do tool tạo (nhóm PCToolkit)'
$tbRuleName = New-Field $cardRule 'Tên luật' 14 44 140 'Phan mem'
$tbRulePort = New-Field $cardRule 'Cổng (80 / 80,443 / 5000-5100)' 160 44 170 '8080'
[void](New-Label $cardRule 'Giao thức' 336 44 70 18 -Muted -Font $FontSmall)
$cbProto = New-Combo $cardRule 336 63 70 @('TCP', 'UDP')
[void](New-Button $cardRule 'Mở cổng' 412 61 114 30 {
    $port = $tbRulePort.Text.Trim() -replace '\s', ''
    if ($port -notmatch '^\d+(-\d+)?(,\d+(-\d+)?)*$') { Show-Info 'Cổng dạng: 80 hoặc 80,443 hoặc 5000-5100'; return }
    $nm = $tbRuleName.Text.Trim(); if (-not $nm) { $nm = 'Cong ' + $port }
    Backup-Firewall
    try {
        New-NetFirewallRule -DisplayName ('PCToolkit - {0} ({1} {2})' -f $nm, $cbProto.SelectedItem, $port) -Group 'PCToolkit' -Direction Inbound -Action Allow -Protocol ([string]$cbProto.SelectedItem) -LocalPort ($port.Split(',')) -Profile Any -ErrorAction Stop | Out-Null
        Write-Log ('Đã mở cổng {0} {1}.' -f $cbProto.SelectedItem, $port) 'OK'
    } catch { Write-Log $_.Exception.Message 'ERROR' }
    Refresh-Firewall
} 'primary')
$lvFw = New-ListView $cardRule 1 100 538 306 @('Tên luật:200', 'Hướng:50', 'Hành động:70', 'Giao thức:65', 'Cổng / phần mềm:130')
[void](New-Button $cardRule 'Chặn 1 phần mềm ra Internet...' 14 414 200 32 {
    $od = New-Object System.Windows.Forms.OpenFileDialog
    $od.Filter = 'Chương trình (*.exe)|*.exe'
    if ($od.ShowDialog() -ne 'OK') { return }
    Backup-Firewall
    $nm = [System.IO.Path]::GetFileName($od.FileName)
    try {
        New-NetFirewallRule -DisplayName ('PCToolkit - Chặn {0}' -f $nm) -Group 'PCToolkit' -Direction Outbound -Action Block -Program $od.FileName -Profile Any -ErrorAction Stop | Out-Null
        Write-Log ('Đã chặn {0} kết nối ra Internet.' -f $nm) 'OK'
    } catch { Write-Log $_.Exception.Message 'ERROR' }
    Refresh-Firewall
})
[void](New-Button $cardRule 'Xóa luật đang chọn' 220 414 140 32 {
    if ($lvFw.SelectedItems.Count -eq 0) { Show-Info 'Hãy chọn luật cần xóa.'; return }
    foreach ($it in @($lvFw.SelectedItems)) { Remove-NetFirewallRule -Name ([string]$it.Tag) -ErrorAction SilentlyContinue; Write-Log ('Đã xóa luật: ' + $it.Text) 'OK' }
    Refresh-Firewall
})
[void](New-Button $cardRule 'Tường lửa nâng cao' 366 414 160 32 { Start-Process wf.msc })

New-HeaderButtons $pgFw @(
    @('Đặt lại mặc định', 130, {
        if (-not (Confirm-Action 'Đặt lại tường lửa về mặc định của Windows? Mọi luật tự thêm (của mọi phần mềm) sẽ mất. Tool sẽ sao lưu trước.')) { return }
        Backup-Firewall -Force
        Write-CmdOutput (& netsh.exe advfirewall reset 2>&1)
        Write-Log 'Đã đặt lại tường lửa mặc định.' 'OK'; Refresh-Firewall
    }),
    @('Khôi phục', 100, {
        $od = New-Object System.Windows.Forms.OpenFileDialog
        $od.InitialDirectory = $BackupDir; $od.Filter = 'Sao lưu tường lửa (*.wfw)|*.wfw'
        if ($od.ShowDialog() -ne 'OK') { return }
        if (-not (Confirm-Action ('Khôi phục toàn bộ tường lửa từ: ' + $od.FileName + ' ?'))) { return }
        Write-CmdOutput (& netsh.exe advfirewall import "$($od.FileName)" 2>&1)
        Write-Log 'Đã khôi phục tường lửa.' 'OK'; Refresh-Firewall
    }),
    @('Sao lưu', 90, { Backup-Firewall -Force; Start-Process explorer.exe $BackupDir })
)

# ============================================================
#  TRANG 8: AN TOÀN & SHA-256
# ============================================================
$pgAbout = New-Page 'about' 'An toàn & SHA-256' 0xE72E 'Thông tin tác giả, cam kết an toàn và kiểm chứng file bằng mã SHA-256'
$navSep = New-Object System.Windows.Forms.Panel; $navSep.BackColor = $UI.SideHover
[void](Add-Ctl $sidebar $navSep 14 ($script:navY - 42) 200 1)
$script:Nav['about'].Panel.Top = (S ($script:navY - 36))

$cardMe = New-Card $pgAbout 20 76 400 540
$bigLogo = New-Object System.Windows.Forms.Label
$bigLogo.BackColor = $UI.Accent; $bigLogo.ForeColor = [System.Drawing.Color]::White
$bigLogo.Font = New-Object System.Drawing.Font('Segoe MDL2 Assets', 22); $bigLogo.Text = [string][char]0xE7F8; $bigLogo.TextAlign = 'MiddleCenter'
[void](Add-Ctl $cardMe $bigLogo 22 22 56 56)
[void](New-Label $cardMe $AppName 92 22 290 28 -Font (New-Object System.Drawing.Font('Segoe UI', 14, [System.Drawing.FontStyle]::Bold)))
[void](New-Label $cardMe ('Phiên bản {0} · cập nhật {1} · Windows 10 / 11' -f $AppVersion, $AppDate) 92 52 290 20 -Muted -Font $FontSmall)
$authBox = New-Object System.Windows.Forms.Panel; $authBox.BackColor = $UI.Soft
[void](Add-Ctl $cardMe $authBox 22 96 356 66)
[void](New-Label $authBox 'Tác giả' 14 8 200 18 -Muted -Font $FontSmall)
[void](New-Label $authBox $AppAuthor 14 26 300 30 -Font (New-Object System.Drawing.Font('Segoe UI', 14, [System.Drawing.FontStyle]::Bold)))
[void](New-Label $cardMe 'Cam kết an toàn' 22 178 300 22 -Bold)
$py = 206
foreach ($pr in @(
        'Toàn bộ tool là 1 file chữ (.ps1): mở bằng Notepad đọc được hết, không có file .exe, không mã ẩn.',
        'Chỉ kết nối Internet khi bạn bấm "Kiểm tra cập nhật" (GitHub) hoặc "Tìm driver" (Windows Update).',
        'Bản cập nhật được kiểm tra mã SHA-256 trước khi thay; bản cũ được sao lưu để quay lại.',
        'Không gửi dữ liệu đi đâu, không cài dịch vụ, không chạy ngầm, không tự khởi động cùng Windows.',
        'Mọi thay đổi registry, IP, tường lửa đều được sao lưu để hoàn tác.',
        'Mọi thao tác được ghi nhật ký; không lưu thông tin khách hàng, không ghi mật khẩu.')) {
    $ck = New-Label $cardMe ([string][char]0xE73E) 22 $py 22 22 -Font $FontIcon
    $ck.ForeColor = $UI.Green
    $pt = New-Label $cardMe $pr 48 $py 330 46
    $pt.TextAlign = 'TopLeft'
    $py += 50
}

$cardSha = New-Card $pgAbout 432 76 580 236 'SHA-256 của file tool đang chạy'
$selfHash = ''
try { $selfHash = (Get-FileHash -Path $PSCommandPath -Algorithm SHA256).Hash } catch { $selfHash = 'Không đọc được' }
$tbSelf = New-TextBox $cardSha 14 50 552 28 $selfHash -ReadOnly
$tbSelf.Font = New-Object System.Drawing.Font('Consolas', 10)
$tbSelf.BackColor = $UI.Side; $tbSelf.ForeColor = Hex '#E2E8F0'
[void](New-Button $cardSha 'Sao chép' 486 6 80 28 { [System.Windows.Forms.Clipboard]::SetText($tbSelf.Text); Write-Log 'Đã sao chép mã SHA-256.' 'OK' })
[void](New-Label $cardSha 'Dán mã công bố (trong file SHA256.txt) để so sánh' 14 88 552 18 -Muted -Font $FontSmall)
$tbPub = New-TextBox $cardSha 14 108 440 28
$tbPub.Font = $FontMono
$lblCmp = New-Label $cardSha '' 14 146 552 28 -Bold
[void](New-Button $cardSha 'So sánh' 460 106 106 30 {
    $a = ($tbPub.Text -replace '[^0-9A-Fa-f]', '').ToUpper()
    if ($a.Length -ne 64) { $lblCmp.Text = '  Mã không đúng định dạng (cần 64 ký tự).'; $lblCmp.BackColor = $Badge['warn'][0]; $lblCmp.ForeColor = $Badge['warn'][1]; return }
    if ($a -eq $tbSelf.Text.ToUpper()) {
        $lblCmp.Text = '  TRÙNG KHỚP - file nguyên bản, an toàn để dùng.'; $lblCmp.BackColor = $Badge['ok'][0]; $lblCmp.ForeColor = $Badge['ok'][1]
        Write-Log 'SHA-256 trùng khớp - file nguyên bản.' 'OK'
    } else {
        $lblCmp.Text = '  KHÔNG KHỚP - file đã bị thay đổi, không nên dùng!'; $lblCmp.BackColor = $Badge['bad'][0]; $lblCmp.ForeColor = $Badge['bad'][1]
        Write-Log 'SHA-256 KHÔNG KHỚP - file đã bị thay đổi, không nên dùng.' 'ERROR'
    }
} 'primary')
[void](New-Label $cardSha 'Tự kiểm độc lập (không cần tin tool), mở PowerShell trong thư mục tool và gõ:' 14 182 552 18 -Muted -Font $FontSmall)
[void](New-Label $cardSha 'Get-FileHash .\PCToolkit.ps1 -Algorithm SHA256' 14 202 552 20 -Font $FontMono)

# --- Cập nhật phần mềm từ GitHub ---
$cardUpd = New-Card $pgAbout 432 322 580 150 'Cập nhật phần mềm'
[void](New-Label $cardUpd ('Đang dùng: v{0} (cập nhật {1})' -f $AppVersion, $AppDate) 14 48 300 22 -Bold)
$lnkRepo = New-Object System.Windows.Forms.LinkLabel
$lnkRepo.Text = $RepoWeb
$lnkRepo.Add_LinkClicked({ Start-Process $RepoWeb })
[void](Add-Ctl $cardUpd $lnkRepo 14 72 400 20)
$script:UpdStatus = New-Label $cardUpd 'Bấm "Kiểm tra cập nhật" để xem có phiên bản mới không.' 14 94 552 20 -Muted -Font $FontSmall
[void](New-Button $cardUpd 'Kiểm tra cập nhật' 14 112 150 30 { Invoke-UpdateCheck } 'primary')
[void](New-Button $cardUpd 'Mở trang GitHub' 170 112 130 30 { Start-Process $RepoWeb })
[void](New-Button $cardUpd 'Quay lại bản trước' 306 112 150 30 {
    $old = @(Get-ChildItem -Path $BackupDir -Filter 'PCToolkit_v*.ps1' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if ($old.Count -eq 0) { Show-Info 'Chưa có bản cũ nào được sao lưu (chỉ có sau lần cập nhật đầu tiên).'; return }
    if (-not (Confirm-Action ('Quay lại bản đã sao lưu: {0}?{1}Tool sẽ khởi động lại.' -f $old[0].Name, "`r`n"))) { return }
    try {
        Copy-Item -Path $PSCommandPath -Destination (Join-Path $BackupDir ('PCToolkit_v{0}_{1}.ps1' -f $AppVersion, (Get-Date -Format 'yyyyMMdd_HHmmss'))) -Force
        Copy-Item -Path $old[0].FullName -Destination $PSCommandPath -Force
        Write-Log ('Đã quay lại bản: ' + $old[0].Name) 'OK'
        Restart-Toolkit
    } catch { Write-Log ('Không quay lại được: ' + $_.Exception.Message) 'ERROR' }
})

# --- Công cụ khác ---
$cardAny = New-Card $pgAbout 432 482 580 134 'Công cụ khác'
$tbAny = New-TextBox $cardAny 130 52 436 26 'SHA-256 của file bất kỳ (driver, bộ cài tải về...)' -ReadOnly
$tbAny.Font = $FontMono
[void](New-Button $cardAny 'Kiểm SHA-256...' 14 50 110 30 {
    $od = New-Object System.Windows.Forms.OpenFileDialog
    if ($od.ShowDialog() -ne 'OK') { return }
    $script:HashFile = $od.FileName
    $tbAny.Text = 'Đang tính...'
    Start-Bg -Script { param($f) (Get-FileHash -Path $f -Algorithm SHA256).Hash } -ArgList @($od.FileName) -Title 'tính SHA-256' -OnDone {
        param($r) $tbAny.Text = [string]@($r)[0]; Write-Log ('SHA-256 của {0}: {1}' -f $script:HashFile, $tbAny.Text) 'OK'
    }
})
[void](New-Button $cardAny 'Thư mục sao lưu' 14 90 132 32 { Start-Process explorer.exe $BackupDir })
[void](New-Button $cardAny 'Nhật ký hôm nay' 152 90 132 32 { if (Test-Path $LogFile) { Start-Process notepad.exe $LogFile } })
[void](New-Button $cardAny 'Giấy phép' 290 90 132 32 { [void](Show-Terms) })
[void](New-Button $cardAny 'Xem mã nguồn' 428 90 138 32 { Start-Process notepad.exe $PSCommandPath })

# --- Hàm cập nhật ---
function Restart-Toolkit {
    $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    Start-Process -FilePath $psExe -ArgumentList ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -STA -File "{0}"' -f $PSCommandPath)
    $script:Restarting = $true
    $form.Close()
}

# Đọc qua GitHub API trước (không bị lưu đệm 5 phút), lỗi thì dùng link raw
$UpdFetchInfo = {
    param($apiUrl, $rawUrl)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $err = ''
    foreach ($u in @($apiUrl, $rawUrl)) {
        try {
            $wc = New-Object System.Net.WebClient
            $wc.Encoding = [System.Text.Encoding]::UTF8
            $wc.Headers.Add('User-Agent', 'PCToolkit')
            $wc.Headers.Add('Cache-Control', 'no-cache')
            if ($u -like '*api.github.com*') { $wc.Headers.Add('Accept', 'application/vnd.github.raw') }
            $txt = $wc.DownloadString($u + '?ref=main&t=' + [DateTime]::UtcNow.Ticks)
            $o = $txt.TrimStart([char]0xFEFF) | ConvertFrom-Json
            if ($o.version) { return $o }
        } catch { $err = $_.Exception.Message }
    }
    return [pscustomobject]@{ Error = $err }
}

$UpdDownload = {
    param($apiUrl, $rawUrl, $dest, $expect)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $err = ''; $h = ''; $size = 0
    foreach ($u in @($apiUrl, $rawUrl)) {
        try {
            $wc = New-Object System.Net.WebClient
            $wc.Headers.Add('User-Agent', 'PCToolkit')
            if ($u -like '*api.github.com*') { $wc.Headers.Add('Accept', 'application/vnd.github.raw') }
            $bytes = $wc.DownloadData($u + '?ref=main&t=' + [DateTime]::UtcNow.Ticks)
            [System.IO.File]::WriteAllBytes($dest, $bytes)
            $h = (Get-FileHash -Path $dest -Algorithm SHA256).Hash; $size = $bytes.Length
            if ($h -eq ([string]$expect).ToUpper()) { return [pscustomobject]@{ Ok = $true; Hash = $h; Size = $size; Error = '' } }
        } catch { $err = $_.Exception.Message }
    }
    return [pscustomobject]@{ Ok = $false; Hash = $h; Size = $size; Error = $err }
}

function Invoke-UpdateCheck {
    $script:UpdStatus.Text = 'Đang kiểm tra phiên bản mới trên GitHub...'
    Start-Bg -Script $UpdFetchInfo -ArgList @(($RepoApi + 'version.json'), ($RepoRaw + 'version.json')) -Title 'kiểm tra phiên bản mới' -OnDone {
        param($r)
        $info = @($r)[0]
        if (-not $info -or $info.Error) {
            $msg = 'Không kiểm tra được (máy chưa có Internet hoặc GitHub chưa có bản phát hành).'
            $script:UpdStatus.Text = $msg; Write-Log ($msg + ' ' + [string]$info.Error) 'WARN'; return
        }
        $newV = $null; $curV = $null
        try { $newV = [version]([string]$info.version); $curV = [version]$AppVersion } catch {}
        if (-not $newV -or $newV -le $curV) {
            $script:UpdStatus.Text = ('Bạn đang dùng bản mới nhất (v{0}).' -f $AppVersion)
            Write-Log $script:UpdStatus.Text 'OK'; return
        }
        $notes = (@($info.notes) | ForEach-Object { '  - ' + $_ }) -join "`r`n"
        $script:UpdStatus.Text = ('Có phiên bản mới v{0} ({1}).' -f $info.version, $info.date)
        Write-Log $script:UpdStatus.Text 'OK'
        if (-not (Confirm-Action ("Có phiên bản mới v{0} (cập nhật {1}).`r`n`r`nThay đổi:`r`n{2}`r`n`r`nTải và cập nhật ngay? Bản hiện tại sẽ được sao lưu, tool tự khởi động lại." -f $info.version, $info.date, $notes))) { return }
        $script:UpdInfo = $info
        $script:UpdFile = Join-Path $DataDir 'PCToolkit_update.ps1'
        $file = 'PCToolkit.ps1'; if ($info.file) { $file = [string]$info.file }
        Start-Bg -Script $UpdDownload -ArgList @(($RepoApi + $file), ($RepoRaw + $file), $script:UpdFile, [string]$info.sha256) -Title ('tải phiên bản v{0}' -f $info.version) -OnDone {
            param($r)
            $d = @($r)[0]
            if (-not $d.Ok) {
                if ($d.Error -and -not $d.Hash) { Write-Log ('Tải bản cập nhật lỗi: ' + $d.Error) 'ERROR' }
                else { Write-Log ('Mã SHA-256 KHÔNG KHỚP ({0}) - đã hủy cập nhật để an toàn. Thử lại sau vài phút.' -f $d.Hash) 'ERROR' }
                Remove-Item $script:UpdFile -Force -ErrorAction SilentlyContinue
                $script:UpdStatus.Text = 'Cập nhật không thành công - xem nhật ký bên dưới.'
                return
            }
            Write-Log ('Đã tải v{0} ({1:N0} KB), mã SHA-256 trùng khớp.' -f $script:UpdInfo.version, ($d.Size / 1KB)) 'OK'
            try {
                $bk = Join-Path $BackupDir ('PCToolkit_v{0}_{1}.ps1' -f $AppVersion, (Get-Date -Format 'yyyyMMdd_HHmmss'))
                Copy-Item -Path $PSCommandPath -Destination $bk -Force
                Copy-Item -Path $script:UpdFile -Destination $PSCommandPath -Force
                Remove-Item $script:UpdFile -Force -ErrorAction SilentlyContinue
                Write-Log ('Đã sao lưu bản cũ: ' + $bk) 'OK'
                Show-Info ('Đã cập nhật lên v{0}. Tool sẽ khởi động lại.' -f $script:UpdInfo.version)
                Restart-Toolkit
            } catch {
                Write-Log ('Không ghi được file tool (thư mục chỉ đọc?): ' + $_.Exception.Message + '. Bản mới nằm tại: ' + $script:UpdFile) 'ERROR'
                Start-Process explorer.exe $DataDir
            }
        }
    }
}

# ============================================================
#  CHẠY
# ============================================================
Select-Page 'check'
if ($script:Settings.TermsAccepted -ne $TermsVersion) {
    if (-not (Show-Terms -FirstRun)) { $form.Dispose(); exit }
    $script:Settings.TermsAccepted = $TermsVersion
    Save-Settings
}
$form.Add_Shown({
    # Bản 2.7 bỏ phiếu A4: xóa các phiếu cũ còn chứa thông tin khách hàng
    $oldP = @(Get-ChildItem -Path $ReportDir -Filter 'Phieu_*.html' -ErrorAction SilentlyContinue)
    if ($oldP.Count -gt 0) { $oldP | Remove-Item -Force -ErrorAction SilentlyContinue; Write-Log ('Đã xóa {0} phiếu cũ có thông tin khách hàng (bản 2.7 không còn lưu phiếu).' -f $oldP.Count) 'OK' }
    Write-Log ('{0} v{1} (cập nhật {2}) - tác giả {3} - đã sẵn sàng. Máy: {4}' -f $AppName, $AppVersion, $AppDate, $AppAuthor, $env:COMPUTERNAME) 'OK'
    $script:JobTimer.Start()
    try { Refresh-Adapters } catch { Write-Log $_.Exception.Message 'WARN' }
    try { Refresh-NetBackups } catch {}
    try { Update-AdsButton } catch {}
    try { Refresh-FixStates } catch {}
    Start-InfoScan
    Refresh-Printers
    Refresh-Firewall
})
$form.Add_FormClosing({
    if ($script:Jobs.Count -gt 0 -and -not $script:Restarting) {
        if (-not (Confirm-Action 'Đang có tác vụ chạy (ví dụ cài driver). Thoát ngay có thể làm hỏng tác vụ. Vẫn thoát?')) { $_.Cancel = $true; return }
    }
    $script:JobTimer.Stop()
    try { [void](Invoke-Mci 'close pctkmic' -Quiet) } catch {}
})
[void]$form.ShowDialog()
$form.Dispose()
