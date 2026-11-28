# Electronic Mastermind Machine (FPGA / Verilog)

## Table of Contents
* [Introduction](#introduction)
* [Motivation & Design Goals](#motivation--design-goals)
* [Hardware Platform & Pinout](#hardware-platform--pinout)
* [System Architecture](#system-architecture)
  * [1. Clock Domain & Debouncing](#1-clock-domain--debouncing)
  * [2. Finite State Machine (FSM)](#2-finite-state-machine-fsm)
  * [3. Single-Player Bonus Mode (LFSR RNG)](#3-single-player-bonus-mode-lfsr-rng)
* [Game Rules & Gameplay Flow](#game-rules--gameplay-flow)
  * [A. Two-Player Match Mode](#a-two-player-match-mode)
  * [B. Single-Player Mode (`SW3 = 1`)](#b-single-player-mode-sw3--1)
* [Input & Output Encoding](#input--output-encoding)
  * [1. 3-Bit Letter Encoding](#1-3-bit-letter-encoding)
  * [2. 7-Segment Display (SSD) States](#2-7-segment-display-ssd-states)
  * [3. 8-Bit LED Evaluation Feedback](#3-8-bit-led-evaluation-feedback)
* [Repository Structure](#repository-structure)
* [Limitations & Future Improvements](#limitations--future-improvements)

---

## Introduction
This project is a complete hardware implementation of the classic **Mastermind** code-breaking game written in **Verilog HDL** for **CS 303 (Logic & Digital System Design)** at Sabancı University (Fall 2025). Synthesized and demonstrated on a **Sipeed Tang Nano 9K** FPGA board, the design transforms physical push buttons, slide switches, 8 discrete LEDs, and a 4-digit 7-segment display (SSD) into an interactive digital game machine.

Unlike software implementations that rely on sequential CPU execution, every game rule—turn management, button debouncing, timed display transitions, exact/partial match evaluation, and pseudo-random secret generation—is realized purely through synchronous digital logic and combinational decoders.

---

## Motivation & Design Goals
Designing a multi-round interactive game directly on an FPGA presents fundamental digital design challenges that go beyond basic combinational circuits:
1. **Strict Turn Enforcement:** Preventing race conditions or unintended state transitions when the inactive player presses their button during another player's turn.
2. **Human-Scale Timing vs. MHz Clock:** Bridging a **27 MHz** crystal oscillator with human reaction times (2-second informational prompts and bounce-free button presses).
3. **Resource-Constrained Visual Feedback:** Communicating complex game states (scores, active player, remaining lives, sequential character entry, and positional match hints) using only four 7-segment digits and eight LEDs.
4. **Hardware Randomness:** Implementing a lightweight **32-bit Linear Feedback Shift Register (LFSR)** to enable a standalone single-player mode where the FPGA acts as the code-maker.

---

## Hardware Platform & Pinout
The system targets the **Sipeed Tang Nano 9K** development board equipped with an external 4-digit common-anode 7-segment display module, 4 push buttons, 4 slide switches, and 8 user LEDs.

| Hardware Interface | Board Signal | Verilog Port (`top_module`) | Function |
| :--- | :--- | :--- | :--- |
| **Oscillator** | 27 MHz Clock | `clk` | Drives SSD multiplexing and clock divider |
| **Push Button 2** | `BTN2` | `rst` | Active-low global asynchronous reset |
| **Push Button 3** | `BTN3` | `enterA` | Player A confirm / enter button |
| **Push Button 0** | `BTN0` | `enterB` | Player B confirm / enter button |
| **Slide Switches 2–0** | `SW2`, `SW1`, `SW0` | `letterIn[2:0]` | 3-bit letter selection (`SW0` = LSB) |
| **Slide Switch 3** | `SW3` | `sp_mode` | Mode selector (`0`: 2-Player, `1`: Single-Player) |
| **User LEDs 7–0** | `LD7`–`LD0` | `led[7:0]` | Positional match evaluation & game-over blink |
| **7-Segment Displays** | `AN3`–`AN0`, `a`–`p` | `an[3:0]`, `a_out`–`p_out` | 4-digit multiplexed character & score display |

---

## System Architecture

### 1. Clock Domain & Debouncing
* **Clock Division (`clk_divider.v`):** Divides the incoming **27 MHz** system clock down to a **50 Hz** clock (`divided_clk`) by toggling every `270,000` cycles. This slower clock governs the game FSM, 2-second timers (`target = 100` cycles at 50 Hz), and button debouncers.
* **Button Debouncing (`debouncer.v`):** Mechanical push buttons produce noisy voltage bounces upon press/release. Each player's button passes through a shift-register debouncer clocked at 50 Hz that outputs a clean, single-cycle rising-edge pulse (`clean_enterA`, `clean_enterB`).
* **Display Multiplexing (`ssd.v`):** Driven directly by the fast **27 MHz** clock so that the four 7-segment digits cycle rapidly without visible flicker.

### 2. Finite State Machine (FSM)
The core game logic in `mastermind.v` is structured as a **15-state synchronous FSM** with combinational output decoding for LEDs and SSDs:

| State Name | Encoding | Duration / Trigger | Description |
| :--- | :---: | :--- | :--- |
| `start_state` | `4'b0000` | Wait for `enterA` / `enterB` | Displays `A-b`. Selects code-maker and mode (`sp_mode`) |
| `gen_random` | `4'b1111` | 13 clock cycles | Samples 12 bits serially from `rng_module` to form a 4-letter secret |
| `show_score` | `4'b0001` | 2 seconds (`timer_2sec`) | Displays current match score (`score_A - score_B`) |
| `show_setter` | `4'b0010` | 2 seconds (`timer_2sec`) | Announces the code-maker (`P-A` or `P-b`) |
| `get_setter_inputs` | `4'b0011` | Maker button press | Captures each secret letter (`secret_1`..`secret_4`) left-to-right |
| `wait_release_setter` | `4'b0100` | Maker button release | Prevents accidental double-entry across consecutive digits |
| `show_breaker` | `4'b0101` | 2 seconds (`timer_2sec`) | Announces the code-breaker (`P-A` or `P-b`) |
| `show_lives` | `4'b0110` | 2 seconds (`timer_2sec`) | Displays remaining attempts (`L-3`, `L-2`, `L-1`) |
| `get_breaker_inputs` | `4'b0111` | Breaker button press | Captures each guessed letter (`guess_1`..`guess_4`) left-to-right |
| `wait_release_breaker`| `4'b1000` | Breaker button release | Ensures clean sequential entry of the 4-letter guess |
| `wait_led_press` | `4'b1001` | Breaker button press | Holds guess on SSDs and match hints on LEDs until acknowledged |
| `evaluate_game_andrelease`| `4'b1010` | Breaker button release | Updates scores, decrements lives, or triggers round/match end |
| `show_secret` | `4'b1011` | 2 seconds (`timer_2sec`) | Reveals the hidden 4-letter code if all 3 lives are exhausted |
| `show_last_score` | `4'b1101` | Wait for button press | Displays final score while blinking all 8 LEDs |
| `wait_release_restart`| `4'b1110` | Button release | Cleanly resets the FSM back to `start_state` for a new match |

### 3. Single-Player Bonus Mode (LFSR RNG)
When `SW3` (`sp_mode`) is set high before Player A starts the game, the machine acts as the code-maker:
* `rng_module.v` implements a **32-bit maximal-length LFSR** with feedback polynomial $x^{32} + x^{22} + x^2 + x + 1$ (`state[31] ^ state[21] ^ state[1] ^ state[0]`), shifting out one pseudo-random bit per clock cycle.
* In `gen_random`, the FSM collects 12 sequential bits over 12 clock cycles to populate the four 3-bit secret letters (`secret_1` through `secret_4`).

---

## Game Rules & Gameplay Flow

### A. Two-Player Match Mode (`SW3 = 0`)
1. **Role Selection:** On power-up or reset, the display reads `A-b`. Whichever player presses their button first (`BTN3` for A, `BTN0` for B) becomes the **Code-Maker** for Round 1.
2. **Secret Code Entry:** After showing the score (`0-0`) and active player (`P-A` or `P-b`) for 2 seconds each, the Code-Maker selects four letters one by one using `SW2:SW0`. During entry, only the currently active digit is shown on the SSD (e.g., `A***`, `-L**`, `--E*`, `---F`) so the opponent cannot read the full sequence at once. Inputs from the inactive player are ignored.
3. **Code Breaking:** The turn passes to the **Code-Breaker**, who gets **3 lives** (`L-3`). Unlike the Code-Maker, the Code-Breaker sees all previously entered letters simultaneously (`A***` $\rightarrow$ `AL**` $\rightarrow$ `ALE*` $\rightarrow$ `ALEF`).
4. **Evaluation & Scoring:** Once the 4th letter is entered, the 8 LEDs illuminate to show letter/position accuracy. Pressing the Code-Breaker's button advances the game:
   * **Exact Match:** Code-Breaker earns **1 point**.
   * **Mismatch with Lives Left:** Lives decrease by 1 (`L-2`, `L-1`) and the Code-Breaker tries again.
   * **Out of Lives:** Code-Maker earns **1 point**, and the secret code is revealed on the SSDs for 2 seconds.
5. **Best-of-Three Match:** Roles swap after every round. The first player to reach **2 points** wins the match, triggering blinking LEDs on the final score screen.

### B. Single-Player Mode (`SW3 = 1`)
* Player A presses `BTN3` to start.
* The FPGA generates a random 4-letter secret code via `rng_module`, skips the setter input states, and challenges Player A to break the code within **3 lives** in a single-round match.

---

## Input & Output Encoding

### 1. 3-Bit Letter Encoding
| Binary (`SW2 SW1 SW0`) | Decimal | Displayed Character | Active-Low 7-Segment (`gfedcba`) |
| :---: | :---: | :---: | :---: |
| `000` | `0` | `-` | `7'b0111111` |
| `001` | `1` | `A` | `7'b0001000` |
| `010` | `2` | `C` | `7'b1000110` |
| `011` | `3` | `E` | `7'b0000110` |
| `100` | `4` | `F` | `7'b0001110` |
| `101` | `5` | `H` | `7'b0001001` |
| `110` | `6` | `L` | `7'b1000111` |
| `111` | `7` | `U` | `7'b1000001` |

*(Note: `3'b000` corresponds to `-`, which is intended as an empty/dash symbol rather than a valid secret character in standard play.)*

### 2. 7-Segment Display (SSD) States
| Game Phase | `AN3` (Left) | `AN2` | `AN1` | `AN0` (Right) | Example |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Start Screen** | Blank | `A` | `-` | `b` | ` A-b` |
| **Score Screen** | Blank | `score_A` | `-` | `score_B` | ` 1-0` |
| **Active Player** | Blank | `P` | `-` | `A` / `b` | ` P-A` |
| **Remaining Lives** | Blank | `L` | `-` | `lives` | ` L-3` |
| **Setter Entry** | Active / `-` | Active / `-` | Active / `-` | Active / Blank | `-L  ` |
| **Breaker Entry & Reveal** | `char_1` | `char_2` | `char_3` | `char_4` | `ALEF` |

### 3. 8-Bit LED Evaluation Feedback
During `wait_led_press` and `evaluate_game_andrelease`, the 8 LEDs are grouped into four 2-bit pairs corresponding to each character position from left (`AN3`) to right (`AN0`):
* `LEDX[7:6]` $\rightarrow$ 1st letter (`guess_1`)
* `LEDX[5:4]` $\rightarrow$ 2nd letter (`guess_2`)
* `LEDX[3:2]` $\rightarrow$ 3rd letter (`guess_3`)
* `LEDX[1:0]` $\rightarrow$ 4th letter (`guess_4`)

| LED Pair State | Meaning |
| :---: | :--- |
| **`11`** (Both ON) | **Exact Match:** Correct letter in the exact right position. |
| **`01`** (Right ON) | **Partial Match:** Letter exists in the secret code, but in a different position. |
| **`00`** (Both OFF) | **No Match:** Letter does not appear anywhere in the secret code. |

---

## Repository Structure
```text
├── top_module.v      # Top-level hardware wrapper connecting clock, debouncers, FSM, and SSD driver
├── mastermind.v      # Core 15-state game FSM, LED/SSD logic, decoders, and 2-second timer
├── clk_divider.v     # 27 MHz to 50 Hz clock frequency divider
├── debouncer.v       # Push-button noise filter and single-cycle rising-edge detector
├── ssd.v             # 4-digit 7-segment display time-multiplexing driver
├── rng_module.v      # 32-bit LFSR pseudo-random bit generator for single-player mode
├── tangnano9k.cst    # Physical pin constraints for Sipeed Tang Nano 9K
└── README.md         # Project documentation
```

---

## Limitations & Future Improvements
1. **Duplicate Letter Handling in Partial Matches:** Currently, partial match checks (`guess_i == secret_j`) test membership across all positions without tracking whether a matching secret character has already been consumed by an exact match elsewhere in the guess. Implementing a frequency/used-flag mask would align duplicate-letter edge cases with official board-game rules.
2. **Input Restriction on `3'b000` (`-`):** Enforcing hardware-level rejection when `letterIn == 3'b000` during `get_setter_inputs` and `get_breaker_inputs` (and filtering `3'b000` outputs during `gen_random`) would prevent `-` from being selected as a secret or guessed character.
3. **Configurable Match Length & Timer:** Parameterizing the winning score threshold and 2-second display timer in `top_module` would allow faster automated testbench simulation without modifying internal module constants.
````[cite: 55, 66, 67, 68, 69, 70, 71]
