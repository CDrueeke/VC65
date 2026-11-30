<!-- SPDX-License-Identifier: MIT-0 -->
# 13 Memory layout and the limits of the debugger

German version: [../de/13-speicher-und-debugger.md](../de/13-speicher-und-debugger.md). Back to the [overview](README.md).

> **Status:** Everything here is based on the VC65 source code and on tests in the Xemu emulator. Nothing has been checked on a real MEGA65. Where something only follows from the design and was not tried, it says **"not checked"**.

This chapter explains which memory VC65 claims for itself, which memory your program gets, what you can and cannot do with it, and under which conditions the debugger works.

## The basic idea: bank 0 belongs to your program

The MEGA65 has 384 KB of main memory in six banks of 64 KB (bank 0 to 5) and, depending on the board revision, 8 MB of **attic RAM** (HyperRAM) at the 28-bit address `$0800_0000`. VC65 does **not** run in bank 0. At startup it copies itself to **bank 4** and works from there. Bank 0, in which BASIC and nearly all programs run, stays free for the program you are developing.

| Area | Owner | Note for your program |
|---|---|---|
| **Bank 0** `$0000–$1FFF` | KERNAL, BASIC and the bridge of VC65 with its buffers and base page | do not change, especially not `$1200–$1FFF` and `$1000–$101F` (see below) |
| **Bank 0** `$2000–$FFFF` | **your program** | load address at least `$2000`; below that the IDE does not start the program (`Load address below $2000`) |
| **Bank 1** `$1_0000–$1_FFFF` | free | VC65 does not use this bank |
| **Banks 2 and 3** `$2_0000–$3_FFFF` | ROM area of the MEGA65 | protected, leave alone |
| **Bank 4** `$4_0000–$4_FFFF` | **VC65** (program, overlays, screen of the editor and the debugger) | off limits |
| **Bank 5** `$5_0000–$5_FFFF` | **assembler** (working data: macros, error lists, hash table) | off limits |
| **Colour RAM** `$0FF8_0000 …` | editor (from `$0FF8_0000`) and debugger (from `$0FF8_1000`) | VC65 sets up the display state when the program starts; what the program writes to colour RAM afterwards does not survive the return to the IDE |
| **Attic** `$0800_0000 – $0872_FFFF`, `$0878_0000 – $0878_01FF` (VIC-IV state) and `$0878_1000 – $0878_22FF` | **VC65**: source copy, symbols, file table, editor text (768 KB), history, clipboard, output, line table, problems bar (`$0872_0000`), copy of overlay A | off limits |
| **Attic** `$0873_0000 – $0877_FFFF`, `$0878_0200 – $0878_0FFF` and from `$0878_2400` to `$087F_FFFF` | free (according to the sources) | not used by VC65; **not checked** |

### In detail: bank 0 below `$2000`

VC65 keeps a few important things there (in free gaps that the assembler used to need):

- `$1200–$12DF`: save area for the stack of your program while the debugger has it stopped.
- `$12E0–$12EE`: state cells of the trap (registers, program counter at the halt).
- `$1380–$13FF`: the **trap handler** that takes BRK and NMI.
- `$1500–$15FF`: save area for the zero page of your program at a halt.
- `$1800–$1EFF`: buffers of the IDE (for example the file buffer `fbuf` at `$1E00`).
- `$1F00–$1FFF`: the **base page of the IDE** (register B = `$1F`): the zero page of the IDE lives in bank 0. For KERNAL calls VC65 sets B to 0.
- `$1648–$17FF`: the **bridge**. It switches between the IDE mapping and the default mapping, calls KERNAL routines, starts your program and catches it again.
- `$1000–$101F`: the function key assignment of the KERNAL. VC65 changes it so that HELP and the F keys deliver their key codes, and restores it **before every program start**; your program therefore sees the KERNAL state.

If your program writes to `$1200–$1FFF`, it destroys the bridge, the trap handler or the debugger save areas. It can then **no longer be brought back into the IDE** (RESTORE, program end and breakpoints all go through this bridge).

### How VC65 switches the banks

For itself, VC65 uses the "IDE" mapping (MAP): the CPU addresses `$2000–$FFFF` point to **bank 4**, and input/output is hidden. Your program gets the **default mapping** (KERNAL ROM at `$E000`, bank 0 at `$0000–$FFFF`). The bridge in bank 0 is visible in both mappings and switches at the transitions (program start, breakpoint, RESTORE, return). That is why your program **must not rebuild the mapping of the low area**: if it moves the block `$0000–$1FFF` with `MAP`, the bridge is gone and VC65 loses control.

## What your program may do

- Use bank 0 and bank 1 completely, switch the **VIC-IV** completely (example: `prallball` with 640 × 400 and full-colour characters), SID, DMA (also for copying and filling in banks 0 and 1), CIA, joystick.
- Hide the KERNAL (`$01 = $35`, like `prallball`). A breakpoint in a test program with `$01 = $35` stopped in Xemu. RESTORE then works through a RAM NMI vector that VC65 sets.
- Install your own interrupt routines (IRQ). How the debugger deals with them is described in "When the debugger works".
- Load from and save to disk (KERNAL, drives 8 and 9).

## What does not work

- Overwrite **banks 4 and 5 and the attic of VC65** (see the table). The editor, the assembler or the symbol table would be damaged at once.
- Overwrite **bank 0 `$1200–$1FFF`** (bridge, trap, debugger save areas, buffers, base page of the IDE).
- Remap the memory view `$0000–$1FFF` with `MAP` (see above).
- Load a **program below `$2000`**: Ctrl+R reports `Load address below $2000`.
- Let the stack run into the bridge: the stack lives in bank 0 at `$0100–$01FF`, the bridge far above it; but a pointer or stack that writes across bank 0 on an error can hit it.
- Write to **banks 2 and 3**: that is the ROM area of the MEGA65.

> **Example:** A program that copies data from `$2000` to `$BFFF` is fine. One that clears the whole range `$0000–$FFFF` in bank 0 in a loop destroys the bridge and can no longer be interrupted.

## When the debugger works and when it does not

The debugger stops your program by writing a **BRK byte (`$00`)** into program memory at breakpoints. When it is hit, the BRK triggers the bridge through the **BRK vector of the KERNAL** (`$0316`); the bridge switches into the IDE, saves registers, zero page and stack and removes all BRKs again. Single stepping works without instruction emulation: the debugger determines the possible following instructions from the instruction at the program counter and sets **intermediate breakpoints** there. The emergency key (RESTORE) and NMI sources go through the NMI vector.

### It works if …

- the program runs in **bank 0 in RAM** (below `$C000`) and its instructions are in memory that the debugger can read and write;
- the **bridge and the trap are intact** (see "What does not work");
- the **KERNAL can serve the BRK path**, or the program runs in the default mapping; in Xemu a breakpoint also stopped with `$01 = $35`. **Not checked:** whether a program that sets its own vector at `$FFFE` in RAM can still be stopped;
- the program uses the stack and the zero page **within limits**: the debugger saves the stack from the stack pointer up to the stack depth of the session (at most 224 bytes) and the whole zero page.

### The debugger stops at …

- **breakpoints** (Ctrl+G) in lines with output, in the **main file**, up to 16 breakpoints;
- **single step, "over" and "go"**;
- **RESTORE**, also in the middle of an endless loop (`interrupted (emergency key)`).

### It does not work (or only partly) if …

- the program runs in the **ROM area from `$C000`**: no BRK can be inserted there. A `JSR` into it runs through; if the program counter is there, only "go" works, not "step".
- the breakpoint is in a **macro body** or in an **include file**: the line table applies to the main file only; output of macros and includes is assigned to the calling line.
- the **source line was changed**: breakpoints are addresses of the text assembled last; after a change VC65 clears them at the next assembly (`ide_asm`).
- the program contains a **real `BRK`**: it is skipped on "go".
- the program **destroys the stack or zero page** or overwrites the bridge (see above).
- the program changes the **screen or colour RAM** at places the debugger also uses (colour RAM from `$0FF8_1000`): after the halt the display is then no longer clean.

### Interrupts (IRQ and NMI)

- **Interrupts are disabled while stopped.** As long as the debugger has stopped your program, **your IRQ routine does not run either**. Music, raster bars and everything that lives on IRQs stand still during the halt.
- **On resume**, VC65 restores the status register of the program. If the program had enabled interrupts, they continue. An interrupt that **accumulated** during the halt (for example a raster interrupt) is served only now. Timers (CIA, raster) also keep running during the halt: the time between halt and "go" counts for your timers.
- **Single step and "over"** set intermediate breakpoints and let the program run until it hits one. If an **IRQ occurs in between**, your routine runs too. A "step" can therefore skip an interrupt routine that you do not see step by step. To go in, set a **breakpoint inside the routine**.
- **Breakpoints in an IRQ routine** should stop when the routine runs; the stack then shows return address and status register of the interrupted main program. **Not checked.**
- **NMI:** RESTORE is an NMI. Programs that use an NMI themselves (for example a CIA 2 source) and the debugger **share this vector**: VC65 sets its own NMI vector while the program runs. A program's own NMI operation is therefore **not covered**.
- The **BRK vector ($0316)** and the **NMI vector ($0318)** of the KERNAL are set to VC65 at program start and restored on return. If your program sets these vectors itself, that cancels the breakpoints or RESTORE.

> **Not checked:** the exact behaviour with your own IRQ and raster routines combined with breakpoints and single steps, and the behaviour on a real MEGA65. My attempts with my own IRQ test programs are not conclusive so far. If you debug a program with its own IRQ and see something unexpected, that is exactly the feedback this chapter is missing.

### Rules of thumb

1. Leave bank 0 below `$2000` and especially `$1200–$1FFF` alone.
2. Do not rebuild the memory with `MAP` while the debugger is supposed to run.
3. Programs with their own IRQ: set breakpoints **in** the routine, do not rely on single stepping.
4. If the program hangs, **RESTORE** helps; only if bridge or trap are destroyed, only a restart helps.
5. Set breakpoints again after every change of the text.
