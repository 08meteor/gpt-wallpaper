$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot 'gpt-wallpaper.exe'
if (-not (Test-Path -LiteralPath $exe)) {
    Write-Host "未找到 gpt-wallpaper.exe，请把本脚本与 exe 放在同一目录。" -ForegroundColor Red
    exit 1
}

$destDir = Join-Path $env:LOCALAPPDATA 'Programs\gpt-wallpaper'
New-Item -ItemType Directory -Force -Path $destDir | Out-Null
Copy-Item -LiteralPath $exe -Destination $destDir -Force
$target = Join-Path $destDir 'gpt-wallpaper.exe'

$icon = $target
$shell = New-Object -ComObject WScript.Shell

$desktop = [Environment]::GetFolderPath('Desktop')
$desktopLink = Join-Path $desktop 'gpt壁纸.lnk'
$shortcut = $shell.CreateShortcut($desktopLink)
$shortcut.TargetPath = $target
$shortcut.WorkingDirectory = $destDir
$shortcut.IconLocation = "$icon,0"
$shortcut.Description = 'gpt壁纸 - ChatGPT 壁纸管理器'
$shortcut.Save()

$startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\gpt壁纸.lnk'
$shortcut2 = $shell.CreateShortcut($startMenu)
$shortcut2.TargetPath = $target
$shortcut2.WorkingDirectory = $destDir
$shortcut2.IconLocation = "$icon,0"
$shortcut2.Save()

Write-Host ""
Write-Host "已安装到：$destDir" -ForegroundColor Green
Write-Host "已在桌面创建：gpt壁纸" -ForegroundColor Green
Write-Host "已在开始菜单创建：gpt壁纸" -ForegroundColor Green
Write-Host ""
Start-Process -FilePath $target
