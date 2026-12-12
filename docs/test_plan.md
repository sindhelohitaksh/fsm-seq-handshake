# Verification Test Plan

All checks run automatically via `make test` using [tb/tb_fsm_handshake.sv](../tb/tb_fsm_handshake.sv) against [rtl/fsm_handshake.sv](../rtl/fsm_handshake.sv) in Icarus Verilog (`iverilog -g2012 -Wall`).

## Functional & Edge-Case Coverage

| # | Target Module | Behavior / Requirement Checked | Check Method | Test Case in `tb_fsm_handshake` |
|---|---|---|---|---|
| 1 | `seq_detect`, `handshake_fsm` | Synchronous active-low reset (`rst_n=0`) clears states and outputs (`match=0`, `ready=1`, `busy=0`, `done=0`) | Directed + Golden model | Section 1: Initial synchronous reset (3 cycles) |
| 2 | `seq_detect` | Non-matching near-miss `4'b1010` does not assert Mealy `match` when `State==S101` and `din==0` | Directed + Assertion | Section 2a: `drive_seq_stream(4, 4'b1010)` |
| 3 | `seq_detect` | Single non-overlapping pattern `4'b1011` asserts `match` for 1 cycle | Directed + Golden model | Section 2b: `drive_seq_stream(4, 4'b1011)` |
| 4 | `seq_detect` | Repeated leading `1`s (`6'b111011`) stay in `S1` and detect trailing `1011` | Directed + Golden model | Section 2c: `drive_seq_stream(6, 6'b111011)` |
| 5 | `seq_detect` | Overlapping matches (`10'b1011011011`) assert `match` 3 times via `S101 -> S1` transition | Directed + Golden model | Section 2d: `drive_seq_stream(10, 10'b1011011011)` |
| 6 | `seq_detect` | Mid-sequence `rst_n=0` while in `S101` aborts partial match on next cycle | Directed | Section 2e: `101` -> reset -> `1` |
| 7 | `handshake_fsm` (`N=8,5,2`) | Exact latency: `1` `LOAD` + `N-1` `RUN` (`N` `busy` cycles) + `1` `DONE` (`done=1`) -> `IDLE` | Directed + Golden model | Section 3a (`N=8`, `N=5`, `N=2` checked in parallel) |
| 8 | `handshake_fsm` | `start` asserted during `LOAD`, `RUN`, or `DONE` is ignored (non-retriggerable) | Directed + Golden model | Section 3a: `run_hsk_transaction(9, 1'b1)` |
| 9 | `handshake_fsm` | Immediate back-to-back transactions re-zero `counter` in `LOAD` | Directed + Golden model | Section 3b & 3c |
| 10 | `handshake_fsm` | Mid-operation synchronous `rst_n=0` during `RUN` resets to `IDLE` and clears `counter` | Directed + Golden model | Section 3d |
| 11 | `handshake_fsm` | Outputs `{ready, busy, done}` remain strictly one-hot every active cycle | Cycle assertion | `check_hsk_instance` on every cycle |
| 12 | `seq_detect`, `handshake_fsm` | Randomized `din`, `start`, and `rst_n` stress across 300 cycles (fixed seed `32'h2026_1212`) | Constrained random + Golden model | Section 4 |
| 13 | Simulation harness | Hung design or missed finish triggers timeout watchdog (`#50000`) and fails `make test` | Timeout watchdog | `tb_fsm_handshake` watchdog block |

## Mutation Verification (`make mutate`)

Each `BUG_x` macro in [rtl/fsm_handshake.sv](../rtl/fsm_handshake.sv) injects one realistic RTL defect. `make mutate` builds and runs `make test` for each macro individually and verifies that `TEST FAILED` is emitted and `make test` exits non-zero.

| Macro | Module | Injected Defect | Catching Check |
|---|---|---|---|
| `BUG_1` | `seq_detect` | `S101` transitions to `IDLE` instead of `S1` when `din == PATTERN[0]` | Overlapping `1011011011` test + random stream |
| `BUG_2` | `seq_detect` | `S1` transitions to `IDLE` instead of `S1` when `din != PATTERN[2]` | Repeated-leading-`1` `111011` + random stream |
| `BUG_3` | `seq_detect` | `match` drops `&& (din == PATTERN[0])` check | `4'b1010` near-miss test + random stream |
| `BUG_4` | `handshake_fsm` | Off-by-one `RUN -> DONE` condition (`counter == (N-1)` instead of `N-2`) | Cycle-by-cycle golden model across `N=8, 5, 2` |
| `BUG_5` | `handshake_fsm` | Omits `counter <= 0` reset in `LOAD` state | Back-to-back transaction check + `N=5, 2` wrap |
