# Verification

The project uses directed RTL simulation, UVM subsystem
verification, SystemVerilog assertions, bounded formal
verification, and FPGA hardware testing.

## Processor Verification

Processor verification uses Verilator and self-checking
SystemVerilog testbenches.

Requirements: Verilator, Make, and a compatible C++ toolchain.

```bash
make -C build lint
make -C build lint-core
make -C build regress-processor
```

| Target | Verification Scope |
| --- | --- |
| `test-ifbus` | Instruction fetch and control-flow redirects |
| `test-dualbus` | Load/store behavior and variable memory latency |
| `test-stall-forwarding` | Forwarding during extended memory stalls |
| `test-id-ex-hold` | Operand preservation and writeback snooping |
| `test-bram` | Integrated processor and BRAM subsystem |
| `test-processor-uart` | Software-driven UART communication |

**Result:** All six processor tests passed.

The UART integration test executes an RV32I program that
receives serial bytes, applies an XOR operation, and transmits
the results back to the external host. All five transmitted
responses matched their expected values.

## UART Subsystem Verification

The UART subsystem is verified using Synopsys VCS and UVM 1.2.

The environment includes:

- Reusable memory bus and UART agents
- Drivers, monitors, and sequencers
- Reference model and scoreboard
- Protocol and functional assertions
- Functional coverage and constrained-random stimulus
- Automated regression execution and log parsing

### Regression

Requirements: Synopsys VCS and Python 3.

```bash
make -C build regress-uart
make -C build coverage-uart
```

Individual tests can be executed using:

```bash
make -C build test-uart UVM_TEST=uart_rx_test
```

| Test | Verification Scope |
| --- | --- |
| `uart_tx_test` | Transmit functionality and FIFO behavior |
| `uart_rx_test` | Receive functionality and FIFO behavior |
| `uart_mmio_test` | Register access and bus routing |
| `uart_error_test` | Framing errors, overruns, and error clearing |
| `uart_full_duplex_test` | Concurrent transmission and reception |
| `uart_reset_test` | Reset and recovery |
| `uart_boundary_test` | Simultaneous FIFO and error-clear operations |
| `uart_random_test` | Constrained-random traffic |

The regression executes seven directed tests and four
constrained-random seeds.

**Result:** 11/11 runs passed, with no UVM warnings, errors,
or fatal reports.

Regression logs are stored in `build/uart_regression_logs/`.

### Coverage

Coverage results from the 11-run regression:

| Metric | Coverage |
| --- | ---: |
| Line | 94.12% |
| Condition | 91.85% |
| Toggle | 89.71% |
| FSM | 95.00% |
| Branch | 94.02% |
| Assertion | 93.48% |
| Functional | 100.00% |
| **Overall** | **94.02%** |

The `uart_subsys_tb` hierarchy achieved 97.67% assertion
coverage. All three targeted boundary-condition cover
properties were exercised.

The aggregate results include the reported verification
hierarchy and are not exclusively UART RTL coverage.
Functional coverage refers to the defined coverage model,
not exhaustive verification of all possible behaviors.

Coverage reports are generated in
`build/uart_subsys_coverage.rpt/`.

## Formal Verification

The processor exposes architectural retirement metadata
through an RVFI adapter for
[riscv-formal](https://github.com/YosysHQ/riscv-formal).

The V1 processor passed the following bounded formal checks:

| Check | Passing Jobs |
| --- | ---: |
| RV32I instruction models | 37 |
| Architectural consistency | 5 |
| Reachability cover | 1 |
| **Total** | **43** |

The architectural consistency checks cover register values,
PC continuity, retirement order, causality, and memory
causality.

Formal infrastructure is located in [`formal/`](../formal/).
The toolchain consists of SymbiYosys, Yosys with Slang,
Boolector, and an external riscv-formal checkout.

The pinned framework revision is recorded in
[`riscv-formal-revision.txt`](../formal/riscv-formal-revision.txt).

The formal wrapper has been updated for the bus-based
processor using symbolic instruction and data memory models.

**The current processor version's verification is still pending.**

## FPGA Verification

The V2 processor was implemented on the Real Digital Urbana
(Spartan-7) using Vivado.

| Metric | Result |
| --- | --- |
| Processor clock | 80 MHz |
| Post-route setup slack | +0.181 ns |
| Post-route hold slack | +0.111 ns |
| Hardware smoke test | PASS |

A BRAM-resident program exercised arithmetic, register
dependencies, and memory transactions. The expected result
of `0x2B` was observed on the onboard LEDs.

Hardware validation and timing characterization of the
UART-enabled implementation remain pending.

