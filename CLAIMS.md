# Claims supported by the current product

| Claim | Evidence | Boundary |
|---|---|---|
| Tested memory transactions preserve data/count/order | 30 cache runs + 8 oracle checks | Tested traces/configurations, not formal proof. Write completion is a handshake contract in the demo memory model; there is no write-acknowledge or memory-error channel, so write durability is not observable there |
| CPU demos execute correct architectural state | 26 CPU runs; every commit/register/memory checked | Documented teaching subset, not ISA certification |
| Forwarding reduces cycles in the three examples | Six measured runs, forwarding off/on | Short programs; startup and memory stalls included |
| MSHR/bank/early restart affect selected workloads | 11 RTL benchmark configurations | Same-axis comparisons only |
| UI reflects real simulator output | Embedded timeline and source fingerprint | Offline replay, not an HDL simulator in JavaScript |

No claims of full OoO, speculative LSQ, full RV32I platform support, FPGA validation, maximum clock frequency, silicon area, energy or general workload speedup are made. Historical claims and measurements are archived in `archive/v1/`.
