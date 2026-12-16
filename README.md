# fsm-seq-handshake

[![RTL Simulation & Mutation Tests](https://github.com/sindhelohitaksh/fsm-seq-handshake/actions/workflows/test.yml/badge.svg)](https://github.com/sindhelohitaksh/fsm-seq-handshake/actions/workflows/test.yml)

Overlapping 4-bit Mealy sequence detector and parameterized `N`-cycle `ready`/`busy`/`done` handshake FSM, proven against cycle-accurate golden models over 5,104 directed and random cycles plus 5/5 caught RTL mutations.

**Verified 2026-12-16 (`make test` & `make mutate`):**

```text
$ make test
Simulation completed: 5104 cycles, 300 seq matches, 0 errors.
TEST PASSED
tb/tb_fsm_handshake.sv:374: $finish called at 51045000 (1ps)

$ make mutate
=== Testing mutant: BUG_1 ===
Simulation completed: 5104 cycles, 300 seq matches, 34 errors.
TEST FAILED
OK: Mutant BUG_1 caught (TEST FAILED).
=== Testing mutant: BUG_2 ===
Simulation completed: 5104 cycles, 300 seq matches, 85 errors.
TEST FAILED
OK: Mutant BUG_2 caught (TEST FAILED).
=== Testing mutant: BUG_3 ===
Simulation completed: 5104 cycles, 300 seq matches, 286 errors.
TEST FAILED
OK: Mutant BUG_3 caught (TEST FAILED).
=== Testing mutant: BUG_4 ===
Simulation completed: 5104 cycles, 300 seq matches, 6603 errors.
TEST FAILED
OK: Mutant BUG_4 caught (TEST FAILED).
=== Testing mutant: BUG_5 ===
Simulation completed: 5104 cycles, 300 seq matches, 1858 errors.
TEST FAILED
OK: Mutant BUG_5 caught (TEST FAILED).
All 5 mutants caught successfully!
```

**Limits:** Synchronous active-low reset only (no async reset or clock enable), `seq_detect` fallback transitions are hardcoded for `4'b1011`, and `handshake_fsm` requires `N >= 2`.

**Status:** Done — verified in Icarus Verilog 13.0 (`5104` simulated cycles, `0` errors, `5/5` mutation bugs caught).

---

## Features

- Two independent, synchronous-reset SystemVerilog modules in [rtl/fsm_handshake.sv](rtl/fsm_handshake.sv):
  - `seq_detect`: Overlapping 4-bit Mealy sequence detector (default `PATTERN = 4'b1011`).
  - `handshake_fsm`: Parameterized `N`-cycle `RUN` handshake controller (`IDLE -> LOAD -> RUN -> DONE -> IDLE`).
- Self-checking SystemVerilog testbench ([tb/tb_fsm_handshake.sv](tb/tb_fsm_handshake.sv)) with cycle-accurate golden reference models, timeout watchdog, directed corner cases, and 5000-cycle fixed-seed random stimulus.
- Mutation verification (`make mutate`) covering 5 injected RTL defects (`BUG_1`..`BUG_5`).

## Block Diagram

![Module and FSM block diagram](docs/block_diagram.svg)

## Parameters

### `seq_detect`

| Parameter | Type / Width | Default | Description |
|---|---|---|---|
| `PATTERN` | `[3:0]` | `4'b1011` | 4-bit target serial pattern (`PATTERN[3]` received first, `PATTERN[0]` last) |

### `handshake_fsm`

| Parameter | Type / Width | Default | Description |
|---|---|---|---|
| `N` | integer | `8` | Number of clock cycles spent in `RUN` (`1` `LOAD` + `N` `RUN` = `N+1` `busy` cycles); requires `N >= 2` |

## Ports

### `seq_detect`

| Port | Direction | Width | Description |
|---|---|---|---|
| `clk` | `input wire` | 1 | System clock (rising-edge triggered) |
| `rst_n` | `input wire` | 1 | Active-low synchronous reset |
| `din` | `input wire` | 1 | Serial input bitstream (MSB of `PATTERN` first) |
| `match` | `output wire` | 1 | Combinational Mealy match indicator (`State == S101 && din == PATTERN[0]`) |

### `handshake_fsm`

| Port | Direction | Width | Description |
|---|---|---|---|
| `clk` | `input wire` | 1 | System clock (rising-edge triggered) |
| `rst_n` | `input wire` | 1 | Active-low synchronous reset |
| `start` | `input wire` | 1 | Start pulse sampled while in `IDLE` |
| `ready` | `output wire` | 1 | High when `State == IDLE` |
| `busy` | `output wire` | 1 | High when `State == LOAD` or `State == RUN` |
| `done` | `output wire` | 1 | High for 1 cycle when `State == DONE` |

## Behavior

- **Reset:** Both modules use synchronous active-low reset (`always @(posedge clk) if (!rst_n)`).
  - `seq_detect` resets `State <= IDLE` (`3'd0`).
  - `handshake_fsm` resets `State <= IDLE` (`2'd0`) and `counter <= 0`.
- **Sequence Detection (`seq_detect`):**
  - **Latency:** 0 registered output cycles after the 4th bit arrives on `din` (`match` asserts combinationally within the cycle where `State == S101` and `din == PATTERN[0]`).
  - **Overlap:** On `match`, the next state transitions to `S1` (reusing the trailing `1`), allowing back-to-back overlapping matches such as `1011011011` (3 matches).
  - **Edge cases:** Near-miss `1010` transitions `S101 -> S10` with `match = 0`; repeated leading `1`s (`111011`) remain in `S1` until `0` arrives; asserting `rst_n = 0` mid-sequence clears `State` on the next rising clock edge.
- **Handshake Timing (`handshake_fsm`):**
  - **Latency:** From `start = 1` sampled at a rising clock edge in `IDLE`:
    - `1` clock cycle in `LOAD` (`busy = 1`, `counter` cleared to `0` at the `LOAD -> RUN` clock edge)
    - `N` clock cycles in `RUN` (`busy = 1`, `counter` increments `0` to `N - 1`) — total `N + 1` `busy` cycles
    - `1` clock cycle in `DONE` (`done = 1`)
    - Unconditionally returns to `IDLE` (`ready = 1`) on the following clock edge (`N + 2` cycles after leaving `IDLE`).
  - **Edge cases:** `start` asserted during `LOAD`, `RUN`, or `DONE` is ignored; immediate back-to-back transactions are supported as soon as `ready` returns high (`IDLE`); `{ready, busy, done}` is strictly one-hot.

## Quick Start

Run on a fresh clone in under 10 seconds (requires `iverilog`, `vvp`, `make`; `gtkwave` and `verilator` are optional):

```bash
git clone https://github.com/sindhelohitaksh/fsm-seq-handshake.git
cd fsm-seq-handshake
make test
make mutate
make lint
```

On Windows, run from Git Bash or MSYS2 UCRT64 (or PowerShell with `make`, `iverilog`, and `sh` in `PATH`). Run `make wave` after `make sim` or `make test` to open `build/fsm_handshake.vcd` in GTKWave.

## Test Results

- **`make test`** (`iverilog -g2012 -Wall`):
  - `Simulation completed: 5104 cycles, 300 seq matches, 0 errors.`
  - `TEST PASSED`
- **`make mutate`**:
  - `BUG_1`..`BUG_5` all detected (`TEST FAILED`, exit code 1 per mutant; `All 5 mutants caught successfully!`).
- **`make lint`** (Verilator 5.054 with `-Wall -Wno-DECLFILENAME -Wno-MULTITOP -Wno-fatal`):
  - Exits 0; reports 1 width-expansion warning (`WIDTHEXPAND` on `counter == (N-1)`).

See [docs/test_plan.md](docs/test_plan.md) for the full verification matrix and [docs/README.md](docs/README.md) for documentation files.

## Waveform

![Simulated waveforms for seq_detect and handshake_fsm](docs/waveform.png)

## Known Limitations

- `seq_detect` exposes `PATTERN` as a 4-bit parameter, but the fallback transitions in `S1`, `S10`, and `S101` are hardcoded for the overlapping prefix structure of `4'b1011`; overriding `PATTERN` to other values will not compute general KMP fallback states.
- `handshake_fsm` requires `N >= 2` (`N < 2` causes `$clog2(N) - 1` bit-range underflow and negative `N - 1` comparison issues when `N == 0`).
- Synthesis area/timing numbers and code-coverage metrics are not measured here (`TODO`: add target FPGA/ASIC synthesis and coverage reports if needed).

## Hardest Bug

In `handshake_fsm`, the spec calls for `RUN` to last `N` cycles (`8` by default). Because `counter` starts at `0` on entering `RUN` and `Next_State` only latches on the next clock edge, checking `counter == (N - 2)` actually exits after `N - 1` cycles (`0..6`, or `7` cycles) instead of `N`. Changing the check to `counter == (N - 1)` fixed `RUN` to `N` cycles (`0..7`).

## License

[MIT](LICENSE)
