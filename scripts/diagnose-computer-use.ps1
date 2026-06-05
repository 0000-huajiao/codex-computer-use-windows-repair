$ErrorActionPreference = "Continue"

$CodexHome = Join-Path $env:USERPROFILE ".codex"
$ConfigPath = Join-Path $CodexHome "config.toml"
$CacheRoot = Join-Path $CodexHome "plugins\cache\openai-bundled"
$Plugins = @("browser", "chrome", "computer-use")

Write-Host "Codex Computer Use diagnostic"
Write-Host "Codex home: $CodexHome"
Write-Host ""

if (Test-Path -LiteralPath $ConfigPath) {
  $bytes = [System.IO.File]::ReadAllBytes($ConfigPath)
  $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
  Write-Host "config.toml exists: yes"
  Write-Host "config.toml has UTF-8 BOM: $hasBom"
  Select-String -LiteralPath $ConfigPath -Pattern 'marketplaces\.openai-bundled|browser@openai-bundled|chrome@openai-bundled|computer-use@openai-bundled|sandbox' |
    ForEach-Object { Write-Host ("config line {0}: {1}" -f $_.LineNumber, $_.Line.Trim()) }
} else {
  Write-Host "config.toml exists: no"
}

Write-Host ""
Write-Host "Plugin cache:"
foreach ($plugin in $Plugins) {
  $pluginRoot = Join-Path $CacheRoot $plugin
  $latest = Join-Path $pluginRoot "latest"
  Write-Host "- $plugin"
  Write-Host "  root exists: $(Test-Path -LiteralPath $pluginRoot)"
  Write-Host "  latest exists: $(Test-Path -LiteralPath $latest)"

  if (Test-Path -LiteralPath $pluginRoot) {
    Get-ChildItem -LiteralPath $pluginRoot -Directory -Force |
      ForEach-Object { Write-Host "  dir: $($_.Name)" }
  }
}

Write-Host ""
Write-Host "Key files:"
$checks = @(
  "browser\latest\scripts\browser-client.mjs",
  "chrome\latest\scripts\browser-client.mjs",
  "computer-use\latest\scripts\computer-use-client.mjs",
  "computer-use\latest\node_modules\@oai\sky\bin\windows\codex-computer-use.exe"
)

foreach ($check in $checks) {
  $path = Join-Path $CacheRoot $check
  Write-Host "$check : $(Test-Path -LiteralPath $path)"
}

Write-Host ""
Write-Host "Recent desktop log signals:"
$logRoot = Join-Path $env:LOCALAPPDATA "Codex\Logs"
if (Test-Path -LiteralPath $logRoot) {
  Get-ChildItem -LiteralPath $logRoot -Recurse -File -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 10 |
    ForEach-Object {
      Select-String -LiteralPath $_.FullName -Pattern 'computer-use native pipe startup failed|Windows Computer Use helper paths are unavailable|bundled_plugins_marketplace_resolve_failed|EPERM' -CaseSensitive:$false |
        ForEach-Object { Write-Host "$($_.Path):$($_.LineNumber): $($_.Line.Trim())" }
    }
} else {
  Write-Host "No Codex desktop log directory found."
}
