# Claude Code 使用量メーター（Windows の取得係）。タスク スケジューラから5分おきに動く。
# Windows に最初から入っている PowerShell 5.1 で動く（powershell.exe で動かす）。
# 1) %USERPROFILE%\.claude\.credentials.json の claudeAiOauth.accessToken を読む
# 2) GET https://api.anthropic.com/api/oauth/usage
# 3) five_hour / seven_day の％とリセット時刻だけを latest.json に書く
# 4) gh にログイン済みなら secret gist（usage.json）を作る／更新する（ID は config.json）
# 鍵はメモリの中だけで使い、ファイル・ログ・引数には出さない。
param([string]$Dir = $PSScriptRoot)
$ErrorActionPreference = 'Continue'
$API = 'https://api.anthropic.com/api/oauth/usage'
$PAGE = 'https://aoy1106-ops.github.io/claude-usage-meter/'
$Utf8 = New-Object System.Text.UTF8Encoding $false
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

function NowIso { (Get-Date).ToString("yyyy-MM-dd'T'HH:mm:sszzz", [Globalization.CultureInfo]::InvariantCulture) }
function WriteText($path, $text) { # 一時ファイルに書いて置き換える（読みかけで壊れない）
  $tmp = "$path.tmp"
  [IO.File]::WriteAllText($tmp, $text, $Utf8)
  Move-Item -LiteralPath $tmp -Destination $path -Force
}
function ReadJson($path) {
  try { if (Test-Path -LiteralPath $path) { return [IO.File]::ReadAllText($path, $Utf8) | ConvertFrom-Json } } catch {}
  return $null
}
function Pick($b) {
  if ($null -eq $b) { return $null }
  $u = $b.utilization
  $pct = $null
  if ($null -ne $u) { $pct = [int][math]::Floor([double]$u + 0.5) }
  $r = $null
  if ($null -ne $b.resets_at) { $r = [string]$b.resets_at }
  return [ordered]@{ pct = $pct; resets_at = $r }
}
function FindGh {
  $c = @("$env:ProgramFiles\GitHub CLI\gh.exe", "$env:LOCALAPPDATA\Programs\GitHub CLI\gh.exe", "$Dir\bin\gh.exe")
  foreach ($p in $c) { if (Test-Path -LiteralPath $p) { return $p } }
  $g = Get-Command gh -ErrorAction SilentlyContinue
  if ($g) { return $g.Source }
  return $null
}
function PushGist($data) {
  $gh = FindGh
  if (-not $gh) { return 'gh_not_installed' }
  & $gh auth status *> $null
  if ($LASTEXITCODE -ne 0) { return 'gh_not_logged_in（latest.json だけ更新）' }
  $cfgPath = Join-Path $Dir 'config.json'
  $cfg = ReadJson $cfgPath
  $gistId = $null
  if ($cfg) { $gistId = $cfg.gist_id }
  $body = [ordered]@{ files = @{ 'usage.json' = @{ content = ($data | ConvertTo-Json -Depth 5) } } }
  if (-not $gistId) { $body.public = $false; $body.description = 'Claude Code usage meter' }
  $bodyPath = Join-Path $Dir 'gist-body.json'
  [IO.File]::WriteAllText($bodyPath, ($body | ConvertTo-Json -Depth 6), $Utf8)
  if ($gistId) { $out = & $gh api -X PATCH "/gists/$gistId" --input $bodyPath 2>&1 }
  else { $out = & $gh api -X POST /gists --input $bodyPath 2>&1 }
  $code = $LASTEXITCODE
  Remove-Item -LiteralPath $bodyPath -ErrorAction SilentlyContinue
  if ($code -ne 0) { return 'gist_failed: ' + (($out | Out-String).Trim() -split "`n")[-1] }
  if (-not $gistId) {
    $newId = (($out | Out-String) | ConvertFrom-Json).id
    WriteText $cfgPath ((@{ gist_id = $newId } | ConvertTo-Json) + "`n")
    WriteText (Join-Path $Dir 'page-url.txt') ($PAGE + '#' + $newId + "`n")
    return 'gist_created'
  }
  return 'gist_updated'
}
function Log($msg) {
  $p = Join-Path $Dir 'meter.log'
  $lines = @()
  if (Test-Path -LiteralPath $p) { $lines = @([IO.File]::ReadAllLines($p, $Utf8) | Where-Object { $_ }) }
  $lines += ((NowIso) + ' ' + $msg)
  if ($lines.Count -gt 500) { $lines = $lines[-300..-1] } # 500行を超えたら後ろの300行だけ残す
  WriteText $p (($lines -join "`n") + "`n")
}

$latest = Join-Path $Dir 'latest.json'
$prev = ReadJson $latest
$out = [ordered]@{ five_hour = $null; seven_day = $null; updated_at = $null }
if ($prev) { $out.five_hour = $prev.five_hour; $out.seven_day = $prev.seven_day; $out.updated_at = $prev.updated_at }
$status = ''
$cfgDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }
$credPath = Join-Path $cfgDir '.credentials.json'
$tok = $null
if (-not (Test-Path -LiteralPath $credPath)) {
  $out.error = 'keychain_read_failed'
  $status = 'error credentials_missing（Claude Code に /login でログインし直す）'
} else {
  try { $tok = ([IO.File]::ReadAllText($credPath, $Utf8) | ConvertFrom-Json -ErrorAction Stop).claudeAiOauth.accessToken } catch { $tok = $null }
  if (-not $tok) {
    $out.error = 'credentials_format'
    $status = 'error credentials_format（鍵の形が変わった見込み。usagemeter.ps1 を新しくする）'
  } else {
    try {
      $resp = Invoke-WebRequest -Uri $API -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop -Headers @{
        Authorization = "Bearer $tok"; 'anthropic-beta' = 'oauth-2025-04-20'; 'User-Agent' = 'usage-meter/2.0' }
      $tok = $null
      $raw = $resp.Content | ConvertFrom-Json -ErrorAction Stop
      $out = [ordered]@{ five_hour = (Pick $raw.five_hour); seven_day = (Pick $raw.seven_day); updated_at = (NowIso) }
      $status = "ok 5h=$($out.five_hour.pct)% 7d=$($out.seven_day.pct)%"
    } catch {
      $tok = $null
      $code = $null
      try { $code = [int]$_.Exception.Response.StatusCode } catch {}
      if ($code -eq 401) { $out.error = 'token_expired'; $status = 'error 401 鍵が期限切れ。Claude Code を一度開いて1回やりとりすると直る' }
      elseif ($code) { $out.error = "http_$code"; $status = "error http $code（次の5分でもう一度）" }
      else { $out.error = 'network'; $status = 'error network（次の5分でもう一度）' }
    }
  }
}
if ($out.error) { $out.error_at = NowIso }
WriteText $latest (($out | ConvertTo-Json -Depth 5) + "`n")
Log ($status + ' | ' + (PushGist $out))
Write-Output $status
