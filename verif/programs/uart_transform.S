    .section .text
    .option norvc
    .global _start

_start:
    lui  x5, 0x10000       # UART base address

rx_wait:
    lw   x6, 4(x5)         # Read STATUS
    andi x6, x6, 2         # RX data available
    beq  x6, x0, rx_wait

    lbu  x7, 8(x5)         # Read RXDATA
    xori x7, x7, 0xFF      # Invert received byte

tx_wait:
    lw   x6, 4(x5)         # Read STATUS
    andi x6, x6, 1         # TX ready
    beq  x6, x0, tx_wait

    sb   x7, 0(x5)         # Write TXDATA
    jal  x0, rx_wait       # Continue receiving
