# SK NEXILIS POLAND · RENGER RC 1.3 · Diagnostyka stanowiska Windows i połączenia z serwerem RENGER.
# Uruchamiana z START_RENGER.exe (krok 9). Nic nie wysyła poza wskazany serwer SK Nexilis. Raport: Pulpit\RENGER_diagnostyka_<data>.txt
$ErrorActionPreference = "Continue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
$lines = New-Object System.Collections.Generic.List[string]
function Ok($t)   { Write-Host "  [OK]   $t" -ForegroundColor Green;  $lines.Add("[OK]   $t") }
function Bad($t)  { Write-Host "  [BŁĄD] $t" -ForegroundColor Red;    $lines.Add("[BŁĄD] $t") }
function Warn($t) { Write-Host "  [UWAGA] $t" -ForegroundColor Yellow; $lines.Add("[UWAGA] $t") }
Write-Host "RENGER SECURITY ENTERPRISE RC 1.3 – diagnostyka" -ForegroundColor Cyan

$os = Get-CimInstance Win32_OperatingSystem
Ok ("System: {0} {1} ({2})" -f $os.Caption, $os.Version, $(if ([Environment]::Is64BitOperatingSystem) { "64-bit → instalatory 32-bitowe (ia32)" } else { "32-bit → instalatory ia32" }))
$ram = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
if ($ram -ge 4) { Ok "Pamięć RAM: $ram GB" } else { Warn "Pamięć RAM: $ram GB (zalecane ≥ 4 GB)" }
$disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$($env:SystemDrive)'"
$free = [math]::Round($disk.FreeSpace / 1GB, 1)
if ($free -ge 2) { Ok "Wolne miejsce na $($env:SystemDrive): $free GB" } else { Bad "Wolne miejsce na $($env:SystemDrive): $free GB (potrzeba ≥ 2 GB)" }

foreach ($p in "RENGER MANAGER","RENGER OCHRONA","RENGER ADMINISTRATOR STUDIO","RENGER SERVER CONFIGURATION") {
  $exe = Join-Path $env:LOCALAPPDATA "Programs\RENGER\$p\$p.exe"
  if (Test-Path $exe) { Ok "$p zainstalowany (wersja $((Get-Item $exe).VersionInfo.ProductVersion))" } else { $lines.Add("[-]    $p nie jest zainstalowany na tym komputerze") ; Write-Host "  [-]    $p nie jest zainstalowany" }
}

$url = Read-Host "Adres serwera RENGER (np. https://renger.sknexilis.local lub https://xxxx.supabase.co; Enter = pomiń)"
if ($url) {
  $url = $url.TrimEnd('/')
  if ($url -notmatch '^https://') { Bad "Adres musi zaczynać się od https://" }
  else {
    $u = [Uri]$url
    try { $ip = [Net.Dns]::GetHostAddresses($u.Host) | Select-Object -First 1; Ok "DNS: $($u.Host) → $ip" } catch { Bad "DNS: nie można rozwiązać nazwy $($u.Host)" }
    $port = if ($u.Port -gt 0) { $u.Port } else { 443 }
    $tcp = Test-NetConnection -ComputerName $u.Host -Port $port -WarningAction SilentlyContinue
    if ($tcp.TcpTestSucceeded) { Ok "Port $port otwarty" } else { Bad "Port $port niedostępny – zapora, VPN lub serwer wyłączony" }
    try {
      $sw = [Diagnostics.Stopwatch]::StartNew()
      $r = Invoke-WebRequest -UseBasicParsing -Uri "$url/auth/v1/health" -TimeoutSec 15
      Ok ("Serwer odpowiada: Auth {0} w {1} ms" -f $r.StatusCode, $sw.ElapsedMilliseconds)
    } catch {
      $code = $_.Exception.Response.StatusCode.value__
      if ($code) { Ok "Serwer odpowiada (HTTP $code – usługa działa, wymagany klucz API)" }
      elseif ($_.Exception.Message -match 'trust|zaufan|SSL|TLS') { Bad "Certyfikat HTTPS niezaufany: zaimportuj root CA firmy (instrukcja 05_DOKUMENTACJA)" }
      else { Bad "Brak odpowiedzi HTTPS: $($_.Exception.Message)" }
    }
    try {
      $c = New-Object Net.Sockets.TcpClient($u.Host, $port)
      $s = New-Object Net.Security.SslStream($c.GetStream(), $false, ({ $true }))
      $s.AuthenticateAsClient($u.Host)
      $cert = New-Object Security.Cryptography.X509Certificates.X509Certificate2($s.RemoteCertificate)
      $days = [int]($cert.NotAfter - (Get-Date)).TotalDays
      $chain = New-Object Security.Cryptography.X509Certificates.X509Chain
      $trusted = $chain.Build($cert)
      if ($days -lt 30) { Warn "Certyfikat wygasa za $days dni ($($cert.NotAfter))" } else { Ok "Certyfikat ważny jeszcze $days dni, protokół $($s.SslProtocol)" }
      if ($trusted) { Ok "Certyfikat zaufany na tym komputerze" } else { Bad "Certyfikat NIE jest zaufany na tym komputerze (zaimportuj root CA)" }
      $c.Close()
    } catch { Warn "Nie odczytano certyfikatu: $($_.Exception.Message)" }
    try {
      $d = [DateTime]::Parse((Invoke-WebRequest -UseBasicParsing -Method Head -Uri $url -TimeoutSec 10).Headers.Date)
      $skew = [math]::Abs(((Get-Date).ToUniversalTime() - $d.ToUniversalTime()).TotalSeconds)
      if ($skew -lt 120) { Ok "Zegar zgodny z serwerem (różnica $([int]$skew) s)" } else { Bad "Zegar różni się od serwera o $([int]$skew) s – kody 2FA mogą nie działać" }
    } catch { }
  }
}
$out = Join-Path ([Environment]::GetFolderPath("Desktop")) ("RENGER_diagnostyka_{0}.txt" -f (Get-Date -Format "yyyy-MM-dd_HHmm"))
$lines | Set-Content -Encoding UTF8 $out
Write-Host "`nRaport zapisano: $out" -ForegroundColor Cyan
Read-Host "Naciśnij Enter, aby zamknąć"
