# Mutation results

Each row is one injected defect. A row with CAUGHT means an existing test failed
against the mutated RTL, which is the only evidence that the test can fail at all.

| store-buffer-forwards-oldest | store_buffer.sv | CAUGHT by tb_storebuf | `FAIL case2: probe_rdata=ee554433 want EEDDCC33 (younger wins bytes 1,2)` |
| mshr-waiter-gets-word-zero | mshr_controller.sv | CAUGHT by tb_mshr | `FAIL waiter-words: a waiter came back with the wrong word data` |
| mshr-releases-on-every-beat | mshr_controller.sv | CAUGHT by tb_mshr | `FAIL release-on-last-beat: a non-last beat released the entry` |
| pipeline-ignores-byte-mask | cache_pipeline.sv | CAUGHT by tb_pipeline | `FAIL byte-write masked merge data=00003300 want a5003303` |

Summary: 4 caught, 0 gaps.
