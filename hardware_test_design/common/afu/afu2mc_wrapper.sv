// (C) 2001-2022 Intel Corporation. All rights reserved.
// Your use of Intel Corporation's design tools, logic functions and other 
// software and tools, and its AMPP partner logic functions, and any output 
// files from any of the foregoing (including device programming or simulation 
// files), and any associated documentation or information are expressly subject 
// to the terms and conditions of the Intel Program License Subscription 
// Agreement, Intel FPGA IP License Agreement, or other applicable 
// license agreement, including, without limitation, that your use is for the 
// sole purpose of programming logic devices manufactured by Intel and sold by 
// Intel or its authorized distributors.  Please refer to the applicable 
// agreement for further details.


// Copyright 2022 Intel Corporation.
//
// THIS SOFTWARE MAY CONTAIN PREPRODUCTION CODE AND IS PROVIDED BY THE
// COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED
// WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF
// MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
// LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
// CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
// SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR
// BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY,
// WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
// OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE,
// EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
///////////////////////////////////////////////////////////////////////
/*                COHERENCE-COMPLIANCE VALIDATION AFU

  Description   : FPGA CXL Compliance Engine Initiator AFU
                  Speaks to the AXI-to-CCIP+ translator.
                  This afu is the initiatior
                  The axi-to-ccip+ is the responder

  initial -> 07/12/2022 -> Antony Mathew
*/

import cxlip_top_pkg::*;
import cust_afu_pkg::*;

module afu2mc_wrapper#(
  parameter int unsigned FIFO_REQ_FROM_IP_DEPTH = 64,
  parameter int unsigned TIME_STAMP_FIFO_DEPTH = 640,
  parameter int unsigned FIFO_RSP_FROM_MC_DEPTH = 512,

  parameter int DDR_OFFSET = 32'h1000000, // 128B granularity
  parameter int fast_memory_bound = 32'h900000,
  // parameter int soft_reserved_memory_bound = 32'h100000,
  // parameter int slow_memory_add_cycle = 256,
  parameter int page_granularity = 32,
  parameter int device_capacity = 32'h20000
)(
      // Clocks
    input logic  afu_clk, 

        // Resets
    input logic  afu_rstn,

    // input logic  afu_clk_slow,
    // input logic  iopll_locked,

    input  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             mc2iafu_ready_eclk,
    input  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             mc2iafu_read_poison_eclk,
    input  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             mc2iafu_readdatavalid_eclk,
    // Error Correction Code (ECC)
    // Note *ecc_err_* are valid when mc2iafu_readdatavalid_eclk is active
    input  logic [cxlip_top_pkg::ALTECC_INST_NUMBER-1:0]     mc2iafu_ecc_err_corrected_eclk  [cxlip_top_pkg::MC_CHANNEL-1:0],
    input  logic [cxlip_top_pkg::ALTECC_INST_NUMBER-1:0]     mc2iafu_ecc_err_detected_eclk   [cxlip_top_pkg::MC_CHANNEL-1:0],
    input  logic [cxlip_top_pkg::ALTECC_INST_NUMBER-1:0]     mc2iafu_ecc_err_fatal_eclk      [cxlip_top_pkg::MC_CHANNEL-1:0],
    input  logic [cxlip_top_pkg::ALTECC_INST_NUMBER-1:0]     mc2iafu_ecc_err_syn_e_eclk      [cxlip_top_pkg::MC_CHANNEL-1:0],
    input  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             mc2iafu_ecc_err_valid_eclk,
    input  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             mc2iafu_cxlmem_ready,
    input  logic [cxlip_top_pkg::MC_HA_DP_DATA_WIDTH-1:0]    mc2iafu_readdata_eclk           [cxlip_top_pkg::MC_CHANNEL-1:0],
    input  logic [cxlip_top_pkg::MC_MDATA_WIDTH-1:0]         mc2iafu_rsp_mdata_eclk          [cxlip_top_pkg::MC_CHANNEL-1:0],
    
    
    output logic [cxlip_top_pkg::MC_HA_DP_DATA_WIDTH-1:0]    iafu2mc_writedata_eclk          [cxlip_top_pkg::MC_CHANNEL-1:0],
    output logic [cxlip_top_pkg::MC_HA_DP_BE_WIDTH-1:0]      iafu2mc_byteenable_eclk         [cxlip_top_pkg::MC_CHANNEL-1:0],
    output logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2mc_read_eclk,
    output logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2mc_write_eclk,
    output logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2mc_write_poison_eclk,
    output logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2mc_write_ras_sbe_eclk,    
    output logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2mc_write_ras_dbe_eclk,    
    output logic  [(cxlip_top_pkg::CXLIP_FULL_ADDR_MSB):(cxlip_top_pkg::CXLIP_FULL_ADDR_LSB)]   iafu2mc_address_eclk            [cxlip_top_pkg::MC_CHANNEL-1:0],
    output logic [cxlip_top_pkg::MC_MDATA_WIDTH-1:0]         iafu2mc_req_mdata_eclk          [cxlip_top_pkg::MC_CHANNEL-1:0],

                //CXL_IP to AFU to MC TOP Passthrough signals
    output  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2cxlip_ready_eclk,
    output  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2cxlip_read_poison_eclk,
    output  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2cxlip_readdatavalid_eclk,
    // Error Correction Code (ECC)
    // Note *ecc_err_* are valid when mc2iafu_readdatavalid_eclk is active
    output  logic [cxlip_top_pkg::ALTECC_INST_NUMBER-1:0]     iafu2cxlip_ecc_err_corrected_eclk  [cxlip_top_pkg::MC_CHANNEL-1:0],
    output  logic [cxlip_top_pkg::ALTECC_INST_NUMBER-1:0]     iafu2cxlip_ecc_err_detected_eclk   [cxlip_top_pkg::MC_CHANNEL-1:0],
    output  logic [cxlip_top_pkg::ALTECC_INST_NUMBER-1:0]     iafu2cxlip_ecc_err_fatal_eclk      [cxlip_top_pkg::MC_CHANNEL-1:0],
    output  logic [cxlip_top_pkg::ALTECC_INST_NUMBER-1:0]     iafu2cxlip_ecc_err_syn_e_eclk      [cxlip_top_pkg::MC_CHANNEL-1:0],
    output  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2cxlip_ecc_err_valid_eclk,
    output  logic [cxlip_top_pkg::MC_CHANNEL-1:0]             iafu2cxlip_cxlmem_ready,
    output  logic [cxlip_top_pkg::MC_HA_DP_DATA_WIDTH-1:0]    iafu2cxlip_readdata_eclk           [cxlip_top_pkg::MC_CHANNEL-1:0],
    output  logic [cxlip_top_pkg::MC_MDATA_WIDTH-1:0]         iafu2cxlip_rsp_mdata_eclk          [cxlip_top_pkg::MC_CHANNEL-1:0],
    
    input logic [cxlip_top_pkg::MC_HA_DP_DATA_WIDTH-1:0]      cxlip2iafu_writedata_eclk          [cxlip_top_pkg::MC_CHANNEL-1:0],
    input logic [cxlip_top_pkg::MC_HA_DP_BE_WIDTH-1:0]        cxlip2iafu_byteenable_eclk         [cxlip_top_pkg::MC_CHANNEL-1:0],
    input logic [cxlip_top_pkg::MC_CHANNEL-1:0]               cxlip2iafu_read_eclk,
    input logic [cxlip_top_pkg::MC_CHANNEL-1:0]               cxlip2iafu_write_eclk,
    input logic [cxlip_top_pkg::MC_CHANNEL-1:0]               cxlip2iafu_write_poison_eclk,
    input logic [cxlip_top_pkg::MC_CHANNEL-1:0]               cxlip2iafu_write_ras_sbe_eclk,    
    input logic [cxlip_top_pkg::MC_CHANNEL-1:0]               cxlip2iafu_write_ras_dbe_eclk,    
    input logic  [(cxlip_top_pkg::CXLIP_FULL_ADDR_MSB):(cxlip_top_pkg::CXLIP_FULL_ADDR_LSB)]      cxlip2iafu_address_eclk            [cxlip_top_pkg::MC_CHANNEL-1:0],
    input logic [cxlip_top_pkg::MC_MDATA_WIDTH-1:0]           cxlip2iafu_req_mdata_eclk          [cxlip_top_pkg::MC_CHANNEL-1:0],

   /*
   *   register access ports
   */
   input cust_afu_treg_req_t   treg_req,
  output cust_afu_treg_ack_t   treg_ack
   
);

  /* verilator lint_off WIDTH */

  localparam WR_TEST_REG = 21'h100;
  localparam BOUNDARY_1_REG = 21'h200;
  localparam BOUNDARY_2_REG = 21'h300;
  localparam BOUNDARY_3_REG = 21'h400;
  localparam ADD_CYCLE_1_REG = 21'h500;
  localparam ADD_CYCLE_2_REG = 21'h600;
  localparam ADD_CYCLE_3_REG = 21'h700;
  localparam ADD_CYCLE_4_REG = 21'h800;

  logic [31:0] csr_test_reg;
  logic [31:0] boundary_1_reg;
  logic [31:0] boundary_2_reg;
  logic [31:0] boundary_3_reg;
  logic [7:0] add_cycle_1_reg;
  logic [7:0] add_cycle_2_reg;
  logic [7:0] add_cycle_3_reg;
  logic [7:0] add_cycle_4_reg;
  // localparam  slow_memory_add_cycle = 256;
  // logic [7:0] slow_memory_add_cycle_reg;
// assign slow_memory_add_cycle_reg = 8'h10;
  logic [3:0] be;
  always_comb be = {4{treg_req.valid}} & treg_req.be;


  logic config_access; 
  assign config_access = treg_req.opcode[2]; 

  logic [31:0] mask ;
  assign mask[7:0]   = be[0]? 8'hFF:8'h0; 
  assign mask[15:8]  = be[1]? 8'hFF:8'h0; 
  assign mask[23:16] = be[2]? 8'hFF:8'h0; 
  assign mask[31:24] = be[3]? 8'hFF:8'h0; 


  always @(posedge afu_clk) begin: VALID_BLOCK
    if (treg_req.opcode[0]) begin  // write
      treg_ack.write_valid <= treg_req.valid;
      treg_ack.read_valid <= 1'b0;
    end
    else if (treg_req.opcode[1]) begin    // read
      treg_ack.read_valid <= treg_req.valid;
      treg_ack.write_valid <= 1'b0;
    end
    else begin
      treg_ack.write_valid <= 1'b0;
      treg_ack.read_valid <= 1'b0;
    end
  end

  always @(posedge afu_clk) begin: READ_DATA_BLOCK
    if (treg_req.valid && treg_req.opcode[1] && (treg_req.addr[20:0] == WR_TEST_REG)) begin
      treg_ack.data <= csr_test_reg + 32'h123;
    end
    else if (treg_req.valid && treg_req.opcode[1] && (treg_req.addr[20:0] == BOUNDARY_1_REG)) begin
      treg_ack.data <= boundary_1_reg;
    end
    else if (treg_req.valid && treg_req.opcode[1] && (treg_req.addr[20:0] == BOUNDARY_2_REG)) begin
      treg_ack.data <= boundary_2_reg;
    end
    else if (treg_req.valid && treg_req.opcode[1] && (treg_req.addr[20:0] == BOUNDARY_3_REG)) begin
      treg_ack.data <= boundary_3_reg;
    end
    else if (treg_req.valid && treg_req.opcode[1] && (treg_req.addr[20:0] == ADD_CYCLE_1_REG)) begin
      treg_ack.data <= add_cycle_1_reg;
    end
    else if (treg_req.valid && treg_req.opcode[1] && (treg_req.addr[20:0] == ADD_CYCLE_2_REG)) begin
      treg_ack.data <= add_cycle_2_reg;
    end
    else if (treg_req.valid && treg_req.opcode[1] && (treg_req.addr[20:0] == ADD_CYCLE_3_REG)) begin
      treg_ack.data <= add_cycle_3_reg;
    end
    else if (treg_req.valid && treg_req.opcode[1] && (treg_req.addr[20:0] == ADD_CYCLE_4_REG)) begin
      treg_ack.data <= add_cycle_4_reg;
    end
    else begin
      treg_ack.data <= 0;
    end
  end

  always @(posedge afu_clk) begin: WRITE_DATA_BLOCK
    if (treg_req.valid && treg_req.opcode[0] && (treg_req.addr[20:0] == WR_TEST_REG)) begin
      csr_test_reg <= treg_req.data & mask;
    end
    else if (treg_req.valid && treg_req.opcode[0] && (treg_req.addr[20:0] == BOUNDARY_1_REG)) begin
      boundary_1_reg <= treg_req.data & mask;
    end
    else if (treg_req.valid && treg_req.opcode[0] && (treg_req.addr[20:0] == BOUNDARY_2_REG)) begin
      boundary_2_reg <= treg_req.data & mask;
    end
    else if (treg_req.valid && treg_req.opcode[0] && (treg_req.addr[20:0] == BOUNDARY_3_REG)) begin
      boundary_3_reg <= treg_req.data & mask;
    end
    else if (treg_req.valid && treg_req.opcode[0] && (treg_req.addr[20:0] == ADD_CYCLE_1_REG)) begin
      add_cycle_1_reg <= treg_req.data & mask;
    end
    else if (treg_req.valid && treg_req.opcode[0] && (treg_req.addr[20:0] == ADD_CYCLE_2_REG)) begin
      add_cycle_2_reg <= treg_req.data & mask;
    end
    else if (treg_req.valid && treg_req.opcode[0] && (treg_req.addr[20:0] == ADD_CYCLE_3_REG)) begin
      add_cycle_3_reg <= treg_req.data & mask;
    end
    else if (treg_req.valid && treg_req.opcode[0] && (treg_req.addr[20:0] == ADD_CYCLE_4_REG)) begin
      add_cycle_4_reg <= treg_req.data & mask;
    end
  end


  logic [31:0] debug_read_req_counter [1:0];
  logic [31:0] debug_read_rsp_counter [1:0];

  generate
    for (genvar i = 0; i < 2; i++) begin
      always_ff @(posedge afu_clk) begin
        if (~afu_rstn)
          debug_read_req_counter[i] <= 0;
        if (cxlip2iafu_read_eclk[i])
          debug_read_req_counter[i] <= debug_read_req_counter[i] + 1;
      end
    end
  endgenerate

  generate
    for (genvar i = 0; i < 2; i++) begin
      always_ff @(posedge afu_clk) begin
        if (~afu_rstn)
          debug_read_rsp_counter[i] <= 0;
        if (iafu2cxlip_readdatavalid_eclk[i])
          debug_read_rsp_counter[i] <= debug_read_rsp_counter[i] + 1;
      end
    end
  endgenerate

  // (* max_fanout = "50" *) logic afu_clk_slow;
  // (* max_fanout = "50" *) logic iopll_locked;

  // iopll iopll_inst(
  //   .refclk(afu_clk),
  //   .rst(~afu_rstn),
  //   .locked(iopll_locked),
  //   .outclk_0(afu_clk_slow)
  // );

  // always_ff @(posedge afu_clk) begin
  //   if (~afu_rstn) begin
  //     iopll_locked <= 0;
  //     afu_clk_slow <= 0;
  //   end
  //   else begin
  //     iopll_locked <= 1;
  //     afu_clk_slow <= ~afu_clk_slow;
  //   end
  // end

  logic afu_clk_slow;
  logic iopll_locked;

  assign iopll_locked = afu_rstn;

  clock_control clock_control_inst(
    .inclk(afu_clk),
    .clock_div1x(),
    .clock_div2x(afu_clk_slow)
  );


  
  // latency bridge, form a illusion that it's mc
  logic [1:0] fake_mc_ready;
  cust_memory_req_t [1:0] memory_req_to_mc_slow;
  cust_memory_rsp_t [1:0] memory_rsp_from_fake_mc_slow;

  add_latency_interface #(
    .TIME_STAMP_FIFO_DEPTH(TIME_STAMP_FIFO_DEPTH),
    .FIFO_RSP_FROM_MC_DEPTH(FIFO_RSP_FROM_MC_DEPTH),
    .fast_memory_bound(fast_memory_bound)
  ) add_latency_interface_inst(
    .afu_clk(afu_clk),
    .afu_rstn(afu_rstn),

    .afu_clk_slow(afu_clk_slow),
    .iopll_locked(iopll_locked),

    .mc2iafu_ready_eclk(mc2iafu_ready_eclk),
    .mc2iafu_read_poison_eclk(mc2iafu_read_poison_eclk),
    .mc2iafu_readdatavalid_eclk(mc2iafu_readdatavalid_eclk),
    .mc2iafu_ecc_err_corrected_eclk(mc2iafu_ecc_err_corrected_eclk),
    .mc2iafu_ecc_err_detected_eclk(mc2iafu_ecc_err_detected_eclk),
    .mc2iafu_ecc_err_fatal_eclk(mc2iafu_ecc_err_fatal_eclk),
    .mc2iafu_ecc_err_syn_e_eclk(mc2iafu_ecc_err_syn_e_eclk),
    .mc2iafu_ecc_err_valid_eclk(mc2iafu_ecc_err_valid_eclk),
    .mc2iafu_cxlmem_ready(mc2iafu_cxlmem_ready),
    .mc2iafu_readdata_eclk(mc2iafu_readdata_eclk),
    .mc2iafu_rsp_mdata_eclk(mc2iafu_rsp_mdata_eclk),

    .iafu2mc_writedata_eclk(iafu2mc_writedata_eclk),
    .iafu2mc_byteenable_eclk(iafu2mc_byteenable_eclk),
    .iafu2mc_read_eclk(iafu2mc_read_eclk),
    .iafu2mc_write_eclk(iafu2mc_write_eclk),
    .iafu2mc_write_poison_eclk(iafu2mc_write_poison_eclk),
    .iafu2mc_write_ras_sbe_eclk(iafu2mc_write_ras_sbe_eclk),
    .iafu2mc_write_ras_dbe_eclk(iafu2mc_write_ras_dbe_eclk),
    .iafu2mc_address_eclk(iafu2mc_address_eclk),
    .iafu2mc_req_mdata_eclk(iafu2mc_req_mdata_eclk),

    .boundary_1_reg(boundary_1_reg),
    .boundary_2_reg(boundary_2_reg),
    .boundary_3_reg(boundary_3_reg),
    .add_cycle_1_reg(add_cycle_1_reg),
    .add_cycle_2_reg(add_cycle_2_reg),
    .add_cycle_3_reg(add_cycle_3_reg),
    .add_cycle_4_reg(add_cycle_4_reg),

    .memory_req_to_mc_slow(memory_req_to_mc_slow),
    .memory_rsp_from_fake_mc_slow(memory_rsp_from_fake_mc_slow),
    .mc_ready(fake_mc_ready)
  );


  cust_memory_req_t [1:0] remapped_memory_req_to_mc;
  cdc_module #(
    .FIFO_REQ_FROM_IP_DEPTH(FIFO_REQ_FROM_IP_DEPTH),
    .DDR_OFFSET(DDR_OFFSET),
    .fast_memory_bound(fast_memory_bound),
    .device_capacity(device_capacity)
  ) cdc_module_inst (
    .afu_clk(afu_clk),
    .afu_rstn(afu_rstn),

    .afu_clk_slow(afu_clk_slow),
    .iopll_locked(iopll_locked),

    .iafu2cxlip_ready_eclk(iafu2cxlip_ready_eclk),
    .iafu2cxlip_read_poison_eclk(iafu2cxlip_read_poison_eclk),
    .iafu2cxlip_readdatavalid_eclk(iafu2cxlip_readdatavalid_eclk),
    .iafu2cxlip_ecc_err_corrected_eclk(iafu2cxlip_ecc_err_corrected_eclk),
    .iafu2cxlip_ecc_err_detected_eclk(iafu2cxlip_ecc_err_detected_eclk),
    .iafu2cxlip_ecc_err_fatal_eclk(iafu2cxlip_ecc_err_fatal_eclk),
    .iafu2cxlip_ecc_err_syn_e_eclk(iafu2cxlip_ecc_err_syn_e_eclk),
    .iafu2cxlip_ecc_err_valid_eclk(iafu2cxlip_ecc_err_valid_eclk),
    .iafu2cxlip_cxlmem_ready(iafu2cxlip_cxlmem_ready),
    .iafu2cxlip_readdata_eclk(iafu2cxlip_readdata_eclk),
    .iafu2cxlip_rsp_mdata_eclk(iafu2cxlip_rsp_mdata_eclk),

    .cxlip2iafu_writedata_eclk(cxlip2iafu_writedata_eclk),
    .cxlip2iafu_byteenable_eclk(cxlip2iafu_byteenable_eclk),
    .cxlip2iafu_read_eclk(cxlip2iafu_read_eclk),
    .cxlip2iafu_write_eclk(cxlip2iafu_write_eclk),
    .cxlip2iafu_write_poison_eclk(cxlip2iafu_write_poison_eclk),
    .cxlip2iafu_write_ras_sbe_eclk(cxlip2iafu_write_ras_sbe_eclk),
    .cxlip2iafu_write_ras_dbe_eclk(cxlip2iafu_write_ras_dbe_eclk),
    .cxlip2iafu_address_eclk(cxlip2iafu_address_eclk),
    .cxlip2iafu_req_mdata_eclk(cxlip2iafu_req_mdata_eclk),


    .memory_rsp_from_mc_slow(memory_rsp_from_fake_mc_slow),
    .remapped_memory_req_to_mc(memory_req_to_mc_slow),

    .mc_ready(fake_mc_ready)
  );

endmodule