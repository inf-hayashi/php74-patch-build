# php-cgi（App Serviceと同じ実行方式）で、通常リクエスト・ファイルアップロード・メモリ上限超過の動きを確認する
param([string]$Php, [string]$Variant, [string]$ReportDir = (Get-Location).Path)
$ErrorActionPreference = 'Stop'
$dir = Join-Path $env:RUNNER_TEMP "cgitest-$Variant"
New-Item -ItemType Directory -Force $dir | Out-Null
$report = Join-Path $ReportDir ("cgi-{0}.txt" -f $Variant)

Set-Content "$dir\hello.php" '<?php echo "PHP ", PHP_VERSION, " / SAPI=", PHP_SAPI, " / arch=", PHP_INT_SIZE * 8, "bit\n";'
Set-Content "$dir\upload.php" @'
<?php
foreach ($_FILES as $k => $f) {
  echo "$k: name={$f['name']} size={$f['size']} error={$f['error']} content=", str_replace(["\r","\n"], ['','|'], trim(file_get_contents($f['tmp_name']))), "\n";
}
echo "POST field: ", isset($_POST['note']) ? $_POST['note'] : '(none)', "\n";
'@
Set-Content "$dir\oom.php" @'
<?php
register_shutdown_function(function () {
  // CakePHPのエラー処理（例外アラートメール）の代わり：シャットダウン処理が動いたら記録を残す
  file_put_contents(__DIR__ . '/shutdown_ran.txt', json_encode(error_get_last()));
});
echo "start\n";
$a = [];
while (true) { $a[] = str_repeat('x', 100000); }
'@
$crlf = "`r`n"
$body = "--B123$crlf" + 'Content-Disposition: form-data; name="note"' + "$crlf$crlf" + "hello$crlf" +
        "--B123$crlf" + 'Content-Disposition: form-data; name="csv"; filename="master.csv"' + $crlf +
        "Content-Type: text/csv$crlf$crlf" + "code,name$crlf" + "001,test$crlf" + "--B123--$crlf"
[IO.File]::WriteAllBytes("$dir\body.bin", [Text.Encoding]::ASCII.GetBytes($body))

function Invoke-Cgi([string]$Script, [string]$Method, [hashtable]$ExtraEnv, [string[]]$CgiArgs, [string]$Stdin, [string]$Tag) {
  $env:REDIRECT_STATUS = '200'; $env:GATEWAY_INTERFACE = 'CGI/1.1'
  $env:REQUEST_METHOD = $Method; $env:SCRIPT_FILENAME = "$dir\$Script"
  foreach ($k in $ExtraEnv.Keys) { Set-Item "env:$k" $ExtraEnv[$k] }
  $out = "$dir\$Tag.out"; $err = "$dir\$Tag.err"
  $sp = @{ FilePath = "$Php\php-cgi.exe"; ArgumentList = $CgiArgs; NoNewWindow = $true; Wait = $true; PassThru = $true
           RedirectStandardOutput = $out; RedirectStandardError = $err }
  if ($Stdin) { $sp.RedirectStandardInput = $Stdin }
  $p = Start-Process @sp
  foreach ($k in $ExtraEnv.Keys) { Remove-Item "env:$k" -ErrorAction SilentlyContinue }
  [pscustomobject]@{ ExitCode = $p.ExitCode; Out = (Get-Content $out -Raw); Err = (Get-Content $err -Raw) }
}

$lines = @("=== variant: $Variant")
$r = Invoke-Cgi -Script 'hello.php' -Method 'GET' -ExtraEnv @{} -CgiArgs @('-n') -Tag 'get'
$lines += "--- [1] GET  exit=$($r.ExitCode)", $r.Out

$r = Invoke-Cgi -Script 'upload.php' -Method 'POST' -CgiArgs @('-n', '-d', "upload_tmp_dir=$dir") -Stdin "$dir\body.bin" -Tag 'upload' `
       -ExtraEnv @{ CONTENT_TYPE = 'multipart/form-data; boundary=B123'; CONTENT_LENGTH = (Get-Item "$dir\body.bin").Length.ToString() }
$lines += "--- [2] multipart upload  exit=$($r.ExitCode)", $r.Out

Remove-Item "$dir\shutdown_ran.txt", "$dir\err.log" -ErrorAction SilentlyContinue
$r = Invoke-Cgi -Script 'oom.php' -Method 'GET' -ExtraEnv @{} -Tag 'oom' `
       -CgiArgs @('-n', '-d', 'memory_limit=8M', '-d', 'display_errors=0', '-d', 'log_errors=1', '-d', "error_log=$dir\err.log")
$lines += "--- [3] memory_limit exceeded (8M)  exit=$($r.ExitCode)"
$lines += "stdout:", $r.Out, "stderr:", $r.Err
$lines += "error_log: " + $(if (Test-Path "$dir\err.log") { Get-Content "$dir\err.log" -Raw } else { '(none)' })
$lines += "shutdown function ran?: " + $(if (Test-Path "$dir\shutdown_ran.txt") { 'YES' } else { 'NO' })

$lines | Set-Content $report
Get-Content $report
