# Architecture

The processor is a single-issue, in-order RV32I implementation
with a five-stage pipeline and separate instruction and data
memory interfaces.

## Processor Core

![Processor Architecture](images/pipelined-arch-diagram-1-6.svg)

| Stage | Responsibilities |
| --- | --- |
| IF | Instruction fetch, PC management, and redirects |
| ID | Instruction decoding, immediate generation, and register reads |
| EX | ALU operations, branch resolution, and address generation |
| MEM | Memory transactions, byte masks, and load extension |
| WB | Register writeback and architectural retirement |

The pipeline includes:

- EX/MEM and MEM/WB operand forwarding
- Load-use hazard detection and bubble insertion
- Writeback-to-decode register bypass
- Pipeline holds during outstanding memory transactions
- Operand preservation during extended stalls
- Wrong-path instruction and fetch-response invalidation

Branches and jumps are resolved in EX. Each pipeline stage
carries validity and instruction metadata to preserve in-order
execution.

Exceptions are reported through a simplified trap/halt mechanism.
Full privileged-mode exception handling is not implemented (future goal).

The retirement interface (`retire_t`) exposes architectural
instruction, register, PC, and memory-access metadata, which is
mapped to RVFI for formal verification.

## System Architecture

The processor core is separated from the memory and peripheral
implementations through request/response bus interfaces.

```mermaid
flowchart LR
    CPU["RV32I Core"]
    IMEM["Instruction BRAM"]
    ROUTER["Data Bus Router"]
    DMEM["Data BRAM"]
    UART["UART Controller"]
    HOST["External Host"]

    CPU <-->|Instruction Bus| IMEM
    CPU <-->|Data Bus| ROUTER
    ROUTER <--> DMEM
    ROUTER <--> UART
    UART <-->|RX / TX| HOST
```

The `riscv_system` module integrates the core, BRAM adapters,
data bus router, and UART peripheral.

### Memory Bus

The `mem_bus_if` interface uses independent request and response
channels with valid/ready handshakes.

- 32-bit byte addresses and data
- Four byte-write strobes
- One outstanding transaction per bus
- Variable-latency responses
- Response error indication

The BRAM adapters translate bus transactions into synchronous
memory accesses. The instruction memory is read-only, while the
data memory supports byte-masked writes.

### Default Memory Map

| Address Range | Component | Size |
| --- | --- | --- |
| `0x00000000–0x00000FFF` | Instruction BRAM | 4 KiB |
| `0x00000000–0x00000FFF` | Data BRAM | 4 KiB |
| `0x10000000–0x1000000F` | UART MMIO | 16 bytes |

Note that instruction and data memory occupy separate physical address
spaces.

Unmapped data bus accesses return an error response. Memory
depths and base addresses are configurable.

## UART Peripheral

The memory-mapped UART provides full-duplex serial communication
with independent transmit and receive FIFOs.

| Parameter | Default |
| --- | --- |
| System clock | 80 MHz |
| Baud rate | 115200 |
| Frame format | 8N1, LSB first |
| RX oversampling | 16× with majority voting |
| FIFO depth | 8 bytes per direction |

The receiver uses a two-stage input synchronizer and rejects
false starts and malformed frames.

### Register Map

Base address: `0x10000000`

| Offset | Register | Access | Description |
| --- | --- | --- | --- |
| `0x00` | `TXDATA` | W | Enqueue a transmit byte |
| `0x04` | `STATUS` | R | FIFO status and error flags |
| `0x08` | `RXDATA` | R | Read and dequeue a received byte |
| `0x0C` | `ERROR_CLEAR` | W | Clear sticky error flags |

### STATUS Register

| Bit | Field | Description |
| --- | --- | --- |
| 0 | TX_READY | Transmit FIFO is not full |
| 1 | RX_VALID | Receive FIFO contains data |
| 2 | RX_OVERRUN | Receive data lost because FIFO could not accept it |
| 3 | FRAME_ERROR | Invalid stop bit detected |
| 4 | TX_EMPTY | Transmit FIFO is empty |
| 5 | RX_FULL | Receive FIFO is full |
| 6 | TX_BUSY | Transmitter is active |
| 31:7 | Reserved | Zero |

### Register Behavior

- `TXDATA` writes enqueue the least-significant byte.
  Writes wait if the transmit FIFO cannot accept data.
- `RXDATA` reads return a zero-extended byte and dequeue
  the corresponding FIFO entry. Reading an empty FIFO
  returns a bus error.
- `ERROR_CLEAR` uses write-one-to-clear semantics for bits
  2 and 3. New errors take priority over simultaneous clears.
- Writes to `TXDATA` and `ERROR_CLEAR` require byte strobe 0.
- Unsupported register accesses return a bus error.

Software should poll `STATUS` before accessing `RXDATA` or
`TXDATA`.

See [uart_transform.S](../verif/programs/uart_transform.S)
for an example of software-controlled UART communication.

## FPGA Integration

The target board is the Real Digital Urbana
(Spartan-7 XC7S50-CSGA324-1).

The FPGA wrapper provides:

- A Clocking Wizard generating an 80 MHz processor clock
  from the 100 MHz board oscillator
- Synchronized reset release
- Instruction BRAM initialization
- Debug LEDs and error indicators
- UART RX/TX connections to the onboard USB interface

The FPGA-related sources are located in [`fpga/`](../fpga/).
Recreating the Vivado design requires a `clk_wiz_0` instance
with its reset and locked ports enabled.

The previous BRAM-based system was validated on physical
hardware. Hardware validation of the UART-enabled system
remains pending.
