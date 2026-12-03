# Supplied APB VIP and local adaptations

This directory contains the `common/` and `master/` sources from the
course-supplied APB verification IP archive, not a replacement APB agent.

- Upstream repository: <https://github.com/asveske/apb_vip>
- Course-linked source: <https://github.com/asveske/apb_vip/tree/master>
- Archive revision: `91d54230e4c52db53c835f3f4fc4e0e100ba0469`
- Original source author: `sefaveske@gmail.com` (2018 headers retained).
- Source archive supplied for this work: `apb_vip-master.zip`.

The public names `apb_if`, `apb_common_pkg`, `apb_master_pkg`,
`apb_master_agent`, and `apb_master_agent.m_sequencer` are retained.
Virtual interfaces still use the `apb_vif` UVM configuration key; agent
configuration still uses the `apb_master_config` key.

## Changes for the Lab 3 design used in Lab 6 Part 1

1. Set APB address and data widths to 16 bits. Change the randomized address
   alignment constraint to `addr[0] == 0`, allowing the two-byte CSR spacing.
2. Register transaction and configuration fields for readable UVM `.print()`
   output. Render transfer direction with the enum's `.name()` method.
3. Correct the active-low reset wait. The driver waits until `PRESET_N` is
   high, initializes all master outputs, drives SETUP/ACCESS on falling
   edges, and samples a completed transfer on a rising edge.
4. Wait for `PREADY` for at most 64 ACCESS rising edges, then issue an
   `APB_TIMEOUT` UVM fatal instead of hanging. Reset during an active transfer
   is reported explicitly. This Part 1 adaptation does not implement
   transaction retry after mid-transfer reset.
5. For a read, copy `PRDATA` into the **same request object's `data` field**
   before `item_done()`. A sequence can inspect that field immediately after
   `finish_item()`; no separate response item is needed.
6. Have the monitor publish exactly one fresh transaction on each completed
   rising-edge handshake, including the sampled read data. SETUP and wait
   cycles do not publish transactions.
7. Construct a default active-agent configuration if none was supplied (or a
   null object was supplied), avoiding the upstream null-handle dereference.
   Forward that configuration to children; `has_coverage` enables the optional
   monitor READ/WRITE covergroup.
8. Repair the upstream APB protocol assertions: disable checks while the
   active-low reset is asserted; check SETUP-to-ACCESS stability, wait-state
   stability, valid selection, read data at completion, and the end of ACCESS.
   Invalid/unbounded assertion expressions were replaced with bounded,
   single-cycle protocol checks. These are existing VIP protocol checks, not
   the additional DUT-specific assertions requested by Lab 6 Part 3.
9. Keep the interface clocking blocks and modports. The master clocking block
   launches at the falling edge, while the actual driver uses explicit raw
   pin accesses and edge controls. No task in the testbench should also drive
   `PADDR`, `PWDATA`, `PWRITE`, `PSEL`, or `PENABLE`.
10. Make default-sequence randomization failure a UVM fatal, rather than an
    assertion whose behavior could be disabled by simulator switches.

## Optional tool compatibility define

Use `+define+APB_NO_COVERAGE` only for a tool that cannot compile the optional
monitor covergroup (for example, a limited Verilator build). This removes the
covergroup declaration, construction, and sampling only; the monitor analysis
port and protocol assertions remain present. VCS should compile without this
define so that the supplied VIP's coverage can be collected.

The lab-specific sequences, environment, matrix loading, C-matrix checking,
and simulation commands live outside this vendor directory.
