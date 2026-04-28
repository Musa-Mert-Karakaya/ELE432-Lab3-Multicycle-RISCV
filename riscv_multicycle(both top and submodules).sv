// ============================================================
// riscv_multicycle.sv  –  Multicycle RISC-V Processor
// ELE432 Lab 3
/* 	MUSA MERT KARAKAYA
	2210357056			*/
// ============================================================


// ============================================================
// TOP MODULE
// ============================================================
module top(
    input  logic        clk, reset,
    output logic [31:0] WriteData, DataAdr,
    output logic        MemWrite
);
    logic [31:0] ReadData;

    riscv rv(clk, reset, DataAdr, WriteData, MemWrite, ReadData);

    mem memory(clk, MemWrite, DataAdr, WriteData, ReadData);

endmodule


// ============================================================
// RISCV  (controller + datapath, no memory inside)
// ============================================================
module riscv(
    input  logic        clk, reset,
    output logic [31:0] Adr, WriteData,
    output logic        MemWrite,
    input  logic [31:0] ReadData
);
    logic [1:0] ResultSrc, ALUSrcA, ALUSrcB, ImmSrc;
	logic [2:0] ALUControl;
	logic PCWrite, AdrSrc, IRWrite, RegWrite;
	logic        Zero;
    logic [31:0] Instr;
	controller c(clk, reset, Instr[6:0], Instr[14:12], Instr[30],
                 Zero, ImmSrc, ALUSrcA, ALUSrcB, ResultSrc,
                 AdrSrc, ALUControl, IRWrite, PCWrite, RegWrite, MemWrite);
    datapath dp(clk, reset, PCWrite, AdrSrc, IRWrite, RegWrite,
                ResultSrc, ALUControl, ALUSrcA, ALUSrcB, ImmSrc,
                Zero, Instr, Adr, WriteData, ReadData);
endmodule


// ============================================================
// DATAPATH
// ============================================================
module datapath(
    input  logic        clk, reset,
    // Control inputs
    input  logic        PCWrite,
    input  logic        AdrSrc,
    input  logic        IRWrite,
    input  logic        RegWrite,
    input  logic [1:0]  ResultSrc,
    input  logic [2:0]  ALUControl,
    input  logic [1:0]  ALUSrcA,
    input  logic [1:0]  ALUSrcB,
    input  logic [1:0]  ImmSrc,
    // Status output
    output logic        Zero,
    // Instruction (to controller)
    output logic [31:0] Instr,
    // Memory interface
    output logic [31:0] Adr, WriteData,
    input  logic [31:0] ReadData
);

    // --------------------------------------------------------
    // Internal signal declarations
    // --------------------------------------------------------
    logic [31:0] PC, OldPC;
    logic [31:0] A, B;                   // reg file read registers
    logic [31:0] ImmExt;
    logic [31:0] SrcA, SrcB;             // ALU inputs
    logic [31:0] ALUResult, ALUOut;      // ALU output and its register
    logic [31:0] Result;                 // write-back / next PC source
    logic [31:0] Data;                   // memory read register
	logic [31:0] RD1;
	logic [31:0] RD2;
    // --------------------------------------------------------
    // PC register
	flopenr #(32) pcreg(clk, reset, PCWrite, Result, PC);
    // Adr mux  (selects PC or ALUOut for memory address)
	mux2 #(32) adrmux(PC, ALUOut, AdrSrc, Adr);
    //Instruction Register  (flopenr, enabled by IRWrite)
	flopenr #(32) instreg(clk, reset, IRWrite, ReadData, Instr);
    //OldPC register  (plain flopr, always captures PC)
	flopenr #(32) oldpcreg(clk, reset,IRWrite, PC, OldPC);
	//Register File
	regfile rf(clk, RegWrite, Instr[19:15], Instr[24:20], 
				Instr[11:7], Result, RD1, RD2);
	extend ext(Instr[31:7], ImmSrc, ImmExt);
	flopr #(32) regB(clk, reset, RD2, B);
	assign WriteData = B;
    //A register  (plain flopr, holds rs1 read data)
	flopr #(32) regA(clk, reset, RD1, A);
    //ALUSrcA mux  (3-way: PC, OldPC, A)
	mux3 #(32) alusrcA(PC, OldPC, A, ALUSrcA, SrcA);
    //ALUSrcB mux  (3-way: B, ImmExt, 32'd4)
	mux3 #(32) alusrcB(B, ImmExt, 32'd4, ALUSrcB, SrcB);
    //ALU  (reused from single-cycle)
	alu alu(SrcA, SrcB, ALUControl, ALUResult, Zero);
	flopr #(32) aluoutreg(clk, reset, ALUResult, ALUOut);
    //Result mux  (3-way: ALUOut, Data, ALUResult)
	mux3 #(32) resultmux(ALUOut, Data, ALUResult, ResultSrc, Result);
	flopr #(32) datareg(clk, reset, ReadData, Data);
endmodule


// ============================================================
// UNIFIED MEMORY  (instruction + data, single RAM)
// ============================================================
module mem(
    input  logic        clk, we,
    input  logic [31:0] a, wd,
    output logic [31:0] rd
);
    logic [31:0] RAM[63:0];

    initial $readmemh("memfile.txt", RAM);

    assign rd = RAM[a[31:2]];

    always_ff @(posedge clk)
        if (we) RAM[a[31:2]] <= wd; /*since each word is 4 bytes,
									we drop the bottom 2 bits to convert 
									a byte address into a word index. */

endmodule


// ============================================================
// FLOPENR  –  Flip-flop with synchronous Enable and async Reset
// ============================================================
module flopenr #(parameter WIDTH = 32)(
    input  logic             clk, reset, en,
    input  logic [WIDTH-1:0] d,
    output logic [WIDTH-1:0] q
);
	always_ff @(posedge clk, posedge reset)
		if(reset)	q <= 0;
		else if(en)	q <= d;
endmodule


// ============================================================
// BUILDING BLOCKS (reused from single-cycle — no changes)
// ============================================================

module flopr #(parameter WIDTH = 8)
             (input  logic             clk, reset,
              input  logic [WIDTH-1:0] d,
              output logic [WIDTH-1:0] q);
  always_ff @(posedge clk, posedge reset)
    if (reset) q <= 0;
    else       q <= d;
endmodule

module mux2 #(parameter WIDTH = 8)
             (input  logic [WIDTH-1:0] d0, d1,
              input  logic             s,
              output logic [WIDTH-1:0] y);
  assign y = s ? d1 : d0;
endmodule

module mux3 #(parameter WIDTH = 8)
             (input  logic [WIDTH-1:0] d0, d1, d2,
              input  logic [1:0]       s,
              output logic [WIDTH-1:0] y);
  assign y = s[1] ? d2 : (s[0] ? d1 : d0);
endmodule

module adder(input  logic [31:0] a, b,
             output logic [31:0] y);
  assign y = a + b;
endmodule

module extend(input  logic [31:7] instr,
              input  logic [1:0]  immsrc,
              output logic [31:0] immext);
  always_comb
    case(immsrc)
      2'b00: immext = {{20{instr[31]}}, instr[31:20]};
      2'b01: immext = {{20{instr[31]}}, instr[31:25], instr[11:7]};
      2'b10: immext = {{20{instr[31]}}, instr[7], instr[30:25],
                       instr[11:8], 1'b0};
      2'b11: immext = {{12{instr[31]}}, instr[19:12], instr[20],
                       instr[30:21], 1'b0};
      default: immext = 32'bx;
    endcase
endmodule

module regfile(input  logic        clk,
               input  logic        we3,
               input  logic [4:0]  a1, a2, a3,
               input  logic [31:0] wd3,
               output logic [31:0] rd1, rd2);
  logic [31:0] rf[31:0];
  always_ff @(posedge clk)
    if (we3) rf[a3] <= wd3;
  assign rd1 = (a1 != 0) ? rf[a1] : 32'b0;
  assign rd2 = (a2 != 0) ? rf[a2] : 32'b0;
endmodule

module alu(input  logic [31:0] a, b,
           input  logic [2:0]  alucontrol,
           output logic [31:0] result,
           output logic        zero);
  logic [31:0] condinvb, sum;
  logic        overflow, cout;
  assign condinvb = alucontrol[0] ? ~b : b;
  assign {cout, sum} = a + condinvb + {31'b0, alucontrol[0]};
  assign overflow = (~(a[31] ^ b[31] ^ alucontrol[0])) & (a[31] ^ sum[31]);
  always_comb
    case (alucontrol)
      3'b000:  result = sum;
      3'b001:  result = sum;
      3'b010:  result = a & b;
      3'b011:  result = a | b;
      3'b101:  result = {31'b0, (sum[31] ^ overflow)};
      default: result = 32'bx;
    endcase
  assign zero = (result == 32'b0);
endmodule

module controller(
    input  logic        clk, reset,
    input  logic [6:0]  op,
    input  logic [2:0]  funct3,
    input  logic        funct7b5,
    input  logic        zero,
    output logic [1:0]  immsrc,
    output logic [1:0]  alusrca, alusrcb,
    output logic [1:0]  resultsrc,
    output logic        adrsrc,
    output logic [2:0]  alucontrol,
    output logic        irwrite, pcwrite, 
    output logic        regwrite, memwrite
);

    logic [1:0] aluop;
    logic       branch, pcupdate;

maindec md(
    .clk(clk), .reset(reset),
    .op(op),
    .alusrca(alusrca), .alusrcb(alusrcb),
    .resultsrc(resultsrc), .adrsrc(adrsrc),
    .aluop(aluop),
    .irwrite(irwrite),
    .pcupdate(pcupdate),
    .regwrite(regwrite), .memwrite(memwrite),
    .branch(branch)
);
    
	aludec  	ad(.opb5(op[5]), .funct3(funct3), .funct7b5(funct7b5), .ALUOp(aluop), .ALUControl(alucontrol));                                     
    
	instrdec 	id(.op(op), .ImmSrc(immsrc));

    assign pcwrite = pcupdate | (branch & zero);

endmodule

// MainDec Submodule-------------------------
module maindec(
    input  logic        clk, reset,
    input  logic [6:0]  op,
    output logic [1:0]  alusrca, alusrcb,
    output logic [1:0]  resultsrc,
    output logic        adrsrc,
    output logic [1:0]  aluop,
    output logic        irwrite, pcupdate,
    output logic        regwrite, memwrite,
    output logic        branch
);
logic [3:0] state, nextstate;

always_ff @(posedge clk, posedge reset)
    if (reset) state <= 4'd0;  // reset → S0 Fetch
    else       state <= nextstate;
	always_comb begin
    case(state)
        4'd0: nextstate = 4'd1;  // Fetch → always Decode
        4'd1: case(op)           // Decode → depends on op
			7'b0000011: nextstate = 4'd2 ; // lw
			7'b0100011: nextstate = 4'd2 ; // sw
			7'b0110011: nextstate = 4'd6 ; // R-type
			7'b0010011: nextstate = 4'd8 ; // I-type Alu
			7'b1101111: nextstate = 4'd9 ; // jal
			7'b1100011: nextstate = 4'd10; // beq
			default:	nextstate = 4'd0 ;
        endcase
		4'd2: case(op)
			7'b0000011: nextstate = 4'd3 ;
			7'b0100011: nextstate = 4'd5 ;
			default: 	nextstate = 4'd0 ;
			endcase
		4'd3: nextstate = 4'd4;
		4'd4: nextstate = 4'd0;
		4'd5: nextstate = 4'd0;
		4'd6: nextstate = 4'd7;
		4'd7: nextstate = 4'd0;
		4'd8: nextstate = 4'd7;
		4'd9: nextstate = 4'd7;
		4'd10:nextstate = 4'd0;
		default: nextstate = 4'd0;
    endcase
end
always_comb begin
    // default everything to 0 first
    {alusrca, alusrcb, resultsrc, adrsrc, aluop,
     irwrite, pcupdate, regwrite, memwrite, branch} = '0;
    
        case(state)
            4'd0: begin  // Fetch
                irwrite   = 1'b1;
                pcupdate  = 1'b1;
                alusrca   = 2'b00;
                alusrcb   = 2'b10;
                aluop     = 2'b00;
                resultsrc = 2'b10;
            end
            4'd1: begin  // Decode
                alusrca = 2'b01;
                alusrcb = 2'b01;
                aluop   = 2'b00;
            end
            4'd2: begin  // MemAdr
                alusrca = 2'b10;
                alusrcb = 2'b01;
                aluop   = 2'b00;
            end
            4'd3: begin  // MemRead
                resultsrc = 2'b00;
                adrsrc    = 1'b1;
            end
            4'd4: begin  // MemWB
                resultsrc = 2'b01;
                regwrite  = 1'b1;
            end
            4'd5: begin  // MemWrite
                resultsrc = 2'b00;
                adrsrc    = 1'b1;
                memwrite  = 1'b1;
            end
            4'd6: begin  // ExecuteR
                alusrca = 2'b10;
                alusrcb = 2'b00;
                aluop   = 2'b10;
            end
            4'd7: begin  // ALUWB
                resultsrc = 2'b00;
                regwrite  = 1'b1;
            end
            4'd8: begin  // ExecuteI
                alusrca = 2'b10;
                alusrcb = 2'b01;
                aluop   = 2'b10;
            end
            4'd9: begin  // JAL
                alusrca   = 2'b01;
                alusrcb   = 2'b10;
                aluop     = 2'b00;
                resultsrc = 2'b00;
                pcupdate  = 1'b1;
            end
            4'd10: begin  // BEQ
                alusrca   = 2'b10;
                alusrcb   = 2'b00;
                aluop     = 2'b01;
                resultsrc = 2'b00;
                branch    = 1'b1;
            end
        endcase
    end
endmodule

// AluDec Submodule--------------------------
module aludec(input logic opb5,
	 input logic [2:0] funct3,
	 input logic funct7b5,
	 input logic [1:0] ALUOp,
	 output logic [2:0] ALUControl);
	 logic RtypeSub;
	 assign RtypeSub = funct7b5 & opb5; // TRUE for R-type subtract instruction
	 always_comb
		 case(ALUOp)
		 2'b00: ALUControl = 3'b000; // addition
		 2'b01: ALUControl = 3'b001; // subtraction
			default: case(funct3) // R-type or I-type ALU
			3'b000: if (RtypeSub)
			ALUControl = 3'b001; // sub
			else
			ALUControl = 3'b000; // add, addi
			3'b010: ALUControl = 3'b101; // slt, slti
			3'b110: ALUControl = 3'b011; // or, ori
			3'b111: ALUControl = 3'b010; // and, andi
			default: ALUControl = 3'bxxx; // ???
			endcase
		 endcase
endmodule

// InstrDec Submodule-------------------------
module instrdec (input logic [6:0] op,
	 output logic [1:0] ImmSrc);
	 always_comb
	 case(op)
		 7'b0110011: ImmSrc = 2'bxx; // R-type
		 7'b0010011: ImmSrc = 2'b00; // I-type ALU
		 7'b0000011: ImmSrc = 2'b00; // lw
		 7'b0100011: ImmSrc = 2'b01; // sw
		 7'b1100011: ImmSrc = 2'b10; // beq
		 7'b1101111: ImmSrc = 2'b11; // jal
		 default: ImmSrc = 2'bxx;    // ???
	 endcase
endmodule