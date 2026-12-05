# Claude Code 使用量メーター：Windows に入れる（何度動かしても同じ状態になる）
#   powershell.exe -NoProfile -ExecutionPolicy Bypass -File install.ps1         … 入れる
#   powershell.exe -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Login  … gh で GitHub にログイン（コードと URL を出して待つ）
# 前提：Claude Code に Pro/Max でログイン済み
param([switch]$Login)
$ErrorActionPreference = 'Continue'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch {}
$Base = if ($env:UM_BASE) { $env:UM_BASE } else { 'https://raw.githubusercontent.com/aoy1106-ops/claude-usage-meter/main' }
$Dir = if ($env:UM_DIR) { $env:UM_DIR } else { Join-Path $env:USERPROFILE '.claude-usage-meter' }
$Task = 'Claude Usage Meter'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
New-Item -ItemType Directory -Force -Path $Dir | Out-Null

$gh = $null
foreach ($p in @("$env:ProgramFiles\GitHub CLI\gh.exe", "$env:LOCALAPPDATA\Programs\GitHub CLI\gh.exe", "$Dir\bin\gh.exe")) { if (Test-Path -LiteralPath $p) { $gh = $p; break } }
if (-not $gh) { $g = Get-Command gh -ErrorAction SilentlyContinue; if ($g) { $gh = $g.Source } }
if (-not $gh) {
  # gh が無ければ GitHub の公式の配布物を $Dir\bin\gh.exe に置く（管理者の許可は要らない）
  Write-Output "gh（GitHub CLI）を $Dir\bin に入れます"
  try {
    $rel = Invoke-RestMethod -UseBasicParsing -Uri 'https://api.github.com/repos/cli/cli/releases/latest' -ErrorAction Stop
    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64' } else { 'amd64' }
    $asset = $rel.assets | Where-Object { $_.name -like "*_windows_$arch.zip" } | Select-Object -First 1
    $tmp = Join-Path $env:TEMP ('gh-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile "$tmp\gh.zip" -ErrorAction Stop
    Expand-Archive -Force -Path "$tmp\gh.zip" -DestinationPath "$tmp\x" -ErrorAction Stop
    New-Item -ItemType Directory -Force -Path "$Dir\bin" | Out-Null
    Copy-Item -Force -Path "$tmp\x\bin\gh.exe" -Destination "$Dir\bin\gh.exe" -ErrorAction Stop
    Remove-Item -Recurse -Force -Path $tmp -ErrorAction SilentlyContinue
    $gh = "$Dir\bin\gh.exe"
  } catch { }
  if (-not $gh) { Write-Output 'NG_GH_MISSING: gh（GitHub CLI）を入れられませんでした'; exit 3 }
}

if ($Login) {
  & $gh auth status *> $null
  if ($LASTEXITCODE -eq 0) { Write-Output 'OK_GH_LOGIN: すでにログイン済み'; exit 0 }
  $null | & $gh auth login --web --hostname github.com --git-protocol https
  & $gh auth status *> $null
  if ($LASTEXITCODE -eq 0) { Write-Output 'OK_GH_LOGIN'; exit 0 }
  Write-Output 'NG_GH_LOGIN: ログインできませんでした'; exit 4
}

$cfgDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }
if (-not (Test-Path -LiteralPath (Join-Path $cfgDir '.credentials.json'))) {
  Write-Output 'NG_CLAUDE_LOGIN: Claude Code のログイン情報（Pro / Max）が見つかりません'
  exit 2
}
& $gh auth status *> $null
if ($LASTEXITCODE -ne 0) { Write-Output 'NG_GH_LOGIN: gh が GitHub にログインしていません'; exit 4 }

$script = Join-Path $Dir 'usagemeter.ps1'
if ($env:UM_SRC) { Copy-Item -LiteralPath (Join-Path $env:UM_SRC 'windows\usagemeter.ps1') -Destination $script -Force }
else {
  try { Invoke-WebRequest -UseBasicParsing -Uri "$Base/windows/usagemeter.ps1" -OutFile $script -ErrorAction Stop }
  catch { Write-Output 'NG: usagemeter.ps1 を取れませんでした'; exit 5 }
}

# 1回目はここで動かす
$first = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script | Out-String).Trim()
Write-Output "1回目: $first"
if ($first -notlike 'ok*') {
  if ($first -like '*401*') { Write-Output 'NG_TOKEN_EXPIRED: Claude Code の鍵が期限切れです'; exit 9 }
  Write-Output "NG_FIRST_RUN: $first"; exit 10
}
$url = Join-Path $Dir 'page-url.txt'
if (-not (Test-Path -LiteralPath $url)) { Write-Output "NG_NO_GIST: gist を作れませんでした（$Dir\meter.log の最後の行）"; exit 7 }

# 5分おき（ログオン中・電池でも動く・窓を出さない）
$psArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
$conhost = Join-Path $env:WINDIR 'System32\conhost.exe'
$action = New-ScheduledTaskAction -Execute $conhost -Argument "--headless powershell.exe $psArgs"
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration (New-TimeSpan -Days 3650)
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 2)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName $Task -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force | Out-Null
if (-not (Get-ScheduledTask -TaskName $Task -ErrorAction SilentlyContinue)) { Write-Output 'NG: 5分おきの登録に失敗しました'; exit 6 }

Write-Output 'OK: 5分おきに更新します。スマホで開く URL:'
Get-Content -LiteralPath $url
