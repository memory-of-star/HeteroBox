module afu_csr_avmm_slave
    import cust_afu_pkg::*;
(
    // AVMM Slave Interface
    input                 clk,
    input                 reset_n,
    input         [31:0]  writedata,
    input                 read,
    input                 write,
    input         [3:0]   byteenable,
    output  logic [31:0]  readdata,
    output  logic         readdatavalid,
    input         [21:0]  address,
    output  logic         waitrequest,

    //Target Register Access Interface
    output         cust_afu_treg_req_t treg_req,
    input          cust_afu_treg_ack_t treg_ack
);

    enum int unsigned { IDLE = 0, REQ = 2, ACK = 4 } state, next_state;

    logic [3:0]  treg_opcode;
    logic [47:0] treg_address;
    logic [3:0]  treg_be;
    logic [31:0] treg_data;
    logic        data_valid;
    logic        data_wait  ;

    always_comb begin : next_state_logic
        next_state = IDLE;
            case(state)
                IDLE    : begin 
                            if( write | read) begin
                                next_state = REQ;
                            end
                            else begin
                                next_state = IDLE;
                            end 
                            end
                REQ     : begin
                            if (treg_ack.read_valid | treg_ack.write_valid) begin
                                next_state = ACK;
                            end
                            else begin
                                next_state = REQ;
                            end 
                            end 
                ACK     : begin
                                next_state = IDLE;
                            end
                default : next_state = IDLE;
            endcase
        end

    always_comb begin
        case(state)
            IDLE    : begin
                        data_valid  = 1'b0;
                        data_wait   = 1'b1;
                        end
            REQ     : begin 
                        data_valid  = 1'b1;
                        data_wait   = 1'b1; 
                        end
            ACK     : begin 
                        data_valid  = 1'b0;
                        data_wait   = 1'b0; 
                        end
            default : begin 
                        data_valid = 1'b0;
                        data_wait  = 1'b1;
                        end
        endcase
    end

    always_ff@(posedge clk) begin
        if(~reset_n)
            state <= IDLE;
        else
            state <= next_state;
    end

    always_ff@(posedge clk) begin
        if(~reset_n) begin
            treg_opcode    <= 4'h0;
            treg_address   <= 48'h0;
            treg_be        <= 4'h0;
            treg_data      <= 32'h0;
            readdata       <= 32'h0;
            readdatavalid  <= 1'b0;
        end
        else begin
            treg_opcode    <= {1'b0,address[21],read,write};
            treg_address   <= {27'd0,address[20:0]};
            treg_be        <=  byteenable[3:0];
            treg_data      <=  writedata;
            readdata       <= treg_ack.data;
            readdatavalid  <= treg_ack.read_valid;
        end
    end

    assign treg_req.valid   = data_valid;
    assign treg_req.addr    = treg_address;
    assign treg_req.be      = treg_be;
    // assign treg_req.bar     = 3'd0;
    // assign treg_req.fid     = 8'd0;
    assign treg_req.opcode  = treg_opcode;

    // assign treg_req.sai     = 8'h3f;
    assign treg_req.data    = treg_data;
    assign waitrequest = data_wait;

endmodule