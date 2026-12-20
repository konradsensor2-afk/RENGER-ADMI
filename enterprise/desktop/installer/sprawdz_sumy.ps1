# RENGER RC 1.3 – kontrola sum SHA-256 całego nośnika (SHA256SUMS.txt w katalogu głównym paczki).
param([string]$Root = (Split-Path -Parent $PSScriptRoot))
Set-Location -LiteralPath $Root
$bad = 0; $n = 0
foreach ($line in Get-Content -LiteralPath (Join-Path $Root "SHA256SUMS.txt")) {
  $h, $f = $line -split '  ', 2
  if (-not $f) { continue }
  $n++
  $p = Join-Path $Root ($f -replace '^\./', '')
  if (-not (Test-Path -LiteralPath $p)) { Write-Host "BRAK  $f" -ForegroundColor Red; $bad++; continue }
  if ((Get-FileHash -Algorithm SHA256 -LiteralPath $p).Hash.ToLower() -ne $h) { Write-Host "BŁĄD  $f" -ForegroundColor Red; $bad++ }
}
if ($bad) { Write-Host "`nUszkodzone lub brakujące pliki: $bad z $n – NIE instaluj, skopiuj nośnik ponownie." -ForegroundColor Red }
else { Write-Host "`nWszystkie pliki ($n) zgodne z SHA256SUMS.txt" -ForegroundColor Green }
Read-Host "Naciśnij Enter, aby zamknąć"
