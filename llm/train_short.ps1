Set-Location $PSScriptRoot
& .\gru.exe train2 data_short.tsv brain_tiny_s.bin 96 800 0.005 *> train_tiny_s.log
& .\gru.exe bench brain_tiny_s.bin data_short.tsv bench_tiny_s.json *> bench_tiny_s.log
& .\gru.exe train2 data_short.tsv brain_small_s.bin 128 800 0.004 *> train_small_s.log
& .\gru.exe bench brain_small_s.bin data_short.tsv bench_small_s.json *> bench_small_s.log