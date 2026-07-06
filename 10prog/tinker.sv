`timescale 1ns/1ps
// ============================================================================
// Tinker CPU Core — pipelined, with register renaming + reorder buffer
// Single-file version (all submodules inlined).
// Architecture adapted from reference implementation.
// ============================================================================

// ============================================================================
// reg_file — architectural register file (committed state only)
// Testbench accesses: dut.reg_file.registers[N]
// ============================================================================
module reg_file (
    input  clk,
    input  reset,
    input  [63:0] dataIn0,
    input  [4:0]  writeAddress0,
    input         writeEnable0,
    input  [63:0] dataIn1,
    input  [4:0]  writeAddress1,
    input         writeEnable1,
    input  [4:0]  readAddress1,  output [63:0] dataFromAddress1,
    input  [4:0]  readAddress2,  output [63:0] dataFromAddress2,
    input  [4:0]  readAddress3,  output [63:0] dataFromAddress3,
    input  [4:0]  readAddress4,  output [63:0] dataFromAddress4,
    input  [4:0]  readAddress5,  output [63:0] dataFromAddress5,
    input  [4:0]  readAddress6,  output [63:0] dataFromAddress6,
    input  [4:0]  readAddress7,  output [63:0] dataFromAddress7,
    output [63:0] sp_val
);
    localparam MEM_SIZE = 64'h80000;
    reg [63:0] registers [0:31];
    integer i;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            for (i = 0; i < 31; i = i + 1) registers[i] <= 64'h0;
            registers[31] <= MEM_SIZE;
        end else begin
            if (writeEnable0) registers[writeAddress0] <= dataIn0;
            if (writeEnable1) registers[writeAddress1] <= dataIn1;
        end
    end
    assign dataFromAddress1 = registers[readAddress1];
    assign dataFromAddress2 = registers[readAddress2];
    assign dataFromAddress3 = registers[readAddress3];
    assign dataFromAddress4 = registers[readAddress4];
    assign dataFromAddress5 = registers[readAddress5];
    assign dataFromAddress6 = registers[readAddress6];
    assign dataFromAddress7 = registers[readAddress7];
    assign sp_val = registers[31];
endmodule

// ============================================================================
// memory — 512 KB byte-addressable, 512-bit instruction fetch,
//          two 64-bit data ports.
// Testbench accesses: dut.memory.bytes[addr]
// NOTE: bytes are NOT zeroed on reset so testbench writes before reset persist.
// ============================================================================
module memory (
    input         clk,
    input         reset,
    input  [63:0] instrAddress,
    output [511:0] instrOut,
    input  [63:0] dataAddress0,
    input  [63:0] dataIn0,
    input         writeEnable0,
    output [63:0] dataOut0,
    input  [63:0] dataAddress1,
    input  [63:0] dataIn1,
    input         writeEnable1,
    output [63:0] dataOut1
);
    localparam MEM_SIZE = 64'h80000;
    reg [7:0] bytes [0:MEM_SIZE-1];

    genvar gi;
    generate
        for (gi = 0; gi < 16; gi = gi + 1) begin : fetch_words
            assign instrOut[gi*32 +: 32] = {
                bytes[instrAddress + gi*4 + 3],
                bytes[instrAddress + gi*4 + 2],
                bytes[instrAddress + gi*4 + 1],
                bytes[instrAddress + gi*4]
            };
        end
    endgenerate

    assign dataOut0 = {bytes[dataAddress0+7], bytes[dataAddress0+6],
                       bytes[dataAddress0+5], bytes[dataAddress0+4],
                       bytes[dataAddress0+3], bytes[dataAddress0+2],
                       bytes[dataAddress0+1], bytes[dataAddress0]};
    assign dataOut1 = {bytes[dataAddress1+7], bytes[dataAddress1+6],
                       bytes[dataAddress1+5], bytes[dataAddress1+4],
                       bytes[dataAddress1+3], bytes[dataAddress1+2],
                       bytes[dataAddress1+1], bytes[dataAddress1]};

    always @(posedge clk) begin
        if (writeEnable0) begin
            bytes[dataAddress0]   <= dataIn0[7:0];
            bytes[dataAddress0+1] <= dataIn0[15:8];
            bytes[dataAddress0+2] <= dataIn0[23:16];
            bytes[dataAddress0+3] <= dataIn0[31:24];
            bytes[dataAddress0+4] <= dataIn0[39:32];
            bytes[dataAddress0+5] <= dataIn0[47:40];
            bytes[dataAddress0+6] <= dataIn0[55:48];
            bytes[dataAddress0+7] <= dataIn0[63:56];
        end
        if (writeEnable1) begin
            bytes[dataAddress1]   <= dataIn1[7:0];
            bytes[dataAddress1+1] <= dataIn1[15:8];
            bytes[dataAddress1+2] <= dataIn1[23:16];
            bytes[dataAddress1+3] <= dataIn1[31:24];
            bytes[dataAddress1+4] <= dataIn1[39:32];
            bytes[dataAddress1+5] <= dataIn1[47:40];
            bytes[dataAddress1+6] <= dataIn1[55:48];
            bytes[dataAddress1+7] <= dataIn1[63:56];
        end
    end
endmodule

// ============================================================================
// alfpu — combinational ALU (integer + shift ops)
// ============================================================================
module alfpu (
    input  [4:0]  opcode,
    input  [63:0] rd_val,
    input  [63:0] rs_val,
    input  [63:0] rt_val,
    input  [11:0] literal,
    output reg [63:0] result,
    output reg        writeEnableFlag
);
    always @(*) begin
        result = 64'h0;
        writeEnableFlag = 1;
        case (opcode)
            5'h00: result = rs_val & rt_val;
            5'h01: result = rs_val | rt_val;
            5'h02: result = rs_val ^ rt_val;
            5'h03: result = ~rs_val;
            5'h04: result = rs_val >> rt_val;
            5'h06: result = rs_val << rt_val;
            5'h05: result = rd_val >> literal;
            5'h07: result = rd_val << literal;
            5'h19: result = rd_val + {{52{literal[11]}}, literal};
            5'h1b: result = rd_val - {{52{literal[11]}}, literal};
            5'h18: result = rs_val + rt_val;
            5'h1a: result = rs_val - rt_val;
            5'h1c: result = $signed(rs_val) * $signed(rt_val);
            5'h1d: result = $signed(rs_val) / $signed(rt_val);
            default: begin result = 64'h0; writeEnableFlag = 0; end
        endcase
    end
endmodule

// ============================================================================
// fpu — 2-stage pipelined IEEE 754 double-precision FPU
// Instance MUST be named "fpu" in tinker_core (per spec).
// ============================================================================
module fpu (
    input          clk,
    input          reset,
    input  [4:0]   opcode,
    input  [63:0]  rd_val,
    input  [63:0]  rs_val,
    input  [63:0]  rt_val,
    input  [11:0]  literal,
    input          valid_in,
    output [63:0]  result,
    output         writeEnableFlag,
    output         valid_out
);
    localparam [4:0] OP_ADDF = 5'h14;
    localparam [4:0] OP_SUBF = 5'h15;
    localparam [4:0] OP_MULF = 5'h16;
    localparam [4:0] OP_DIVF = 5'h17;

    wire        u_sign_a = rs_val[63];
    wire        u_sign_b = rt_val[63];
    wire [10:0] u_exp_a  = rs_val[62:52];
    wire [10:0] u_exp_b  = rt_val[62:52];
    wire [52:0] u_mant_a = (u_exp_a == 11'h0) ? {1'b0, rs_val[51:0]} : {1'b1, rs_val[51:0]};
    wire [52:0] u_mant_b = (u_exp_b == 11'h0) ? {1'b0, rt_val[51:0]} : {1'b1, rt_val[51:0]};

    reg [4:0]         s1_opcode;
    reg               s1_valid;
    reg               s1_sign_result;
    reg signed [12:0] s1_exp_result;
    reg [53:0]        s1_mant_big, s1_mant_small;
    reg               s1_effective_sub;
    reg [52:0]        s1_mant_a, s1_mant_b;

    reg [4:0]         s2_opcode;
    reg               s2_valid;
    reg               s2_sign_result;
    reg signed [12:0] s2_exp_result;
    reg [54:0]        s2_mant_add;
    reg [105:0]       s2_mant_mul;
    reg [53:0]        s2_mant_div;

    wire [105:0] div_full = {s1_mant_a, 53'h0} / {53'h0, s1_mant_b};

    reg [63:0] result_comb;
    assign valid_out       = s2_valid;
    assign writeEnableFlag = s2_valid;
    assign result          = result_comb;

    function [5:0] leading_one_pos53;
        input [52:0] v;
        integer loi;
        begin
            leading_one_pos53 = 6'h3F;
            for (loi = 52; loi >= 0; loi = loi - 1)
                if (v[loi] && (leading_one_pos53 == 6'h3F))
                    leading_one_pos53 = loi[5:0];
        end
    endfunction

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            s1_valid <= 1'b0;
            s2_valid <= 1'b0;
        end else begin
            s1_opcode <= opcode; s1_valid <= valid_in;
            s1_mant_a <= u_mant_a; s1_mant_b <= u_mant_b;
            case (opcode)
                OP_ADDF, OP_SUBF: begin
                    s1_effective_sub <= (opcode == OP_SUBF) ? (u_sign_a == u_sign_b)
                                                           : (u_sign_a != u_sign_b);
                    if (u_exp_a >= u_exp_b) begin
                        s1_exp_result  <= $signed({2'b0, u_exp_a});
                        s1_mant_big    <= {u_mant_a, 1'b0};
                        s1_mant_small  <= {u_mant_b, 1'b0} >> (u_exp_a - u_exp_b);
                        s1_sign_result <= u_sign_a;
                    end else begin
                        s1_exp_result  <= $signed({2'b0, u_exp_b});
                        s1_mant_big    <= {u_mant_b, 1'b0};
                        s1_mant_small  <= {u_mant_a, 1'b0} >> (u_exp_b - u_exp_a);
                        s1_sign_result <= u_sign_b ^ (opcode == OP_SUBF);
                    end
                end
                OP_MULF: begin
                    s1_exp_result  <= $signed({2'b0,u_exp_a})+$signed({2'b0,u_exp_b})-13'sd1023;
                    s1_sign_result <= u_sign_a ^ u_sign_b;
                    s1_effective_sub <= 1'b0;
                    s1_mant_big <= 54'h0; s1_mant_small <= 54'h0;
                end
                OP_DIVF: begin
                    s1_exp_result  <= $signed({2'b0,u_exp_a})-$signed({2'b0,u_exp_b})+13'sd1023;
                    s1_sign_result <= u_sign_a ^ u_sign_b;
                    s1_effective_sub <= 1'b0;
                    s1_mant_big <= 54'h0; s1_mant_small <= 54'h0;
                end
                default: begin
                    s1_exp_result <= 13'sd0; s1_sign_result <= 1'b0;
                    s1_effective_sub <= 1'b0;
                    s1_mant_big <= 54'h0; s1_mant_small <= 54'h0;
                end
            endcase

            s2_opcode <= s1_opcode; s2_valid <= s1_valid;
            s2_sign_result <= s1_sign_result; s2_exp_result <= s1_exp_result;
            case (s1_opcode)
                OP_ADDF, OP_SUBF: begin
                    if (!s1_effective_sub)
                        s2_mant_add <= {1'b0,s1_mant_big}+{1'b0,s1_mant_small};
                    else if (s1_mant_big >= s1_mant_small)
                        s2_mant_add <= {1'b0,s1_mant_big}-{1'b0,s1_mant_small};
                    else begin
                        s2_mant_add <= {1'b0,s1_mant_small}-{1'b0,s1_mant_big};
                        s2_sign_result <= ~s1_sign_result;
                    end
                end
                OP_MULF: s2_mant_mul <= s1_mant_a * s1_mant_b;
                OP_DIVF: begin
                    if (s1_mant_b==53'h0) s2_mant_div <= 54'h3FFFFFFFFFFFFF;
                    else                  s2_mant_div <= div_full[53:0];
                end
                default: begin s2_mant_add<=55'h0; s2_mant_mul<=106'h0; s2_mant_div<=54'h0; end
            endcase
        end
    end

    always @(*) begin : norm_round_pack
        reg signed [12:0] exp_norm;
        reg [52:0]        mant_norm;
        reg               sign_norm;
        reg [5:0]         lz_pos;
        sign_norm=s2_sign_result; exp_norm=13'sd0; mant_norm=53'h0; lz_pos=6'h0;
        case (s2_opcode)
            OP_ADDF, OP_SUBF: begin
                if (s2_mant_add[54]) begin
                    mant_norm=s2_mant_add[54:2]; exp_norm=s2_exp_result+13'sd1;
                end else if (s2_mant_add[53]) begin
                    mant_norm=s2_mant_add[53:1]; exp_norm=s2_exp_result;
                end else if (s2_mant_add[52:0]==53'h0) begin
                    mant_norm=53'h0; exp_norm=13'sd0;
                end else begin
                    lz_pos=leading_one_pos53(s2_mant_add[52:0]);
                    mant_norm=s2_mant_add[52:0]<<(6'd52-lz_pos);
                    exp_norm=s2_exp_result-13'sd1-$signed({7'b0,6'd52-lz_pos});
                end
            end
            OP_MULF: begin
                if (s2_mant_mul[105]) begin
                    mant_norm=s2_mant_mul[105:53]; exp_norm=s2_exp_result+13'sd1;
                end else begin
                    mant_norm=s2_mant_mul[104:52]; exp_norm=s2_exp_result;
                end
            end
            OP_DIVF: begin
                if (s2_mant_div[53]) begin
                    mant_norm=s2_mant_div[53:1]; exp_norm=s2_exp_result;
                end else begin
                    mant_norm=s2_mant_div[52:0]; exp_norm=s2_exp_result-13'sd1;
                end
            end
            default: begin mant_norm=53'h0; exp_norm=13'sd0; end
        endcase
        if ($signed(exp_norm) <= 13'sd0)
            result_comb = {sign_norm, 63'h0};
        else if ($signed(exp_norm) >= 13'sd2047)
            result_comb = {sign_norm, 11'h7FF, 52'h0};
        else
            result_comb = {sign_norm, exp_norm[10:0], mant_norm[51:0]};
    end
endmodule

// ============================================================================
// ls_unit — effective address calculation
// ============================================================================
module ls_unit (
    input  [4:0]  opcode,
    input  [63:0] base_val,
    input  [11:0] offset,
    output [63:0] eff_addr,
    output        is_load,
    output        is_store
);
    assign eff_addr = base_val + {{52{offset[11]}}, offset};
    assign is_load  = (opcode == 5'h10);
    assign is_store = (opcode == 5'h13);
endmodule

// ============================================================================
// instructionSetDecoder — combinational instruction decoder
// ============================================================================
module instructionSetDecoder (
    input  [31:0] instruction,
    output [4:0]  opcode,
    output [4:0]  rd,
    output [4:0]  rs1,
    output [4:0]  rs2,
    output [11:0] L
);
    assign opcode = instruction[31:27];
    assign rd     = instruction[26:22];
    assign rs1    = instruction[21:17];
    assign rs2    = instruction[16:12];
    assign L      = instruction[11:0];
endmodule

// ============================================================================
// phys_regfile — 64-entry physical register file with CDB bypass
// ============================================================================
module phys_regfile (
    input  clk, input  reset,
    input         alloc0_valid, input  [5:0] alloc0_idx,
    input         alloc1_valid, input  [5:0] alloc1_idx,
    input         cdb0_valid, input  [5:0] cdb0_idx, input [63:0] cdb0_val,
    input         cdb1_valid, input  [5:0] cdb1_idx, input [63:0] cdb1_val,
    input         cdb2_valid, input  [5:0] cdb2_idx, input [63:0] cdb2_val,
    input  [5:0]  r0_idx, r1_idx, r2_idx,
    input  [5:0]  r3_idx, r4_idx, r5_idx,
    output [63:0] r0_val, r1_val, r2_val,
    output [63:0] r3_val, r4_val, r5_val,
    output        r0_ready, r1_ready, r2_ready,
    output        r3_ready, r4_ready, r5_ready,
    input  [5:0]  rc_idx, output [63:0] rc_val
);
    localparam MEM_SIZE = 64'h80000;
    reg [63:0] values [0:63];
    reg        ready  [0:63];

`define PRF_BYP_VAL(IDX) \
    ((cdb0_valid&&cdb0_idx==(IDX))?cdb0_val: \
     (cdb1_valid&&cdb1_idx==(IDX))?cdb1_val: \
     (cdb2_valid&&cdb2_idx==(IDX))?cdb2_val:values[(IDX)])
`define PRF_BYP_RDY(IDX) \
    ((cdb0_valid&&cdb0_idx==(IDX))|| \
     (cdb1_valid&&cdb1_idx==(IDX))|| \
     (cdb2_valid&&cdb2_idx==(IDX))||ready[(IDX)])

    assign r0_val=`PRF_BYP_VAL(r0_idx); assign r1_val=`PRF_BYP_VAL(r1_idx);
    assign r2_val=`PRF_BYP_VAL(r2_idx); assign r3_val=`PRF_BYP_VAL(r3_idx);
    assign r4_val=`PRF_BYP_VAL(r4_idx); assign r5_val=`PRF_BYP_VAL(r5_idx);
    assign r0_ready=`PRF_BYP_RDY(r0_idx); assign r1_ready=`PRF_BYP_RDY(r1_idx);
    assign r2_ready=`PRF_BYP_RDY(r2_idx); assign r3_ready=`PRF_BYP_RDY(r3_idx);
    assign r4_ready=`PRF_BYP_RDY(r4_idx); assign r5_ready=`PRF_BYP_RDY(r5_idx);
    assign rc_val = values[rc_idx];

    integer pi;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            for (pi=0;pi<64;pi=pi+1) begin values[pi]<=64'h0; ready[pi]<=1'b1; end
            values[31] <= MEM_SIZE;
        end else begin
            if (alloc0_valid) ready[alloc0_idx] <= 1'b0;
            if (alloc1_valid) ready[alloc1_idx] <= 1'b0;
            if (cdb0_valid) begin values[cdb0_idx]<=cdb0_val; ready[cdb0_idx]<=1'b1; end
            if (cdb1_valid) begin values[cdb1_idx]<=cdb1_val; ready[cdb1_idx]<=1'b1; end
            if (cdb2_valid) begin values[cdb2_idx]<=cdb2_val; ready[cdb2_idx]<=1'b1; end
        end
    end
endmodule

// ============================================================================
// tinker_core — top-level pipelined OOO processor
// Implements: register renaming (RAT + 64 phys regs), ROB (16 entries),
//             store queue, dual-issue, BTB branch prediction, pipelined FPU.
// ============================================================================
module tinker_core (
    input  clk,
    input  reset,
    output logic hlt
);
    localparam N_ROB     = 16;
    localparam ROB_BITS  = 4;
    localparam N_PHYS    = 64;
    localparam PHYS_BITS = 6;
    localparam N_SQ      = 8;
    localparam SQ_BITS   = 3;
    localparam MEM_SIZE  = 64'h80000;
    localparam BTB_BITS     = 6;
    localparam BTB_SIZE     = 64;
    localparam BTB_TAG_BITS = 12;

    // ------------------------------------------------------------------
    // Memory
    // ------------------------------------------------------------------
    wire [63:0]  mem_instrAddress;
    wire [511:0] mem_instrOut;
    wire [63:0]  mem_dataAddress0, mem_dataAddress1;
    wire [63:0]  mem_dataIn0, mem_dataIn1;
    wire         mem_writeEnable0, mem_writeEnable1;
    wire [63:0]  mem_dataOut0, mem_dataOut1;

    memory memory (
        .clk(clk), .reset(reset),
        .instrAddress(mem_instrAddress), .instrOut(mem_instrOut),
        .dataAddress0(mem_dataAddress0), .dataIn0(mem_dataIn0),
        .writeEnable0(mem_writeEnable0), .dataOut0(mem_dataOut0),
        .dataAddress1(mem_dataAddress1), .dataIn1(mem_dataIn1),
        .writeEnable1(mem_writeEnable1), .dataOut1(mem_dataOut1)
    );

    // ------------------------------------------------------------------
    // Architectural register file (committed state only)
    // ------------------------------------------------------------------
    wire [63:0] arf_dataIn0, arf_dataIn1;
    wire [4:0]  arf_writeAddress0, arf_writeAddress1;
    wire        arf_writeEnable0, arf_writeEnable1;
    wire [4:0]  arf_readAddress1, arf_readAddress2, arf_readAddress3, arf_readAddress4;
    wire [4:0]  arf_readAddress5, arf_readAddress6, arf_readAddress7;
    wire [63:0] arf_val1, arf_val2, arf_val3, arf_val4;
    wire [63:0] arf_val5, arf_val6, arf_val7;
    wire [63:0] arf_sp;

    reg_file reg_file (
        .clk(clk), .reset(reset),
        .dataIn0(arf_dataIn0), .writeAddress0(arf_writeAddress0), .writeEnable0(arf_writeEnable0),
        .dataIn1(arf_dataIn1), .writeAddress1(arf_writeAddress1), .writeEnable1(arf_writeEnable1),
        .readAddress1(arf_readAddress1), .dataFromAddress1(arf_val1),
        .readAddress2(arf_readAddress2), .dataFromAddress2(arf_val2),
        .readAddress3(arf_readAddress3), .dataFromAddress3(arf_val3),
        .readAddress4(arf_readAddress4), .dataFromAddress4(arf_val4),
        .readAddress5(arf_readAddress5), .dataFromAddress5(arf_val5),
        .readAddress6(arf_readAddress6), .dataFromAddress6(arf_val6),
        .readAddress7(arf_readAddress7), .dataFromAddress7(arf_val7),
        .sp_val(arf_sp)
    );

    // ARF read port wiring (connected after decoder wires are declared below)
    wire [4:0] dec_rs1, dec_rs2, dec_rd;
    wire [4:0] dec_rs1_1, dec_rs2_1, dec_rd1;
    assign arf_readAddress1 = dec_rs1;
    assign arf_readAddress2 = dec_rs2;
    assign arf_readAddress3 = dec_rd;
    assign arf_readAddress4 = 5'd31;
    assign arf_readAddress5 = dec_rs1_1;
    assign arf_readAddress6 = dec_rs2_1;
    assign arf_readAddress7 = dec_rd1;

    // ------------------------------------------------------------------
    // Fetch + BTB
    // ------------------------------------------------------------------
    reg [63:0] PC;
    reg        halt_pending;
    wire       flush_pipeline;
    wire [63:0] flush_pc;

    assign mem_instrAddress = PC & 64'hFFFFFFFFFFFFFFC0;
    wire [31:0] fetched_instr_raw  = mem_instrOut[PC[5:2]*32 +: 32];
    wire        fetch_line_end     = (PC[5:2] == 4'hF);
    wire [31:0] fetched_instr_raw1 = fetch_line_end ? 32'h0
                                                    : mem_instrOut[(PC[5:2]+1)*32 +: 32];

    reg [63:0]             btb_target [0:BTB_SIZE-1];
    reg [BTB_TAG_BITS-1:0] btb_tag    [0:BTB_SIZE-1];
    reg                    btb_valid_r[0:BTB_SIZE-1];

    wire [BTB_BITS-1:0]     btb_idx0 = PC[BTB_BITS+1:2];
    wire [BTB_TAG_BITS-1:0] btb_tag0 = PC[BTB_BITS+1+BTB_TAG_BITS:BTB_BITS+2];
    wire                    btb_hit0 = btb_valid_r[btb_idx0] && (btb_tag[btb_idx0]==btb_tag0);
    wire [63:0]             btb_tgt0 = btb_target[btb_idx0];
    wire                    btb_taken0 = btb_hit0;
    wire [63:0]             pred_next_pc = btb_taken0 ? btb_tgt0 : (PC + 64'h4);

    wire [63:0]             pc4           = PC + 64'h4;
    wire [BTB_BITS-1:0]     btb_idx1      = pc4[BTB_BITS+1:2];
    wire [BTB_TAG_BITS-1:0] btb_tag1      = pc4[BTB_BITS+1+BTB_TAG_BITS:BTB_BITS+2];
    wire                    btb_hit1      = btb_valid_r[btb_idx1] && (btb_tag[btb_idx1]==btb_tag1);
    wire [63:0]             btb_tgt1      = btb_target[btb_idx1];
    wire                    btb_taken1    = btb_hit1;

    // IF/ID latch (2 slots)
    reg [31:0] ifid_instr,  ifid_instr1;
    reg [63:0] ifid_pc,     ifid_pc1;
    reg        ifid_valid,  ifid_valid1;
    reg        ifid_pred_taken,  ifid_pred_taken1;
    reg [63:0] ifid_pred_target, ifid_pred_target1;

    // ------------------------------------------------------------------
    // Decoders
    // ------------------------------------------------------------------
    wire [4:0]  dec_opcode;
    wire [11:0] dec_L;
    instructionSetDecoder decoder (
        .instruction(ifid_instr),
        .opcode(dec_opcode), .rd(dec_rd), .rs1(dec_rs1), .rs2(dec_rs2), .L(dec_L)
    );
    wire [4:0]  dec_opcode1;
    wire [11:0] dec_L1;
    instructionSetDecoder decoder1 (
        .instruction(ifid_instr1),
        .opcode(dec_opcode1), .rd(dec_rd1), .rs1(dec_rs1_1), .rs2(dec_rs2_1), .L(dec_L1)
    );

    // ------------------------------------------------------------------
    // Opcode classification functions
    // ------------------------------------------------------------------
    function is_slot1_eligible_f;
        input [4:0] op;
        begin
            is_slot1_eligible_f =
                (op <= 5'h07) || (op == 5'h11) || (op == 5'h12) ||
                (op >= 5'h18 && op <= 5'h1d);
        end
    endfunction
    function is_fpu_op_f;    input [4:0] op; begin is_fpu_op_f    = (op >= 5'h14 && op <= 5'h17); end endfunction
    function is_load_op_f;   input [4:0] op; begin is_load_op_f   = (op == 5'h10); end endfunction
    function is_store_op_f;  input [4:0] op; begin is_store_op_f  = (op == 5'h13); end endfunction
    function is_call_f;      input [4:0] op; begin is_call_f      = (op == 5'h0c); end endfunction
    function is_return_f;    input [4:0] op; begin is_return_f    = (op == 5'h0d); end endfunction
    function is_branch_op_f; input [4:0] op; begin is_branch_op_f = (op >= 5'h08 && op <= 5'h0e); end endfunction
    function is_halt_f;
        input [4:0] op; input [11:0] L;
        begin is_halt_f = (op == 5'h0f) && (L == 12'h0); end
    endfunction
    function is_mov_reg_f; input [4:0] op; begin is_mov_reg_f = (op == 5'h11); end endfunction
    function is_mov_lit_f; input [4:0] op; begin is_mov_lit_f = (op == 5'h12); end endfunction
    function writes_reg_f;
        input [4:0] op;
        begin
            writes_reg_f = (op <= 5'h07) || (op == 5'h11) || (op == 5'h12) ||
                           (op >= 5'h18 && op <= 5'h1d) || is_fpu_op_f(op) || is_load_op_f(op);
        end
    endfunction
    function needs_rd_read_f;
        input [4:0] op;
        begin
            needs_rd_read_f = (op==5'h05)||(op==5'h07)||(op==5'h12)||(op==5'h19)||(op==5'h1b);
        end
    endfunction

    // ------------------------------------------------------------------
    // RAT + free list (circular queue)
    // ------------------------------------------------------------------
    reg [PHYS_BITS-1:0] rat      [0:31];
    reg [PHYS_BITS-1:0] arch_rat [0:31];
    reg [PHYS_BITS-1:0] free_list[0:N_PHYS-1];
    reg [6:0] free_head, free_tail, free_count;

    wire [PHYS_BITS-1:0] new_phys_alloc  = free_list[free_head[5:0]];
    wire [PHYS_BITS-1:0] new_phys_alloc1; // assigned after id_dispatch/slot0_writes_f declared

    // ------------------------------------------------------------------
    // Physical register file
    // ------------------------------------------------------------------
    reg         prf_alloc0_valid; reg [PHYS_BITS-1:0] prf_alloc0_idx;
    reg         prf_alloc1_valid; reg [PHYS_BITS-1:0] prf_alloc1_idx;
    reg [PHYS_BITS-1:0] prf_r0_idx,prf_r1_idx,prf_r2_idx;
    reg [PHYS_BITS-1:0] prf_r3_idx,prf_r4_idx,prf_r5_idx;
    reg [PHYS_BITS-1:0] prf_rc_idx;
    wire [63:0] prf_r0_val,prf_r1_val,prf_r2_val,prf_rc_val;
    wire [63:0] prf_r3_val,prf_r4_val,prf_r5_val;
    wire prf_r0_rdy,prf_r1_rdy,prf_r2_rdy;
    wire prf_r3_rdy,prf_r4_rdy,prf_r5_rdy;

    wire        cdb0_valid_w; wire [PHYS_BITS-1:0] cdb0_idx_w; wire [63:0] cdb0_val_w;
    wire        cdb1_valid_w; wire [PHYS_BITS-1:0] cdb1_idx_w; wire [63:0] cdb1_val_w;
    wire        cdb2_valid_w; wire [PHYS_BITS-1:0] cdb2_idx_w; wire [63:0] cdb2_val_w;

    phys_regfile prf (
        .clk(clk), .reset(reset),
        .alloc0_valid(prf_alloc0_valid), .alloc0_idx(prf_alloc0_idx),
        .alloc1_valid(prf_alloc1_valid), .alloc1_idx(prf_alloc1_idx),
        .cdb0_valid(cdb0_valid_w), .cdb0_idx(cdb0_idx_w), .cdb0_val(cdb0_val_w),
        .cdb1_valid(cdb1_valid_w), .cdb1_idx(cdb1_idx_w), .cdb1_val(cdb1_val_w),
        .cdb2_valid(cdb2_valid_w), .cdb2_idx(cdb2_idx_w), .cdb2_val(cdb2_val_w),
        .r0_idx(prf_r0_idx),.r1_idx(prf_r1_idx),.r2_idx(prf_r2_idx),
        .r3_idx(prf_r3_idx),.r4_idx(prf_r4_idx),.r5_idx(prf_r5_idx),
        .r0_val(prf_r0_val),.r1_val(prf_r1_val),.r2_val(prf_r2_val),
        .r3_val(prf_r3_val),.r4_val(prf_r4_val),.r5_val(prf_r5_val),
        .r0_ready(prf_r0_rdy),.r1_ready(prf_r1_rdy),.r2_ready(prf_r2_rdy),
        .r3_ready(prf_r3_rdy),.r4_ready(prf_r4_rdy),.r5_ready(prf_r5_rdy),
        .rc_idx(prf_rc_idx), .rc_val(prf_rc_val)
    );

    // ------------------------------------------------------------------
    // ROB
    // ------------------------------------------------------------------
    reg                 rob_valid    [0:N_ROB-1];
    reg                 rob_done     [0:N_ROB-1];
    reg [4:0]           rob_opcode   [0:N_ROB-1];
    reg [11:0]          rob_L        [0:N_ROB-1];
    reg [4:0]           rob_arch_rd  [0:N_ROB-1];
    reg                 rob_writes   [0:N_ROB-1];
    reg [PHYS_BITS-1:0] rob_new_phys [0:N_ROB-1];
    reg [PHYS_BITS-1:0] rob_old_phys [0:N_ROB-1];
    reg                 rob_is_store [0:N_ROB-1];
    reg                 rob_is_call  [0:N_ROB-1];
    reg                 rob_is_return[0:N_ROB-1];
    reg                 rob_is_branch[0:N_ROB-1];
    reg                 rob_is_halt  [0:N_ROB-1];
    reg                 rob_br_taken [0:N_ROB-1];
    reg [63:0]          rob_br_target[0:N_ROB-1];
    reg                 rob_br_mispr [0:N_ROB-1];
    reg [63:0]          rob_pc       [0:N_ROB-1];
    reg [SQ_BITS-1:0]   rob_sq_idx   [0:N_ROB-1];
    reg [63:0]          rob_result   [0:N_ROB-1];
    reg [ROB_BITS-1:0]  rob_head, rob_tail;
    reg [ROB_BITS:0]    rob_count;

    // ------------------------------------------------------------------
    // Store Queue
    // ------------------------------------------------------------------
    reg                sq_valid    [0:N_SQ-1];
    reg                sq_addr_rdy [0:N_SQ-1];
    reg                sq_committed[0:N_SQ-1];
    reg                sq_written  [0:N_SQ-1];
    reg [63:0]         sq_addr     [0:N_SQ-1];
    reg [63:0]         sq_data     [0:N_SQ-1];
    reg [ROB_BITS-1:0] sq_rob      [0:N_SQ-1];
    reg [SQ_BITS:0]    sq_head, sq_tail;
    reg [SQ_BITS+1:0]  sq_count;

    // ------------------------------------------------------------------
    // Pipeline latches: slot 0
    // ------------------------------------------------------------------
    reg                 idex_valid, exmem_valid, memwb_valid;
    reg [4:0]           idex_opcode, exmem_opcode, memwb_opcode;
    reg [4:0]           idex_arch_rd;
    reg [11:0]          idex_L, exmem_L;
    reg [63:0]          idex_pc, exmem_pc;
    reg                 idex_writes, exmem_writes, memwb_writes;
    reg [PHYS_BITS-1:0] idex_dest_phys, exmem_dest_phys, memwb_dest_phys;
    reg [ROB_BITS-1:0]  idex_rob_idx,   exmem_rob_idx,   memwb_rob_idx;
    reg [SQ_BITS-1:0]   idex_sq_idx, exmem_sq_idx;
    reg                 idex_is_store, idex_is_load, idex_is_call, idex_is_return, idex_is_branch, idex_is_halt;
    reg                 exmem_is_load, exmem_is_store, exmem_is_branch;
    reg                 exmem_is_call, exmem_is_return, exmem_is_halt;
    reg [63:0]          idex_rd_val, idex_rs1_val, idex_rs2_val;
    reg [63:0]          exmem_alu_result, exmem_eff_addr, exmem_store_data;
    reg                 exmem_br_taken; reg [63:0] exmem_br_target;
    reg                 exmem_pred_taken; reg [63:0] exmem_pred_target;
    reg                 idex_pred_taken; reg [63:0] idex_pred_target;
    reg                 memwb_is_branch, memwb_is_halt, memwb_is_return;
    reg                 memwb_br_taken, memwb_br_mispr; reg [63:0] memwb_br_target;
    reg [63:0]          memwb_result;

    // Pipeline latches: slot 1
    reg                 idex1_valid, exmem1_valid, memwb1_valid;
    reg [4:0]           idex1_opcode, exmem1_opcode;
    reg [4:0]           idex1_arch_rd;
    reg [11:0]          idex1_L;
    reg                 idex1_writes, exmem1_writes, memwb1_writes;
    reg [PHYS_BITS-1:0] idex1_dest_phys, exmem1_dest_phys, memwb1_dest_phys;
    reg [ROB_BITS-1:0]  idex1_rob_idx,   exmem1_rob_idx,   memwb1_rob_idx;
    reg [63:0]          idex1_rd_val, idex1_rs1_val, idex1_rs2_val;
    reg [63:0]          exmem1_alu_result, memwb1_result;

    // ------------------------------------------------------------------
    // ALU units
    // ------------------------------------------------------------------
    wire [63:0] alu0_result; wire alu0_wef;
    alfpu alu0 (.opcode(idex_opcode), .rd_val(idex_rd_val),
                .rs_val(idex_rs1_val), .rt_val(idex_rs2_val), .literal(idex_L),
                .result(alu0_result), .writeEnableFlag(alu0_wef));
    wire [63:0] alu1_result; wire alu1_wef;
    alfpu alu1 (.opcode(idex1_opcode), .rd_val(idex1_rd_val),
                .rs_val(idex1_rs1_val), .rt_val(idex1_rs2_val), .literal(idex1_L),
                .result(alu1_result), .writeEnableFlag(alu1_wef));

    // LS unit
    wire [63:0] ls0_base = (idex_opcode == 5'h13) ? idex_rd_val : idex_rs1_val;
    wire [63:0] ls0_eff_addr; wire ls0_is_load, ls0_is_store;
    ls_unit ls0 (.opcode(idex_opcode), .base_val(ls0_base), .offset(idex_L),
                 .eff_addr(ls0_eff_addr), .is_load(ls0_is_load), .is_store(ls0_is_store));

    // ------------------------------------------------------------------
    // Branch resolution (combinational)
    // ------------------------------------------------------------------
    reg [63:0] branch_target; reg branch_taken;
    always @(*) begin
        branch_target = 64'h0; branch_taken = 0;
        case (idex_opcode)
            5'h08: begin branch_target = idex_rd_val;                            branch_taken = 1; end
            5'h09: begin branch_target = idex_pc + idex_rd_val;                 branch_taken = 1; end
            5'h0a: begin branch_target = idex_pc + {{52{idex_L[11]}},idex_L};   branch_taken = 1; end
            5'h0b: begin branch_target = idex_rd_val; branch_taken = (idex_rs1_val != 64'h0); end
            5'h0c: begin branch_target = idex_rd_val;                            branch_taken = 1; end
            5'h0d: begin branch_taken = 1; end
            5'h0e: begin branch_target = idex_rd_val;
                         branch_taken = ($signed(idex_rs1_val) > $signed(idex_rs2_val)); end
            default: ;
        endcase
    end

    // FPU output wires declared here (FPU instance placed later after eff_*_val/id_dispatch declared)
    wire [63:0] fpu_result_w;
    wire        fpu_wef_w, fpu_valid_out_w;

    // EX result mux
    wire [63:0] mov_reg_res  = idex_rs1_val;
    wire [63:0] mov_lit_res  = (idex_rd_val & 64'hFFFFFFFFFFFFF000) | {52'h0, idex_L};
    wire [63:0] ex_result    = is_fpu_op_f(idex_opcode)  ? fpu_result_w :
                               is_mov_reg_f(idex_opcode) ? mov_reg_res  :
                               is_mov_lit_f(idex_opcode) ? mov_lit_res  : alu0_result;
    wire [63:0] mov_reg_res1 = idex1_rs1_val;
    wire [63:0] mov_lit_res1 = (idex1_rd_val & 64'hFFFFFFFFFFFFF000) | {52'h0, idex1_L};
    wire [63:0] ex_result1   = is_mov_reg_f(idex1_opcode) ? mov_reg_res1 :
                               is_mov_lit_f(idex1_opcode) ? mov_lit_res1 : alu1_result;

    // ------------------------------------------------------------------
    // Dispatch / stall logic
    // ------------------------------------------------------------------
    wire rob_full = (rob_count == N_ROB[ROB_BITS:0]);
    wire id_cannot_dispatch = rob_full
        || (writes_reg_f(dec_opcode) && free_count == 7'd0)
        || ((is_store_op_f(dec_opcode) || is_call_f(dec_opcode)) && (sq_count == N_SQ[SQ_BITS+1:0]));

    wire reads_rd_src  = needs_rd_read_f(dec_opcode) ||
                         is_branch_op_f(dec_opcode) || is_call_f(dec_opcode) || is_store_op_f(dec_opcode);
    wire reads_rs1_src =
        (dec_opcode==5'h00)||(dec_opcode==5'h01)||(dec_opcode==5'h02)||(dec_opcode==5'h03)||
        (dec_opcode==5'h04)||(dec_opcode==5'h06)||(dec_opcode==5'h11)||
        (dec_opcode==5'h18)||(dec_opcode==5'h1a)||(dec_opcode==5'h1c)||(dec_opcode==5'h1d)||
        is_fpu_op_f(dec_opcode)||is_load_op_f(dec_opcode)||is_store_op_f(dec_opcode)||
        (dec_opcode==5'h0b)||(dec_opcode==5'h0e);
    wire reads_rs2_src =
        (dec_opcode==5'h00)||(dec_opcode==5'h01)||(dec_opcode==5'h02)||
        (dec_opcode==5'h04)||(dec_opcode==5'h06)||
        (dec_opcode==5'h18)||(dec_opcode==5'h1a)||(dec_opcode==5'h1c)||(dec_opcode==5'h1d)||
        is_fpu_op_f(dec_opcode)||(dec_opcode==5'h0e);

    wire [PHYS_BITS-1:0] src_rd_phys  = rat[dec_rd];
    wire [PHYS_BITS-1:0] src_rs1_phys = rat[dec_rs1];
    wire [PHYS_BITS-1:0] src_rs2_phys = rat[dec_rs2];
    wire rd_bypass_arf  = (src_rd_phys  == {1'b0, dec_rd});
    wire rs1_bypass_arf = (src_rs1_phys == {1'b0, dec_rs1});
    wire rs2_bypass_arf = (src_rs2_phys == {1'b0, dec_rs2});

    wire ex_fwd_can          = idex_valid && idex_writes && !is_fpu_op_f(idex_opcode) && !idex_is_load;
    wire mem_fwd_can_nonload = exmem_valid && exmem_writes && !exmem_is_load;
    wire mem_fwd_can_load    = exmem_valid && exmem_writes &&  exmem_is_load;

    wire rd_fwd_ex   = ex_fwd_can          && (idex_dest_phys  == src_rd_phys);
    wire rd_fwd_mem  = mem_fwd_can_nonload && (exmem_dest_phys == src_rd_phys);
    wire rd_fwd_mld  = mem_fwd_can_load    && (exmem_dest_phys == src_rd_phys);
    wire rs1_fwd_ex  = ex_fwd_can          && (idex_dest_phys  == src_rs1_phys);
    wire rs1_fwd_mem = mem_fwd_can_nonload && (exmem_dest_phys == src_rs1_phys);
    wire rs1_fwd_mld = mem_fwd_can_load    && (exmem_dest_phys == src_rs1_phys);
    wire rs2_fwd_ex  = ex_fwd_can          && (idex_dest_phys  == src_rs2_phys);
    wire rs2_fwd_mem = mem_fwd_can_nonload && (exmem_dest_phys == src_rs2_phys);
    wire rs2_fwd_mld = mem_fwd_can_load    && (exmem_dest_phys == src_rs2_phys);

    // sq_fwd regs declared here so eff_*_val assignments below can reference them
    // (driven by always@(*) block later in file - iverilog requires decl before use in assign)
    reg [63:0]         sq_fwd_data;
    reg                sq_fwd_hit;
    reg [ROB_BITS-1:0] sq_fwd_rob;
    integer sfk;

    wire [63:0] eff_rd_val  = rd_bypass_arf  ? arf_val3 : rd_fwd_ex  ? ex_result :
                              rd_fwd_mem      ? exmem_alu_result :
                              rd_fwd_mld      ? (sq_fwd_hit ? sq_fwd_data : mem_dataOut1) : prf_r0_val;
    wire [63:0] eff_rs1_val = rs1_bypass_arf ? arf_val1 : rs1_fwd_ex ? ex_result :
                              rs1_fwd_mem     ? exmem_alu_result :
                              rs1_fwd_mld     ? (sq_fwd_hit ? sq_fwd_data : mem_dataOut1) : prf_r1_val;
    wire [63:0] eff_rs2_val = rs2_bypass_arf ? arf_val2 : rs2_fwd_ex ? ex_result :
                              rs2_fwd_mem     ? exmem_alu_result :
                              rs2_fwd_mld     ? (sq_fwd_hit ? sq_fwd_data : mem_dataOut1) : prf_r2_val;

    wire eff_rd_rdy  = rd_bypass_arf  || rd_fwd_ex  || rd_fwd_mem  || rd_fwd_mld  || prf_r0_rdy;
    wire eff_rs1_rdy = rs1_bypass_arf || rs1_fwd_ex || rs1_fwd_mem || rs1_fwd_mld || prf_r1_rdy;
    wire eff_rs2_rdy = rs2_bypass_arf || rs2_fwd_ex || rs2_fwd_mem || rs2_fwd_mld || prf_r2_rdy;

    wire src_stall = (reads_rd_src  && !eff_rd_rdy) ||
                     (reads_rs1_src && !eff_rs1_rdy) ||
                     (reads_rs2_src && !eff_rs2_rdy);
    wire id_dispatch = ifid_valid && !id_cannot_dispatch && !halt_pending && !src_stall;

    // Slot-1 sources
    wire [PHYS_BITS-1:0] src_rd_phys1  = rat[dec_rd1];
    wire [PHYS_BITS-1:0] src_rs1_phys1 = rat[dec_rs1_1];
    wire [PHYS_BITS-1:0] src_rs2_phys1 = rat[dec_rs2_1];
    wire rd_bypass_arf1  = (src_rd_phys1  == {1'b0, dec_rd1});
    wire rs1_bypass_arf1 = (src_rs1_phys1 == {1'b0, dec_rs1_1});
    wire rs2_bypass_arf1 = (src_rs2_phys1 == {1'b0, dec_rs2_1});
    wire rd_fwd_ex1   = ex_fwd_can          && (idex_dest_phys  == src_rd_phys1);
    wire rd_fwd_mem1  = mem_fwd_can_nonload && (exmem_dest_phys == src_rd_phys1);
    wire rd_fwd_mld1  = mem_fwd_can_load    && (exmem_dest_phys == src_rd_phys1);
    wire rs1_fwd_ex1  = ex_fwd_can          && (idex_dest_phys  == src_rs1_phys1);
    wire rs1_fwd_mem1 = mem_fwd_can_nonload && (exmem_dest_phys == src_rs1_phys1);
    wire rs1_fwd_mld1 = mem_fwd_can_load    && (exmem_dest_phys == src_rs1_phys1);
    wire rs2_fwd_ex1  = ex_fwd_can          && (idex_dest_phys  == src_rs2_phys1);
    wire rs2_fwd_mem1 = mem_fwd_can_nonload && (exmem_dest_phys == src_rs2_phys1);
    wire rs2_fwd_mld1 = mem_fwd_can_load    && (exmem_dest_phys == src_rs2_phys1);

    wire [63:0] eff_rd_val1  = rd_bypass_arf1  ? arf_val7 : rd_fwd_ex1  ? ex_result :
                               rd_fwd_mem1      ? exmem_alu_result :
                               rd_fwd_mld1      ? (sq_fwd_hit ? sq_fwd_data : mem_dataOut1) : prf_r3_val;
    wire [63:0] eff_rs1_val1 = rs1_bypass_arf1 ? arf_val5 : rs1_fwd_ex1 ? ex_result :
                               rs1_fwd_mem1     ? exmem_alu_result :
                               rs1_fwd_mld1     ? (sq_fwd_hit ? sq_fwd_data : mem_dataOut1) : prf_r4_val;
    wire [63:0] eff_rs2_val1 = rs2_bypass_arf1 ? arf_val6 : rs2_fwd_ex1 ? ex_result :
                               rs2_fwd_mem1     ? exmem_alu_result :
                               rs2_fwd_mld1     ? (sq_fwd_hit ? sq_fwd_data : mem_dataOut1) : prf_r5_val;
    wire eff_rd_rdy1  = rd_bypass_arf1  || rd_fwd_ex1  || rd_fwd_mem1  || rd_fwd_mld1  || prf_r3_rdy;
    wire eff_rs1_rdy1 = rs1_bypass_arf1 || rs1_fwd_ex1 || rs1_fwd_mem1 || rs1_fwd_mld1 || prf_r4_rdy;
    wire eff_rs2_rdy1 = rs2_bypass_arf1 || rs2_fwd_ex1 || rs2_fwd_mem1 || rs2_fwd_mld1 || prf_r5_rdy;

    wire reads_rd_src1  = needs_rd_read_f(dec_opcode1);
    wire reads_rs1_src1 =
        (dec_opcode1==5'h00)||(dec_opcode1==5'h01)||(dec_opcode1==5'h02)||(dec_opcode1==5'h03)||
        (dec_opcode1==5'h04)||(dec_opcode1==5'h06)||(dec_opcode1==5'h11)||
        (dec_opcode1==5'h18)||(dec_opcode1==5'h1a)||(dec_opcode1==5'h1c)||(dec_opcode1==5'h1d);
    wire reads_rs2_src1 =
        (dec_opcode1==5'h00)||(dec_opcode1==5'h01)||(dec_opcode1==5'h02)||
        (dec_opcode1==5'h04)||(dec_opcode1==5'h06)||
        (dec_opcode1==5'h18)||(dec_opcode1==5'h1a)||(dec_opcode1==5'h1c)||(dec_opcode1==5'h1d);
    wire src_stall1 = (reads_rd_src1  && !eff_rd_rdy1) ||
                      (reads_rs1_src1 && !eff_rs1_rdy1) ||
                      (reads_rs2_src1 && !eff_rs2_rdy1);

    wire slot0_writes_f = writes_reg_f(dec_opcode);
    wire slot1_writes_f = writes_reg_f(dec_opcode1);
    wire hazard_slot0_slot1 = slot0_writes_f && (
        (reads_rd_src1  && dec_rd1   == dec_rd) ||
        (reads_rs1_src1 && dec_rs1_1 == dec_rd) ||
        (reads_rs2_src1 && dec_rs2_1 == dec_rd) ||
        (slot1_writes_f && dec_rd1   == dec_rd));

    // new_phys_alloc1 assigned here after id_dispatch and slot0_writes_f are declared
    assign new_phys_alloc1 = free_list[(free_head + ((id_dispatch && slot0_writes_f) ? 7'd1 : 7'd0)) & 7'h3F];

    // ------------------------------------------------------------------
    // FPU (instance named "fpu" per spec) — placed after eff_*_val and id_dispatch declared
    // ------------------------------------------------------------------
    fpu fpu (
        .clk(clk), .reset(reset),
        .opcode(dec_opcode), .rd_val(eff_rd_val),
        .rs_val(eff_rs1_val), .rt_val(eff_rs2_val),
        .literal(dec_L),
        .valid_in(id_dispatch && is_fpu_op_f(dec_opcode)),
        .result(fpu_result_w), .writeEnableFlag(fpu_wef_w), .valid_out(fpu_valid_out_w)
    );
    reg [PHYS_BITS-1:0] fpu_shadow_dest [0:1];
    reg [ROB_BITS-1:0]  fpu_shadow_rob  [0:1];
    reg                 fpu_shadow_valid[0:1];

    // Forward declare commit wires (assigned later, needed by id_dispatch1)
    wire halt_blocked;
    wire commit_ready;
    wire commit_ready1;

    wire id_dispatch1 =
        id_dispatch && ifid_valid1 && is_slot1_eligible_f(dec_opcode1) &&
        !hazard_slot0_slot1 && !src_stall1 && !halt_pending &&
        (free_count >= (slot0_writes_f + slot1_writes_f)) &&
        (rob_count + 5'd2
           - (commit_ready  ? 5'd1 : 5'd0)
           - (commit_ready1 ? 5'd1 : 5'd0) <= N_ROB[ROB_BITS:0]);

    always @(*) begin
        prf_r0_idx = src_rd_phys;  prf_r1_idx = src_rs1_phys; prf_r2_idx = src_rs2_phys;
        prf_r3_idx = src_rd_phys1; prf_r4_idx = src_rs1_phys1; prf_r5_idx = src_rs2_phys1;
        prf_alloc0_valid = id_dispatch  && slot0_writes_f;
        prf_alloc0_idx   = new_phys_alloc;
        prf_alloc1_valid = id_dispatch1 && slot1_writes_f;
        prf_alloc1_idx   = new_phys_alloc1;
        prf_rc_idx = rob_new_phys[rob_head];
    end

    wire [ROB_BITS-1:0] alloc_rob_idx  = rob_tail;
    wire [ROB_BITS-1:0] alloc_rob_idx1 = (rob_tail + 4'd1) & 4'hF;
    wire [SQ_BITS-1:0]  alloc_sq_idx   = sq_tail[SQ_BITS-1:0];

    // ------------------------------------------------------------------
    // Commit logic
    // ------------------------------------------------------------------
    // Forward declare sq_commit_pick_valid (driven by always@(*) below - needed by halt_blocked assign)
    reg [SQ_BITS-1:0] sq_commit_pick;
    reg sq_commit_pick_valid;
    integer sk;

    assign halt_blocked = rob_is_halt[rob_head] && (sq_count != 0 || sq_commit_pick_valid);
    wire cdb_for_head_fpu = cdb1_valid_w && (cdb1_idx_w == rob_new_phys[rob_head]) && rob_writes[rob_head];

    assign commit_ready = rob_valid[rob_head] && (rob_done[rob_head] || cdb_for_head_fpu) &&
                          !halt_blocked && !hlt;
    wire commit_is_mispr  = commit_ready && rob_br_mispr[rob_head];
    wire commit_is_return = commit_ready && rob_is_return[rob_head];
    assign flush_pipeline = commit_is_mispr || commit_is_return;
    assign flush_pc       = rob_br_target[rob_head];

    wire [ROB_BITS-1:0] rob_head1 = (rob_head + 4'd1) & 4'hF;
    assign commit_ready1 = commit_ready && !commit_is_mispr && !commit_is_return &&
                           rob_valid[rob_head1] && rob_done[rob_head1] &&
                           !rob_br_mispr[rob_head1] && !rob_is_return[rob_head1] &&
                           !rob_is_halt[rob_head1] && !rob_is_halt[rob_head] &&
                           !(rob_is_store[rob_head] || rob_is_call[rob_head]);

    wire rh0_push_free = commit_ready  && rob_writes[rob_head];
    wire rh1_push_free = commit_ready1 && rob_writes[rob_head1];

    assign arf_writeAddress0 = rob_arch_rd[rob_head];
    assign arf_dataIn0       = cdb_for_head_fpu ? cdb1_val_w : rob_result[rob_head];
    assign arf_writeEnable0  = commit_ready && rob_writes[rob_head];
    assign arf_writeAddress1 = rob_arch_rd[rob_head1];
    assign arf_dataIn1       = rob_result[rob_head1];
    assign arf_writeEnable1  = commit_ready1 && rob_writes[rob_head1];

    // SQ commit pick (regs declared earlier to fix forward-ref)
    always @(*) begin
        sq_commit_pick = 0; sq_commit_pick_valid = 0;
        for (sk = 0; sk < N_SQ; sk = sk + 1) begin
            if (sq_valid[sk] && sq_committed[sk] && !sq_written[sk] && !sq_commit_pick_valid) begin
                sq_commit_pick = sk[SQ_BITS-1:0]; sq_commit_pick_valid = 1;
            end
        end
    end

    // ROB age
    function rob_older;
        input [ROB_BITS-1:0] a, b;
        reg [ROB_BITS-1:0] da, db;
        begin da=(a-rob_head); db=(b-rob_head); rob_older=(da<db); end
    endfunction

    // Store-to-load forwarding (regs declared earlier to fix forward-ref)
    always @(*) begin
        sq_fwd_hit=1'b0; sq_fwd_data=64'h0; sq_fwd_rob=4'h0;
        for (sfk=0; sfk<N_SQ; sfk=sfk+1) begin
            if (sq_valid[sfk] && sq_addr_rdy[sfk] && !sq_written[sfk] &&
                sq_addr[sfk]==exmem_eff_addr && rob_older(sq_rob[sfk], exmem_rob_idx)) begin
                if (!sq_fwd_hit || rob_older(sq_fwd_rob, sq_rob[sfk])) begin
                    sq_fwd_hit=1'b1; sq_fwd_data=sq_data[sfk]; sq_fwd_rob=sq_rob[sfk];
                end
            end
        end
    end

    // Memory port assignments
    assign mem_dataAddress0 = sq_commit_pick_valid ? sq_addr[sq_commit_pick] : 64'h0;
    assign mem_dataIn0      = sq_commit_pick_valid ? sq_data[sq_commit_pick] : 64'h0;
    assign mem_writeEnable0 = sq_commit_pick_valid;
    assign mem_dataAddress1 = exmem_is_return ? (arf_sp - 64'h8) : exmem_eff_addr;
    assign mem_dataIn1      = 64'h0;
    assign mem_writeEnable1 = 1'b0;

    // CDB
    assign cdb0_valid_w = memwb_valid && memwb_writes;
    assign cdb0_idx_w   = memwb_dest_phys;
    assign cdb0_val_w   = memwb_result;
    assign cdb1_valid_w = fpu_valid_out_w && fpu_shadow_valid[1];
    assign cdb1_idx_w   = fpu_shadow_dest[1];
    assign cdb1_val_w   = fpu_result_w;
    assign cdb2_valid_w = memwb1_valid && memwb1_writes;
    assign cdb2_idx_w   = memwb1_dest_phys;
    assign cdb2_val_w   = memwb1_result;

    // ------------------------------------------------------------------
    // Sequential logic
    // ------------------------------------------------------------------
    integer i;
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            PC <= 64'h2000; hlt <= 0; halt_pending <= 0;
            ifid_valid<=0; ifid_valid1<=0; ifid_pred_taken<=0; ifid_pred_taken1<=0;
            idex_valid<=0; idex1_valid<=0;
            exmem_valid<=0; exmem1_valid<=0;
            memwb_valid<=0; memwb1_valid<=0;

            for (i=0;i<32;i=i+1) begin rat[i]<=i[5:0]; arch_rat[i]<=i[5:0]; end
            for (i=0;i<32;i=i+1) free_list[i] <= 6'd32 + i[5:0];
            for (i=32;i<64;i=i+1) free_list[i] <= 6'd0;
            free_head<=7'd0; free_tail<=7'd32; free_count<=7'd32;

            for (i=0;i<N_ROB;i=i+1) begin
                rob_valid[i]<=0; rob_done[i]<=0; rob_is_store[i]<=0; rob_is_call[i]<=0;
                rob_is_return[i]<=0; rob_is_branch[i]<=0; rob_is_halt[i]<=0;
                rob_br_mispr[i]<=0; rob_writes[i]<=0; rob_new_phys[i]<=6'd0;
                rob_old_phys[i]<=6'd0; rob_arch_rd[i]<=5'd0; rob_opcode[i]<=5'd0;
                rob_br_taken[i]<=0;
            end
            rob_head<=0; rob_tail<=0; rob_count<=0;

            for (i=0;i<N_SQ;i=i+1) begin
                sq_valid[i]<=0; sq_committed[i]<=0; sq_written[i]<=0; sq_addr_rdy[i]<=0;
            end
            sq_head<=0; sq_tail<=0; sq_count<=0;
            for (i=0;i<2;i=i+1) fpu_shadow_valid[i]<=0;
            for (i=0;i<BTB_SIZE;i=i+1) begin
                btb_valid_r[i]<=0; btb_target[i]<=64'h0; btb_tag[i]<={BTB_TAG_BITS{1'b0}};
            end
        end else begin
            // ============================================================
            // COMMIT
            // ============================================================
            if (commit_ready) begin : commit_block
                reg rh0_push, rh1_push;
                rh0_push = rob_writes[rob_head];
                rh1_push = commit_ready1 && rob_writes[rob_head1];

                if (rob_is_halt[rob_head]) hlt <= 1;
                if (rob_is_store[rob_head] || rob_is_call[rob_head])
                    sq_committed[rob_sq_idx[rob_head]] <= 1;
                if (rob_writes[rob_head])
                    arch_rat[rob_arch_rd[rob_head]] <= rob_new_phys[rob_head];
                if (rob_is_branch[rob_head] && !rob_is_return[rob_head]) begin : btb_upd0
                    reg [BTB_BITS-1:0]     bi0; reg [BTB_TAG_BITS-1:0] bt0;
                    bi0 = rob_pc[rob_head][BTB_BITS+1:2];
                    bt0 = rob_pc[rob_head][BTB_BITS+1+BTB_TAG_BITS:BTB_BITS+2];
                    if (rob_br_taken[rob_head]) begin
                        btb_valid_r[bi0]<=1; btb_target[bi0]<=rob_br_target[rob_head]; btb_tag[bi0]<=bt0;
                    end else if (btb_valid_r[bi0] && btb_tag[bi0]==bt0) btb_valid_r[bi0]<=0;
                end
                rob_valid[rob_head]<=0; rob_done[rob_head]<=0;

                if (commit_ready1) begin
                    if (rob_is_halt[rob_head1]) hlt <= 1;
                    if (rob_is_store[rob_head1] || rob_is_call[rob_head1])
                        sq_committed[rob_sq_idx[rob_head1]] <= 1;
                    if (rob_writes[rob_head1])
                        arch_rat[rob_arch_rd[rob_head1]] <= rob_new_phys[rob_head1];
                    if (rob_is_branch[rob_head1] && !rob_is_return[rob_head1]) begin : btb_upd1
                        reg [BTB_BITS-1:0]     bi1; reg [BTB_TAG_BITS-1:0] bt1;
                        bi1 = rob_pc[rob_head1][BTB_BITS+1:2];
                        bt1 = rob_pc[rob_head1][BTB_BITS+1+BTB_TAG_BITS:BTB_BITS+2];
                        if (rob_br_taken[rob_head1]) begin
                            btb_valid_r[bi1]<=1; btb_target[bi1]<=rob_br_target[rob_head1]; btb_tag[bi1]<=bt1;
                        end else if (btb_valid_r[bi1] && btb_tag[bi1]==bt1) btb_valid_r[bi1]<=0;
                    end
                    rob_valid[rob_head1]<=0; rob_done[rob_head1]<=0;
                end

                if (!flush_pipeline) begin
                    if (rh0_push && rh1_push) begin
                        free_list[free_tail[5:0]]             <= rob_old_phys[rob_head];
                        free_list[(free_tail+7'd1)&7'h3F]     <= rob_old_phys[rob_head1];
                        free_tail <= (free_tail+7'd2)&7'h3F;
                    end else if (rh0_push) begin
                        free_list[free_tail[5:0]] <= rob_old_phys[rob_head];
                        free_tail <= (free_tail+7'd1)&7'h3F;
                    end else if (rh1_push) begin
                        free_list[free_tail[5:0]] <= rob_old_phys[rob_head1];
                        free_tail <= (free_tail+7'd1)&7'h3F;
                    end
                end
                rob_head <= (rob_head + (commit_ready1 ? 4'd2 : 4'd1)) & 4'hF;
            end

            if (sq_commit_pick_valid) begin
                sq_written[sq_commit_pick]  <= 1;
                sq_valid[sq_commit_pick]     <= 0;
                sq_committed[sq_commit_pick] <= 0;
                if (sq_commit_pick == sq_head[SQ_BITS-1:0])
                    sq_head <= (sq_head+1) & {1'b0,{SQ_BITS{1'b1}}};
            end

            // ============================================================
            // FLUSH
            // ============================================================
            if (flush_pipeline) begin : flush_block
                integer fi; reg [6:0] n_freed;
                PC <= flush_pc;
                ifid_valid<=0; ifid_valid1<=0; ifid_pred_taken<=0; ifid_pred_taken1<=0;
                idex_valid<=0; idex1_valid<=0; exmem_valid<=0; exmem1_valid<=0;
                memwb_valid<=0; memwb1_valid<=0; halt_pending<=0;
                for (fi=0;fi<32;fi=fi+1) begin
                    if (commit_ready && rob_writes[rob_head] && rob_arch_rd[rob_head]==fi[4:0])
                        rat[fi] <= rob_new_phys[rob_head];
                    else
                        rat[fi] <= arch_rat[fi];
                end
                n_freed = 7'd0;
                if (commit_ready && rob_writes[rob_head]) begin
                    free_list[(free_tail+n_freed)&7'h3F] <= rob_old_phys[rob_head];
                    n_freed = n_freed + 7'd1;
                end
                for (fi=0;fi<N_ROB;fi=fi+1) begin
                    if (rob_valid[fi] && (fi[ROB_BITS-1:0]!=rob_head)) begin
                        rob_valid[fi] <= 0;
                        if (rob_writes[fi]) begin
                            free_list[(free_tail+n_freed)&7'h3F] <= rob_new_phys[fi];
                            n_freed = n_freed + 7'd1;
                        end
                    end
                end
                free_tail  <= (free_tail+n_freed)&7'h3F;
                free_count <= free_count + n_freed;
                rob_tail  <= (rob_head+4'd1)&4'hF;
                rob_count <= commit_ready ? 5'd0 : 5'd1;
                for (fi=0;fi<2;fi=fi+1) fpu_shadow_valid[fi] <= 0;
                begin : sq_flush
                    integer sfi; reg [SQ_BITS+1:0] kept; reg ph;
                    kept=0; ph=sq_commit_pick_valid&&(sq_commit_pick==sq_head[SQ_BITS-1:0]);
                    for (sfi=0;sfi<N_SQ;sfi=sfi+1) begin
                        if (sq_valid[sfi]&&!sq_committed[sfi]&&sq_rob[sfi]!=rob_head)
                            sq_valid[sfi]<=0;
                        else if (sq_valid[sfi]&&!(sq_commit_pick_valid&&sq_commit_pick==sfi[SQ_BITS-1:0]))
                            kept=kept+1;
                    end
                    sq_count<=kept;
                    sq_tail<=(sq_head+(ph?1:0)+{1'b0,kept[SQ_BITS-1:0]})&{1'b0,{SQ_BITS{1'b1}}};
                end
            end else begin
                // ============================================================
                // NORMAL PIPELINE ADVANCE
                // ============================================================
                // --- IF ---
                if (hlt || halt_pending) begin
                    ifid_valid<=0; ifid_valid1<=0;
                end else begin : if_stage
                    reg pv0,pv1; reg [31:0] pi0,pi1; reg [63:0] pp0,pp1;
                    reg pt0,pt1; reg [63:0] ptg0,ptg1; reg cft;
                    if (id_dispatch && id_dispatch1) begin
                        pv0=0; pv1=0; pi0=0; pi1=0; pp0=0; pp1=0;
                        pt0=0; pt1=0; ptg0=0; ptg1=0;
                    end else if (id_dispatch) begin
                        pv0=ifid_valid1; pi0=ifid_instr1; pp0=ifid_pc1;
                        pt0=ifid_pred_taken1; ptg0=ifid_pred_target1;
                        pv1=0; pi1=0; pp1=0; pt1=0; ptg1=0;
                    end else begin
                        pv0=ifid_valid; pi0=ifid_instr; pp0=ifid_pc;
                        pt0=ifid_pred_taken; ptg0=ifid_pred_target;
                        pv1=ifid_valid1; pi1=ifid_instr1; pp1=ifid_pc1;
                        pt1=ifid_pred_taken1; ptg1=ifid_pred_target1;
                    end
                    cft = !fetch_line_end && !btb_taken0;
                    if (!pv0) begin
                        ifid_instr<=fetched_instr_raw; ifid_pc<=PC; ifid_valid<=1;
                        ifid_pred_taken<=btb_taken0; ifid_pred_target<=btb_tgt0;
                        if (!pv1 && cft) begin
                            ifid_instr1<=fetched_instr_raw1; ifid_pc1<=PC+64'h4; ifid_valid1<=1;
                            ifid_pred_taken1<=btb_taken1; ifid_pred_target1<=btb_tgt1;
                            PC <= btb_taken1 ? btb_tgt1 : (PC+64'h8);
                        end else begin
                            ifid_instr1<=pi1; ifid_pc1<=pp1; ifid_valid1<=pv1;
                            ifid_pred_taken1<=pt1; ifid_pred_target1<=ptg1;
                            PC <= pred_next_pc;
                        end
                    end else if (!pv1 && cft) begin
                        ifid_instr<=pi0; ifid_pc<=pp0; ifid_valid<=pv0;
                        ifid_pred_taken<=pt0; ifid_pred_target<=ptg0;
                        ifid_instr1<=fetched_instr_raw; ifid_pc1<=PC; ifid_valid1<=1;
                        ifid_pred_taken1<=btb_taken0; ifid_pred_target1<=btb_tgt0;
                        PC <= btb_taken0 ? btb_tgt0 : (PC+64'h4);
                    end else begin
                        ifid_instr<=pi0; ifid_pc<=pp0; ifid_valid<=pv0;
                        ifid_pred_taken<=pt0; ifid_pred_target<=ptg0;
                        ifid_instr1<=pi1; ifid_pc1<=pp1; ifid_valid1<=pv1;
                        ifid_pred_taken1<=pt1; ifid_pred_target1<=ptg1;
                    end
                end

                // --- ID/Rename/Dispatch slot 0 ---
                if (id_dispatch) begin
                    if (writes_reg_f(dec_opcode)) begin
                        rat[dec_rd] <= new_phys_alloc;
                        free_head <= (free_head+7'd1)&7'h3F;
                    end
                    rob_valid[alloc_rob_idx]     <= 1;
                    rob_done[alloc_rob_idx]      <= is_halt_f(dec_opcode,dec_L);
                    rob_opcode[alloc_rob_idx]    <= dec_opcode;
                    rob_L[alloc_rob_idx]         <= dec_L;
                    rob_arch_rd[alloc_rob_idx]   <= dec_rd;
                    rob_writes[alloc_rob_idx]    <= writes_reg_f(dec_opcode);
                    rob_new_phys[alloc_rob_idx]  <= writes_reg_f(dec_opcode) ? new_phys_alloc : 6'd0;
                    rob_old_phys[alloc_rob_idx]  <= writes_reg_f(dec_opcode) ? rat[dec_rd] : 6'd0;
                    rob_is_store[alloc_rob_idx]  <= is_store_op_f(dec_opcode);
                    rob_is_call[alloc_rob_idx]   <= is_call_f(dec_opcode);
                    rob_is_return[alloc_rob_idx] <= is_return_f(dec_opcode);
                    rob_is_branch[alloc_rob_idx] <= is_branch_op_f(dec_opcode)||is_call_f(dec_opcode);
                    rob_is_halt[alloc_rob_idx]   <= is_halt_f(dec_opcode,dec_L);
                    rob_br_mispr[alloc_rob_idx]  <= 0;
                    rob_br_taken[alloc_rob_idx]  <= 0;
                    rob_pc[alloc_rob_idx]        <= ifid_pc;
                    if (is_halt_f(dec_opcode,dec_L)) halt_pending <= 1;
                    if (is_store_op_f(dec_opcode)||is_call_f(dec_opcode)) begin
                        sq_valid[alloc_sq_idx]     <= 1;
                        sq_addr_rdy[alloc_sq_idx]  <= 0;
                        sq_committed[alloc_sq_idx] <= 0;
                        sq_written[alloc_sq_idx]   <= 0;
                        sq_rob[alloc_sq_idx]       <= alloc_rob_idx;
                        rob_sq_idx[alloc_rob_idx]  <= alloc_sq_idx;
                        sq_tail <= (sq_tail+1)&{1'b0,{SQ_BITS{1'b1}}};
                    end
                    idex_valid<=1; idex_opcode<=dec_opcode; idex_arch_rd<=dec_rd;
                    idex_L<=dec_L; idex_pc<=ifid_pc; idex_writes<=writes_reg_f(dec_opcode);
                    idex_dest_phys<=writes_reg_f(dec_opcode)?new_phys_alloc:6'd0;
                    idex_rob_idx<=alloc_rob_idx; idex_sq_idx<=alloc_sq_idx;
                    idex_is_store<=is_store_op_f(dec_opcode);
                    idex_is_load<=is_load_op_f(dec_opcode);
                    idex_is_call<=is_call_f(dec_opcode);
                    idex_is_return<=is_return_f(dec_opcode);
                    idex_is_branch<=is_branch_op_f(dec_opcode)||is_call_f(dec_opcode);
                    idex_is_halt<=is_halt_f(dec_opcode,dec_L);
                    idex_rd_val<=eff_rd_val; idex_rs1_val<=eff_rs1_val; idex_rs2_val<=eff_rs2_val;
                    idex_pred_taken<=ifid_pred_taken; idex_pred_target<=ifid_pred_target;
                end else idex_valid<=0;

                // --- ID/Rename/Dispatch slot 1 ---
                if (id_dispatch1) begin
                    if (slot1_writes_f) rat[dec_rd1] <= new_phys_alloc1;
                    rob_valid[alloc_rob_idx1]     <= 1;
                    rob_done[alloc_rob_idx1]      <= 0;
                    rob_opcode[alloc_rob_idx1]    <= dec_opcode1;
                    rob_L[alloc_rob_idx1]         <= dec_L1;
                    rob_arch_rd[alloc_rob_idx1]   <= dec_rd1;
                    rob_writes[alloc_rob_idx1]    <= slot1_writes_f;
                    rob_new_phys[alloc_rob_idx1]  <= slot1_writes_f ? new_phys_alloc1 : 6'd0;
                    rob_old_phys[alloc_rob_idx1]  <= slot1_writes_f ? rat[dec_rd1] : 6'd0;
                    rob_is_store[alloc_rob_idx1]  <= 0; rob_is_call[alloc_rob_idx1]  <= 0;
                    rob_is_return[alloc_rob_idx1] <= 0; rob_is_branch[alloc_rob_idx1] <= 0;
                    rob_is_halt[alloc_rob_idx1]   <= 0; rob_br_mispr[alloc_rob_idx1] <= 0;
                    rob_br_taken[alloc_rob_idx1]  <= 0; rob_pc[alloc_rob_idx1] <= ifid_pc1;
                    idex1_valid<=1; idex1_opcode<=dec_opcode1; idex1_arch_rd<=dec_rd1;
                    idex1_L<=dec_L1; idex1_writes<=slot1_writes_f;
                    idex1_dest_phys<=slot1_writes_f?new_phys_alloc1:6'd0;
                    idex1_rob_idx<=alloc_rob_idx1;
                    idex1_rd_val<=eff_rd_val1; idex1_rs1_val<=eff_rs1_val1; idex1_rs2_val<=eff_rs2_val1;
                end else idex1_valid<=0;

                // Combined counter updates
                if (id_dispatch && slot0_writes_f && id_dispatch1 && slot1_writes_f)
                    free_head <= (free_head+7'd2)&7'h3F;
                else if ((id_dispatch&&slot0_writes_f)||(id_dispatch1&&slot1_writes_f))
                    free_head <= (free_head+7'd1)&7'h3F;

                if (id_dispatch&&id_dispatch1) rob_tail<=(rob_tail+4'd2)&4'hF;
                else if (id_dispatch)          rob_tail<=(rob_tail+4'd1)&4'hF;

                rob_count <= rob_count
                    + (id_dispatch  ? 5'd1 : 5'd0) + (id_dispatch1 ? 5'd1 : 5'd0)
                    - (commit_ready ? 5'd1 : 5'd0) - (commit_ready1? 5'd1 : 5'd0);
                free_count <= free_count
                    + (rh0_push_free ? 7'd1 : 7'd0) + (rh1_push_free ? 7'd1 : 7'd0)
                    - ((id_dispatch &&slot0_writes_f)?7'd1:7'd0)
                    - ((id_dispatch1&&slot1_writes_f)?7'd1:7'd0);
                sq_count <= sq_count
                    + ((id_dispatch&&(is_store_op_f(dec_opcode)||is_call_f(dec_opcode)))?1:0)
                    - ((sq_commit_pick_valid&&sq_commit_pick==sq_head[SQ_BITS-1:0])?1:0);

                // --- EX->MEM slot 0 ---
                exmem_valid     <= idex_valid && !is_fpu_op_f(idex_opcode);
                exmem_opcode    <= idex_opcode; exmem_L<=idex_L;
                exmem_dest_phys <= idex_dest_phys; exmem_rob_idx<=idex_rob_idx;
                exmem_sq_idx    <= idex_sq_idx; exmem_writes<=idex_writes;
                exmem_alu_result<= ex_result; exmem_eff_addr<=ls0_eff_addr;
                exmem_store_data<= (idex_opcode==5'h0c) ? (idex_pc+64'h4) :
                                   (idex_opcode==5'h13) ? idex_rs1_val : idex_rs2_val;
                exmem_is_load   <= ls0_is_load||idex_is_return;
                exmem_is_store  <= ls0_is_store||idex_is_call;
                exmem_is_branch <= idex_is_branch; exmem_is_call<=idex_is_call;
                exmem_is_return <= idex_is_return; exmem_is_halt<=idex_is_halt;
                exmem_br_taken  <= branch_taken; exmem_br_target<=branch_target;
                exmem_pred_taken<=idex_pred_taken; exmem_pred_target<=idex_pred_target;
                exmem_pc        <= idex_pc;

                // --- EX->MEM slot 1 ---
                exmem1_valid<=idex1_valid; exmem1_opcode<=idex1_opcode;
                exmem1_dest_phys<=idex1_dest_phys; exmem1_rob_idx<=idex1_rob_idx;
                exmem1_writes<=idex1_writes; exmem1_alu_result<=ex_result1;

                // SQ fill at EX
                if (idex_valid && idex_is_store) begin
                    sq_addr[idex_sq_idx]<=ls0_eff_addr; sq_data[idex_sq_idx]<=idex_rs1_val;
                    sq_addr_rdy[idex_sq_idx]<=1;
                end
                if (idex_valid && idex_is_call) begin
                    sq_addr[idex_sq_idx]<=arf_sp-64'h8; sq_data[idex_sq_idx]<=idex_pc+64'h4;
                    sq_addr_rdy[idex_sq_idx]<=1;
                end

                // FPU shadow
                fpu_shadow_valid[0] <= id_dispatch && is_fpu_op_f(dec_opcode);
                fpu_shadow_dest[0]  <= new_phys_alloc;
                fpu_shadow_rob[0]   <= alloc_rob_idx;
                for (i=1;i<2;i=i+1) begin
                    fpu_shadow_valid[i]<=fpu_shadow_valid[i-1];
                    fpu_shadow_dest[i] <=fpu_shadow_dest[i-1];
                    fpu_shadow_rob[i]  <=fpu_shadow_rob[i-1];
                end

                // --- MEM->WB slot 0 ---
                memwb_valid     <= exmem_valid; memwb_opcode<=exmem_opcode;
                memwb_dest_phys <= exmem_dest_phys; memwb_rob_idx<=exmem_rob_idx;
                memwb_writes    <= exmem_writes;
                memwb_result    <= exmem_is_load?(sq_fwd_hit?sq_fwd_data:mem_dataOut1):exmem_alu_result;
                memwb_is_branch <= exmem_is_branch; memwb_is_halt<=exmem_is_halt;
                memwb_is_return <= exmem_is_return; memwb_br_taken<=exmem_br_taken;
                memwb_br_target <= exmem_br_target;
                memwb_br_mispr  <=
                    (exmem_is_branch&&(exmem_is_return||
                     (exmem_br_taken!=exmem_pred_taken)||
                     (exmem_br_taken&&(exmem_br_target!=exmem_pred_target))))||
                    (!exmem_is_branch&&exmem_pred_taken);

                // --- MEM->WB slot 1 ---
                memwb1_valid<=exmem1_valid; memwb1_dest_phys<=exmem1_dest_phys;
                memwb1_rob_idx<=exmem1_rob_idx; memwb1_writes<=exmem1_writes;
                memwb1_result<=exmem1_alu_result;

                // Mark ROB done
                if (exmem_valid) begin
                    rob_done[exmem_rob_idx]   <= 1;
                    rob_result[exmem_rob_idx] <= exmem_is_load?(sq_fwd_hit?sq_fwd_data:mem_dataOut1):exmem_alu_result;
                    if (exmem_is_branch) begin
                        rob_br_taken[exmem_rob_idx]  <= exmem_br_taken;
                        rob_br_target[exmem_rob_idx] <=
                            exmem_is_return ? mem_dataOut1 :
                            (exmem_br_taken ? exmem_br_target : (exmem_pc+64'h4));
                        rob_br_mispr[exmem_rob_idx]  <=
                            exmem_is_return ||
                            (exmem_br_taken!=exmem_pred_taken) ||
                            (exmem_br_taken&&(exmem_br_target!=exmem_pred_target));
                    end else if (exmem_pred_taken) begin
                        rob_br_taken[exmem_rob_idx]  <= 0;
                        rob_br_target[exmem_rob_idx] <= exmem_pc+64'h4;
                        rob_br_mispr[exmem_rob_idx]  <= 1;
                    end
                end
                if (exmem1_valid) begin
                    rob_done[exmem1_rob_idx]   <= 1;
                    rob_result[exmem1_rob_idx] <= exmem1_alu_result;
                end
                if (fpu_valid_out_w && fpu_shadow_valid[1]) begin
                    rob_done[fpu_shadow_rob[1]]   <= 1;
                    rob_result[fpu_shadow_rob[1]] <= fpu_result_w;
                end
            end // !flush_pipeline
        end // !reset
    end // always
endmodule
