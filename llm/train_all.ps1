# Trains every brain in order (smallest first), then benchmarks each one.
$ErrorActionPreference = 'Continue'
Set-Location $PSScriptRoot
$brains = @(
  @{ name = 'tiny';   h = 96;  epochs = 400; lr = '0.005'  },
  @{ name = 'small';  h = 128; epochs = 350; lr = '0.004'  },
  @{ name = 'medium'; h = 192; epochs = 300; lr = '0.003'  },
  @{ name = 'large';  h = 256; epochs = 250; lr = '0.0025' },
  @{ name = 'xl';     h = 384; epochs = 180; lr = '0.002'  },
  @{ name = 'xxl';    h = 512; epochs = 140; lr = '0.0015' }
)
foreach ($b in $brains) {
  $bin = "brain_$($b.name).bin"
  if (Test-Path "$bin.done") { continue }
  "=== $($b.name) (hidden $($b.h)) started $(Get-Date -Format s)" | Out-File -Append -Encoding utf8 progress.log
  & .\gru.exe train2 data2.tsv $bin $b.h $b.epochs $b.lr *> "train_$($b.name).log"
  & .\gru.exe bench $bin data2.tsv "bench_$($b.name).json" *> "bench_$($b.name).log"
  New-Item "$bin.done" -ItemType File -Force | Out-Null
  "=== $($b.name) finished $(Get-Date -Format s): $((Get-Content "bench_$($b.name).log") -join ' | ')" | Out-File -Append -Encoding utf8 progress.log
}
"ALL DONE $(Get-Date -Format s)" | Out-File -Append -Encoding utf8 progress.log
