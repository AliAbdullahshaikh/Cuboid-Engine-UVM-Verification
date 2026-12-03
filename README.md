# Cuboid-Hardware-UVM-Verification
UVM testbench for a cuboid RTL block (valid/ready streams). Active/passive agent, constrained-random and directed sequences, SVA protocol checks, scoreboard with reference model, functional coverage, back-pressure and reset tests.

# Cuboid Engine: UVM Verification

A UVM verification environment for `cuboid_engine`, a small RTL block that reads three 16-bit words (length, width, height) over a valid/ready stream and returns the cuboid's area, volume and perimeter over a second valid/ready stream.

The project covers a full verification flow: an active/passive agent, constrained-random and directed stimulus, protocol assertions, a scoreboard with a reference model, functional coverage, back-pressure testing and mid-transaction reset testing.

- **Author:** Ali Abdullah
- **Language / methodology:** SystemVerilog, UVM 1.2
- **Simulator used for the runs:** Synopsys VCS

## Contents

- [The design under test](#the-design-under-test)
- [Repository layout](#repository-layout)
- [Testbench architecture](#testbench-architecture)
- [Stimulus](#stimulus)
- [Assertions](#assertions)
- [Functional coverage](#functional-coverage)
- [Tests](#tests)
- [How to run](#how-to-run)
- [Results](#results)
- [Limitations](#limitations)
- [Documentation](#documentation)

## The design under test

| Result | Definition | Port width |
|---|---|---|
| Area | `(2 * (L*W + W*H + H*L)) mod 2^32` | 32 bit |
| Volume | `L * W * H` | 64 bit |
| Perimeter | `4 * (L + W + H)` | 32 bit |

Interface: `clk`, active-low asynchronous `rst_n`, a 16-bit input stream
(`in_data`, `in_valid`, `in_ready`) and an output stream (`area_out`, `vol_out`, `perim_out`,
`out_valid`, `out_ready`).

Behavior worth knowing:

- **Area wraps.** The 32-bit `area_out` cannot hold the true maximum (about 2.58e10), so the
  result is defined modulo 2^32. This is specified behavior, not a bug. It is guaranteed to wrap
  when all three dimensions are 26,755 or larger. For L = W = H = 65535 the true area is
  25,769,017,350 and `area_out` is 4,294,180,870.
- **One transaction at a time.** `in_ready` drops after the height word is accepted and returns
  only after the result has been popped (`out_valid && out_ready`).
- **Stable outputs.** While `out_valid && !out_ready`, the outputs must not change or drop.
- **Reset.** Asynchronous; the DUT returns to idle and discards any partial or pending
  transaction.

## Repository layout

```
rtl/        cuboid_engine.v                   design under test
tb/         testbench.sv + UVM files          testbench.sv `include`s the rest; keep them together
docs/       verification specification        (PDF / Word export)
results/    log screenshots from the runs
```

## Testbench architecture

```
                    +----------------------- cuboid_env -----------------------+
 test               |                                                          |
  |                 |   cuboid_agent (ACTIVE or PASSIVE)                       |
  |  sequences  --> |     sequencer --> driver ----------+                     |
  |                 |                                    v                     |
  |                 |     monitor <--------------- cuboid_interface <--> DUT   |
  |                 |        |                           ^     (assertions)    |
  |                 |        | analysis port             |                     |
  |                 |        v                      cuboid_sink (out_ready)    |
  |                 |   cuboid_scoreboard (reference model + coverage)         |
  |                 +----------------------------------------------------------+
```

| Component | File | Role |
|---|---|---|
| Test | `cuboid_test.sv` | Common base: configures the env, runs sequences, waits for the scoreboard to reach the expected count (with timeout) |
| Agent | `cuboid_agent.sv` | **Active** (driver + sequencer + monitor) or **passive** (monitor only), selected with `is_active` |
| Driver | `cuboid_driver.sv` | Valid/ready source with optional idle gaps; aborts the item in flight if reset asserts |
| Monitor | `cuboid_monitor.sv` | Observes pins only; pairs accepted inputs with results through an in-order queue; flushes on reset; holds back-pressure and input-gap coverage |
| Sink | `cuboid_sink.sv` | Drives `out_ready`: always ready, random, or burst stalls. Independent of the agent, so it also works with a passive agent |
| Scoreboard | `cuboid_scoreboard.sv` | Reference model (area modulo 2^32), comparison, input-range functional coverage, pass/fail summary |
| Interface | `cuboid_interface.sv` | Signals plus protocol assertions |
| Sequences | `cuboid_seq.sv` | Random, corner, zero and overflow sequences |

### Passive agent

With `is_active = UVM_PASSIVE` the agent builds only the monitor: no driver, no sequencer.
`cuboid_passive_test` sets this mode and drives the input pins from the test itself, standing in
for an upstream block. The monitor, scoreboard, coverage, assertions and sink work unchanged.

## Stimulus

Each dimension is drawn from a weighted distribution that favors the normal range (1 to 1000)
while still reaching corners and the full 16-bit range:

| Value or range | Weight |
|---|---|
| 0 | 2 |
| 65535 | 2 |
| 1 to 255 | 8 |
| 256 to 1000 | 8 |
| 1001 to 4095 | 3 |
| 4096 to 65534 | 5 |

Each input beat is also preceded by a random idle gap (0 cycles 60%, 1 to 3 cycles 30%,
4 to 8 cycles 10%) to check that the DUT waits correctly between words.

| Sequence | Transactions | Content |
|---|---|---|
| `cuboid_seq` | configurable | Constrained random |
| `cuboid_corner_seq` | 125 | Every combination of one value per coverage bin (5 x 5 x 5) |
| `cuboid_zero_seq` | 35 | Every non-empty subset of {L, W, H} forced to 0 |
| `cuboid_overflow_seq` | 51 | 50 items with all dimensions at least 30000 (guaranteed area wrap) plus L = W = H = 65535 |

## Assertions

Defined in `cuboid_interface.sv` and active in both active and passive mode. Failures are
reported through `uvm_error`.

| Assertion | Property |
|---|---|
| `a_in_hold` | `in_valid` and `in_data` stay stable until `in_ready` accepts the beat |
| `a_out_hold` | `out_valid` and all result buses stay stable while `out_valid && !out_ready` |
| `a_busy_blocks_in` | `in_ready` is never high while `out_valid` is high |
| `a_no_x_ctrl` | `in_ready` and `out_valid` are never X/Z after reset |
| `a_no_x_data` | Result buses are never X/Z while `out_valid` is high |
| `a_reset_state` | In reset, the next cycle shows `in_ready = 1` and `out_valid = 0` |

Cover properties: input handshake, output handshake, and a 3-cycle output stall.

## Functional coverage

| Covergroup / point | Where | Bins |
|---|---|---|
| `cp_L`, `cp_W`, `cp_H` | scoreboard | 0, 1-255, 256-4095, 4096-65534, 65535 |
| `cx_LWH` | scoreboard | Cross of the three: 125 bins |
| `cp_area_ovf` | scoreboard | Area wrapped / not wrapped |
| `cp_out_ready` | monitor | `out_ready` high / low while `out_valid` |
| `cp_stall` | monitor | Stall length before the result is popped: 0, 1-3, 4-15, 16 or more |
| `cp_in_gap` | monitor | Idle cycles between input beats: 0, 1-3, 4 or more |

## Tests

Select a test with `+UVM_TESTNAME=<name>`. The default is `cuboid_base_test`.

| Test | Transactions | Out_ready behavior | Purpose |
|---|---|---|---|
| `cuboid_base_test` | 600 random | Random, 50% | Standard constrained-random regression |
| `cuboid_corner_test` | 211 (125 + 35 + 51) | Random, 50% | All cross bins, zeros and area wrap |
| `cuboid_backpressure_test` | 200 random | Burst stalls (8 to 150 cycles low) | Long stalls; no data loss or change |
| `cuboid_passive_test` | 225 (125 corner + 100 random) | Random, 50% | Passive agent observing pin-level stimulus |
| `cuboid_reset_test` | 20, then 3 x 6 with a reset each, then 20 | Random, 50% | Asynchronous reset mid-input, with a result pending, and during calculation; recovery check |

## How to run

Example with Synopsys VCS (adjust the flags to your flow):

```
vcs -sverilog -full64 -ntb_opts uvm-1.2 -timescale=1ns/1ps +incdir+tb \
    rtl/cuboid_engine.v tb/testbench.sv -o simv

./simv +UVM_TESTNAME=cuboid_corner_test +ntb_random_seed=201
```

Do not put quotes around the test name. Use a different `+ntb_random_seed` for every run, and
rerun the same seed only to reproduce a failure.

Suggested seed ranges:

| Test | Seeds | Runs |
|---|---|---|
| `cuboid_base_test` | 1 to 30 | 30 |
| `cuboid_backpressure_test` | 101 to 120 | 20 |
| `cuboid_corner_test` | 201 to 210 | 10 |
| `cuboid_passive_test` | 301 to 310 | 10 |
| `cuboid_reset_test` | 401 to 420 | 20 |

## Results

All five tests were run on VCS with **0 `UVM_ERROR` and 0 `UVM_FATAL`**. Logs reviewed:

| Test | Seed | Checked / failed | Scoreboard functional coverage | Notes |
|---|---|---|---|---|
| `cuboid_base_test` | 1 | 600 / 0 | 96.48% | 35 area wraps; out_ready 100%, stall 75%, in_gap 100% |
| `cuboid_backpressure_test` | 107 | 200 / 0 | 91.68% | 17 area wraps; out_ready 100%, stall 100%, in_gap 100% |
| `cuboid_reset_test` | 400 | 54 / 0 | 85.92% | 3 resets, 3 items dropped by the driver, 2 transactions flushed by the monitor |
| `cuboid_corner_test` | 201 | 211 / 0 | 100% | 68 area wraps; out_ready 100%, stall 75%, in_gap 100% |
| `cuboid_passive_test` | 301 | 225 / 0 | 100% | 22 area wraps; out_ready 100%, stall 75%, in_gap 100% |

Screenshots of the logs are in `results/`.

The corner and passive tests close the L/W/H cross. The other runs are below 100% by design:
each test only has to cover what it was written to target.

## Limitations

- **Code coverage was not measured.** Merging coverage databases was too slow in the available
  environment, so no merged coverage database was built. Functional coverage was read per test
  from the run logs. The specification keeps 100% line, branch and toggle coverage as the target
  if it is measured later, with three justified waivers: the unreachable FSM `default` branch,
  `vol_out[63:48]` (maximum volume is below 2^48), and `perim_out[31:20]` (maximum perimeter is
  786,420).
- **`cp_stall` closure is inferred.** It is expected to close from the base test (no-stall to
  mid bins) together with the backpressure test (mid and long bins), but that union was not
  confirmed by a merged run.
- **Area is 32 bits and wraps.** This is the documented behavior; widening the port to 36 bits
  would remove the wrap if the design ever needs it.
- **One DUT, one clock.** The environment targets this single-clock block and is not a generic
  verification IP.

## Documentation

The full verification specification and plan (architecture, strategy, coverage model, test list,
sign-off criteria and status) is in `docs/`.
