<#
    Tạo version.json + SHA256.txt cho bản phát hành mới - PC Toolkit (tác giả Huỳnh Vũ)
    Cách dùng: sửa $AppVersion và $AppDate trong PCToolkit.ps1, rồi chạy:
        powershell -ExecutionPolicy Bypass -File .\tools\Tao-Version-Json.ps1
    Sau đó tải lên GitHub 3 file: PCToolkit.ps1, version.json, SHA256.txt
#>
param([string[]]$Notes)
$root = Split-Path -Parent $PSScriptRoot
$ps1 = Join-Path $root 'PCToolkit.ps1'
$txt = [System.IO.File]::ReadAllText($ps1, [System.Text.Encoding]::UTF8)
$ver = [regex]::Match($txt, "\`$AppVersion\s*=\s*'([^']+)'").Groups[1].Value
$date = [regex]::Match($txt, "\`$AppDate\s*=\s*'([^']+)'").Groups[1].Value
if (-not $ver) { Write-Host 'Không tìm thấy $AppVersion trong PCToolkit.ps1' -ForegroundColor Red; exit 1 }
Write-Host ('Phiên bản trong PCToolkit.ps1: v{0} (cập nhật {1})' -f $ver, $date) -ForegroundColor Cyan
if (-not $Notes) {
    $line = Read-Host 'Ghi chú thay đổi (nhiều ý cách nhau bằng dấu ;)'
    $Notes = @($line.Split(';') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}
$hash = (Get-FileHash -Path $ps1 -Algorithm SHA256).Hash
$obj = [ordered]@{ version = $ver; date = $date; file = 'PCToolkit.ps1'; sha256 = $hash; notes = @($Notes) }
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $root 'version.json'), ($obj | ConvertTo-Json -Depth 3), $utf8)
$lines = @("SHA-256 - PC Toolkit Ky Thuat v$ver (cap nhat $date) - Tac gia: Huynh Vu", '')
foreach ($f in @('PCToolkit.ps1', 'Chay-PCToolkit.bat', 'Chay-Che-Do-Kiem-Loi.bat')) {
    $p = Join-Path $root $f
    if (Test-Path $p) { $lines += ('{0}  {1}' -f (Get-FileHash -Path $p -Algorithm SHA256).Hash, $f) }
}
[System.IO.File]::WriteAllText((Join-Path $root 'SHA256.txt'), (($lines -join "`r`n") + "`r`n"), $utf8)
Write-Host ('Xong. SHA-256 PCToolkit.ps1 = {0}' -f $hash) -ForegroundColor Green
Write-Host 'Tải lên GitHub: PCToolkit.ps1, version.json, SHA256.txt' -ForegroundColor Green
