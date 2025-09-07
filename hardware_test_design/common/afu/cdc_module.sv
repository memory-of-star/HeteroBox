import cxlip_top_pkg::*;
import cust_afu_pkg::*;

// two channel share one table in dram with page granularity
// for every req from ip, if remap cache miss, we need to issue read req to remap table in dram
// when migration happen, we need to update the remap cache (or remap table in dram)

module cdc_module#(
  parameter int unsigned FIFO_REQ_FROM_IP_DEPTH = 64,
  parameter int DDR_OFFSET = 32'h1000000, // 128B granularity
  parameter int fast_memory_bound = 32'h900000,
  parameter int device_capacity = 32'h20000   // 16GB memory space, 4KB granularity, 4M entries, 32bit(4B) per entry, 16MB space for remap table, 0x20000 in 128B granularity
  // parameter int soft_reserved_memory_bound = 32'h100000,
)(
    // Clocks
    input logic  afu_clk, 
    // Resets
    input logic  afu_rstn,

    input logic afu_clk_slow,
    input logic iopll_locked,
    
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


    input cust_memory_rsp_t [1:0] memory_rsp_from_mc_slow,
    output cust_memory_req_t  [1:0] remapped_memory_req_to_mc,

    input logic [1:0] mc_ready
);


    assign iafu2cxlip_ready_eclk = 2'h3; // deprecated signal 

    cust_memory_req_t [1:0] memory_req_from_ip;
    cust_memory_rsp_t [1:0] memory_rsp_to_ip;

    generate
      for (genvar i = 0; i < 2; i++) begin: connect_req_from_ip
        assign memory_req_from_ip[i].read_eclk = cxlip2iafu_read_eclk[i];
        assign memory_req_from_ip[i].write_eclk = cxlip2iafu_write_eclk[i];
        assign memory_req_from_ip[i].address_eclk = cxlip2iafu_address_eclk[i];
        assign memory_req_from_ip[i].writedata_eclk = cxlip2iafu_writedata_eclk[i];
        assign memory_req_from_ip[i].byteenable_eclk = cxlip2iafu_byteenable_eclk[i];
        assign memory_req_from_ip[i].write_poison_eclk = cxlip2iafu_write_poison_eclk[i];
        assign memory_req_from_ip[i].write_ras_sbe_eclk = cxlip2iafu_write_ras_sbe_eclk[i];
        assign memory_req_from_ip[i].write_ras_dbe_eclk = cxlip2iafu_write_ras_dbe_eclk[i];
        assign memory_req_from_ip[i].req_mdata_eclk = cxlip2iafu_req_mdata_eclk[i];
      end 
    endgenerate

    generate
      for (genvar i = 0; i < 2; i++) begin: connect_rsp_to_ip
        assign iafu2cxlip_readdatavalid_eclk[i]     = memory_rsp_to_ip[i].readdatavalid_eclk    ;
        assign iafu2cxlip_readdata_eclk[i]          = memory_rsp_to_ip[i].readdata_eclk         ;
        assign iafu2cxlip_ecc_err_corrected_eclk[i] = memory_rsp_to_ip[i].ecc_err_corrected_eclk;
        assign iafu2cxlip_ecc_err_detected_eclk[i]  = memory_rsp_to_ip[i].ecc_err_detected_eclk ;
        assign iafu2cxlip_ecc_err_fatal_eclk[i]     = memory_rsp_to_ip[i].ecc_err_fatal_eclk    ;
        assign iafu2cxlip_ecc_err_syn_e_eclk[i]     = memory_rsp_to_ip[i].ecc_err_syn_e_eclk    ;
        assign iafu2cxlip_ecc_err_valid_eclk[i]     = memory_rsp_to_ip[i].ecc_err_valid_eclk    ;
        assign iafu2cxlip_read_poison_eclk[i]       = memory_rsp_to_ip[i].read_poison_eclk      ;
        assign iafu2cxlip_rsp_mdata_eclk[i]         = memory_rsp_to_ip[i].rsp_mdata_eclk        ;
      end
    endgenerate

    // input queue
    logic [$clog2(FIFO_REQ_FROM_IP_DEPTH):0] fifo_from_ip_req_usage [1:0];
    cust_memory_req_t [1:0] fifo_req_from_ip_data_o;
    logic [1:0] fifo_from_ip_req_empty_o;
    logic [1:0] fifo_from_ip_req_full_o;
    logic [1:0] fifo_from_ip_req_fetch;

    
    generate
      for (genvar i = 0; i < 2; i++) begin: fifo_from_ip_req
        fifo_v3 #(
          .DATA_WIDTH(641),
          .DEPTH(FIFO_REQ_FROM_IP_DEPTH)
        ) fifo_from_ip_req_inst
        (
          .clk_i(afu_clk),
          .rst_ni(afu_rstn),
          .flush_i(1'b0),
          .data_i(memory_req_from_ip[i]),
          .push_i(memory_req_from_ip[i].read_eclk | memory_req_from_ip[i].write_eclk),
          .pop_i(fifo_from_ip_req_fetch[i] & iopll_locked), 

          .full_o(fifo_from_ip_req_full_o[i]),
          .empty_o(fifo_from_ip_req_empty_o[i]),
          .usage_o(fifo_from_ip_req_usage[i]),
          .data_o(fifo_req_from_ip_data_o[i]) // temporaily, we need to do remap between data_o and memory_req_to_mc
        );
      end
    endgenerate


    // back pressure to cxl ip
    always_comb begin
      for (int i = 0; i < 2; i++) begin
      if (~iopll_locked)
        iafu2cxlip_cxlmem_ready[i] = 1'b0;
      if (fifo_from_ip_req_usage[i] < FIFO_REQ_FROM_IP_DEPTH - 15)
        iafu2cxlip_cxlmem_ready[i] = 1'b1;
      else
        iafu2cxlip_cxlmem_ready[i] = 1'b0;
      end
    end

    cust_memory_req_t [1:0] memory_req_from_ip_slow;
    cust_memory_rsp_t [1:0] memory_rsp_to_ip_slow;

    logic [1:0] memory_req_from_ip_cdc_fifo_n_empty;
    logic [1:0] memory_req_from_ip_cdc_fifo_pop;

    logic [1:0] memory_rsp_to_ip_cdc_fifo_n_full;
    logic [1:0] memory_rsp_to_ip_cdc_fifo_n_empty;
    logic [1:0] memory_rsp_to_ip_cdc_fifo_push;
    cust_memory_rsp_t [1:0] memory_rsp_to_ip_cdc_fifo_data_o;


    generate
    for (genvar i = 0; i < 2; i++) begin
      cdc_fifo_gray #(
            .WIDTH (641),
            .LOG_DEPTH (3), // num of entries
            .T(logic [640:0]),
            .SYNC_STAGES(2)
        )
        memory_req_from_ip_cdc_fifo(
            .src_rst_ni (afu_rstn),
            .src_clk_i  (afu_clk),
            .src_data_i (fifo_req_from_ip_data_o[i]),
            .src_valid_i(~fifo_from_ip_req_empty_o[i] & iopll_locked),
            .src_ready_o(fifo_from_ip_req_fetch[i]),

            .dst_rst_ni (iopll_locked),
            .dst_clk_i  (afu_clk_slow),
            .dst_data_o (memory_req_from_ip_slow[i]),
            .dst_valid_o(memory_req_from_ip_cdc_fifo_n_empty[i]),
            .dst_ready_i(memory_req_from_ip_cdc_fifo_pop[i])
        );

        cdc_fifo_gray #(
            .WIDTH (561),
            .LOG_DEPTH (3), // num of entries
            .T(logic [560:0]),
            .SYNC_STAGES(2)
        )
        memory_rsp_to_ip_cdc_fifo(
            .src_rst_ni (iopll_locked),
            .src_clk_i  (afu_clk_slow),
            .src_data_i (memory_rsp_from_mc_slow[i]),
            .src_valid_i(memory_rsp_to_ip_cdc_fifo_push[i]),
            .src_ready_o(memory_rsp_to_ip_cdc_fifo_n_full[i]),

            .dst_rst_ni (afu_rstn),
            .dst_clk_i  (afu_clk),
            .dst_data_o (memory_rsp_to_ip_cdc_fifo_data_o[i]),
            .dst_valid_o(memory_rsp_to_ip_cdc_fifo_n_empty[i]),
            .dst_ready_i(1'b1)  // ip works in 400M, can always accept data
        );
    end
  endgenerate


// delete duplicated signal
  always_comb begin
    for (int i = 0; i < 2; i++) begin

      if (memory_req_from_ip_cdc_fifo_n_empty[i] & mc_ready[i]) begin
        remapped_memory_req_to_mc[i] = memory_req_from_ip_slow[i];
      end
      else begin
        remapped_memory_req_to_mc[i] = 0;
      end

      if (memory_rsp_to_ip_cdc_fifo_n_empty[i])
        memory_rsp_to_ip[i] = memory_rsp_to_ip_cdc_fifo_data_o[i];
      else
        memory_rsp_to_ip[i] = 0;
    end
  end



  // pop push logic
    generate
      for (genvar i = 0; i < 2; i++) begin
        always_comb begin
          memory_req_from_ip_cdc_fifo_pop[i] = mc_ready[i]; // we can always pop memory_req_from_ip_cdc_fifo
          memory_rsp_to_ip_cdc_fifo_push[i] = memory_rsp_from_mc_slow[i].readdatavalid_eclk;
        end
      end
    endgenerate



endmodule