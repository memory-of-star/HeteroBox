package cust_afu_pkg;

typedef struct packed {
   logic valid; 
   logic [3:0]  opcode;
   logic [47:0] addr;   
   logic [3:0]  be;
   logic [31:0] data;
} cust_afu_treg_req_t;

typedef struct packed {
   logic read_valid; 
   logic write_valid;   
   logic [31:0] data;
} cust_afu_treg_ack_t;


// width: 641
typedef struct packed {
   logic read_eclk;
   logic write_eclk;
   logic [51:6] address_eclk;
   logic [511:0] writedata_eclk;
   logic [63:0] byteenable_eclk;
   logic write_poison_eclk;
   logic write_ras_sbe_eclk;
   logic write_ras_dbe_eclk;
   logic [13:0] req_mdata_eclk;
} cust_memory_req_t;

// width: 561
typedef struct packed {
   logic readdatavalid_eclk;
   logic [511:0] readdata_eclk;
   logic [7:0] ecc_err_corrected_eclk;
   logic [7:0] ecc_err_detected_eclk;
   logic [7:0] ecc_err_fatal_eclk;
   logic [7:0] ecc_err_syn_e_eclk;
   logic ecc_err_valid_eclk;
   logic read_poison_eclk;
   logic [13:0] rsp_mdata_eclk;
} cust_memory_rsp_t;

endpackage: cust_afu_pkg