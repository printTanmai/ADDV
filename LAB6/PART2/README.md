# Lab 6, Part 2: UVM memory slave agents

This testbench moves the matrix memories outside the DUT and models them with
three UVM slave agents. It reuses the Part 1 APB master VIP and CSR controller.
The test randomizes matrices A and B, starts the accelerator through APB, and
checks the C memory agent's stored result after DONE.

## Testbench structure

```mermaid
flowchart LR
    T[matmul_part2_test] --> E[part2_env]
    E --> APB[APB master agent]
    E --> MA[Matrix A READ agent]
    E --> MB[Matrix B READ agent]
    E --> MC[Matrix C WRITE agent]
    APB --> DUT[matmul_apb_mem_top]
    MA <--> DUT
    MB <--> DUT
    DUT --> MC
```

The A and B agents return words from associative memory models. The C agent
stores DUT writes and records which bank lanes wrote each address. The test
checks all 64 output bytes and verifies that both C lanes wrote every result
word.

## DUT and memory bus layout

The Part 2 DUT is `matmul_apb_mem_top`. It contains the APB CSR controller and
the 8x8 FP8 array; it does not instantiate the RAM blocks. The testbench
connects three instances of `matrix_mem_if` to the exposed A, B, and C buses.

Each logical matrix interface packs the array's two physical 32-bit banks:

| Signal | Width | Meaning |
| --- | ---: | --- |
| `addr` | 20 | Lane 0 address in `[9:0]`; lane 1 address in `[19:10]`. |
| `data` | 64 | Lane 0 data in `[31:0]`; lane 1 data in `[63:32]`. |
| `enable` | 2 | Independent request/valid for each bank lane. |
| `clk`, `reset` | 1 each | Shared clock and active-high reset. |

The A and B enable lanes expose the core's memory requests. C enable lanes
indicate valid result writes. A and B memories use one 64-bit word per matrix
address: A packs a column across its byte lanes, B packs a row, and C packs an
output column.

The memory agent mode is set through `uvm_config_db`: A/B use `READ`, and C
uses `WRITE`. The agent driver snapshots address, data, and enable at the
clock edge before requesting its sequence item, avoiding same-edge DUT updates
from changing the transaction being serviced.

## Files

| Path | Purpose |
| --- | --- |
| `rtl/matmul_apb_mem_top.sv` | Part 2 DUT with external matrix buses. |
| `rtl/matmul_8x8.sv`, `rtl/vendor/matmul.sv` | 8x8 array and exposed A/B request enables. |
| `tb/matrix_mem_if.sv` | Shared interface used by the three memory agents. |
| `tb/matrix_mem_defines.svh` | READ and WRITE mode definitions. |
| `tb/matrix_mem_pkg.sv` | Memory item, sequencer, ready sequence, driver, model, and agent. |
| `tb/lab6_part2_pkg.sv` | Environment, randomized test, APB launch/poll sequences, and result check. |
| `tb/tb_matmul_part2.sv` | Clock/reset, DUT and interface instances, and `run_test()`. |
| `vendor/apb_vip/` | Reused APB master VIP. |

## Run with VCS

In a csh/tcsh terminal, source the provided environment and run from PART2:

```csh
cd ~/ADDV/LAB6/PART2
source env.cshrc
make check_preserved
make compile
make sim
```

The test top is `tb_matmul_part2`; the UVM test is `matmul_part2_test`. The
simulation writes `logs/sim_all.log` and `build/part2.vcd`.

To build a separate VCD executable and open the waveform:

```csh
make compile_vcd
make sim_vcd
make waves_vcd
```

`make gtkwave` opens the generated VCD with GTKWave when installed. `make
clean` removes generated `build/` and `logs/` only.

## Test behavior and result policy

The test randomizes signed FP8 A/B entries while constraining their exponent
field to 2, calculates expected C using the DUT's round-to-nearest-even
multiply/add behavior, then initializes the A/B agent models. UVM 1.2 has no
standard `configure_phase`, so model initialization happens at end of
elaboration, after the agents exist and before simulation starts.

The three always-ready memory sequences start before the APB sequence writes
START, so the responders are ready for the core's first request. The APB
sequence configures base addresses 16, 80, and 160 with stride 1; a second
sequence polls STATUS until DONE. The test then checks C addresses 160 through
167 and compares every byte against expected C.

Near-cancelling signed sums can underflow and flush to zero. The systolic PE
also adds padding positive zeros after its useful MACs, so the checker accepts
positive zero and negative zero as equivalent and reports the count. Every
nonzero FP8 result is compared exactly; missing lane writes and other byte
mismatches produce `uvm_error` reports.

The default test uses one randomized matrix pair. Additional random seeds can
be passed to the simulator with `+ntb_random_seed=<seed>`.
