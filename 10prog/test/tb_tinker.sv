`timescale 1ns/1ps
// ============================================================
// Testbench for 10prog OOO Tinker CPU
// Compile:
//   iverilog -g2012 -o ../vvp/tb_tinker.vvp tb_tinker.sv ../tinker.sv
// Run:
//   vvp ../vvp/tb_tinker.vvp
// Waveform:
//   gtkwave ../sim/tb_tinker.vcd
// ============================================================

module tb_tinker;
    reg  clk;
    reg  reset;
    wire hlt;

    tinker_core dut (.clk(clk), .reset(reset), .hlt(hlt));

    initial clk = 0;
    always #5 clk = ~clk;

    // ------- memory / instruction helpers -------
    task write_instr;
        input [63:0] addr;
        input [31:0] instr;
        begin
            dut.memory.bytes[addr]   = instr[7:0];
            dut.memory.bytes[addr+1] = instr[15:8];
            dut.memory.bytes[addr+2] = instr[23:16];
            dut.memory.bytes[addr+3] = instr[31:24];
        end
    endtask

    task write_mem64;
        input [63:0] addr;
        input [63:0] val;
        begin
            dut.memory.bytes[addr]   = val[7:0];
            dut.memory.bytes[addr+1] = val[15:8];
            dut.memory.bytes[addr+2] = val[23:16];
            dut.memory.bytes[addr+3] = val[31:24];
            dut.memory.bytes[addr+4] = val[39:32];
            dut.memory.bytes[addr+5] = val[47:40];
            dut.memory.bytes[addr+6] = val[55:48];
            dut.memory.bytes[addr+7] = val[63:56];
        end
    endtask

    // opcodes
    localparam OP_AND    = 5'h00;
    localparam OP_OR     = 5'h01;
    localparam OP_XOR    = 5'h02;
    localparam OP_NOT    = 5'h03;
    localparam OP_SHFTL  = 5'h06;
    localparam OP_SHFTLI = 5'h07;
    localparam OP_ADD    = 5'h18;
    localparam OP_ADDI   = 5'h19;
    localparam OP_SUB    = 5'h1A;
    localparam OP_SUBI   = 5'h1B;
    localparam OP_MUL    = 5'h1C;
    localparam OP_MOV    = 5'h10;
    localparam OP_MOV2   = 5'h12;
    localparam OP_MOV3   = 5'h13;
    localparam OP_BRNZ   = 5'h0B;
    localparam OP_CALL   = 5'h0C;
    localparam OP_RETURN = 5'h0D;
    localparam OP_PRIV   = 5'h0F;
    localparam OP_ADDF   = 5'h14;
    localparam OP_SUBF   = 5'h15;
    localparam OP_MULF   = 5'h16;

    // waveform
    initial begin
        $dumpfile("../sim/tb_tinker.vcd");
        $dumpvars(0, tb_tinker);
    end

    // ============================================================
    // Test 1: Basic ALU operations
    // r1 = 100, r2 = 30
    // r3 = r1+r2 (130), r4 = r1-r2 (70)
    // r5 = r1&r2, r6 = r1|r2, r7 = r1^r2
    // ============================================================
    task test_alu;
        integer i;
        begin
            $display("=== Test: ALU ===");
            for (i = 0; i < 64; i = i + 1) dut.memory.bytes[32'h2000+i] = 8'h0;

            write_instr(64'h2000, {OP_MOV2,  5'd1, 5'd0, 5'd0, 12'd100});
            write_instr(64'h2004, {OP_MOV2,  5'd2, 5'd0, 5'd0, 12'd30});
            write_instr(64'h2008, {OP_ADD,   5'd3, 5'd1, 5'd2, 12'd0});
            write_instr(64'h200C, {OP_SUB,   5'd4, 5'd1, 5'd2, 12'd0});
            write_instr(64'h2010, {OP_AND,   5'd5, 5'd1, 5'd2, 12'd0});
            write_instr(64'h2014, {OP_OR,    5'd6, 5'd1, 5'd2, 12'd0});
            write_instr(64'h2018, {OP_XOR,   5'd7, 5'd1, 5'd2, 12'd0});
            write_instr(64'h201C, {OP_PRIV,  27'b0});

            reset = 1; @(posedge clk); @(posedge clk); reset = 0;
            for (i = 0; i < 500 && !hlt; i = i + 1) @(posedge clk);

            if (!hlt) $display("  FAIL: no halt");
            else begin
                $display("  ADD  r3=%0d %s",  dut.reg_file.registers[3],
                    dut.reg_file.registers[3]===64'd130 ? "PASS":"FAIL");
                $display("  SUB  r4=%0d %s",  dut.reg_file.registers[4],
                    dut.reg_file.registers[4]===64'd70  ? "PASS":"FAIL");
                $display("  AND  r5=%0d %s",  dut.reg_file.registers[5],
                    dut.reg_file.registers[5]===(64'd100 & 64'd30) ? "PASS":"FAIL");
                $display("  OR   r6=%0d %s",  dut.reg_file.registers[6],
                    dut.reg_file.registers[6]===(64'd100 | 64'd30) ? "PASS":"FAIL");
                $display("  XOR  r7=%0d %s",  dut.reg_file.registers[7],
                    dut.reg_file.registers[7]===(64'd100 ^ 64'd30) ? "PASS":"FAIL");
            end
        end
    endtask

    // ============================================================
    // Test 2: Load / Store
    // ============================================================
    task test_mem;
        integer i;
        begin
            $display("=== Test: Load/Store ===");
            for (i = 0; i < 64; i = i + 1) dut.memory.bytes[32'h2000+i] = 8'h0;

            write_mem64(64'h3000, 64'hDEADBEEFCAFEF00D);

            // r1 = 0x3000
            write_instr(64'h2000, {OP_MOV2,  5'd1, 5'd0, 5'd0, 12'd3});
            write_instr(64'h2004, {OP_SHFTLI,5'd1, 5'd0, 5'd0, 12'd12});
            // r2 = mem[r1+0]
            write_instr(64'h2008, {OP_MOV,   5'd2, 5'd1, 5'd0, 12'd0});
            // mem[r1+8] = r2
            write_instr(64'h200C, {OP_MOV3,  5'd1, 5'd2, 5'd0, 12'd8});
            // r3 = mem[r1+8]
            write_instr(64'h2010, {OP_MOV,   5'd3, 5'd1, 5'd0, 12'd8});
            write_instr(64'h2014, {OP_PRIV,  27'b0});

            reset = 1; @(posedge clk); @(posedge clk); reset = 0;
            for (i = 0; i < 500 && !hlt; i = i + 1) @(posedge clk);

            if (!hlt) $display("  FAIL: no halt");
            else if (dut.reg_file.registers[3] === 64'hDEADBEEFCAFEF00D)
                $display("  PASS: r3=0x%h", dut.reg_file.registers[3]);
            else
                $display("  FAIL: r3=0x%h (expected 0xDEADBEEFCAFEF00D)", dut.reg_file.registers[3]);
        end
    endtask

    // ============================================================
    // Test 3: BRNZ loop (count-down from 5)
    // ============================================================
    task test_branch;
        integer i;
        begin
            $display("=== Test: BRNZ loop ===");
            for (i = 0; i < 128; i = i + 1) dut.memory.bytes[32'h2000+i] = 8'h0;

            // r1=5, r2=0
            write_instr(64'h2000, {OP_MOV2,  5'd1, 5'd0, 5'd0, 12'd5});
            write_instr(64'h2004, {OP_MOV2,  5'd2, 5'd0, 5'd0, 12'd0});
            // r5 = 0x2014 (loop top)
            write_instr(64'h2008, {OP_MOV2,  5'd5, 5'd0, 5'd0, 12'd2});
            write_instr(64'h200C, {OP_SHFTLI,5'd5, 5'd0, 5'd0, 12'd12});
            write_instr(64'h2010, {OP_ADDI,  5'd5, 5'd0, 5'd0, 12'd20});
            // loop top (0x2014): r2++, r1--, BRNZ r5, r1
            write_instr(64'h2014, {OP_ADDI,  5'd2, 5'd0, 5'd0, 12'd1});
            write_instr(64'h2018, {OP_SUBI,  5'd1, 5'd0, 5'd0, 12'd1});
            write_instr(64'h201C, {OP_BRNZ,  5'd5, 5'd1, 5'd0, 12'd0});
            write_instr(64'h2020, {OP_PRIV,  27'b0});

            reset = 1; @(posedge clk); @(posedge clk); reset = 0;
            for (i = 0; i < 1000 && !hlt; i = i + 1) @(posedge clk);

            if (!hlt) $display("  FAIL: no halt");
            else if (dut.reg_file.registers[2]===64'd5 && dut.reg_file.registers[1]===64'd0)
                $display("  PASS: r2=%0d r1=%0d", dut.reg_file.registers[2], dut.reg_file.registers[1]);
            else
                $display("  FAIL: r2=%0d (exp 5) r1=%0d (exp 0)",
                    dut.reg_file.registers[2], dut.reg_file.registers[1]);
        end
    endtask

    // ============================================================
    // Test 4: CALL / RETURN
    // ============================================================
    task test_call_ret;
        integer i;
        begin
            $display("=== Test: CALL/RETURN ===");
            for (i = 0; i < 256; i = i + 1) dut.memory.bytes[32'h2000+i] = 8'h0;

            // r6 = 0x2040 (function address)
            write_instr(64'h2000, {OP_MOV2,  5'd6, 5'd0, 5'd0, 12'd2});
            write_instr(64'h2004, {OP_SHFTLI,5'd6, 5'd0, 5'd0, 12'd12});
            write_instr(64'h2008, {OP_ADDI,  5'd6, 5'd0, 5'd0, 12'd64});
            write_instr(64'h200C, {OP_CALL,  5'd6, 5'd0, 5'd0, 12'd0});
            // after return: r3 = 0x99
            write_instr(64'h2010, {OP_MOV2,  5'd3, 5'd0, 5'd0, 12'h099});
            write_instr(64'h2014, {OP_PRIV,  27'b0});

            // function at 0x2040: r2 = 7; return
            write_instr(64'h2040, {OP_MOV2,  5'd2, 5'd0, 5'd0, 12'd7});
            write_instr(64'h2044, {OP_RETURN, 27'b0});

            reset = 1; @(posedge clk); @(posedge clk); reset = 0;
            for (i = 0; i < 1000 && !hlt; i = i + 1) @(posedge clk);

            if (!hlt) $display("  FAIL: no halt");
            else begin
                $display("  r2=%0d %s", dut.reg_file.registers[2],
                    dut.reg_file.registers[2]===64'd7    ? "PASS":"FAIL");
                $display("  r3=0x%h %s", dut.reg_file.registers[3],
                    dut.reg_file.registers[3]===64'h99   ? "PASS":"FAIL");
            end
        end
    endtask

    // ============================================================
    // Test 5: MUL
    // ============================================================
    task test_mul;
        integer i;
        begin
            $display("=== Test: MUL ===");
            for (i = 0; i < 32; i = i + 1) dut.memory.bytes[32'h2000+i] = 8'h0;

            write_instr(64'h2000, {OP_MOV2, 5'd1, 5'd0, 5'd0, 12'd6});
            write_instr(64'h2004, {OP_MOV2, 5'd2, 5'd0, 5'd0, 12'd7});
            write_instr(64'h2008, {OP_MUL,  5'd3, 5'd1, 5'd2, 12'd0});
            write_instr(64'h200C, {OP_PRIV, 27'b0});

            reset = 1; @(posedge clk); @(posedge clk); reset = 0;
            for (i = 0; i < 500 && !hlt; i = i + 1) @(posedge clk);

            if (!hlt) $display("  FAIL: no halt");
            else $display("  MUL r3=%0d %s", dut.reg_file.registers[3],
                    dut.reg_file.registers[3]===64'd42 ? "PASS":"FAIL");
        end
    endtask

    // ============================================================
    // Test 6: FP ADD
    // ============================================================
    task test_fp;
        integer i;
        reg [63:0] fa, fb, expected;
        begin
            $display("=== Test: ADDF ===");
            for (i = 0; i < 32; i = i + 1) dut.memory.bytes[32'h2000+i] = 8'h0;

            // Store 1.0 and 2.0 in memory, load to r1,r2, ADDF r3,r1,r2
            fa = 64'h3FF0000000000000; // 1.0
            fb = 64'h4000000000000000; // 2.0
            write_mem64(64'h3100, fa);
            write_mem64(64'h3108, fb);

            // r4 = 0x3100
            write_instr(64'h2000, {OP_MOV2,  5'd4, 5'd0, 5'd0, 12'd3});
            write_instr(64'h2004, {OP_SHFTLI,5'd4, 5'd0, 5'd0, 12'd12});
            write_instr(64'h2008, {OP_ADDI,  5'd4, 5'd0, 5'd0, 12'd256});
            write_instr(64'h200C, {OP_MOV,   5'd1, 5'd4, 5'd0, 12'd0});   // r1 = 1.0
            write_instr(64'h2010, {OP_MOV,   5'd2, 5'd4, 5'd0, 12'd8});   // r2 = 2.0
            write_instr(64'h2014, {OP_ADDF,  5'd3, 5'd1, 5'd2, 12'd0});   // r3 = 3.0
            write_instr(64'h2018, {OP_PRIV,  27'b0});

            expected = 64'h4008000000000000; // 3.0

            reset = 1; @(posedge clk); @(posedge clk); reset = 0;
            for (i = 0; i < 500 && !hlt; i = i + 1) @(posedge clk);

            if (!hlt) $display("  FAIL: no halt");
            else $display("  ADDF r3=0x%h %s", dut.reg_file.registers[3],
                    dut.reg_file.registers[3]===expected ? "PASS":"FAIL");
        end
    endtask

    // ============================================================
    initial begin
        $display("===== tinker_core OOO testbench =====");
        reset = 1; repeat(4) @(posedge clk); reset = 0;

        test_alu;
        test_mem;
        test_branch;
        test_call_ret;
        test_mul;
        test_fp;

        $display("===== done =====");
        $finish;
    end

    // Timeout guard
    initial begin
        #200000;
        $display("TIMEOUT");
        $finish;
    end

endmodule
