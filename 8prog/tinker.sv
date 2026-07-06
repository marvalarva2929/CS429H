`timescale 1ns/1ps

// Parameters
`define MEM_SIZE  524288   // 512 KB
`define PC_START  64'h2000

// Opcodes  (5-bit, bits [31:27] of instruction)
`define OP_AND    5'h00
`define OP_OR     5'h01
`define OP_XOR    5'h02
`define OP_NOT    5'h03
`define OP_SHFTR  5'h04
`define OP_SHFTRI 5'h05
`define OP_SHFTL  5'h06
`define OP_SHFTLI 5'h07
`define OP_BR     5'h08
`define OP_BRR    5'h09
`define OP_BRR2   5'h0A
`define OP_BRNZ   5'h0B
`define OP_CALL   5'h0C
`define OP_RETURN 5'h0D
`define OP_BRGT   5'h0E
`define OP_PRIV   5'h0F
`define OP_MOV    5'h10
`define OP_MOV1   5'h11
`define OP_MOV2   5'h12
`define OP_MOV3   5'h13
`define OP_ADDF   5'h14
`define OP_SUBF   5'h15
`define OP_MULF   5'h16
`define OP_DIVF   5'h17
`define OP_ADD    5'h18
`define OP_ADDI   5'h19
`define OP_SUB    5'h1A
`define OP_SUBI   5'h1B
`define OP_MUL    5'h1C
`define OP_DIV    5'h1D

// Instruction Decoder
module instr_decoder (
    input  wire [31:0] instr,
    output wire [4:0]  opcode,
    output wire [4:0]  rd,
    output wire [4:0]  rs,
    output wire [4:0]  rt,
    output wire [11:0] imm12
);
    assign opcode = instr[31:27];
    assign rd     = instr[26:22];
    assign rs     = instr[21:17];
    assign rt     = instr[16:12];
    assign imm12  = instr[11:0];
endmodule

// Register File  (3 read ports, 1 write port, with reset)
module reg_file_module (
    input  wire        clk,
    input  wire        reset,
    input  wire        we,
    input  wire [4:0]  wr_addr,
    input  wire [63:0] wr_data,
    input  wire [4:0]  ra_addr,
    input  wire [4:0]  rb_addr,
    input  wire [4:0]  rc_addr,
    output wire [63:0] ra_data,
    output wire [63:0] rb_data,
    output wire [63:0] rc_data
);
    reg [63:0] registers [0:31];

    assign ra_data = registers[ra_addr];
    assign rb_data = registers[rb_addr];
    assign rc_data = registers[rc_addr];

    integer idx;
    always @(posedge clk) begin
        if (reset) begin
            for (idx = 0; idx < 31; idx = idx + 1)
                registers[idx] <= 64'd0;
            registers[31] <= `MEM_SIZE;
        end else if (we) begin
            registers[wr_addr] <= wr_data;
        end
    end
endmodule

// Memory
module memory_module (
    input  wire        clk,
    input  wire [63:0] fetch_addr,
    output wire [31:0] fetch_data,
    input  wire [63:0] rd_addr,
    output wire [63:0] rd_data,
    input  wire        wr_en,
    input  wire [63:0] wr_addr,
    input  wire [63:0] wr_data
);
    reg [7:0] bytes [0:`MEM_SIZE-1];

    // Little-endian reads (combinational)
    assign fetch_data = {bytes[fetch_addr+3], bytes[fetch_addr+2],
                         bytes[fetch_addr+1], bytes[fetch_addr]};

    assign rd_data    = {bytes[rd_addr+7], bytes[rd_addr+6],
                         bytes[rd_addr+5], bytes[rd_addr+4],
                         bytes[rd_addr+3], bytes[rd_addr+2],
                         bytes[rd_addr+1], bytes[rd_addr]};

    // Synchronous write
    always @(posedge clk) begin
        if (wr_en) begin
            bytes[wr_addr]   <= wr_data[7:0];
            bytes[wr_addr+1] <= wr_data[15:8];
            bytes[wr_addr+2] <= wr_data[23:16];
            bytes[wr_addr+3] <= wr_data[31:24];
            bytes[wr_addr+4] <= wr_data[39:32];
            bytes[wr_addr+5] <= wr_data[47:40];
            bytes[wr_addr+6] <= wr_data[55:48];
            bytes[wr_addr+7] <= wr_data[63:56];
        end
    end
endmodule

module fp_add (
    input  wire [63:0] a,
    input  wire [63:0] b,
    output reg  [63:0] result
);
    wire        sa = a[63],    sb = b[63];
    wire [10:0] ea = a[62:52], eb = b[62:52];
    wire [51:0] ma = a[51:0],  mb = b[51:0];

    wire a_nan  = (ea == 11'h7FF) && (ma != 52'b0);
    wire b_nan  = (eb == 11'h7FF) && (mb != 52'b0);
    wire a_inf  = (ea == 11'h7FF) && (ma == 52'b0);
    wire b_inf  = (eb == 11'h7FF) && (mb == 52'b0);

    // 54-bit significands: bit 52 = implicit 1, bit 53 = overflow guard
    wire [53:0] siga = {1'b0, 1'b1, ma};
    wire [53:0] sigb = {1'b0, 1'b1, mb};

    wire [10:0] dab = ea - eb;   // how much to shift b right when ea >= eb
    wire [10:0] dba = eb - ea;   // how much to shift a right when eb > ea

    reg [53:0] sa_al, sb_al;
    reg [10:0] er;
    reg        sr;
    reg [53:0] sum;
    integer    sh;

    always @(*) begin
        if (a_nan)
            result = a;                             // propagate NaN a
        else if (b_nan)
            result = b;                             // propagate NaN b
        else if (a_inf && b_inf) begin
            if (sa == sb) result = a;               // inf + inf = inf (same sign)
            else          result = 64'h7FF8000000000000; // +inf + -inf = NaN
        end
        else if (a_inf) result = a;                 // inf + finite = inf
        else if (b_inf) result = b;                 // finite + inf = inf
        // Zero cases: IEEE 754 — +0 + -0 = +0
        else if (a[62:0] == 0 && b[62:0] == 0) result = 64'b0;
        else if (a[62:0] == 0) result = b;
        else if (b[62:0] == 0) result = a;
        else begin
            // 1. Align to larger exponent
            if (ea >= eb) begin
                er    = ea;
                sa_al = siga;
                sb_al = (dab >= 54) ? 54'd0 : (sigb >> dab);
            end else begin
                er    = eb;
                sa_al = (dba >= 54) ? 54'd0 : (siga >> dba);
                sb_al = sigb;
            end

            // 2. Add or subtract significands
            if (sa == sb) begin
                sum = sa_al + sb_al;
                sr  = sa;
            end else if (sa_al >= sb_al) begin
                sum = sa_al - sb_al;
                sr  = sa;
            end else begin
                sum = sb_al - sa_al;
                sr  = sb;
            end

            // 3. Normalize
            if (sum == 0) begin
                result = 64'b0;   // exact cancellation → +0
            end else begin
                if (sum[53]) begin
                    sum = sum >> 1;
                    er  = er + 11'd1;
                end else begin
                    sh = 0;
                    while (sum[52] == 0 && sh < 52) begin
                        sum = sum << 1;
                        sh  = sh + 1;
                    end
                    er = (er > sh[10:0]) ? (er - sh[10:0]) : 11'd0;
                end
                // Exponent overflow → infinity
                if (er >= 11'h7FF)
                    result = {sr, 11'h7FF, 52'b0};
                else
                    result = {sr, er, sum[51:0]};
            end
        end
    end
endmodule

// FP Sub  a - b  =  a + (-b)
module fp_sub (
    input  wire [63:0] a,
    input  wire [63:0] b,
    output wire [63:0] result
);
    fp_add u (.a(a), .b({~b[63], b[62:0]}), .result(result));
endmodule

module fp_mul (
    input  wire [63:0] a,
    input  wire [63:0] b,
    output reg  [63:0] result
);
    wire        sr    = a[63] ^ b[63];
    wire [10:0] ea    = a[62:52];
    wire [10:0] eb    = b[62:52];
    wire [51:0] ma    = a[51:0];
    wire [51:0] mb    = b[51:0];
    wire a_nan  = (ea == 11'h7FF) && (ma != 52'b0);
    wire b_nan  = (eb == 11'h7FF) && (mb != 52'b0);
    wire a_inf  = (ea == 11'h7FF) && (ma == 52'b0);
    wire b_inf  = (eb == 11'h7FF) && (mb == 52'b0);
    wire a_zero = (a[62:0] == 63'b0);
    wire b_zero = (b[62:0] == 63'b0);

    // Correct implicit leading bit for subnormals
    wire [52:0] siga = (ea == 0) ? {1'b0, ma} : {1'b1, ma};
    wire [52:0] sigb = (eb == 0) ? {1'b0, mb} : {1'b1, mb};

    // Count leading zeros (same priority-encoder approach as fp_div)
    reg [6:0] a_lz, b_lz;
    integer   k;
    always @(*) begin
        a_lz = 7'd52;
        for (k = 0; k <= 52; k = k + 1)
            if (siga[k]) a_lz = 7'd52 - k[6:0];
        b_lz = 7'd52;
        for (k = 0; k <= 52; k = k + 1)
            if (sigb[k]) b_lz = 7'd52 - k[6:0];
    end

    // Normalize: shift so leading 1 is at bit 52
    wire [52:0] siga_n = siga << a_lz;
    wire [52:0] sigb_n = sigb << b_lz;

    // 106-bit product of normalized significands; leading 1 at bit 104 (normal) or 105 (overflow)
    wire [105:0] prod = siga_n * sigb_n;

    // Effective biased exponents
    wire signed [12:0] ea_eff = (ea == 0) ? (13'sd1 - {6'b0, a_lz}) : {2'b0, ea};
    wire signed [12:0] eb_eff = (eb == 0) ? (13'sd1 - {6'b0, b_lz}) : {2'b0, eb};

    // Result exponent before product normalization
    wire signed [12:0] er = ea_eff + eb_eff - 13'sd1023;

    // Find leading bit of the 106-bit product
    reg [7:0] p_lead;
    integer   j;
    always @(*) begin
        p_lead = 8'd0;
        for (j = 0; j <= 105; j = j + 1)
            if (prod[j]) p_lead = j[7:0];
    end

    // Adjust exponent: ideal leading bit is at 104. Actual at p_lead.
    wire signed [12:0] er_final = er + {5'b0, p_lead} - 13'sd104;

    // Align leading bit of prod to bit 52 for mantissa extraction
    wire [7:0]   rshift_p     = (p_lead >= 52) ? (p_lead - 8'd52) : 8'd0;
    wire [7:0]   lshift_p     = (p_lead <  52) ? (8'd52 - p_lead) : 8'd0;
    wire [105:0] prod_aligned = (p_lead >= 52) ? (prod >> rshift_p) : (prod << lshift_p);
    wire [51:0]  mant_norm    = prod_aligned[51:0];

    // Subnormal output: shift mantissa right by (1 - er_final)
    wire signed [12:0] sub_shift_s = 13'sd1 - er_final;
    wire [6:0]         sub_shift7  = sub_shift_s[6:0];
    wire [51:0]        mant_sub    = (sub_shift_s <= 0) ? mant_norm :
                                     (sub_shift_s > 52) ? 52'b0    :
                                     (prod_aligned >> sub_shift7) & 52'hFFFFFFFFFFFFF;

    always @(*) begin
        if (a_nan)
            result = a;
        else if (b_nan)
            result = b;
        else if (a_inf || b_inf)
            result = {sr, 11'h7FF, 52'b0};      // inf * anything = inf
        else if (a_zero || b_zero)
            result = {sr, 63'b0};
        else if (prod == 0)
            result = {sr, 63'b0};               // degenerate zero product
        else if (er_final >= 13'sd2047)
            result = {sr, 11'h7FF, 52'b0};      // overflow → inf
        else if (er_final <= 13'sd0)
            result = {sr, 11'b0, mant_sub};     // subnormal result
        else
            result = {sr, er_final[10:0], mant_norm};
    end
endmodule

module fp_div (
    input  wire [63:0] a,
    input  wire [63:0] b,
    output reg  [63:0] result
);
    wire        sr    = a[63] ^ b[63];
    wire [10:0] ea    = a[62:52];
    wire [10:0] eb    = b[62:52];
    wire [51:0] ma    = a[51:0];
    wire [51:0] mb    = b[51:0];
    wire a_nan  = (ea == 11'h7FF) && (ma != 52'b0);
    wire b_nan  = (eb == 11'h7FF) && (mb != 52'b0);
    wire a_inf  = (ea == 11'h7FF) && (ma == 52'b0);
    wire b_inf  = (eb == 11'h7FF) && (mb == 52'b0);
    wire a_zero = (a[62:0] == 63'b0);
    wire b_zero = (b[62:0] == 63'b0);

    wire [52:0] siga_raw = (ea == 0) ? {1'b0, ma} : {1'b1, ma};
    wire [52:0] sigb_raw = (eb == 0) ? {1'b0, mb} : {1'b1, mb};

    reg [6:0] a_lz, b_lz;
    integer   k;
    always @(*) begin
        a_lz = 7'd52;
        for (k = 0; k <= 52; k = k + 1)
            if (siga_raw[k]) a_lz = 7'd52 - k[6:0];
        b_lz = 7'd52;
        for (k = 0; k <= 52; k = k + 1)
            if (sigb_raw[k]) b_lz = 7'd52 - k[6:0];
    end

    // Normalized 53-bit significands (leading 1 at bit 52)
    wire [52:0] siga_n = siga_raw << a_lz;
    wire [52:0] sigb_n = sigb_raw << b_lz;

    // Effective biased exponents after normalization
    // For normal numbers: eff = biased - lz = ea - 0 = ea (lz is always 0)
    // For subnormal:     eff = 1 - lz  (1 is the min biased exp for subnormal encoding)
    wire signed [12:0] ea_eff = (ea == 0) ? (13'sd1 - {6'b0, a_lz}) : {2'b0, ea};
    wire signed [12:0] eb_eff = (eb == 0) ? (13'sd1 - {6'b0, b_lz}) : {2'b0, eb};

    // Result biased exponent (before quotient normalization adjustment)
    wire signed [12:0] er = ea_eff - eb_eff + 13'sd1023;

    // quot = (siga_n << 104) / sigb_n  →  157-bit / 53-bit = 105-bit quotient
    wire [156:0] num  = {siga_n, 104'b0};
    wire [104:0] quot = num / {52'b0, sigb_n};

    reg [7:0] q_lead;  // bit position of leading 1 in quot (0..104)
    integer   j;
    always @(*) begin
        q_lead = 8'd0;
        for (j = 0; j <= 104; j = j + 1)
            if (quot[j]) q_lead = j[7:0];
    end

    wire signed [12:0] er_final = er + {5'b0, q_lead} - 13'sd104;

    wire [7:0]   rshift      = (q_lead >= 52) ? (q_lead - 8'd52) : 8'd0;
    wire [7:0]   lshift      = (q_lead < 52)  ? (8'd52 - q_lead) : 8'd0;
    wire [104:0] quot_aligned = (q_lead >= 52) ? (quot >> rshift) : (quot << lshift);
    wire [51:0]  mant_norm   = quot_aligned[51:0];

    wire signed [12:0] sub_shift  = 13'sd1 - er_final;  // positive when er_final <= 0
    wire [6:0]         sub_shift7 = sub_shift[6:0];
    wire [51:0]        mant_sub   = (sub_shift <= 0) ? mant_norm :
                                    (sub_shift > 52)  ? 52'b0    :
                                    (quot_aligned >> sub_shift7) & 52'hFFFFFFFFFFFFF;

    always @(*) begin
        if (a_nan)
            result = a;                          // propagate NaN a
        else if (b_nan)
            result = b;                          // propagate NaN b
        else if (a_zero && !b_zero)
            result = {sr, 63'b0};               // 0 / x = ±0
        else if (b_zero)
            result = {sr, 11'h7FF, 52'b0};      // x / 0 = ±inf
        else if (a_inf && !b_inf)
            result = {sr, 11'h7FF, 52'b0};      // inf / finite = ±inf
        else if (b_inf && !a_inf)
            result = {sr, 63'b0};               // finite / inf = ±0
        else if (a_inf && b_inf)
            result = 64'h7FF8000000000000;       // inf / inf = NaN
        else if (er_final >= 13'sd2047)
            result = {sr, 11'h7FF, 52'b0};      // exponent overflow → inf
        else if (er_final <= 13'sd0)
            result = {sr, 11'b0, mant_sub};     // subnormal result
        else
            result = {sr, er_final[10:0], mant_norm};  // normal result
    end
endmodule

// ALU / FPU
module alu_fpu (
    input  wire [4:0]  opcode,
    input  wire [63:0] rs_val,
    input  wire [63:0] rt_val,
    input  wire [63:0] rd_val,
    input  wire [11:0] imm12,
    output reg  [63:0] result
);
    wire [63:0] fadd_o, fsub_o, fmul_o, fdiv_o;
    fp_add fadd (.a(rs_val), .b(rt_val), .result(fadd_o));
    fp_sub fsub (.a(rs_val), .b(rt_val), .result(fsub_o));
    fp_mul fmul (.a(rs_val), .b(rt_val), .result(fmul_o));
    fp_div fdiv (.a(rs_val), .b(rt_val), .result(fdiv_o));

    wire [63:0] simm = {{52{imm12[11]}}, imm12};

    always @(*) begin
        case (opcode)
            `OP_AND   : result = rs_val & rt_val;
            `OP_OR    : result = rs_val | rt_val;
            `OP_XOR   : result = rs_val ^ rt_val;
            `OP_NOT   : result = ~rs_val;
            `OP_SHFTR : result = rs_val >> rt_val;
            `OP_SHFTRI: result = rd_val >> imm12;
            `OP_SHFTL : result = rs_val << rt_val;
            `OP_SHFTLI: result = rd_val << imm12;
            `OP_ADD   : result = rs_val + rt_val;
            `OP_ADDI  : result = rd_val + {52'b0, imm12};   // C: r[rd]+=imm, no sign-ext
            `OP_SUB   : result = rs_val - rt_val;
            `OP_SUBI  : result = rd_val - {52'b0, imm12};   // C: r[rd]-=imm, no sign-ext
            `OP_MUL   : result = rs_val * rt_val;
            `OP_DIV   : result = (rt_val != 0) ? rs_val / rt_val : 64'b0;
            `OP_ADDF  : result = fadd_o;
            `OP_SUBF  : result = fsub_o;
            `OP_MULF  : result = fmul_o;
            `OP_DIVF  : result = fdiv_o;
            `OP_MOV1  : result = rs_val;
            `OP_MOV2  : result = (rd_val & 64'hFFFFFFFFFFFFF000) | {52'b0, imm12};
            default   : result = 64'b0;
        endcase
    end
endmodule

// Tinker Core  (top-level)
module tinker_core (
    input wire clk,
    input wire reset
);

    reg [63:0] pc;

    wire [4:0]  opcode;
    wire [4:0]  dec_rd, dec_rs, dec_rt;
    wire [11:0] imm12;
    wire [31:0] fetch_data;

    instr_decoder decoder (
        .instr (fetch_data),
        .opcode(opcode),
        .rd    (dec_rd),
        .rs    (dec_rs),
        .rt    (dec_rt),
        .imm12 (imm12)
    );

    reg         reg_we;
    reg  [4:0]  reg_wr_addr;
    reg  [63:0] reg_wr_data;

    wire [63:0] rs_val, rt_val, rd_val;

    reg_file_module reg_file (
        .clk    (clk),
        .reset  (reset),
        .we     (reg_we),
        .wr_addr(reg_wr_addr),
        .wr_data(reg_wr_data),
        .ra_addr(dec_rs),
        .rb_addr(dec_rt),
        .rc_addr(dec_rd),
        .ra_data(rs_val),
        .rb_data(rt_val),
        .rc_data(rd_val)
    );

    wire [63:0] r31 = reg_file.registers[31];

    reg  [63:0] mem_rd_addr;
    wire [63:0] mem_rd_data;
    reg         mem_wr_en;
    reg  [63:0] mem_wr_addr, mem_wr_data;

    memory_module memory (
        .clk       (clk),
        .fetch_addr(pc),
        .fetch_data(fetch_data),
        .rd_addr   (mem_rd_addr),
        .rd_data   (mem_rd_data),
        .wr_en     (mem_wr_en),
        .wr_addr   (mem_wr_addr),
        .wr_data   (mem_wr_data)
    );

    // ---- ALU/FPU ----
    wire [63:0] alu_result;

    alu_fpu alu (
        .opcode(opcode),
        .rs_val(rs_val),
        .rt_val(rt_val),
        .rd_val(rd_val),
        .imm12 (imm12),
        .result(alu_result)
    );

    wire [63:0] simm = {{52{imm12[11]}}, imm12};

    reg [63:0] next_pc;
    reg        halt;

    always @(*) begin
        reg_we      = 1'b0;
        reg_wr_addr = dec_rd;
        reg_wr_data = 64'b0;
        mem_wr_en   = 1'b0;
        mem_wr_addr = 64'b0;
        mem_wr_data = 64'b0;
        mem_rd_addr = 64'b0;
        next_pc     = pc + 64'd4;
        halt        = 1'b0;

        case (opcode)
            // Logic
            `OP_AND, `OP_OR, `OP_XOR, `OP_NOT,
            `OP_SHFTR, `OP_SHFTRI, `OP_SHFTL, `OP_SHFTLI: begin
                reg_we      = 1'b1;
                reg_wr_data = alu_result;
            end

            // Integer arithmetic
            `OP_ADD, `OP_ADDI, `OP_SUB, `OP_SUBI,
            `OP_MUL, `OP_DIV: begin
                reg_we      = 1'b1;
                reg_wr_data = alu_result;
            end

            // FP arithmetic
            `OP_ADDF, `OP_SUBF, `OP_MULF, `OP_DIVF: begin
                reg_we      = 1'b1;
                reg_wr_data = alu_result;
            end

            // BR rd  →  pc = r[rd]
            `OP_BR: begin
                next_pc = rd_val;
            end

            // BRR rd  →  pc += r[rd]
            `OP_BRR: begin
                next_pc = pc + rd_val;
            end

            // BRR imm  →  pc += sext(imm)
            `OP_BRR2: begin
                next_pc = pc + simm;
            end

            // BRNZ rd, rs  →  if r[rs] != 0: pc = r[rd], else pc+4
            `OP_BRNZ: begin
                if (rs_val != 64'b0)
                    next_pc = rd_val;
            end

            // CALL rd  →  mem[r[31]-8] = pc+4 ; pc = r[rd]
            `OP_CALL: begin
                mem_wr_en   = 1'b1;
                mem_wr_addr = r31 - 64'd8;
                mem_wr_data = pc + 64'd4;
                next_pc     = rd_val;
            end

            // RETURN  →  pc = mem[r[31]-8]
            `OP_RETURN: begin
                mem_rd_addr = r31 - 64'd8;
                next_pc     = mem_rd_data;
            end

            // BRGT rd, rs, rt  →  if r[rs] > r[rt]: pc = r[rd]
            `OP_BRGT: begin
                if (rs_val > rt_val)
                    next_pc = rd_val;
            end

            // MOV rd, (rs)(imm)  →  rd = mem[r[rs]+sext(imm)]
            `OP_MOV: begin
                mem_rd_addr = rs_val + simm;
                reg_we      = 1'b1;
                reg_wr_data = mem_rd_data;
            end

            // MOV rd, rs
            `OP_MOV1: begin
                reg_we      = 1'b1;
                reg_wr_data = rs_val;
            end

            // MOV rd, imm12  (set lower 12 bits)
            `OP_MOV2: begin
                reg_we      = 1'b1;
                reg_wr_data = alu_result;
            end

            // MOV (rd)(imm), rs  →  mem[r[rd]+sext(imm)] = r[rs]
            `OP_MOV3: begin
                mem_wr_en   = 1'b1;
                mem_wr_addr = rd_val + simm;
                mem_wr_data = rs_val;
            end

            // PRIV: only halt (imm==0) implemented
            `OP_PRIV: begin
                if (imm12 == 12'h000)
                    halt = 1'b1;
            end

            default: begin end
        endcase
    end

    // ---- PC update ----
    always @(posedge clk) begin
        if (reset)
            pc <= `PC_START;
        else if (!halt)
            pc <= next_pc;
    end

endmodule
