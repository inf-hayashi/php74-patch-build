# MicrosoftがPHP 7.4向けに配布しているSQL Server接続ドライバ（5.10.0）が、自前ビルドに読み込めるかを確認する
param([string]$Php, [string]$Arch)
$ErrorActionPreference = 'Continue'
$base = 'https://downloads.php.net/~windows/pecl/releases'
$pkgs = @(
  @{ name = 'sqlsrv';     ver = '5.10.0'; dll = 'php_sqlsrv.dll' },
  @{ name = 'pdo_sqlsrv'; ver = '5.10.0'; dll = 'php_pdo_sqlsrv.dll' }
)
$tmp = Join-Path $env:RUNNER_TEMP 'pecl'; New-Item -ItemType Directory -Force $tmp | Out-Null
$ok = @()
foreach ($p in $pkgs) {
  $file = "php_$($p.name)-$($p.ver)-7.4-nts-vc15-$Arch.zip"
  $url = "$base/$($p.name)/$($p.ver)/$file"
  try {
    Invoke-WebRequest -UseBasicParsing $url -OutFile "$tmp\$file"
    Expand-Archive "$tmp\$file" -DestinationPath "$tmp\$($p.name)" -Force
    Copy-Item "$tmp\$($p.name)\$($p.dll)" "$Php\ext\" -Force
    "downloaded: $url ($((Get-Item "$tmp\$file").Length) bytes)"
    $ok += $p.dll
  } catch { "FAILED: $url ($($_.Exception.Message))" }
}
"--- files in the downloaded packages"
Get-ChildItem $tmp -Recurse -File | Where-Object { $_.Extension -ne '.zip' } | ForEach-Object { "  $($_.FullName.Substring($tmp.Length))  $($_.Length) bytes" }

$test = Join-Path $tmp 'sqlsrv-test.php'
Set-Content $test @'
<?php
echo "PHP ", PHP_VERSION, " ", (PHP_INT_SIZE * 8), "bit ", (ZEND_THREAD_SAFE ? "TS" : "NTS"), PHP_EOL;
echo "sqlsrv loaded: ", extension_loaded('sqlsrv') ? 'yes ' . phpversion('sqlsrv') : 'no', PHP_EOL;
echo "pdo_sqlsrv loaded: ", extension_loaded('pdo_sqlsrv') ? 'yes ' . phpversion('pdo_sqlsrv') : 'no', PHP_EOL;
echo "PDO drivers: ", implode(', ', PDO::getAvailableDrivers()), PHP_EOL;
if (extension_loaded('pdo_sqlsrv')) {
  // DBはないので接続は失敗する。エラーの内容で、ドライバ→ODBCの経路が動くかを見る
  try {
    new PDO('sqlsrv:Server=tcp:127.0.0.1,1433;LoginTimeout=3', 'x', 'y');
  } catch (PDOException $e) {
    echo "connect test (no DB expected): ", $e->getMessage(), PHP_EOL;
  }
}
'@
$ini = @('-n', '-d', "extension_dir=$Php\ext")
foreach ($d in $ok) { $ini += @('-d', "extension=$d") }
"--- load test (php.exe)"
& "$Php\php.exe" @ini $test 2>&1
"--- load test (php-cgi.exe, same as App Service)"
& "$Php\php-cgi.exe" -q @ini $test 2>&1
