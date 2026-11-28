# Benchmarks every brain with the calculator's 8-bit weight format (gru.exe bench8).
# Writes bench8_<brain>.json and a summary line per brain to bench8.log.
Set-Location $PSScriptRoot
$jobs = @(
  @('tiny_s', 'data_short.tsv'), @('small_s', 'data_short.tsv'),
  @('medium', 'data2.tsv'), @('large', 'data2.tsv'), @('xl', 'data2.tsv'), @('xxl', 'data2.tsv'))
"started $(Get-Date -Format s)" | Out-File bench8.log -Encoding utf8
foreach ($j in $jobs) {
  $b, $d = $j
  $out = & .\gru.exe bench8 "brain_$b.bin" $d "bench8_$b.json"
  "== $b : " + (($out | Where-Object { $_ -match '^(beam|self)' }) -join ' | ') | Out-File bench8.log -Append -Encoding utf8
}
"ALL DONE $(Get-Date -Format s)" | Out-File bench8.log -Append -Encoding utf8
