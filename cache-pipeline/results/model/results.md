# Model results

Every number below is produced by `model/cache_model.py`, which simulates the
request streams in `model/export_trace.py` writes to `traces/`. Nothing is copied
from the report; the report tables are only a comparison target.

## Geometry and timing parameters

| parameter | value |
| --- | --- |
| data bytes | 32768 |
| sets x ways | 128 x 4 |
| line | 64 bytes, 16 words |
| miss latency | 20 cycles |
| memory port | one 32-bit word per cycle |
| seed | 2506 |
| request clock | a_i = i, one request per cycle |

## Configuration ladder

| config | pipeline | MSHRs | merge | replay | banks | store buffer | critical word first | early restart |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| C0 | blocking | 1 | no | no | 1 | no | no | no |
| C1 | 3 stage | 1 | no | no | 1 | no | no | no |
| C2 | 3 stage | 4 | no | no | 1 | no | no | no |
| C3 | 3 stage | 4 | yes | no | 1 | no | no | no |
| C4 | 3 stage | 4 | yes | yes | 1 | no | no | no |
| C5 | 3 stage | 4 | yes | yes | 4 | yes | no | no |
| C6 | 3 stage | 4 | yes | yes | 4 | yes | yes | no |
| C7 | 3 stage | 4 | yes | yes | 4 | yes | yes | yes |

## Cycles per request, every trace and configuration

| trace | C0 | C1 | C2 | C3 | C4 | C5 | C6 | C7 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| hot-word | 1.141 | 1.156 | 1.156 | 1.070 | 1.070 | 1.070 | 1.070 | 1.070 |
| sequential | 3.250 | 3.383 | 3.383 | 2.008 | 2.008 | 1.090 | 1.090 | 1.086 |
| random | 36.297 | 38.238 | 21.348 | 21.348 | 21.348 | 15.777 | 15.719 | 15.715 |
| line-burst | 10.000 | 10.508 | 10.508 | 5.438 | 5.438 | 4.090 | 4.090 | 4.039 |
| same-bank | 37.000 | 39.000 | 21.750 | 21.750 | 21.750 | 21.750 | 21.691 | 21.688 |
| store-load | 1.141 | 1.156 | 1.156 | 1.070 | 1.070 | 1.070 | 1.070 | 1.070 |
| mshr-sat | 37.000 | 39.000 | 21.750 | 21.750 | 21.750 | 16.090 | 16.031 | 16.027 |
| reuse | 28.668 | 29.975 | 16.727 | 16.727 | 14.868 | 10.960 | 10.945 | 10.944 |

## Mean response time, every trace and configuration

| trace | C0 | C1 | C2 | C3 | C4 | C5 | C6 | C7 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| hot-word | 37.000 | 40.992 | 40.992 | 19.809 | 19.809 | 19.809 | 19.750 | 18.371 |
| sequential | 307.000 | 325.875 | 325.875 | 145.469 | 145.469 | 31.500 | 30.562 | 23.000 |
| random | 4563.719 | 4814.762 | 2636.719 | 2636.719 | 2584.797 | 1884.438 | 1869.730 | 1868.535 |
| line-burst | 1171.000 | 1237.500 | 1237.500 | 588.000 | 588.000 | 415.500 | 411.750 | 401.000 |
| same-bank | 4627.000 | 4884.000 | 2676.000 | 2676.000 | 2676.000 | 2676.000 | 2661.000 | 2660.000 |
| store-load | 37.000 | 40.992 | 40.992 | 19.809 | 19.809 | 17.555 | 17.555 | 17.555 |
| mshr-sat | 4627.000 | 4884.000 | 2676.000 | 2676.000 | 2676.000 | 1951.500 | 1936.500 | 1935.500 |
| reuse | 17113.762 | 18019.884 | 9825.467 | 9825.377 | 7111.954 | 5115.741 | 5105.487 | 5100.148 |

## Request accounting, every trace and configuration (hits / misses / merges)

| trace | C0 | C1 | C2 | C3 | C4 | C5 | C6 | C7 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| hot-word | 255/1/0 | 255/1/0 | 255/1/0 | 233/1/22 | 233/1/22 | 233/1/22 | 233/1/22 | 233/1/22 |
| sequential | 240/16/0 | 240/16/0 | 240/16/0 | 72/16/168 | 72/16/168 | 0/16/240 | 0/16/240 | 0/16/240 |
| random | 5/251/0 | 5/251/0 | 5/251/0 | 5/251/0 | 0/251/5 | 0/251/5 | 0/251/5 | 0/251/5 |
| line-burst | 192/64/0 | 192/64/0 | 192/64/0 | 0/64/192 | 0/64/192 | 0/64/192 | 0/64/192 | 0/64/192 |
| same-bank | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 |
| store-load | 255/1/0 | 255/1/0 | 255/1/0 | 233/1/22 | 233/1/22 | 256/0/0 | 256/0/0 | 256/0/0 |
| mshr-sat | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 | 0/256/0 |
| reuse | 237/787/0 | 237/787/0 | 237/787/0 | 236/787/1 | 16/700/308 | 26/700/298 | 26/700/298 | 26/700/298 |

## Trace summary at C5

| trace | requests | cycles | cyc/req | hits | misses | merges | retries | bank conflicts | memory requests | stall cycles | MLP | mean W | mean service | mean response |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| hot-word | 256 | 274 | 1.070 | 233 | 1 | 22 | 136 | 136 | 1 | 16 | 0.140 | 14.562 | 5.246 | 19.809 |
| sequential | 256 | 279 | 1.090 | 0 | 16 | 240 | 0 | 0 | 16 | 0 | 2.179 | 0.000 | 31.500 | 31.500 |
| random | 256 | 4039 | 15.777 | 0 | 251 | 5 | 436839 | 108965 | 251 | 3720 | 3.998 | 1819.871 | 64.566 | 1884.438 |
| line-burst | 256 | 1047 | 4.090 | 0 | 64 | 192 | 69221 | 17780 | 64 | 733 | 3.882 | 359.180 | 56.320 | 415.500 |
| same-bank | 256 | 5568 | 21.750 | 0 | 256 | 0 | 638670 | 494289 | 256 | 5229 | 2.781 | 2614.500 | 61.500 | 2676.000 |
| store-load | 256 | 274 | 1.070 | 256 | 0 | 0 | 136 | 136 | 1 | 16 | 0.140 | 14.562 | 2.992 | 17.555 |
| mshr-sat | 256 | 4119 | 16.090 | 0 | 256 | 0 | 452978 | 112777 | 256 | 3799 | 3.998 | 1886.555 | 64.945 | 1951.500 |
| reuse | 1024 | 11223 | 10.960 | 26 | 700 | 298 | 4829838 | 1202727 | 700 | 10135 | 3.998 | 5053.948 | 61.793 | 5115.741 |

## MSHR sweep on mshr-sat, base C5

| MSHR | cycles | cyc/req | MLP | requests that met a full MSHR |
| --- | --- | --- | --- | --- |
| 1 | 9729 | 38.004 | 1.000 | 255 |
| 2 | 4881 | 19.066 | 2.000 | 254 |
| 4 | 4119 | 16.090 | 3.998 | 252 |
| 8 | 4119 | 16.090 | 7.993 | 248 |
| 16 | 4119 | 16.090 | 15.969 | 240 |
| 32 | 4119 | 16.090 | 31.858 | 224 |

## Bank sweep, base C5

| trace | banks | cycles | mean response | bank conflicts |
| --- | --- | --- | --- | --- |
| sequential | 1 | 514 | 145.469 | 15552 |
| sequential | 2 | 295 | 44.863 | 872 |
| sequential | 4 | 279 | 31.500 | 0 |
| sequential | 8 | 279 | 31.500 | 0 |
| same-bank | 1 | 5568 | 2676.000 | 494289 |
| same-bank | 2 | 5568 | 2676.000 | 494289 |
| same-bank | 4 | 5568 | 2676.000 | 494289 |
| same-bank | 8 | 4119 | 1951.500 | 225479 |

## How the numbers are produced

* A request is accepted at most one per cycle; a miss reserves a way and an MSHR
  entry at acceptance and issues its fill `stages` cycles later.
* The memory port carries one word per cycle. Bursts do not overlap, so a fill
  costs `miss latency + line words` cycles of latency and `line words` cycles of
  bandwidth. This sets a floor of about 16.0 cycles per all-miss request.
* A word that has landed is readable, so a lookup to it hits while the rest of the
  line is still filling. C6 reorders the burst so the requesting word lands first;
  C7 consumes each word on the cycle it lands.
* Without a store buffer a store is a write-allocate miss. With one (C5 and later)
  a store answers in one cycle and forwards to later loads.
* `mean W` is the mean of `b_i - a_i`, `mean service` the mean of `c_i - b_i`,
  `mean response` the mean of `c_i - a_i`; the identity holds per request.
* MLP is the mean number of occupied MSHR entries over the simulated window.
