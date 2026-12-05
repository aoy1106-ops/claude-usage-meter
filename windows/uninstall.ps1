# Claude Code 使用量メーター：Windows から外す
#   ... -File uninstall.ps1              … 外す（gist は残す）
#   ... -File uninstall.ps1 -DeleteGist  … gist も消してから外す
param([switch]$DeleteGist)
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch {}
$Dir = if ($env:UM_DIR) { $env:UM_DIR } else { Join-Path $env:USERPROFILE '.claude-usage-meter' }
Unregister-ScheduledTask -TaskName 'Claude Usage Meter' -Confirm:$false -ErrorAction SilentlyContinue
$id = $null
try { $id = (Get-Content -Raw -LiteralPath (Join-Path $Dir 'config.json') -ErrorAction Stop | ConvertFrom-Json).gist_id } catch {}
if ($DeleteGist -and $id) {
  $gh = $null
  foreach ($p in @("$env:ProgramFiles\GitHub CLI\gh.exe", "$env:LOCALAPPDATA\Programs\GitHub CLI\gh.exe", "$Dir\bin\gh.exe")) { if (Test-Path -LiteralPath $p) { $gh = $p; break } }
  if (-not $gh) { $g = Get-Command gh -ErrorAction SilentlyContinue; if ($g) { $gh = $g.Source } }
  if ($gh) { & $gh gist delete $id --yes *> $null }
  if ($gh -and $LASTEXITCODE -eq 0) { Write-Output 'gist を消しました'; $id = $null }
  else { Write-Output 'gist を消せませんでした（github.com の自分の gist から消せます）' }
}
Remove-Item -LiteralPath $Dir -Recurse -Force -ErrorAction SilentlyContinue
if ($id) { Write-Output "gist は残っています: https://gist.github.com/$id" }
Write-Output 'OK: 外しました'
