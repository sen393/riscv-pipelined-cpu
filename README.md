# RISC-V Pipelined Processor

A five-stage, in-order RV32I processor and expandable SoC
platform implemented in SystemVerilog.

## Architecture

![Processor Architecture](docs/images/pipelined-arch-diagram-1-6.svg)

- Five-stage pipeline: IF, ID, EX, MEM, and WB
- RV32I base integer instruction set
- Operand forwarding, load-use stalls, and pipeline flushing
- Exception reporting through a simplified trap/halt model
- Separate instruction and data memory buses
- Synchronous block RAM with byte-masked writes
- Memory-mapped UART with RX/TX FIFOs and error reporting
- Architectural retirement interface compatible with RVFI

## Verification

| Verification | Result |
| --- | --- |
| Processor simulation (Verilator) | 6/6 tests passed |
| UART subsystem (VCS/UVM) | 11/11 tests passed |
| UART functional coverage | 100% |
| UART aggregate coverage score | 94.02% |
| Bounded formal verification (v1) | 42 property checks and 1 cover job passed |
| FPGA implementation (v2) | 80 MHz, hardware smoke test passed |

The UART has been verified at both the subsystem and
software-driven processor integration levels.

Formal verification of the current bus-based core and FPGA
validation of the UART remain pending.

## Building and Testing

### Processor Verification (Verilator)

```bash
make -C build lint
make -C build regress-processor
```

### UART Verification (Synopsys VCS / UVM)

```bash
make -C build regress-uart
make -C build coverage-uart
```

See [verification](docs/verification.md) for tool
requirements and additional verification targets.

## Repository Structure

```text
├── rtl/       # Processor core and system integration
├── ip/        # Memory, UART, and interconnect
├── verif/     # Testbenches, assertions, and UVM
├── formal/    # RVFI formal verification
├── fpga/      # FPGA wrapper, constraints, and programs
├── build/     # Build and regression targets
└── docs/      # Technical documentation
```

## Documentation

- [Architecture](docs/architecture.md)
- [Verification](docs/verification.md)

## Future Goals

- RV64I migration
- Unified executable memory and UART program loading
- External DDR3 memory integration
- Additional peripherals and privileged architecture
- Linux-capable processor system

## Related Project

[Single-Cycle RISC-V Processor](https://github.com/sen393/riscv-single-cycle-cpu)
— the predecessor to this pipelined implementation.

