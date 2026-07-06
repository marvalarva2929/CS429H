---
name: 10prog OOO Tinker CPU
description: Status and architecture notes for creating 10prog from 9prog
type: project
---

# 10prog OOO Processor Task

**Status**: Writing tinker.sv (main file)

## Key Files
- Source: /Users/joshv/CS429/9prog/tinker.sv (read and understood)
- Target: /Users/joshv/CS429/10prog/tinker.sv (to create)
- Testbench: /Users/joshv/CS429/10prog/test/tb_tinker.sv (to create)
- Directory structure already created (hdl/, sim/, test/, vvp/)

## Required Optimizations
1. Forwarding (CDB broadcasting)
2. Multi-issue (dual-issue dispatch)
3. OOO execution (Tomasulo's: ROB + RS + RAT)
4. Pipelined ALU (3 stages) and FPU (5 stages)
5. L/S queues (LSQ with store-to-load forwarding)
6. Deepening pipelines (ALU_LAT=3, FPU_LAT=5)
7. Branch prediction (2-bit BHT + BTB)
8. Register renaming (RAT + 64 physical regs)

## Architecture Parameters
- N_PHYS=64 physical registers (0-31 initially mapped, 32-63 free)
- ROB_SZ=32 entries
- INT_RS_SZ=8, FP_RS_SZ=8, LS_RS_SZ=8
- LSQ_SZ=8
- FBUF_SZ=16 (fetch buffer)
- BTB_SZ=16, BHT_SZ=16 (2-bit counters)
- ALU_LAT=3 pipeline stages
- FPU_LAT=5 pipeline stages

## Required Module Names/Signatures
- `tinker_core(input clk, input reset, output logic hlt)` - top-level
- `reg_file` - architectural reg file, same signature as 9prog's reg_file_module
- `memory_module` - same signature as 9prog
- `fpu_unit` - FP unit module, must be instantiated as instance name `fpu`

## Instruction Source Mapping (for RS dispatch)
- AND/OR/XOR/ADD/SUB/MUL/DIV/ADDF/SUBF/MULF/DIVF: src1=rs, src2=rt, dest=rd
- NOT/MOV1: src1=rs, dest=rd
- SHFTRI/SHFTLI/ADDI/SUBI/MOV2: src1=rd (rd is both src and dest), dest=rd
- SHFTR/SHFTL: src1=rs, src2=rt, dest=rd
- MOV (load): src1=rs (base), dest=rd
- MOV3 (store): src1=rd (base addr), src2=rs (data), no dest
- BR/BRR/CALL: src1=rd (target), no dest
- BRR2: no src (immediate only), no dest
- BRNZ: src1=rs (cond), src2=rd (target), no dest
- BRGT: src1=rs (cond1), src2=rt (cond2), src3=rd (target), no dest
- RETURN: src1=r31 (base), no dest
- PRIV: no src/dest (HALT)

## Key Design Decisions
- CALL/RETURN: serialized (stall dispatch until ROB empty for these instructions)
- Stores only write to memory at commit from ROB
- hlt signal set when PRIV(imm=0) commits from ROB
- Branch misprediction: flush ROB/RS, restore RAT from committed state
- Committed RAT maintained separately for rollback

**Why:** Assignment requires all optimizations; OOO with ROB is mandatory.
**How to apply:** Resume writing tinker.sv from scratch with these parameters.
