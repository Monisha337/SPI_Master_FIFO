# SPI Master with TX/RX FIFO

A modular Verilog RTL implementation of an SPI (Serial Peripheral Interface) master with independent transmit and receive FIFOs. The design separates buffering, serial data conversion, SPI clock generation, and transaction sequencing into dedicated modules.

The project has completed RTL integration and simulation-based functional verification. The integrated testbench completed **8 out of 8 test cases successfully**, including a loopback transfer in which the bytes `0xA5` and `0x3C` were received correctly.

> **Implementation status:** RTL integration and simulation verification completed. FPGA board-specific constraints, synthesis, implementation, bitstream generation, and physical-board verification are pending selection of the target FPGA board.

---

## Contents

1. [Project Overview](#project-overview)
2. [Features](#features)
3. [System Architecture](#system-architecture)
4. [RTL Module Description](#rtl-module-description)
   - [TX FIFO](#1-tx-fifo-tx_fifov)
   - [RX FIFO](#2-rx-fifo-rx_fifov)
   - [SPI Clock Generator](#3-spi-clock-generator-spi_clock_genv)
   - [SPI Transmit Shift Register](#4-spi-transmit-shift-register-spi_tx_shiftv)
   - [SPI Receive Shift Register](#5-spi-receive-shift-register-spi_rx_shiftv)
   - [SPI Controller](#6-spi-controller-spi_controllerv)
   - [Top-Level Integration](#7-top-level-module-spi_master_topv)
5. [Detailed Internal Data Flow](#detailed-internal-data-flow)
6. [SPI Timing and Operating Modes](#spi-timing-and-operating-modes)
7. [FIFO Design Details](#fifo-design-details)
8. [Parameters and Interfaces](#parameters-and-interfaces)
9. [Simulation and Verification](#simulation-and-verification)
10. [Running the Simulation](#running-the-simulation)
11. [Repository Structure](#repository-structure)
12. [Current Limitations and Future Work](#current-limitations-and-future-work)
13. [Tools and Technologies](#tools-and-technologies)

---

## Project Overview

The SPI Master accepts parallel transmit bytes from a user-side interface, buffers them in a TX FIFO, and serializes them onto the SPI `MOSI` line. At the same time, the receive logic samples serial data from `MISO`, reconstructs parallel bytes, and stores them in an RX FIFO for later reading.

A controller FSM coordinates the complete transaction. It requests bytes from the TX FIFO, loads the transmit and receive shift registers, enables the SPI clock generator, waits for transmit and receive completion, and stores each received byte in the RX FIFO.

The architecture uses separate TX and RX buffers so that transmit and receive data have independent storage and read/write control.

### Design objective

The main objective is to implement and verify a reusable, parameterized SPI master data path with FIFO buffering and modular control logic.

---

## Features

- Modular Verilog RTL architecture.
- Independent transmit and receive FIFOs.
- Parameterized FIFO data width and address width.
- Synchronous FIFO read and write operations.
- FIFO `full`, `empty`, `overflow`, `underflow`, and `occupancy` indicators.
- Parallel-to-serial conversion for transmission.
- Serial-to-parallel conversion for reception.
- Programmable SPI clock divider input.
- CPOL and CPHA configuration inputs.
- Controller FSM for multi-byte transactions.
- Transaction `busy` and `done` status outputs.
- TX underrun and RX overflow transaction error indicators.
- Integrated loopback simulation.
- Command-line simulation workflow using Xilinx Vivado Simulator.

---

## System Architecture

The design is made up of seven RTL modules.

```mermaid
flowchart TB
    HOST["User / Parallel Data Interface"]
    TX["TX FIFO"]
    CTRL["SPI Controller FSM"]
    TXSHIFT["SPI TX Shift Register"]
    RXSHIFT["SPI RX Shift Register"]
    RX["RX FIFO"]
    OUT["User / Parallel Receive Interface"]
    CLK["SPI Clock Generator"]

    HOST -->|"tx_data_in, tx_wr_en"| TX
    TX -->|"tx_fifo_data"| TXSHIFT
    TX -->|"empty, read control"| CTRL
    CTRL -->|"tx_fifo_rd_en, tx_load"| TX
    CTRL -->|"load control"| TXSHIFT
    CLK -->|"shift_tick"| TXSHIFT

    TXSHIFT -->|"MOSI"| SPI["SPI External Interface"]
    SPI -->|"MISO"| RXSHIFT
    CLK -->|"sample_tick"| RXSHIFT

    RXSHIFT -->|"rx_shift_data, data_valid"| CTRL
    CTRL -->|"rx_fifo_wr_en and received byte"| RX
    RX -->|"rx_data_out, rx_rd_en"| OUT

    CTRL -->|"clk_enable, CPOL/CPHA timing control"| CLK
    CLK -->|"SCLK"| SPI
    CTRL -->|"CS_n, busy, done"| SPI
```

### Functional partitioning

| Functional block | Responsibility |
|---|---|
| TX FIFO | Buffers parallel bytes waiting to be transmitted. |
| RX FIFO | Buffers completed received bytes until the user reads them. |
| SPI clock generator | Generates SCLK and the internal sample/shift timing pulses. |
| TX shift register | Converts a parallel transmit byte into serial MOSI data. |
| RX shift register | Samples MISO and reconstructs a parallel received byte. |
| SPI controller | Sequences FIFO access, register loading, transfer, storage, and completion. |
| Top-level module | Connects the submodules and exposes the external interfaces. |

---

## RTL Module Description

### 1. TX FIFO (`tx_fifo.v`)

The TX FIFO stores parallel data bytes supplied by the user before they are transmitted. It is implemented as a synchronous FIFO using an internal memory array, read pointer, write pointer, and occupancy counter.

**Default configuration**

- Data width: 8 bits.
- Address width: 4 bits.
- FIFO depth: \(2^4 = 16\) entries.
- Pointer width: 5 bits, including the wrap/phase bit.

**Internal implementation**

1. `mem` is the storage array containing `DEPTH` words.
2. `wr_ptr` selects the location for the next accepted write.
3. `rd_ptr` selects the location for the next accepted read.
4. `count` tracks the number of stored words.
5. `empty` is asserted when the read and write pointers are equal.
6. `full` is asserted when the pointer wrap bits differ while their address bits match.
7. `occupancy` exposes the current value of `count`.

The FIFO uses accepted-operation signals:

```verilog
rd_accept = rd_en && !empty;
wr_accept = wr_en && (!full || rd_accept);
```

A write is accepted when write enable is asserted and the FIFO is not full, or when a read is accepted in the same cycle. This permits a simultaneous read and write when the FIFO is full, because the read frees a location.

**Synchronous read behaviour**

When `rd_accept` is true at a rising edge of `clk`, the selected memory word is copied into the registered `data_out` and the read pointer advances. Therefore, the data output updates on the clock edge that accepts the read; it is not an asynchronous combinational memory read.

**Error indicators**

- `overflow` pulses when a write is requested while full and no read is accepted.
- `underflow` pulses when a read is requested while empty.

The occupancy counter increments for write-only acceptance, decrements for read-only acceptance, and remains unchanged when both or neither operation is accepted.

### 2. RX FIFO (`rx_fifo.v`)

The RX FIFO uses the same pointer, memory, occupancy, full/empty, and accepted-operation architecture as the TX FIFO.

Its purpose is to retain completed parallel receive bytes after the RX shift register has reconstructed them. The user-side logic can read these bytes later using `rx_rd_en`.

The RX FIFO has its own independent:

- Memory array.
- Read and write pointers.
- Occupancy counter.
- Full and empty flags.
- Overflow and underflow indicators.

The RX FIFO write data is supplied by the controller's `rx_fifo_data` connection, which is driven from the receive shift-register data. The controller asserts `rx_fifo_wr_en` when it reaches the receive-storage state and the RX FIFO is not full.

### 3. SPI Clock Generator (`spi_clock_gen.v`)

The SPI clock generator derives the serial clock `sclk` from the system clock `clk`.

**Inputs**

- `enable`: enables serial clock generation during the transfer.
- `clk_div`: programmable divider value.
- `cpol`: determines the idle polarity of SCLK.
- `cpha`: determines which edge is used for sampling and which for shifting.

**Internal operation**

- `div_count` counts system-clock cycles.
- When the counter reaches the selected divider terminal value, it is cleared and SCLK toggles.
- A `clk_div` value of zero is treated as one by the RTL.
- When `enable` is low, the divider counter is cleared and SCLK is returned to the configured idle polarity (`cpol`).
- `sample_tick` and `shift_tick` are one-system-clock-cycle pulses generated on the appropriate SCLK transitions.

The module identifies a leading edge as the transition away from the CPOL idle level and a trailing edge as the transition back to CPOL.

| CPHA | Leading edge | Trailing edge |
|---|---|---|
| 0 | `sample_tick` | `shift_tick` |
| 1 | `shift_tick` | `sample_tick` |

The serial clock output is `sclk`; the top-level module connects it to `SCLK`.

### 4. SPI Transmit Shift Register (`spi_tx_shift.v`)

The transmit shift register converts a parallel byte from the TX FIFO into serial data on `MOSI`.

**Inputs**

- `load`: loads a new parallel word when the transmitter is idle.
- `parallel_data`: byte supplied by the TX FIFO.
- `shift_tick`: timing pulse from the SPI clock generator.
- `cpha`: controls the first-bit and shift behaviour.

**Operation**

1. When `load` is asserted while `busy` is low, `parallel_data` is loaded into the internal `shift_reg`.
2. The bit counter is cleared and the transmitter becomes busy.
3. For CPHA = 0, the most significant bit is placed on MOSI immediately when the word is loaded.
4. For CPHA = 1, the initial MOSI value is set to zero; the current most significant bit is placed on MOSI on a `shift_tick`.
5. On each active `shift_tick`, the shift register moves left by one position.
6. The bit counter tracks the number of shift operations.
7. When the final bit position is reached, `busy` is cleared and `done` pulses for one system-clock cycle.

The implementation shifts from the most significant bit toward the least significant bit, so transmission is MSB-first.

### 5. SPI Receive Shift Register (`spi_rx_shift.v`)

The receive shift register samples the serial input `MISO` and reconstructs a parallel word.

**Inputs**

- `start`: starts reception when the receive block is idle.
- `miso`: serial data input from the SPI interface.
- `sample_tick`: sampling pulse generated by the SPI clock generator.

**Operation**

1. When `start` is asserted while the receiver is idle, the shift register and bit counter are cleared and `busy` is asserted.
2. On each `sample_tick` while busy, the sampled MISO bit is shifted into the least significant position of the receive register.
3. The shift direction reconstructs the incoming MSB-first serial byte.
4. When the final bit is sampled, the completed byte is copied to `data_out`.
5. `data_valid` pulses for one system-clock cycle and `busy` is cleared.

The controller uses `data_valid` to identify when a complete received byte is available.

### 6. SPI Controller (`spi_controller.v`)

The SPI controller is the transaction sequencer. It uses a finite-state machine (FSM) to coordinate the TX FIFO, RX FIFO, shift registers, and clock generator.

The RTL defines six states:

| State | Encoded value | Main responsibility |
|---|---:|---|
| `IDLE` | `3'b000` | Wait for a valid start request. |
| `READ_TX` | `3'b001` | Request the next byte from the TX FIFO. |
| `LOAD_TX` | `3'b010` | Load the TX and RX shift-register blocks. |
| `TRANSFER` | `3'b011` | Enable SPI clocking and wait for transmit and receive completion. |
| `STORE_RX` | `3'b100` | Write the received byte into the RX FIFO. |
| `FINISH` | `3'b101` | Deassert busy and generate transaction completion. |

**Detailed state operation**

- **IDLE:** `busy` is low. When `start` is asserted and `transfer_len` is nonzero, the controller loads `bytes_remaining` with the requested number of bytes and sets `busy`. If the TX FIFO is empty, it pulses `tx_underrun` and proceeds to `FINISH`; otherwise it enters `READ_TX`.
- **READ_TX:** If the TX FIFO is empty, the controller reports an underrun and finishes. Otherwise, `tx_fifo_rd_en` is asserted by the combinational output logic and the controller advances to `LOAD_TX`.
- **LOAD_TX:** `tx_load` and `rx_start` are asserted. The TX shift register loads the FIFO's registered output, and the RX shift register is initialized for the incoming byte. The controller then enters `TRANSFER`.
- **TRANSFER:** `clk_enable` is asserted and `CS_n` remains low. The controller records the transmit `tx_done` and receive `rx_data_valid` events. It advances only after both completion events have been observed.
- **STORE_RX:** If the RX FIFO is full, the controller pulses `rx_overflow` and proceeds to `FINISH`. Otherwise, it asserts `rx_fifo_wr_en`. If this was the final requested byte, the remaining count is cleared and the controller finishes. Otherwise, the count is decremented and the controller returns to `READ_TX` for the next byte.
- **FINISH:** `done` is asserted for one system-clock cycle, `busy` is cleared, and the FSM returns to `IDLE`.

The controller uses `tx_done_seen` and `rx_valid_seen` registers so that the two one-cycle completion events do not have to occur in the same cycle.

**Controller error outputs**

- `tx_underrun` is a one-cycle pulse when a required transmit byte is unavailable.
- `rx_overflow` is a one-cycle pulse when a completed receive byte cannot be stored because the RX FIFO is full.

The FIFO modules also expose their own overflow and underflow flags through the top-level interface.

### 7. Top-Level Module (`spi_master_top.v`)

The top-level module instantiates and interconnects the six functional submodules.

It exposes:

- System clock and active-low reset.
- Transaction start and transfer length.
- SPI clock divider and CPOL/CPHA configuration.
- TX FIFO write interface and status.
- RX FIFO read interface and status.
- SPI physical signals: MOSI, MISO, SCLK, and CS_n.
- Transaction status: busy and done.
- Error indicators.

The top module does not implement the transaction FSM or the FIFO algorithms itself. It connects the blocks through internal wires, including the FIFO data buses, read/write enables, shift-register control signals, and clock-generator timing pulses.

---

## Detailed Internal Data Flow

This section describes the path of one byte and then explains how the controller repeats the sequence for a multi-byte transaction.

### A. Loading transmit data into the TX FIFO

1. The user-side interface places an 8-bit word on `tx_data_in`.
2. The user asserts `tx_wr_en`.
3. At the next rising edge of `clk`, the TX FIFO accepts the write if it is not full (or if a simultaneous accepted read makes room).
4. The word is stored at the memory location selected by the low address bits of `wr_ptr`.
5. The write pointer advances and the occupancy counter increments if no read is accepted in that cycle.
6. The FIFO updates its `full`, `empty`, and `occupancy` status from its pointer/counter state.

The user can preload multiple bytes before starting a transaction, subject to FIFO capacity.

### B. Starting a transaction

1. The user sets `transfer_len` to the number of bytes to transmit and asserts `start`.
2. In `IDLE`, the controller checks that `transfer_len` is nonzero.
3. The controller copies the requested byte count into `bytes_remaining` and asserts `busy`.
4. It checks `tx_fifo_empty`.
5. If the FIFO contains data, the controller enters `READ_TX`. If it is empty, the controller reports `tx_underrun` and finishes.

### C. Reading a byte from the TX FIFO

The TX FIFO uses a synchronous read.

1. In `READ_TX`, the controller asserts `tx_fifo_rd_en` when the TX FIFO is not empty.
2. At the next rising system-clock edge, the TX FIFO accepts the read.
3. The selected memory word is registered onto `tx_fifo_data`, and `rd_ptr` advances.
4. The controller moves to `LOAD_TX`.
5. In `LOAD_TX`, the TX shift register sees the registered FIFO output and loads it when `tx_load` is asserted.

This state separation is important: the FIFO read is accepted before the parallel word is loaded into the TX shift register.

### D. Loading the transmit and receive shift registers

During `LOAD_TX`:

- `tx_load` tells the TX shift register to load `tx_fifo_data`.
- `rx_start` tells the RX shift register to clear its receive shift register and bit counter and become busy.
- The controller keeps `CS_n` low.
- The controller then enters `TRANSFER`.

The TX and RX shift-register operations are started as a pair because SPI is full duplex: each transmitted bit is accompanied by a received bit.

### E. Generating SCLK and transmitting MOSI

1. In `TRANSFER`, the controller asserts `clk_enable`.
2. The clock generator counts system-clock cycles using `div_count`.
3. When the divider terminal count is reached, it toggles SCLK.
4. Depending on CPOL and CPHA, the clock generator emits either `sample_tick` or `shift_tick`.
5. The TX shift register responds to `shift_tick`, advances its data, and updates MOSI according to the selected CPHA behaviour.
6. The bits are transmitted MSB-first.
7. After the final shift operation, the TX shift register clears its `busy` flag and pulses `tx_done`.

`CS_n` remains low during the `READ_TX`, `LOAD_TX`, `TRANSFER`, and `STORE_RX` states. It returns high in the idle/finish interval when the controller is not in one of those active states.

### F. Receiving MISO and reconstructing a byte

1. The external SPI slave drives MISO.
2. The clock generator produces `sample_tick` on the sampling edge selected by CPOL and CPHA.
3. While its `busy` flag is high, the RX shift register samples MISO on each `sample_tick`.
4. Each sampled bit is shifted into the receive register.
5. After `DATA_WIDTH` samples, the completed word is copied to `data_out`.
6. The RX shift register clears `busy` and pulses `data_valid`.

For an 8-bit configuration, eight sample events reconstruct one byte.

### G. Coordinating transmit and receive completion

The controller does not proceed to receive storage merely because one direction has completed.

During `TRANSFER`:

- `tx_done` indicates that the TX shift register has completed its bit sequence.
- `rx_data_valid` indicates that the RX shift register has assembled a complete byte.
- `tx_done_seen` remembers a transmit completion pulse.
- `rx_valid_seen` remembers a receive-valid pulse.

The controller enters `STORE_RX` once both completion events have been observed, including the case where the events occur on different system-clock cycles.

### H. Storing the received byte in the RX FIFO

1. In `STORE_RX`, the controller checks `rx_fifo_full`.
2. If the RX FIFO is not full, the controller asserts `rx_fifo_wr_en`.
3. `rx_fifo_data` is connected to the RX shift-register data through the controller's `rx_data` input and `rx_fifo_data` output.
4. At the next rising system-clock edge, the RX FIFO accepts the write and stores the completed byte.
5. The RX FIFO write pointer advances and its occupancy counter increments, unless a read is accepted simultaneously.

If the RX FIFO is full, the controller pulses its `rx_overflow` transaction error and finishes instead of requesting the write.

### I. Reading received data

1. The user checks `rx_empty` before requesting a read.
2. The user asserts `rx_rd_en`.
3. At the next rising system-clock edge, the RX FIFO accepts the read if it is not empty.
4. The selected word is registered onto `rx_data_out`.
5. The RX read pointer advances and occupancy decrements.

The user can read received bytes independently of the SPI serial transfer, as long as the RX FIFO contains data.

### J. Repeating for a multi-byte transaction

After storing one received byte:

- If `bytes_remaining` was greater than one, the controller decrements it and returns to `READ_TX`.
- The next TX FIFO byte is read and loaded.
- The TX and RX shift registers perform another byte transfer.
- The newly received byte is stored in the RX FIFO.

When the final requested byte has been stored, the controller moves to `FINISH`, pulses `done`, clears `busy`, and returns to `IDLE`.

### Complete byte-level flow

```mermaid
flowchart TD
    A["User writes parallel byte to TX FIFO"] --> B["User asserts start and transfer_len"]
    B --> C["IDLE checks request and TX FIFO status"]
    C --> D["READ_TX: synchronous TX FIFO read"]
    D --> E["LOAD_TX: load TX shift register and start RX shift register"]
    E --> F["TRANSFER: enable SPI clock generator"]
    F --> G["TX shift register sends bits on MOSI"]
    F --> H["RX shift register samples bits from MISO"]
    G --> I["TX done event"]
    H --> J["RX data_valid event"]
    I --> K["Controller waits until both events are seen"]
    J --> K
    K --> L["STORE_RX: write completed byte into RX FIFO"]
    L --> M{"More bytes remaining?"}
    M -->|"Yes"| D
    M -->|"No"| N["FINISH: done pulse, busy low"]
    L --> O["User later reads RX FIFO"]
```

---

## SPI Timing and Operating Modes

The top-level module exposes `cpol` and `cpha` inputs.

- **CPOL (Clock Polarity):** selects the idle level of SCLK.
  - CPOL = 0: SCLK idles low.
  - CPOL = 1: SCLK idles high.
- **CPHA (Clock Phase):** selects whether data is sampled on the leading or trailing SCLK edge.
  - CPHA = 0: sample on the leading edge and shift on the trailing edge.
  - CPHA = 1: shift on the leading edge and sample on the trailing edge.

| SPI mode | CPOL | CPHA | Idle SCLK | Sampling edge |
|---|---:|---:|---|---|
| Mode 0 | 0 | 0 | Low | Leading (rising) |
| Mode 1 | 0 | 1 | Low | Trailing (falling) |
| Mode 2 | 1 | 0 | High | Leading (falling) |
| Mode 3 | 1 | 1 | High | Trailing (rising) |

The clock generator uses the current SCLK level relative to CPOL to identify leading and trailing transitions.

**Clock divider note:** the RTL toggles SCLK once every `clk_div` system-clock cycles, with zero treated as one. Consequently, the nominal SCLK frequency is:

\[
f_{SCLK} = \frac{f_{clk}}{2 \times \max(clk\_div,1)}
\]

This relationship assumes the divider input is applied as an integer number of system-clock cycles and excludes external timing effects. The actual board clock frequency and selected divider must be checked during hardware implementation.

---

## FIFO Design Details

Both FIFOs use the same basic architecture.

### Pointer-based full and empty detection

The read and write pointers have one more bit than the FIFO address width. The lower address bits select a memory location; the additional most-significant bit records pointer wrap phase.

- Empty: `wr_ptr == rd_ptr`.
- Full: wrap bits differ and lower address bits are equal.

This allows the FIFO to distinguish an empty buffer from a full buffer even when the lower pointer address bits match.

### Accepted read and write operations

| `wr_accept` | `rd_accept` | Occupancy update |
|---:|---:|---|
| 0 | 0 | No change |
| 1 | 0 | Increment |
| 0 | 1 | Decrement |
| 1 | 1 | No change |

A simultaneous accepted read and write replaces one FIFO entry with another, so the number of stored words remains unchanged.

### Default FIFO capacity

With `ADDR_WIDTH = 4`:

\[
DEPTH = 2^{ADDR\_WIDTH} = 16
\]

Each FIFO can store up to 16 words of `DATA_WIDTH` bits. With the default `DATA_WIDTH = 8`, each FIFO stores up to 16 bytes.

---

## Parameters and Interfaces

### Top-level parameters

| Parameter | Default | Description |
|---|---:|---|
| `DATA_WIDTH` | 8 | Width of each FIFO/shift-register data word. |
| `FIFO_ADDR_WIDTH` | 4 | FIFO address width; depth is \(2^{FIFO\_ADDR\_WIDTH}\). |
| `COUNT_WIDTH` | 16 | Width of the requested transfer length and remaining-byte counter. |
| `DIV_WIDTH` | 16 | Width of the SPI clock divider input and internal divider counter. |

### Main top-level inputs

| Signal | Width | Description |
|---|---:|---|
| `clk` | 1 | System clock. |
| `rst_n` | 1 | Active-low asynchronous reset. |
| `start` | 1 | Requests a transaction. |
| `transfer_len` | `COUNT_WIDTH` | Number of bytes requested in the transaction. |
| `clk_div` | `DIV_WIDTH` | SPI clock divider setting. |
| `cpol` | 1 | SPI clock polarity. |
| `cpha` | 1 | SPI clock phase. |
| `tx_wr_en` | 1 | Requests a TX FIFO write. |
| `tx_data_in` | `DATA_WIDTH` | Parallel transmit data. |
| `rx_rd_en` | 1 | Requests an RX FIFO read. |
| `MISO` | 1 | Serial data input. |

### Main top-level outputs

| Signal | Width | Description |
|---|---:|---|
| `tx_full`, `tx_empty` | 1 each | TX FIFO status. |
| `rx_full`, `rx_empty` | 1 each | RX FIFO status. |
| `rx_data_out` | `DATA_WIDTH` | Registered RX FIFO read data. |
| `MOSI` | 1 | Serial data output. |
| `SCLK` | 1 | Generated SPI clock. |
| `CS_n` | 1 | Active-low slave select. |
| `busy` | 1 | Transaction active status. |
| `done` | 1 | Transaction completion pulse. |
| `tx_underrun` | 1 | Controller reports missing TX data. |
| `rx_overflow` | 1 | Controller reports that RX data could not be stored. |
| `tx_overflow` | 1 | TX FIFO write overflow indicator. |
| `tx_underflow` | 1 | TX FIFO read underflow indicator. |
| `rx_underflow` | 1 | RX FIFO read underflow indicator. |

The internal RX FIFO overflow output is connected to an internal top-level wire; the external `rx_overflow` output is the controller's transaction-level overflow indication.

---

## Simulation and Verification

The integrated design was simulated using the Xilinx Vivado Simulator (XSim), version 2014.2, from the VS Code terminal.

### Integrated testbench

The top-level testbench instantiates `spi_master_top` and exercises the reset, transmit FIFO, SPI transaction, receive FIFO, and error-status behaviour.

The loopback setup connects the master serial output to its serial input:

```verilog
assign MISO = MOSI;
```

This allows the transmitted serial data to be returned to the receive logic in simulation. It verifies the integrated transmit/receive path in the testbench; it is not a substitute for testing with a physical SPI slave.

### Test results

The recorded simulation log reported the following results:

| Test | Description | Result |
|---|---|---|
| 1 | Reset operation | PASS |
| 2 | TX FIFO write | PASS |
| 3 | SPI transaction | PASS |
| 4 | Transaction status | PASS |
| 5 | RX FIFO storage | PASS |
| 6 | First RX FIFO read | PASS |
| 7 | Second RX FIFO read | PASS |
| 8 | RX FIFO empty check | PASS |

**Received data from the recorded loopback test:**

| Byte | Expected / received |
|---|---|
| First byte | `0xA5` |
| Second byte | `0x3C` |

The testbench log reported:

```text
======================================
 ALL 8 TESTS COMPLETED SUCCESSFULLY
======================================
```

It also reported no unexpected errors and called `$finish` at 910 ns.

### Waveform inspection

The saved waveform configuration is intended to focus on the main interface and transaction signals:

- Clock and reset: `clk`, `rst_n`.
- SPI interface: `MOSI`, `MISO`, `SCLK`, `CS_n`.
- Transaction control: `start`, `busy`, `done`, `transfer_len`.
- FIFO interface: `tx_wr_en`, `tx_data_in`, `tx_fifo_rd_en`, `rx_fifo_wr_en`, `rx_rd_en`, `rx_data_out`.
- Error indicators: `tx_underrun`, `rx_overflow`, `tx_overflow`, `tx_underflow`, `rx_underflow`.

The waveform is useful for checking chip-select activity, serial clock pulses, serial data transitions, FIFO control events, and transaction completion.

---

## Running the Simulation

The commands below illustrate the command-line flow used with Vivado Simulator. Run them from the project root in a PowerShell terminal where the Vivado 2014.2 executables are available on `PATH`.

### 1. Compile the RTL

```powershell
xvlog rtl/tx_fifo.v rtl/rx_fifo.v rtl/spi_clock_gen.v rtl/spi_tx_shift.v rtl/spi_rx_shift.v rtl/spi_controller.v rtl/spi_master_top.v
```

### 2. Compile the integrated testbench

```powershell
xvlog tb/tb_spi_master_top.v
```

### 3. Elaborate with waveform debug information

```powershell
xelab tb_spi_master_top -s spi_master_sim -debug all
```

### 4. Run the simulation

```powershell
xsim spi_master_sim -runall
```

### 5. Open the waveform GUI

```powershell
xsim spi_master_sim -gui
```

In the simulator Tcl console, add the top-level signals or the selected internal signals as required. For example:

```tcl
add_wave -r /tb_spi_master_top/DUT/*
run all
```

The exact waveform configuration can then be saved from the simulator.

> The testbench source file should be present at `tb/tb_spi_master_top.v` for these commands to work. The simulation result documented above is the result reported by the completed run.

---

## Repository Structure

The intended project organization is:

```text
SPI_Master_FIFO/
│
├── rtl/
│   ├── tx_fifo.v
│   ├── rx_fifo.v
│   ├── spi_clock_gen.v
│   ├── spi_tx_shift.v
│   ├── spi_rx_shift.v
│   ├── spi_controller.v
│   └── spi_master_top.v
│
├── tb/
│   ├── tb_tx_fifo.v
│   └── tb_spi_master_top.v
│
├── sim/
│   ├── tx_fifo_sim.wcfg
│   └── spi_master_top_sim.wcfg
│
├── constraints/             # To be added for the selected FPGA board
│   └── spi_master_top.xdc
│
├── implementation/          # Synthesis/implementation reports to be added
│   └── reports/
│
└── README.md
```

The `constraints/` and `implementation/` directories are planned for the FPGA implementation phase. The XDC file must be created using the exact target board, FPGA package pinout, clock information, and I/O requirements; no board-specific pin assignments are assumed here.

---

## Current Limitations and Future Work

### Completed

- [x] TX FIFO RTL implementation.
- [x] TX FIFO functional verification.
- [x] RX FIFO RTL implementation.
- [x] SPI clock generator.
- [x] SPI transmit shift register.
- [x] SPI receive shift register.
- [x] SPI controller FSM.
- [x] Top-level module integration.
- [x] Integrated loopback testbench execution.
- [x] Eight integrated test cases passed.
- [x] Main waveform configuration prepared.

### Planned

- [ ] Review and verify all supported CPOL/CPHA modes with dedicated test cases.
- [ ] Add further corner-case tests for FIFO full/empty conditions and transaction errors.
- [ ] Select the target FPGA development board.
- [ ] Add board-specific XDC constraints.
- [ ] Run synthesis and inspect resource utilization.
- [ ] Run implementation and timing analysis.
- [ ] Generate the FPGA bitstream.
- [ ] Program the FPGA and verify the SPI signals on physical hardware.
- [ ] Test communication with an external SPI slave device.

---

## Tools and Technologies

- **HDL:** Verilog
- **Simulation:** Xilinx Vivado Simulator (XSim) 2014.2
- **Development environment:** Visual Studio Code
- **Command-line tools:** `xvlog`, `xelab`, `xsim`
- **Version control:** Git and GitHub
- **Waveform inspection:** Vivado waveform viewer

---

## Author and Project Information

**Project:** SPI Master with TX/RX FIFO  
**Design type:** Digital RTL design  
**Language:** Verilog  
**Verification status:** Integrated simulation — 8/8 tests passed  
**Hardware status:** FPGA implementation pending target-board selection

This project is developed as an RTL design and verification portfolio project, with an emphasis on modular architecture, synchronous FIFO design, serial communication, FSM-based control, and simulation-driven debugging.
