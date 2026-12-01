# Lab 6, Part 1: UVM APB control of the FP8 matrix multiplier

This part replaces the procedural APB read/write tasks from Lab 3 with a UVM
APB **master** agent. The DUT is still the same 8x8 FP8 matrix multiplier and
APB slave. Matrix A/B loading, expected-result vectors, and matrix C readback
checking stay on the existing external RAM ports. The DUT RTL is unchanged.
Parts 2 and 3 of Lab 6 are not implemented in this folder.

## Files

| Path | Purpose |
| --- | --- |
| `rtl/` | Unchanged Lab 3 Part 4 DUT and file list. |
| `vectors/` | Unchanged input and expected FP8 matrix vectors. |
| `vendor/apb_vip/common/`, `vendor/apb_vip/master/` | Provided APB VIP, adapted to this DUT; no slave agent is needed. |
| `vendor/apb_vip/UPSTREAM.md` | VIP origin and adaptation notes. |
| `tb/lab6_part1_pkg.sv` | Matmul sequence, UVM environment, and UVM test. |
| `tb/matmul_tb_control_if.sv` | Handshake between the UVM sequence and preserved RAM-loading/checking tasks. |
| `tb/tb_matmul_uvm.sv` | Clock/reset, DUT, RAM tasks, checker, waveform dump, and `run_test`. |
| `tools/check_preserved_baseline.py` | Verifies preserved RTL/vector bytes and the inherited RAM/checker mechanisms. |
| `tools/generate_vectors.py` | Original exact-rational vector generator; optional regeneration/checking only. |
| `Makefile` | VCS, seven UVM debug runs, and open-source simulation/viewer targets. |
| `build/`, `logs/` | Generated files only; created by Make and excluded from Git. |

Run every command below from `LAB6/PART1`. Keep your existing `env.cshrc`;
this package does not replace it.

## Testbench architecture

```mermaid
flowchart TD
    T["matmul_apb_test"] --> S["Matmul sequence"]
    T --> E["UVM environment"]
    E --> A["APB master agent"]
    S --> Q["Master sequencer"]
    A --> Q
    Q --> D["Master driver"]
    D --> I["APB interface"]
    I --> U["Unchanged DUT: APB slave + 8x8 FP8 core + RAMs"]
    I --> M["Master monitor"]
    A --> M
    S --> C["RAM-control handshake"]
    T --> C
    C --> H["Preserved RAM loader and C checker"]
    H --> U
    V["Existing A/B and golden C vectors"] --> H
```

The UVM test first asks the module to load a matrix case. It then starts the
finite sequence, which programs the six address/stride CSRs, reads them back,
writes START, polls DONE, checks FLAGS, and asks the module to check the result
RAM. The APB sequencer/driver performs
each bus transfer. The monitor observes completed transfers. The UVM test
raises an objection while the sequence runs and drops it only after the
end-to-end checks complete.

The supplied VIP is adapted for 16-bit address/data buses and two-byte aligned
CSR offsets. Its driver drives controls on falling edges, samples completion
and read data on rising edges, and returns read data to the sequence before
`item_done()`. See `UPSTREAM.md` for the complete VIP-only change list.

The driver pulls each request with `get_next_item()` when it is ready for a
new transfer. It calls `item_done()` only after that transfer completes.
This handshake lets the driver handle bus timing and wait states without
the sequence overwriting an unfinished transfer.

## Run with VCS and Verdi on Apporto

In your existing **csh/tcsh** terminal, source the existing environment file
from its actual location, for example:

```csh
cd ~/ADDV/ADDV/LAB6/PART1
source env.cshrc
make check_preserved
make compile
make sim CASE=all
make waves
```

If `env.cshrc` is one directory above, use `source ../env.cshrc` instead.
GNU Make uses Bash internally, so the terminal itself can remain csh/tcsh.
`compile` uses `-ntb_opts uvm`, `-kdb`, `-lca`, and `-debug_access+all`.
The default waveform is `build/part1.fsdb`, and the log is `logs/sim_all.log`.
FSDB requires your normal VCS/Verdi integration; if it is not configured, use
the VCD flow below rather than removing UVM or altering the DUT.

```bash
make compile_vcd
make sim_vcd CASE=normal
make waves_vcd
```

This builds a separate `build/simv_vcd` executable and writes
`build/part1.vcd`. VCS tool paths can be overridden, for example
`make compile VCS=/absolute/path/to/vcs`.

| `CASE` | What runs |
| --- | --- |
| `all` (default) | Eight jobs: all ones, identity, cross-tile permutation, signed dense data, invalid infinity-times-zero, overflow, underflow pulse, and normal operation after an exception without a global reset. |
| `normal` | One all-ones job; convenient for short debug screenshots. |
| `exception` | One invalid infinity-times-zero job. |
| `underflow` | One underflow-pulse job, checking sticky exception status after the live flag clears. |

`make sim CASE=all` must reach `PASS: Part 1 end-to-end` with eight runs and
512 checked matrix elements. A successful UVM run must also have
`UVM_ERROR : 0` and `UVM_FATAL : 0`. Make checks both the final PASS and UVM
errors, because some UVM fatal exits return a zero shell status.
The `all` run also checks ignored configuration/START writes while BUSY.

Useful optional settings:

```bash
make sim CASE=normal VECTOR_DIR=vectors
make sim CASE=all SIM_ARGS=+no_waves
```

Waveforms and `build/part1_events.csv` are overwritten by subsequent runs.
The seven debug logs below have distinct names. Save screenshots or copy a
waveform under another filename before another run if you need to keep it.

## Seven separate UVM debug demonstrations

Each target runs the short `normal` case by default. Use `DEBUG_CASE=all`
only if you want the longer regression. Capture a separate terminal screenshot
for each feature; having all flags in a single combined run does not make the
demonstration as clear.

| Command | Evidence to show | Saved log |
| --- | --- | --- |
| `make debug_topology` | UVM hierarchy: test, environment, agent, sequencer, driver, monitor. | `logs/debug_topology.log` |
| `make debug_db` | Config DB and resource DB traces plus resource-pool print. | `logs/debug_db.log` |
| `make debug_component` | One UVM component printed with `.print()`. | `logs/debug_component.log` |
| `make debug_object` | One APB transaction object printed with `.print()`. | `logs/debug_object.log` |
| `make debug_objections` | Raise/drop objection messages around the finite test. | `logs/debug_objections.log` |
| `make debug_phases` | UVM phase execution trace. | `logs/debug_phases.log` |
| `make debug_verbose` | Extra transaction details emitted at `UVM_HIGH`. | `logs/debug_verbose.log` |

The custom switches are `+PRINT_TOPOLOGY`, `+PRINT_COMPONENT`, `+PRINT_OBJECT`,
and `+PRINT_RESOURCE_POOL`. The Makefile supplies the standard UVM trace and
verbosity plusargs for the other features. Existing logs can be shown again
with `less logs/debug_topology.log`, for example.

## Open-source simulation and waveform viewers

Use the course-provided Verilator/UVM environment. In a **Bash** terminal,
source the supplied `UVM/enable_surfer_verilator.sh` using its actual path:

```bash
bash
source /path/to/course/repository/UVM/enable_surfer_verilator.sh
cd ~/ADDV/ADDV/LAB6/PART1
make sim_verilator CASE=normal UVM_SRC=/path/to/compatible/uvm/src
make surfer
make gtkwave
```

Do not source that Bash `.sh` setup script in csh/tcsh. `UVM_SRC` must contain
`uvm_pkg.sv`; alternatively set `UVM_HOME` to the directory containing `src/`.
The Makefile validates the path before compiling. The generic command uses
`--binary --timing --trace --assert -DUVM_NO_DPI -DAPB_NO_COVERAGE`, a VCD dump,
and the supplied VIP's Verilator compatibility guards. `APB_NO_COVERAGE`
disables only the upstream VIP's optional transaction covergroups in this
open-source flow; it does not disable the matrix result checker. A recent,
UVM-capable Verilator and a
compatible UVM tree are needed; a random old Verilator/UVM installation is not
equivalent to the course setup. If the course `serialalu_uvm/Makefile` supplies
additional compatibility switches, use those same switches via
`VERILATOR_FLAGS="..."`. A missing or incompatible tool is not a DUT failure.

The lab mentions Surfer but also mentions GTKWave in the open-source screenshot
instructions. Capture the Verilator terminal and the VCD in **both viewers**
when possible, or confirm the required viewer with the instructor. VCD is
`build/part1.vcd`. The same viewer targets also work with a VCS-generated VCD,
but that alone is not evidence of a Verilator simulation.

## CSR register map

All offsets are byte addresses; each transfer is 16 bits and offsets are even.

| Offset | Register | Meaning |
| --- | --- | --- |
| `0x0000` | CONTROL | Write bit 0 = 1 to request START while idle. |
| `0x0002` | STATUS | Bit 0: sticky DONE; bit 1: BUSY. |
| `0x0004` | FLAGS | Bit 0: sticky arithmetic exception. |
| `0x0010` | ADDR_A | Matrix A base, low 10 bits. |
| `0x0012` | ADDR_B | Matrix B base, low 10 bits. |
| `0x0014` | ADDR_C | Matrix C base, low 10 bits. |
| `0x0016` | STRIDE_A | Matrix A address stride, low 8 bits. |
| `0x0018` | STRIDE_B | Matrix B address stride, low 8 bits. |
| `0x001A` | STRIDE_C | Matrix C address stride, low 8 bits. |

START and configuration writes while BUSY are acknowledged but ignored. A new
accepted START clears old DONE/FLAGS and resets the PE accumulators. The slave
is zero-wait (`PREADY=1`) and has no `PSLVERR` port.

## What the unchanged checker verifies

- A/B data are loaded through external RAM ports with the original packing:
  A columns and B rows are read together across the eight byte lanes.
- Both C banks produce exactly eight writes at the requested base/stride.
- All 64 output elements match the existing independent golden vectors,
  both at RAM commit and during external-port readback.
- C is initially poisoned with `0xA5`; a guard word detects a write past the
  result matrix. The inherited expected active-core interval is 35 edges.
- DONE and exception status are sticky; repeated reads and a subsequent job
  are checked. Only positive-zero/negative-zero equivalence is accepted and
  explicitly counted. All nonzero bytes are compared exactly.

`make check_preserved` verifies hashes against the supplied Lab 3 baseline.
You may also compare against your own copy of that same baseline:

```bash
python3 tools/check_preserved_baseline.py --baseline /path/to/LAB3/PART4
```

This is a preservation check, not a substitute for compiling and simulating.
No VCS/Verilator simulation is claimed solely from these static checks.
The preservation script is compatible with Python 3.6+. Normal simulation
uses the delivered `.mem` files and does not regenerate them. The unchanged
optional generator uses `from __future__ import annotations`, so run it with
Python 3.7 or newer if needed, for example:

```bash
python3.9 tools/generate_vectors.py --check
```

Use an installed Python version on your server. A Python 3.6 `future feature
annotations is not defined` error concerns that generator's Python version,
not the DUT or UVM testbench.

## Part 1 report and demo checklist

1. Draw the testbench architecture, identifying the APB master agent and DUT
   APB slave. The diagram above provides the actual component/data paths.
2. Describe the matmul sequence and include the relevant sequence-code
   screenshot requested by the lab.
3. Capture the ordinary terminal output showing completed APB transactions
   and the final matrix checks.
4. Capture each of the seven debug demonstrations separately.
5. Include the open-source simulation/viewer evidence required by the lab.
6. Add both partners' actual contributions and the demo-schedule confirmation
   to the report. Keep code, README, VIP attribution, and vectors in the ZIP;
   exclude `build/`, `logs/`, waveform databases, and other generated output.

`make clean` removes only generated `build/` and `logs/`. It does not delete
the DUT, testbench, VIP, vectors, or an existing environment file.
