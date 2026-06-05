$ErrorActionPreference = "Stop"

$CodexHome = Join-Path $env:USERPROFILE ".codex"
$ConfigPath = Join-Path $CodexHome "config.toml"
$CacheRoot = Join-Path $CodexHome "plugins\cache\openai-bundled"
$StableMarketplaceRoot = Join-Path (Join-Path $env:USERPROFILE "Documents\Codex") "openai-bundled-marketplace-stable"
$Stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$BackupDir = Join-Path (Join-Path $env:USERPROFILE "Documents\Codex") "codex-openai-bundled-stabilize-backup-$Stamp"
$WantedPlugins = @("browser", "chrome", "computer-use")

function Assert-PathUnder {
  param(
    [Parameter(Mandatory = $true)][string]$Path,
    [Parameter(Mandatory = $true)][string]$Root
  )

  $fullPath = [System.IO.Path]::GetFullPath($Path)
  $fullRoot = [System.IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'

  if (!$fullPath.StartsWith($fullRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to remove path outside expected root: $fullPath"
  }
}

function Remove-DirectorySafe {
  param(
    [Parameter(Mandatory = $true)][string]$Path,
    [Parameter(Mandatory = $true)][string]$Root
  )

  if (!(Test-Path -LiteralPath $Path)) {
    return
  }

  Assert-PathUnder -Path $Path -Root $Root
  $item = Get-Item -LiteralPath $Path -Force
  if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
    [System.IO.Directory]::Delete($item.FullName)
  } else {
    Remove-Item -LiteralPath $item.FullName -Recurse -Force
  }
}

function Get-InstalledPluginVersionDir {
  param([Parameter(Mandatory = $true)][string]$PluginName)

  $pluginRoot = Join-Path $CacheRoot $PluginName
  if (!(Test-Path -LiteralPath $pluginRoot)) {
    throw "Plugin cache root is missing: $pluginRoot"
  }

  $versionDir = Get-ChildItem -LiteralPath $pluginRoot -Directory -Force |
    Where-Object { $_.Name -ne "latest" -and (Test-Path -LiteralPath (Join-Path $_.FullName ".codex-plugin\plugin.json")) } |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1

  if (!$versionDir) {
    throw "No complete cached version found for plugin: $PluginName"
  }

  return $versionDir.FullName
}

Write-Host "Codex home: $CodexHome"
Write-Host "Config: $ConfigPath"
Write-Host "Cache root: $CacheRoot"
Write-Host "Stable marketplace: $StableMarketplaceRoot"
Write-Host "Backup: $BackupDir"

$running = Get-Process -ErrorAction SilentlyContinue |
  Where-Object { $_.ProcessName -match "Codex|codex" }

if ($running) {
  Write-Host ""
  Write-Host "Codex is still running. Fully quit Codex Desktop, then run this script again." -ForegroundColor Yellow
  $running | Select-Object ProcessName, Id, MainWindowTitle | Format-Table -AutoSize
  exit 2
}

if (!(Test-Path -LiteralPath $ConfigPath)) {
  throw "config.toml not found: $ConfigPath"
}

$sourceByPlugin = @{}
foreach ($plugin in $WantedPlugins) {
  $sourceByPlugin[$plugin] = Get-InstalledPluginVersionDir -PluginName $plugin
}

if (!(Test-Path -LiteralPath (Join-Path $sourceByPlugin["chrome"] "scripts\browser-client.mjs"))) {
  throw "Cached Chrome plugin is missing scripts\browser-client.mjs"
}

if (!(Test-Path -LiteralPath (Join-Path $sourceByPlugin["computer-use"] "scripts\computer-use-client.mjs"))) {
  throw "Cached Computer Use plugin is missing scripts\computer-use-client.mjs"
}

if (!(Test-Path -LiteralPath (Join-Path $sourceByPlugin["computer-use"] "node_modules\@oai\sky\bin\windows\codex-computer-use.exe"))) {
  throw "Cached Computer Use plugin is missing the Windows helper executable"
}

New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
Copy-Item -LiteralPath $ConfigPath -Destination (Join-Path $BackupDir "config.toml") -Force
Copy-Item -LiteralPath $CacheRoot -Destination (Join-Path $BackupDir "openai-bundled-cache") -Recurse -Force

New-Item -ItemType Directory -Path $StableMarketplaceRoot -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $StableMarketplaceRoot ".agents\plugins") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $StableMarketplaceRoot "plugins") -Force | Out-Null

foreach ($plugin in $WantedPlugins) {
  $stablePluginDir = Join-Path (Join-Path $StableMarketplaceRoot "plugins") $plugin
  Remove-DirectorySafe -Path $stablePluginDir -Root $StableMarketplaceRoot
  Copy-Item -LiteralPath $sourceByPlugin[$plugin] -Destination $stablePluginDir -Recurse -Force

  $pluginCacheRoot = Join-Path $CacheRoot $plugin
  $latestTarget = Join-Path $pluginCacheRoot "latest"
  Remove-DirectorySafe -Path $latestTarget -Root $CacheRoot
  New-Item -ItemType Junction -Path $latestTarget -Target $sourceByPlugin[$plugin] | Out-Null

  Write-Host "Stabilized $plugin from $($sourceByPlugin[$plugin])"
}

$marketplace = [ordered]@{
  name = "openai-bundled"
  interface = [ordered]@{
    displayName = "Codex bundled"
  }
  plugins = @(
    [ordered]@{
      name = "browser"
      source = [ordered]@{ source = "local"; path = "./plugins/browser" }
      policy = [ordered]@{ installation = "AVAILABLE" }
      category = "Engineering"
    },
    [ordered]@{
      name = "chrome"
      source = [ordered]@{ source = "local"; path = "./plugins/chrome" }
      policy = [ordered]@{ installation = "AVAILABLE" }
      category = "Productivity"
    },
    [ordered]@{
      name = "computer-use"
      source = [ordered]@{ source = "local"; path = "./plugins/computer-use" }
      policy = [ordered]@{ installation = "AVAILABLE" }
      category = "Productivity"
    }
  )
}

$marketplaceJson = $marketplace | ConvertTo-Json -Depth 12
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $StableMarketplaceRoot ".agents\plugins\marketplace.json"), $marketplaceJson, $utf8NoBom)

$text = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.Encoding]::UTF8)

$blocksToRemove = @(
  '(?ms)^\[marketplaces\.openai-bundled\]\r?\n.*?(?=^\[|\z)',
  '(?ms)^\[plugins\."browser@openai-bundled"\]\r?\n.*?(?=^\[|\z)',
  '(?ms)^\[plugins\."chrome@openai-bundled"\]\r?\n.*?(?=^\[|\z)',
  '(?ms)^\[plugins\."computer-use@openai-bundled"\]\r?\n.*?(?=^\[|\z)'
)

foreach ($pattern in $blocksToRemove) {
  $text = [regex]::Replace($text, $pattern, "")
}

$text = $text.TrimEnd() + "`r`n`r`n"
$text += @"
[marketplaces.openai-bundled]
last_updated = "$(Get-Date -Format "yyyy-MM-ddTHH:mm:ssZ")"
source_type = "local"
source = '\\?\$StableMarketplaceRoot'

[plugins."browser@openai-bundled"]
enabled = true

[plugins."chrome@openai-bundled"]
enabled = true

[plugins."computer-use@openai-bundled"]
enabled = true

"@

[System.IO.File]::WriteAllText($ConfigPath, $text, $utf8NoBom)

Write-Host ""
Write-Host "Stable bundled marketplace and latest pointers are repaired." -ForegroundColor Green
Write-Host "Open Codex Desktop, create a NEW thread, and re-check nativePipe."
