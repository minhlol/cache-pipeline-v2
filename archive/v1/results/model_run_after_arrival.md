
=== C0 blocking ===
     trace    cycles   cyc/req       svc      respno-mem-req%    merges  mshrfull     stall     retry     bconf       MLP
  hot-word       532      2.08       2.1       2.1      99.6         0         0         0         0         0      0.00
sequential       832      3.25       3.2       3.2      93.8         0         0         0         0         0      0.00
    random      5612     21.92      21.9      21.9       0.4         0         0         0         0         0      0.00
line-burst      1792      7.00       7.0       7.0      75.0         0         0         0         0         0      0.00
 same-bank      1792      7.00       7.0       7.0      75.0         0         0         0         0         0      0.00
store-load      1792      7.00       7.0       7.0      75.0         0         0         0         0         0      0.00
  mshr-sat      5632     22.00      22.0      22.0       0.0         0         0         0         0         0      0.00
dep-limited      1792      7.00       7.0       7.0      75.0         0         0         0         0         0      0.00
independent      1792      7.00       7.0       7.0      75.0         0         0         0         0         0      0.00

=== C1 pipelined ===
     trace    cycles   cyc/req       svc      respno-mem-req%    merges  mshrfull     stall     retry     bconf       MLP
  hot-word       279      1.09       3.1      24.0      98.8         0         2        19         2         0      0.07
sequential       594      2.32       4.4     181.6      81.2         0        32       304        32         0      0.54
    random      5613     21.93      24.9    2692.9       0.4         0       254      4826       506         0      0.91
line-burst      1602      6.26       8.5     685.8      25.0         0       128      1216       128         0      0.80
 same-bank      1602      6.26       8.5     685.8      25.0         0       128      1216       128         0      0.80
store-load      1601      6.25       8.8    1016.2      50.0         0       127      1216       127         0      0.80
  mshr-sat      5635     22.01      25.0    2702.5       0.0         0       255      4845       509         0      0.91
dep-limited      5868     22.92       8.5       8.5      75.0         0         0         0         0         0      0.22
independent      1580      6.17       8.5    1292.8      75.0         0        63      1197       125         2      0.81

=== C2 +MSHR4 ===
     trace    cycles   cyc/req       svc      respno-mem-req%    merges  mshrfull     stall     retry     bconf       MLP
  hot-word       276      1.08       3.4      21.1      97.7         0         2        16         2         6      0.31
sequential       546      2.13       8.9     157.4      62.5         0        32       256        32        96      2.52
    random      1413      5.52      26.2     591.2       0.4         0       152       981       152       324      3.84
line-burst      1414      5.52      26.5     593.5       0.0         0       126      1008       126       378      3.89
 same-bank      1414      5.52      26.5     593.5       0.0         0       126      1008       126       378      3.89
store-load       816      3.19      15.0     433.5      50.0         0        62       496        62       194      3.38
  mshr-sat      1414      5.52      26.5     593.5       0.0         0       126      1008       126       378      3.89
dep-limited      5868     22.92       8.5       8.5      75.0         0         0         0         0         0      0.22
independent       528      2.06       8.9     372.6      75.0         0        30       240        30        98      2.61

=== C3 +merge ===
     trace    cycles   cyc/req       svc      respno-mem-req%    merges  mshrfull     stall     retry     bconf       MLP
  hot-word       258      1.01       4.2       4.2      99.6        21         0         0         0         2      0.09
sequential       265      1.04      19.4      19.4      93.8       240         0         0         0        30      1.32
    random      1413      5.52      26.2     591.2       0.4         0       152       981       152       324      3.84
line-burst       367      1.43      24.9      69.9      69.1       177        30        60        30        90      3.73
 same-bank       367      1.43      24.9      69.9      69.1       177        30        60        30        90      3.73
store-load       468      1.83      14.8     172.3      69.1        49        30       180        30        98      2.94
  mshr-sat      1414      5.52      26.5     593.5       0.0         0       126      1008       126       378      3.89
dep-limited      5868     22.92       8.5       8.5      75.0         0         0         0         0         0      0.22
independent       528      2.06       8.9     372.6      75.0         0        30       240        30        98      2.61

=== C4 +replay ===
     trace    cycles   cyc/req       svc      respno-mem-req%    merges  mshrfull     stall     retry     bconf       MLP
  hot-word       258      1.01       4.2       4.2      99.6        21         0         0         0         2      0.09
sequential       265      1.04      19.4      19.4      93.8       240         0         0         0        30      1.32
    random      1414      5.52      26.1     588.6       0.4         0       207         0       208       294      3.81
line-burst       397      1.55      21.3     105.6      37.5        96       112         0       112       117      3.52
 same-bank       397      1.55      21.3     105.6      37.5        96       112         0       112       117      3.52
store-load       416      1.62      15.5     116.7      37.5        48       122         0       122       115      3.35
  mshr-sat      1415      5.53      26.2     593.6       0.0         0       208         0       209       295      3.83
dep-limited      5868     22.92       8.5       8.5      75.0         0         0         0         0         0      0.22
independent       423      1.65       9.7     264.5      36.3        11       130         0       142       116      3.30

=== C5 +4banks ===
     trace    cycles   cyc/req       svc      respno-mem-req%    merges  mshrfull     stall     retry     bconf       MLP
  hot-word       258      1.01       4.2       4.2      99.6        21         0         0         0         2      0.09
sequential       265      1.04      17.5      17.5      93.8       240         0         0         0         0      1.21
    random      1393      5.44      25.1     572.1       0.0         0       205         0       254        56      3.70
line-burst       349      1.36      23.3      54.9      60.9       156        48         0        48         0      3.67
 same-bank       397      1.55      21.3     105.6      37.5        96       112         0       112       117      3.52
store-load       378      1.48      13.8      98.3      42.2        52        96         0        96         0      3.39
  mshr-sat      1415      5.53      26.2     593.6       0.0         0       208         0       209       295      3.83
dep-limited      5868     22.92       8.5       8.5      75.0         0         0         0         0         0      0.22
independent       435      1.70       8.5     262.6      32.8         0       120         0       120         9      2.96

=== sweep: critical-word-first, C5 vs C6 ===
       trace     resp C5     resp C6        giam      svc C5      svc C6        miss
  `hot-word`         4.2         4.0         0.2         4.2         4.0          22
`sequential`        17.5        17.4         0.1        17.5        17.4         256
    `random`       572.1       570.1         2.0        25.1        23.1         256
`line-burst`        54.9        54.4         0.5        23.3        22.8         256
 `same-bank`       105.6       105.1         0.5        21.3        20.8         256
`store-load`        98.3        97.3         1.0        13.8        12.8         200
  `mshr-sat`       593.6       591.6         2.0        26.2        24.2         256
`dep-limited`         8.5         8.0         0.5         8.5         8.0          64
`independent`       262.6       262.1         0.5         8.5         8.0         172

=== sweep: MSHR entries, trace mshr-sat (256 independent misses) ===
      MSHR    cycles   cyc/req   avg lat       MLP  mshrfull

=== sweep: early restart, C6 vs C7 ===
       trace     resp C6     resp C7      giam %      svc C6      svc C7   cycles C7
  `hot-word`         4.0         3.1          23         4.0         3.1         258
`sequential`        17.4         8.0          54        17.4         8.0         263
    `random`       570.1       562.8           1        23.1        15.8        1384
`line-burst`        54.4        39.4          28        22.8         7.8         336
 `same-bank`       105.1        91.7          13        20.8         7.4         386
`store-load`        97.3        89.8           8        12.8         5.2         378
  `mshr-sat`       591.6       575.4           3        24.2         8.0        1398
`dep-limited`         8.0         4.2          47         8.0         4.2        5868
`independent`       262.1       258.3           1         8.0         4.2         435
         1      5635     22.01    2702.6      0.91       244
         2      2820     11.02    1296.1      1.91       232
         4      1415      5.53     593.6      3.83       208
         8       717      2.80     244.2      7.61       160
        16       374      1.46      72.2     14.88        66
        32       280      1.09      26.8     19.96         0

=== sweep: banks, trace same-bank ===
     banks    cycles   cyc/req   avg lat     bconf       MLP

-- trace sequential --
         1       265      1.04      19.4        30      1.32
         2       265      1.04      17.5         0      1.21
         4       265      1.04      17.5         0      1.21
         8       265      1.04      17.5         0      1.21

-- trace same-bank --
         1       397      1.55     105.6       117      3.52
         2       397      1.55     105.6       117      3.52
         4       397      1.55     105.6       117      3.52
         8       349      1.36      54.9         0      3.67

wrote results.md
