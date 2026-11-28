# Electronic Mastermind Machine (FPGA / Verilog)

# Table of Contents
* [Introduction](#introduction)
* [Game Rules & Modes](#game-rules--modes)
  * [1. Two-Player Match Mode](#1-two-player-match-mode)
  * [2. Single-Player Bonus Mode (LFSR RNG)](#2-single-player-bonus-mode-lfsr-rng)
* [Hardware Architecture & Pin Mapping](#hardware-architecture--pin-mapping)
  * [1. Input Controls](#1-input-controls)
  * [2. 7-Segment Display (SSD) Conventions](#2-7-segment-display-ssd-conventions)
  * [3. 8-Bit LED Evaluation Feedback](#3-8-bit-led-evaluation-feedback)
  * [4. Character Encoding Table](#4-character-encoding-table)
* [Module Hierarchy & Design Details](#module-hierarchy--design-details)
* [Finite State Machine (FSM) Architecture](#finite-state-machine-fsm-architecture)
  * [1. State Definitions](#1-state-definitions)
  * [2. Execution & Turn Flow](#2-execution--turn-flow)
* [Clock Domains & Timing Strategy](#clock-domains--timing-strategy)
* [Repository Structure](#repository-structure)
* [Limitations & Possible Extensions](#limitations--possible-extensions)

---

# Introduction
This repository contains the complete Verilog HDL implementation of an **Electronic Mastermind Machine**, developed as the Term Project for **CS 303: Logic & Digital System Design** at Sabancı University (Fall 2025–2026) and deployed on the **Sipeed Tang Nano 9K** FPGA board.

Mastermind is a classic code-breaking logic game played between a **code-maker** (who defines a hidden 4-letter sequence) and a **code-breaker** (who attempts to deduce the exact sequence within a limited number of lives). In this hardware implementation, the entire game flow, turn management, input debouncing, pseudo-random secret generation, seven-segment multiplexing, and LED evaluation logic are synthesized directly into digital logic circuits without any microcontroller or soft-core processor.

---

# Game Rules & Modes

## 1. Two-Player Match Mode
When `sp_mode` (`SW3`) is `0`, the system operates in standard two-player competitive mode:
* **Match Format:** Best-of-three rounds (first player to reach **2 points** wins the match).
* **Role Selection & Swapping:** On the initial screen (`A-b`), whichever player presses their enter button first becomes the initial **code-maker** for Round 1. After each round concludes, the code-maker and code-breaker roles automatically swap.
* **Turn Isolation:** Once an active player is designated (`P-A` or `P-b`), all button presses from the inactive player are ignored until the turn transitions.
* **Lives & Scoring:**
  * The code-maker enters a 4-letter secret sequence from left to right (`AN3` to `AN0`).
  * The code-breaker has **3 lives** (`L-3`, `L-2`, `L-1`) per round to guess the secret sequence.
  * If the code-breaker guesses the exact 4-letter code within 3 attempts, they earn **1 point**.
  * If all 3 lives are exhausted without a match, the circuit reveals the secret code on the 7-segment displays for ~2 seconds and awards **1 point** to the code-maker.
* **Match Completion:** Once a player reaches 2 points, the final score is displayed while all 8 LEDs blink continuously until the active player presses their button to reset back to `A-b`.

## 2. Single-Player Bonus Mode (LFSR RNG)
When `sp_mode` (`SW3`) is turned ON (`1`) and Player A presses `enterA` (`BTN3`) at the start state:
* The circuit transitions into `gen_random` and samples 12 pseudo-random bits across 12 clock cycles from a 32-bit Linear Feedback Shift Register (`rng_module.v`) to construct a 4-letter secret code (`3 bits × 4 letters`).
* Player A acts as the **code-breaker** against the FPGA hardware for a single-round challenge with **3 lives**.
* Winning awards Player A `1-0`; failing reveals the machine-generated secret code before ending the game.

---

# Hardware Architecture & Pin Mapping
The design targets the **Sipeed Tang Nano 9K** FPGA board paired with an external I/O expansion board (4 push-buttons, 4 slide switches, 8 discrete LEDs, and a 4-digit multiplexed 7-segment display), mapped via `tangnano9k.cst`.

## 1. Input Controls
| Signal Name | Board Component | Function | Polarity / Notes |
| :--- | :--- | :--- | :--- |
| `clk` | On-board Oscillator | 27 MHz Master Clock | Drives `ssd` driver & `clk_divider` |
| `rst` | `BTN2` | Global Asynchronous Reset | Active-low (`~rst` resets FSM to `A-b`) |
| `enterA` | `BTN3` | Player A Enter / Confirm | Active-low physical button, debounced |
| `enterB` | `BTN0` | Player B Enter / Confirm | Active-low physical button, debounced |
| `letterIn[2:0]` | `SW2`, `SW1`, `SW0` | 3-bit Letter Selector | `SW2` = MSB, `SW0` = LSB |
| `sp_mode` | `SW3` | Single-Player Mode Toggle | `1` = Single-player vs. RNG, `0` = 2-Player |

## 2. 7-Segment Display (SSD) Conventions
The 4-digit common-anode/multiplexed display (`AN3` leftmost to `AN0` rightmost) communicates game state transitions to the players:

| Game Phase | `AN3` | `AN2` | `AN1` | `AN0` | Example / Meaning |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **Start Screen** | *Blank* | `A` | `-` | `b` | Ready for Player A or B to start |
| **Scoreboard** | *Blank* | `score_A` | `-` | `score_B` | Current match score (e.g., `0-0`, `1-0`, `2-1`) |
| **Active Player** | *Blank* | `P` | `-` | `A` / `b` | Announces whose turn it is (`P-A` or `P-b`) |
| **Remaining Lives** | *Blank* | `L` | `-` | `3`/`2`/`1` | Remaining attempts for code-breaker (`L-3`) |
| **Code-Maker Input** | `L0`/blank | `L1`/blank | `L2`/blank | `L3`/blank | Displays active letter; previous slots show `-` (e.g., `-L  `) |
| **Code-Breaker Input** | `G0` | `G1`/blank | `G2`/blank | `G3`/blank | Accumulates entered letters left-to-right (e.g., `ALE `) |
| **Secret Reveal** | `S0` | `S1` | `S2` | `S3` | Reveals the hidden 4-letter code if round is lost |

## 3. 8-Bit LED Evaluation Feedback
After the code-breaker confirms their 4th letter, the circuit holds in `wait_led_press` and drives `LEDX[7:0]` to evaluate each position independently (from `guess_1` on `LEDX[7:6]` down to `guess_4` on `LEDX[1:0]`):

| LED Pair Pattern (`xy`) | Visual State | Evaluation Meaning |
| :---: | :--- | :--- |
| **`11`** | Both LEDs ON | **Exact Match:** Correct letter in the exact right position. |
| **`01`** | One LED ON | **Misplaced Match:** Letter exists elsewhere in the secret code, wrong position. |
| **`00`** | Both LEDs OFF | **No Match:** Letter does not appear anywhere in the secret code. |
| **Blinking `11111111`** | All 8 LEDs Flashing | **Game Over:** Match completed (`show_last_score`). |

## 4. Character Encoding Table
`letter_decoder` maps the 3-bit switch input (`letterIn[2:0]`) to active-low 7-segment patterns (`gfedcba`):

| Binary (`SW2..SW0`) | Decimal | Displayed Character | Active-Low Segment Code (`7'b gfedcba`) |
| :---: | :---: | :---: | :---: |
| `000` | `3'd0` | `-` (Dash) | `7'b0111111` |
| `001` | `3'd1` | `A` | `7'b0001000` |
| `010` | `3'd2` | `C` | `7'b1000110` |
| `011` | `3'd3` | `E` | `7'b0000110` |
| `100` | `3'd4` | `F` | `7'b0001110` |
| `101` | `3'd5` | `H` | `7'b0001001` |
| `110` | `3'd6` | `L` | `7'b1000111` |
| `111` | `3'd7` | `U` | `7'b1000001` |

---

# Module Hierarchy & Design Details

```text
top_module.v
 ├── clk_divider.v        (27 MHz -> 50 Hz divided clock generation)
 ├── debouncer.v (x2)     (Push-button noise filtering & single-cycle rising-edge pulse)
 ├── mastermind.v         (Core 15-state FSM, score/life tracking, LED & SSD combinational logic)
 │    ├── timer_2sec      (100-cycle @ 50 Hz = 2.0s non-blocking state delay timer)
 │    ├── letter_decoder  (x9 combinational 3-bit to 7-segment decoders)
 │    ├── digit_decoder   (x3 combinational 2-bit score/life to 7-segment decoders)
 │    └── rng_module.v    (32-bit LFSR pseudo-random bit generator for single-player mode)
 └── ssd.v                (High-frequency 4-digit 7-segment time-multiplexing driver)
