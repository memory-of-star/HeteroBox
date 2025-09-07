module cust_afu_cdc_fifo 
    import cust_afu_pkg::*;
(
    input 	rst				, 
    input 	clk				,
    input 	sbr_clk_i				,
    input 	sbr_rst_i				,
    input 	treg_np					,
    input 	cust_afu_treg_req_t 	treg_req	, //from EP
    input 	cust_afu_treg_ack_t 	treg_ack	, //from CFG
    output 	cust_afu_treg_req_t 	treg_req_fifo 	,
    output 	cust_afu_treg_ack_t 	treg_ack_fifo 
);

    logic 		valid_reg 		;
    logic 		treg_np_reg 		;
    logic 		fifo_SH_wr_en		;
    (* keep *) logic [88:0] 	fifo_SH_in 		;
    (* keep *) logic [88:0] 	fifo_SH_out 		;
    logic 		n_empty_fifo_SH 		;
    logic       n_full_fifo_SH      ;
    (* keep *) cust_afu_treg_req_t 	treg_req_pipe [2:0] 	;
    (* keep *) cust_afu_treg_ack_t 	treg_ack_pipe [2:0]		;
    logic 		fifo_HS_wr_en		;
    logic 		n_empty_fifo_HS 		;
    logic       n_full_fifo_HS    ;
    (* keep *) logic [33:0] 		fifo_HS_in		;
    (* keep *) logic [33:0] 		fifo_HS_out		;
  
    always@(posedge sbr_clk_i)
    begin
        if(sbr_rst_i) begin 
            valid_reg <= 1'b0 ;
            treg_np_reg <= 1'b0 ;
        end 
        else begin  
            valid_reg <= treg_req.valid ; 
            treg_np_reg <= treg_np ;
        end
    end

    assign fifo_SH_wr_en = (treg_req.valid  & ~valid_reg) || (treg_req.valid & (treg_np ^ treg_np_reg));
    assign fifo_SH_in = {treg_req.valid, treg_req.opcode , treg_req.addr, treg_req.be, treg_req.data};
    //assign treg_req_pipe[0] =  ~empty_fifo_SH ? fifo_SH_out : '0  ;
    assign {treg_req_fifo.valid, treg_req_fifo.opcode , treg_req_fifo.addr, treg_req_fifo.be, treg_req_fifo.data}  =  treg_req_pipe[2] ;
  
   
    always@(posedge clk)
    begin
        if(rst)
        begin 
            treg_req_pipe[0] <= '0 ;
            treg_req_pipe[1] <= '0 ;
            treg_req_pipe[2] <= '0 ;
        end
        else begin 
            treg_req_pipe[0] <=  n_empty_fifo_SH ? fifo_SH_out : '0  ;
            treg_req_pipe[1] <= treg_req_pipe[0] ;
            treg_req_pipe[2] <= treg_req_pipe[1] ;
        end
    end
		    
    // cust_afu_cdc_fifo_vcd #(
    //     .SYNC                   (0),   
                                       
    //     .IN_DATAWIDTH           (89), 
    //     .OUT_DATAWIDTH          (89), 
    //     .ADDRWIDTH              (3),  
    //     .FULL_DURING_RST        (0),   
    //     .FWFT_ENABLE            (1),   
    //     .FREQ_IMPROVE           (0),   
                                       
    //     .USE_ASYNC_RST          (1))    
    // iosf_to_cfg_fifo_vcd (
    //     .rst                    (~sbr_rst_i),                    
    //     .wr_clock               (sbr_clk_i),              
    //     .rd_clock               (clk), 
    //     .wr_en                  (fifo_SH_wr_en),  
    //     .rd_en                  (~empty_fifo_SH), 
    //     .din                    (fifo_SH_in), 
    //     .prog_full_offset       (3'd0), 
    //     .prog_empty_offset      (3'd0), 
    //     .full                   (fifo_full1), 
    //     .empty                  (empty_fifo_SH),
    //     .dout                   (fifo_SH_out), 
    //     .prog_full              (), 
    //     .prog_empty             (), 
    //     .underflow              (), 
    //     .overflow               (), 
    //     .word_cnt_rd_side       (), 
    //     .word_cnt_wr_side       ());  

	cdc_fifo_gray #(
        .WIDTH (89),
        .LOG_DEPTH (3), // num of entries
        .T(logic [88:0]),
        .SYNC_STAGES(2)
    ) 
    iosf_to_cfg_fifo(
        .src_rst_ni (~sbr_rst_i),
        .src_clk_i  (sbr_clk_i),
        .src_data_i (fifo_SH_in),
        .src_valid_i(fifo_SH_wr_en),
        .src_ready_o(n_full_fifo_SH),

        .dst_rst_ni (~rst),
        .dst_clk_i  (clk),
        .dst_data_o (fifo_SH_out),
        .dst_valid_o(n_empty_fifo_SH),
        .dst_ready_i(1'b1)
    );
	
	
 
    always@(posedge clk) begin
        if(rst) begin
            treg_ack_pipe[0] <= '0 ;
            treg_ack_pipe[1] <= '0 ;
            treg_ack_pipe[2] <= '0 ;
        end else begin
            treg_ack_pipe[0] <= {treg_ack.read_valid,treg_ack.write_valid,treg_ack.data} ;
            treg_ack_pipe[1] <= treg_ack_pipe[0];
            treg_ack_pipe[2] <= treg_ack_pipe[1];
        end
    end

    assign fifo_HS_wr_en = treg_ack_pipe[2].read_valid | treg_ack_pipe[2].write_valid;

    assign fifo_HS_in = treg_ack_pipe[2] ;
    assign {treg_ack_fifo.read_valid,treg_ack_fifo.write_valid,treg_ack_fifo.data}  = n_empty_fifo_HS ? fifo_HS_out : 'd0 ;
  
    // cust_afu_cdc_fifo_vcd #(
    //     .SYNC                   (0),   
                                       
    //     .IN_DATAWIDTH           (34),  
    //     .OUT_DATAWIDTH          (34),  
    //     .ADDRWIDTH              (3),   
    //     .FULL_DURING_RST        (0),   
    //     .FWFT_ENABLE            (1),   
    //     .FREQ_IMPROVE           (0),   
                                       
    //     .USE_ASYNC_RST          (1))   
    // cfg_to_iosf_fifo_vcd (
    //     .rst                    (~sbr_rst_i),                    
    //     .wr_clock               (clk),              
    //     .rd_clock               (sbr_clk_i), 
    //     .wr_en                  (fifo_HS_wr_en),  
    //     .rd_en                  (~empty_fifo_HS), 
    //     .din                    (fifo_HS_in), 
    //     .prog_full_offset       (3'd0), 
    //     .prog_empty_offset      (3'd0), 
    //     .full                   (fifo_full2), 
    //     .empty                  (empty_fifo_HS),
    //     .dout                   (fifo_HS_out), 
    //     .prog_full              (), 
    //     .prog_empty             (), 
    //     .underflow              (), 
    //     .overflow               (), 
    //     .word_cnt_rd_side       (), 
    //     .word_cnt_wr_side       () );

    cdc_fifo_gray #(
        .WIDTH (34),
        .LOG_DEPTH (3), // num of entries
        .T(logic [33:0]),
        .SYNC_STAGES(2)
    ) 
    cfg_to_iosf_fifo(
        .src_rst_ni (~rst),
        .src_clk_i  (clk),
        .src_data_i (fifo_HS_in),
        .src_valid_i(fifo_HS_wr_en),
        .src_ready_o(n_full_fifo_HS),

        .dst_rst_ni (~sbr_rst_i),
        .dst_clk_i  (sbr_clk_i),
        .dst_data_o (fifo_HS_out),
        .dst_valid_o(n_empty_fifo_HS),
        .dst_ready_i(1'b1)
    );

endmodule