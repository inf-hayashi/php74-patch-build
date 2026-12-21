# 公式PHP 7.4向けに配布されたSQL Server接続ドライバ等が、自前ビルドでも読み込めるかを確認する（参考）
param([string]$Php, [string]$Arch)
$ErrorActionPreference = 'Continue'
$bases = @('https://downloads.php.net/~windows/pecl/releases', 'https://windows.php.net/downloads/pecl/releases')
$pkgs = @(
  @{ name = 'sqlsrv';     ver = '5.10.1';  dll = 'php_sqlsrv.dll' },
  @{ name = 'pdo_sqlsrv'; ver = '5.10.1';  dll = 'php_pdo_sqlsrv.dll' },
  @{ name = 'wincache';   ver = '2.0.0.8'; dll = 'php_wincache.dll' }
)
$tmp = Join-Path $env:RUNNER_TEMP 'pecl'; New-Item -ItemType Directory -Force $tmp | Out-Null
$loaded = @()
foreach ($p in $pkgs) {
  $file = "php_$($p.name)-$($p.ver)-7.4-nts-vc15-$Arch.zip"
  $ok = $false
  foreach ($b in $bases) {
    try {
      Invoke-WebRequest -UseBasicParsing "$b/$($p.name)/$($p.ver)/$file" -OutFile "$tmp\$file"
      Expand-Archive "$tmp\$file" -DestinationPath "$tmp\$($p.name)" -Force
      Copy-Item "$tmp\$($p.name)\$($p.dll)" "$Php\ext\" -Force
      "downloaded: $b/$($p.name)/$($p.ver)/$file"; $ok = $true; break
    } catch { "not available: $b/$($p.name)/$($p.ver)/$file ($($_.Exception.Message))" }
  }
  if ($ok) { $loaded += $p.dll }
}
foreach ($dll in $loaded) {
  "--- load test: $dll"
  & "$Php\php.exe" -n -d "extension_dir=$Php\ext" -d "extension=$dll" -r 'foreach (get_loaded_extensions() as $e) { if (stripos($e, "sql") !== false || stripos($e, "wincache") !== false) echo $e, " ", phpversion($e), PHP_EOL; }' 2>&1
}
