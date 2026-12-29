$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$repo = 'Godwin9527/PicaComic'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$target = Join-Path $root 'PicaComic-Windows'

Write-Host '正在查询最新 Release ...'
$tag = $null
$assetName = $null
$assetUrl = $null
$assetSize = 0
try {
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers @{ 'User-Agent' = 'PicaComic-Updater' }
    $asset = $release.assets | Where-Object { $_.name -like '*windows.zip' } | Select-Object -First 1
    if (-not $asset) { throw '未找到 Windows 发布包' }
    $tag = $release.tag_name
    $assetName = $asset.name
    $assetUrl = $asset.browser_download_url
    $assetSize = $asset.size
} catch {
    # API 匿名限流时，退回网页重定向解析最新 tag
    $resp = Invoke-WebRequest -Uri "https://github.com/$repo/releases/latest" -UseBasicParsing
    $final = $resp.BaseResponse.ResponseUri.AbsoluteUri
    $tag = $final -replace '.*/tag/', ''
    $ver = $tag -replace '^v', ''
    $assetName = "PicaComic-$ver-windows.zip"
    $assetUrl = "https://github.com/$repo/releases/download/$tag/$assetName"
}
if (-not $assetUrl) { throw '未找到 Windows 发布包' }

$tmp = Join-Path $env:TEMP ('picacomic-update-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp -Force | Out-Null
$zip = Join-Path $tmp $assetName

if ($assetSize -gt 0) {
    Write-Host ('下载 ' + $assetName + ' (' + [math]::Round($assetSize / 1MB, 1) + ' MB) ...')
} else {
    Write-Host ('下载 ' + $assetName + ' ...')
}
Invoke-WebRequest -Uri $assetUrl -OutFile $zip -UseBasicParsing

$extract = Join-Path $tmp 'extract'
Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $extract)

if (-not (Test-Path (Join-Path $extract 'pica_comic.exe'))) {
    $exe = Get-ChildItem -Path $extract -Filter 'pica_comic.exe' -Recurse | Select-Object -First 1
    if (-not $exe) { throw '发布包内未找到 pica_comic.exe' }
    $extract = $exe.DirectoryName
}

# 先解压到临时目录，全部成功后再替换，避免中途失败破坏现有目录
# 注意：不能用 Copy-Item -Path "$extract\*" -Recurse，PS 5.1 会扁平化子目录；用 robocopy 保留 data/ 层级
$stage = $target + '.new'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage -Force | Out-Null
robocopy $extract $stage /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "复制到暂存目录失败 (robocopy $LASTEXITCODE)" }

$old = $target + '.old'
if (Test-Path $old) { Remove-Item $old -Recurse -Force }
try {
    if (Test-Path $target) { Rename-Item -Path $target -NewName (Split-Path $old -Leaf) }
    Rename-Item -Path $stage -NewName (Split-Path $target -Leaf)
} catch {
    Write-Host '替换失败：可能 PicaComic 正在运行，请先完全退出后再重试。' -ForegroundColor Red
    if ((Test-Path $old) -and -not (Test-Path $target)) { Rename-Item -Path $old -NewName (Split-Path $target -Leaf) }
    if (Test-Path $stage) { Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue }
    throw
}
if (Test-Path $old) { Remove-Item $old -Recurse -Force }
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue

Write-Host ('已更新 ' + $tag + ' -> ' + $target) -ForegroundColor Green
