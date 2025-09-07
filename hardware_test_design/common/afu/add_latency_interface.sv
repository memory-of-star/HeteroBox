
import cxlip_top_pkg::*;
import cust_afu_pkg::*;

module add_latency_interface#(
  parameter int unsigned TIME_STAMP_FIFO_DEPTH = 640,
  parameter int unsigned FIFO_RSP_FROM_MC_DEPTH = 512,
  parameter int fast_memory_bound =32'h900000,
  parameter int DDR_OFFSET = 32'h1000000,
  parameter int TIME_STAMP_WIDTH = 48,
  parameter int FIFO_FROM_MC_RSP_DEPTH = 128
  // parameter int slow_memory_add_cycle = 256
)(
    input logic afu_clk,
    input logic afu_rstn,

    input logic afu_clk_slow,
    input logic iopll_locked,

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


    input logic [31:0] boundary_1_reg,
    input logic [31:0] boundary_2_reg,
    input logic [31:0] boundary_3_reg,
    input logic [7:0] add_cycle_1_reg,
    input logic [7:0] add_cycle_2_reg,
    input logic [7:0] add_cycle_3_reg,
    input logic [7:0] add_cycle_4_reg,

    input cust_memory_req_t [1:0] memory_req_to_mc_slow,
    output cust_memory_rsp_t [1:0] memory_rsp_from_fake_mc_slow,
    output logic [1:0] mc_ready
);

    /* verilator lint_off WIDTH */

    // two packed interface to mc, in 400M clock domain
    cust_memory_rsp_t [1:0] memory_rsp_from_mc;
    cust_memory_req_t [1:0] memory_req_to_mc;

    assign mc_ready = memory_req_to_mc_cdc_fifo_n_full;

  generate
    for (genvar i = 0; i < 2; i++) begin: connect_req_to_mc
      assign iafu2mc_read_eclk[i]          =  memory_req_to_mc[i].read_eclk         ;
      assign iafu2mc_write_eclk[i]         =  memory_req_to_mc[i].write_eclk        ;
      assign iafu2mc_address_eclk[i]       =  memory_req_to_mc[i].address_eclk      ;
      assign iafu2mc_writedata_eclk[i]     =  memory_req_to_mc[i].writedata_eclk    ;
      assign iafu2mc_byteenable_eclk[i]    =  memory_req_to_mc[i].byteenable_eclk   ;
      assign iafu2mc_write_poison_eclk[i]  =  memory_req_to_mc[i].write_poison_eclk ;
      assign iafu2mc_write_ras_sbe_eclk[i] =  memory_req_to_mc[i].write_ras_sbe_eclk;
      assign iafu2mc_write_ras_dbe_eclk[i] =  memory_req_to_mc[i].write_ras_dbe_eclk;
      assign iafu2mc_req_mdata_eclk[i]     =  memory_req_to_mc[i].req_mdata_eclk    ;
    end
  endgenerate

  generate
    for (genvar i = 0; i < 2; i++) begin: connect_rsp_from_mc
      assign memory_rsp_from_mc[i].readdatavalid_eclk = mc2iafu_readdatavalid_eclk[i];
      assign memory_rsp_from_mc[i].readdata_eclk = mc2iafu_readdata_eclk[i];
      assign memory_rsp_from_mc[i].ecc_err_corrected_eclk = mc2iafu_ecc_err_corrected_eclk[i];
      assign memory_rsp_from_mc[i].ecc_err_detected_eclk = mc2iafu_ecc_err_detected_eclk[i];
      assign memory_rsp_from_mc[i].ecc_err_fatal_eclk = mc2iafu_ecc_err_fatal_eclk[i];
      assign memory_rsp_from_mc[i].ecc_err_syn_e_eclk = mc2iafu_ecc_err_syn_e_eclk[i];
      assign memory_rsp_from_mc[i].ecc_err_valid_eclk = mc2iafu_ecc_err_valid_eclk[i];
      assign memory_rsp_from_mc[i].read_poison_eclk = mc2iafu_read_poison_eclk[i];
      assign memory_rsp_from_mc[i].rsp_mdata_eclk = mc2iafu_rsp_mdata_eclk[i];
    end
  endgenerate

// sync fifo to buffer the rsp from mc, we can't make async fifo deeper because the wider gray code will cause timing violation 
  cust_memory_rsp_t [1:0] fifo_from_mc_rsp_buffer_data_o;
  logic [1:0] fifo_from_mc_rsp_buffer_empty;
  logic [1:0] fifo_from_mc_rsp_buffer_full;
  logic [1:0] fifo_from_mc_rsp_buffer_usage;

  generate
    for (genvar i = 0; i < 2; i++) begin: fifo_from_mc_rsp_buffer
      fifo_v3 #(
        .DATA_WIDTH(561),
        .DEPTH(FIFO_FROM_MC_RSP_DEPTH)
      ) fifo_from_mc_rsp_inst
      (
        .clk_i(afu_clk),
        .rst_ni(afu_rstn),
        .flush_i(1'b0),
        .data_i(memory_rsp_from_mc[i]),
        .push_i(memory_rsp_from_mc[i].readdatavalid_eclk),
        .pop_i(memory_rsp_from_mc_cdc_fifo_n_full[i]), 

        .full_o(fifo_from_mc_rsp_buffer_full[i]),
        .empty_o(fifo_from_mc_rsp_buffer_empty[i]),
        .usage_o(fifo_from_mc_rsp_buffer_usage[i]),
        .data_o(fifo_from_mc_rsp_buffer_data_o[i]) // temporaily, we need to do remap between data_o and memory_req_to_mc
      );
    end
  endgenerate

// two cdc fifo, between afu_clk and afu_clk_slow

  logic [1:0] memory_req_to_mc_cdc_fifo_n_full;
  logic [1:0] memory_req_to_mc_cdc_fifo_n_empty;
  logic [1:0] memory_req_to_mc_cdc_fifo_push;
  cust_memory_req_t [1:0] memory_req_to_mc_cdc_fifo_data_o;

  logic [1:0] memory_rsp_from_mc_cdc_fifo_n_full;
  logic [1:0] memory_rsp_from_mc_cdc_fifo_n_empty;
  logic [1:0] memory_rsp_from_mc_cdc_fifo_pop;
  cust_memory_rsp_t [1:0] memory_rsp_from_mc_cdc_fifo_data_o;

  generate
    for (genvar i = 0; i < 2; i++) begin
        cdc_fifo_gray #(
            .WIDTH (641),
            .LOG_DEPTH (3), // num of entries
            .T(logic [640:0]),
            .SYNC_STAGES(2)
        )
        memory_req_to_mc_cdc_fifo(
            .src_rst_ni (iopll_locked),
            .src_clk_i  (afu_clk_slow),
            .src_data_i (memory_req_to_mc_slow[i]),
            .src_valid_i(memory_req_to_mc_cdc_fifo_push[i]),
            .src_ready_o(memory_req_to_mc_cdc_fifo_n_full[i]),

            .dst_rst_ni (afu_rstn),
            .dst_clk_i  (afu_clk),
            .dst_data_o (memory_req_to_mc_cdc_fifo_data_o[i]),
            .dst_valid_o(memory_req_to_mc_cdc_fifo_n_empty[i]),
            .dst_ready_i(mc2iafu_cxlmem_ready[i])
        );

        cdc_fifo_gray #(
            .WIDTH (561),
            .LOG_DEPTH (3), // num of entries
            .T(logic [560:0]),
            .SYNC_STAGES(2)
        )
        memory_rsp_from_mc_cdc_fifo(
            .src_rst_ni (afu_rstn),
            .src_clk_i  (afu_clk),
            .src_data_i (fifo_from_mc_rsp_buffer_data_o[i]),
            .src_valid_i(~fifo_from_mc_rsp_buffer_empty[i]),
            .src_ready_o(memory_rsp_from_mc_cdc_fifo_n_full[i]),

            .dst_rst_ni (iopll_locked),
            .dst_clk_i  (afu_clk_slow),
            .dst_data_o (memory_rsp_from_mc_cdc_fifo_data_o[i]),
            .dst_valid_o(memory_rsp_from_mc_cdc_fifo_n_empty[i]),
            .dst_ready_i(memory_rsp_from_mc_cdc_fifo_pop[i])
        );
    end
  endgenerate

  cust_memory_rsp_t [1:0] memory_rsp_from_mc_slow;

// delete duplicated signal
  always_comb begin
    for (int i = 0; i < 2; i++) begin

      if (mc2iafu_cxlmem_ready[i] & memory_req_to_mc_cdc_fifo_n_empty[i])
        memory_req_to_mc[i] = memory_req_to_mc_cdc_fifo_data_o[i];
      else
        memory_req_to_mc[i] = 0;

      if (memory_rsp_from_mc_cdc_fifo_n_empty[i])
          memory_rsp_from_mc_slow[i] = memory_rsp_from_mc_cdc_fifo_data_o[i];
        else
          memory_rsp_from_mc_slow[i] = 0;
    end
  end



// we ensure that memory_req_to_mc_slow will not dupicated, every module manage their output signal to be not duplicated
// we can always pop memory_rsp_from_mc_cdc_fifo
  generate
    for (genvar i = 0; i < 2; i++) begin
      always_comb begin
        memory_req_to_mc_cdc_fifo_push[i] = memory_req_to_mc_slow[i].read_eclk | memory_req_to_mc_slow[i].write_eclk;
        memory_rsp_from_mc_cdc_fifo_pop[i] = 1;
      end
    end
  endgenerate


    // generate time_stamp, add 1 every cycle
  logic [TIME_STAMP_WIDTH-1:0] time_stamp;

  always @(posedge afu_clk_slow) begin: TIME_STAMP_BLOCK
    if (~iopll_locked) begin
      time_stamp <= 0;
    end
    else begin
      time_stamp <= time_stamp + 1;
    end
  end

  
    // time_stamp fifo, we push the target time_stamp as well 
  logic [1:0] time_stamp_fifo_empty_o;
  logic [1:0] time_stamp_fifo_full_o;
  logic [$clog2(TIME_STAMP_FIFO_DEPTH):0] time_stamp_fifo_usage [1:0];
  logic [TIME_STAMP_WIDTH-1:0] time_stamp_fifo_data_o [1:0];
  logic [1:0] time_stamp_fifo_pop_i;


  logic [1:0][2:0] memory_region_id;
  logic [TIME_STAMP_WIDTH-1:0] time_stamp_out_region_1 [1:0];
  logic [TIME_STAMP_WIDTH-1:0] time_stamp_out_region_2 [1:0];
  logic [TIME_STAMP_WIDTH-1:0] time_stamp_out_region_3 [1:0];
  logic [TIME_STAMP_WIDTH-1:0] time_stamp_out_region_4 [1:0];

  logic [TIME_STAMP_WIDTH-1:0] time_stamp_fifo_data_in [1:0];
  logic [1:0] iafu2mc_read_eclk_pipe_1;
  logic [1:0] iafu2mc_read_eclk_pipe_2;

  // assign time_stamp_out[0] = time_stamp+slow_memory[0]*slow_memory_add_cycle_reg;
  // assign time_stamp_out[1] = time_stamp+slow_memory[1]*slow_memory_add_cycle_reg;

  logic [63:0] debug_addr_reg [1:0];

  assign debug_addr_reg[0] = memory_req_to_mc_slow[0].address_eclk;
  assign debug_addr_reg[1] = memory_req_to_mc_slow[1].address_eclk;

  generate
    for (genvar i = 0; i < 2; i++) begin

      always_ff @(posedge afu_clk_slow) begin: slow_memory_logic
        if (memory_req_to_mc_slow[i].address_eclk >= DDR_OFFSET && memory_req_to_mc_slow[i].address_eclk < (boundary_1_reg + DDR_OFFSET))
          memory_region_id[i] <= 0;
        else if (memory_req_to_mc_slow[i].address_eclk >= DDR_OFFSET && memory_req_to_mc_slow[i].address_eclk < (boundary_2_reg + DDR_OFFSET))
          memory_region_id[i] <= 1;
        else if (memory_req_to_mc_slow[i].address_eclk >= DDR_OFFSET && memory_req_to_mc_slow[i].address_eclk < (boundary_3_reg + DDR_OFFSET))
          memory_region_id[i] <= 2;
        else
          memory_region_id[i] <= 3;
      end

      always_ff @(posedge afu_clk_slow) begin: iafu2mc_read_eclk_pipe_1_logic
        if (~iopll_locked)
          iafu2mc_read_eclk_pipe_1[i] <= 0;
        else
          iafu2mc_read_eclk_pipe_1[i] <= memory_req_to_mc_slow[i].read_eclk;
      end

      always_ff @(posedge afu_clk_slow) begin: iafu2mc_read_eclk_pipe_2_logic
        if (~iopll_locked)
          iafu2mc_read_eclk_pipe_2[i] <= 0;
        else
          iafu2mc_read_eclk_pipe_2[i] <= iafu2mc_read_eclk_pipe_1[i];
      end

      always_ff @(posedge afu_clk_slow) begin: time_stamp_out_logic
        if (~iopll_locked) begin
          time_stamp_out_region_1[i] <= 0;
          time_stamp_out_region_2[i] <= 0;
          time_stamp_out_region_3[i] <= 0;
          time_stamp_out_region_4[i] <= 0;
        end
        else begin
          time_stamp_out_region_1[i] <= time_stamp + add_cycle_1_reg;
          time_stamp_out_region_2[i] <= time_stamp + add_cycle_2_reg;
          time_stamp_out_region_3[i] <= time_stamp + add_cycle_3_reg;
          time_stamp_out_region_4[i] <= time_stamp + add_cycle_4_reg;
        end
      end

      always_ff @(posedge afu_clk_slow) begin: time_stamp_fifo_data_in_logic
        if (~iopll_locked)
          time_stamp_fifo_data_in[i] <= 0;
        else begin
          if (memory_region_id[i] == 0)
            time_stamp_fifo_data_in[i] <= time_stamp_out_region_1[i];
          else if (memory_region_id[i] == 1)
            time_stamp_fifo_data_in[i] <= time_stamp_out_region_2[i];
          else if (memory_region_id[i] == 2)
            time_stamp_fifo_data_in[i] <= time_stamp_out_region_3[i];
          else
            time_stamp_fifo_data_in[i] <= time_stamp_out_region_4[i];
        end
      end

    end
  endgenerate

  
  generate
    for (genvar i = 0; i < 2; i++) begin: time_stamp_fifo
      fifo_v3 #(
        .DATA_WIDTH(TIME_STAMP_WIDTH),     // the first bit decide slow memory, remain bits are time_stamp
        .DEPTH(TIME_STAMP_FIFO_DEPTH)
      ) time_stamp_fifo_inst
      (
        .clk_i(afu_clk_slow),
        .rst_ni(iopll_locked),
        .flush_i(1'b0),
        .data_i({time_stamp_fifo_data_in[i]}),
        .push_i(iafu2mc_read_eclk_pipe_2[i]),
        .pop_i(time_stamp_fifo_pop_i[i]), // we need to pop the time_stamp when the rsp of the read req is finally returned to the ip slice

        .full_o(time_stamp_fifo_full_o[i]),
        .empty_o(time_stamp_fifo_empty_o[i]),
        .usage_o(time_stamp_fifo_usage[i]),
        .data_o(time_stamp_fifo_data_o[i])
      );
    end
  endgenerate


  


// fifo to process the rsp from mc

  logic [1:0] fifo_from_mc_rsp_empty_o;
  logic [1:0] fifo_from_mc_rsp_full_o;
  logic [$clog2(FIFO_RSP_FROM_MC_DEPTH):0] fifo_from_mc_rsp_usage [1:0];
  cust_memory_rsp_t fifo_from_mc_rsp_data_o [1:0];
  logic [1:0] fifo_from_mc_rsp_pop_i;

  generate
    for (genvar i = 0; i < 2; i++) begin: fifo_from_mc_rsp
      fifo_v3 #(
        .DATA_WIDTH(561),
        .DEPTH(FIFO_RSP_FROM_MC_DEPTH)
      ) fifo_from_mc_rsp_inst
      (
        .clk_i(afu_clk_slow),
        .rst_ni(iopll_locked),
        .flush_i(1'b0),
        .data_i(memory_rsp_from_mc_slow[i]),
        .push_i(memory_rsp_from_mc_slow[i].readdatavalid_eclk),
        .pop_i(fifo_from_mc_rsp_pop_i[i]), // we need to pop the rsp when its time_stamp

        .full_o(fifo_from_mc_rsp_full_o[i]),
        .empty_o(fifo_from_mc_rsp_empty_o[i]),
        .usage_o(fifo_from_mc_rsp_usage[i]),
        .data_o(fifo_from_mc_rsp_data_o[i])
      );
    end
  endgenerate
  
  
  logic [1:0] pop_reg; // two fifo share one pop_reg, and its means that the rsp can be send to ip, the data in temp reg can be cleared
  logic [TIME_STAMP_WIDTH-1:0] time_stamp_fifo_data_o_reg [1:0];
  logic [560:0] mc_rsp_reg [1:0];
  // logic [1:0] fifo_stamp_fifo_data_o_reg_val;
  // logic [1:0] fifo_from_mc_rsp_pop_i_reg_val;



typedef enum bit [1:0] { 
    WAIT_FIRST_RSP = 0, 
    FIRST_RSP = 1, 
    STALL = 2, 
    PIPELINE_NEXT_RSP = 3 
} state_t;

  state_t state[2], next_state[2];

  generate

    for (genvar i = 0; i < 2; i++) begin
      always_comb begin: next_state_logic

        next_state[i] = WAIT_FIRST_RSP;
        time_stamp_fifo_pop_i[i] = 0;
        fifo_from_mc_rsp_pop_i[i] = 0;
        memory_rsp_from_fake_mc_slow[i] = 0;

        case(state[i])

          WAIT_FIRST_RSP: begin
            if (fifo_from_mc_rsp_empty_o[i])
              next_state[i] = WAIT_FIRST_RSP;
            else begin
              time_stamp_fifo_pop_i[i] = 1;  // now the first element in the fifo is poped to the temp reg
              fifo_from_mc_rsp_pop_i[i] = 1;
              if (time_stamp_fifo_data_o[i] > time_stamp)
                next_state[i] = STALL;
              else
                next_state[i] = PIPELINE_NEXT_RSP;
            end
          end

          STALL: begin
            time_stamp_fifo_pop_i[i] = 0;
            fifo_from_mc_rsp_pop_i[i] = 0;

            if (time_stamp_fifo_data_o_reg[i] <= time_stamp) begin // fifo_from_mc_rsp_pop_i_reg is always equal to time_stamp_fifo_pop_i_reg
              next_state[i] = PIPELINE_NEXT_RSP;
            end
            else begin
              next_state[i] = STALL;
            end
          end

          PIPELINE_NEXT_RSP: begin

            if (pop_reg[i]) begin
              if (fifo_from_mc_rsp_empty_o[i]) begin
                time_stamp_fifo_pop_i[i] = 0;
                fifo_from_mc_rsp_pop_i[i] = 0;
                next_state[i] = WAIT_FIRST_RSP;
              end
              else begin
                time_stamp_fifo_pop_i[i] = 1;
                fifo_from_mc_rsp_pop_i[i] = 1;
                next_state[i] = PIPELINE_NEXT_RSP;
              end
              memory_rsp_from_fake_mc_slow[i] = mc_rsp_reg[i];
            end
            else begin
              time_stamp_fifo_pop_i[i] = 0;
              fifo_from_mc_rsp_pop_i[i] = 0;
              next_state[i] = STALL;
            end

          end

        endcase
      end
    

      always_ff @(posedge afu_clk_slow) begin: state_logic
        if (~iopll_locked) begin
          state[i] <= WAIT_FIRST_RSP;
        end
        else begin
          state[i] <= next_state[i];
        end
      end

      always_ff @(posedge afu_clk_slow) begin: pop_logic
        if (~iopll_locked) begin
          pop_reg[i] <= 0;
          time_stamp_fifo_data_o_reg[i] <= 0;
          mc_rsp_reg[i] <= 0;
        end
        else begin
        
          case(state[i])
            WAIT_FIRST_RSP: begin
              pop_reg[i] <= (time_stamp_fifo_data_o[i] <= time_stamp);
              time_stamp_fifo_data_o_reg[i] <= time_stamp_fifo_data_o[i];
              mc_rsp_reg[i] <= fifo_from_mc_rsp_data_o[i];
            end

            STALL: begin
              pop_reg[i] <= (time_stamp_fifo_data_o_reg[i] <= time_stamp);
              time_stamp_fifo_data_o_reg[i] <= time_stamp_fifo_data_o_reg[i];
              mc_rsp_reg[i] <= mc_rsp_reg[i];
            end

            PIPELINE_NEXT_RSP: begin
              if (pop_reg[i]) begin
                pop_reg[i] <= (time_stamp_fifo_data_o[i] <= time_stamp);
                time_stamp_fifo_data_o_reg[i] <= time_stamp_fifo_data_o[i];
                mc_rsp_reg[i] <= fifo_from_mc_rsp_data_o[i];
              end
              else begin
                pop_reg[i] <= (time_stamp_fifo_data_o_reg[i] <= time_stamp);
                time_stamp_fifo_data_o_reg[i] <= time_stamp_fifo_data_o_reg[i];
                mc_rsp_reg[i] <= mc_rsp_reg[i];
              end
            end

            default: begin
              pop_reg[i] <= 0;
              time_stamp_fifo_data_o_reg[i] <= 0;
              mc_rsp_reg[i] <= 0;
            end
          endcase

        end
      end
    end
  endgenerate



endmodule