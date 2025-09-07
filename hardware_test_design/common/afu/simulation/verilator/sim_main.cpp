// DESCRIPTION: Verilator: Verilog example module
//
// This file ONLY is placed under the Creative Commons Public Domain, for
// any use, without warranty, 2017 by Wilson Snyder.
// SPDX-License-Identifier: CC0-1.0
//======================================================================
 
// Include common routines
#include <verilated.h>
 
// Include model header, generated from Verilating "top.v"
#include "Vafu_top.h"
#include "verilated_vcd_c.h"
#include <stdio.h>
#include <string.h>
#include <queue>
#include <unistd.h>
#include <time.h>

#define MEM_SIZE (((__uint64_t)(18))*1024*1024*1024)
#define MAX_TIME 30000
#define MC_REQ_WAIT_TIME 59

// #define DEBUG

// vluint64_t main_time = 0; 

__uint64_t afu_clock_time = 0;

enum IP_action {NOP, RESET, AVMM_READ, AVMM_WRITE, READ, WRITE};
class IP_package
{
public:
    IP_action act;
    VL_IN(csr_avmm_address,21,0);
    VL_OUT(csr_avmm_data,31,0);
    VL_IN8(cxlip2iafu_read_eclk,1,0);
    VL_IN8(cxlip2iafu_write_eclk,1,0);
    VL_IN64(cxlip2iafu_address_eclk[2],51,6);
    VL_INW(cxlip2iafu_writedata_eclk[2],511,0,16);
    VL_IN64(cxlip2iafu_byteenable_eclk[2],63,0);

    void IP_package_clear(){
        act = NOP;
        csr_avmm_address = 0;
        csr_avmm_data = 0;
        cxlip2iafu_read_eclk = 0;
        cxlip2iafu_write_eclk = 0;
        cxlip2iafu_address_eclk[0] = 0;
        cxlip2iafu_address_eclk[1] = 0;
        for (int i = 0; i < 16; i++){
            cxlip2iafu_writedata_eclk[0][i] = 0;
            cxlip2iafu_writedata_eclk[1][i] = 0;
        }
        cxlip2iafu_byteenable_eclk[0] = 0;
        cxlip2iafu_byteenable_eclk[1] = 0;
    }

    IP_package(){
        IP_package_clear();
    }

    IP_package* nop(){
        IP_package_clear();
        return this;
    }

    IP_package* reset(){
        IP_package_clear();
        act = RESET;
        return this;
    }

    IP_package* avmm_read(__uint32_t address){
        IP_package_clear();
        act = AVMM_READ;
        csr_avmm_address = address;
        return this;
    }

    IP_package* avmm_write(__uint32_t address, __uint32_t data){
        IP_package_clear();
        act = AVMM_WRITE;
        csr_avmm_address = address;
        csr_avmm_data = data;
        return this;
    }

    IP_package* read(__uint8_t read_eclk, __uint64_t address0, __uint64_t address1){
        IP_package_clear();
        act = READ;
        cxlip2iafu_address_eclk[0] = address0;
        cxlip2iafu_address_eclk[1] = address1;

        cxlip2iafu_read_eclk = read_eclk;

        cxlip2iafu_byteenable_eclk[0] = 0xffffffffffffffff;
        cxlip2iafu_byteenable_eclk[1] = 0xffffffffffffffff;
        
        return this;
    }

    IP_package* write(__uint8_t write_eclk, __uint64_t address0, __uint64_t address1, __uint32_t data0[16], __uint32_t data1[16]){
        IP_package_clear();
        act = WRITE;
        cxlip2iafu_address_eclk[0] = address0;
        cxlip2iafu_address_eclk[1] = address1;
        
        cxlip2iafu_write_eclk = write_eclk;

        for (int i = 0; i < 16; i++){
            cxlip2iafu_writedata_eclk[0][i] = data0[i];
            cxlip2iafu_writedata_eclk[1][i] = data1[i];
        }

        cxlip2iafu_byteenable_eclk[0] = 0xffffffffffffffff;
        cxlip2iafu_byteenable_eclk[1] = 0xffffffffffffffff;

        return this;
    }
};





class CXL_IP{
public:
    // PORTS
    // The application code writes and reads these signals to
    // propagate new values into/out from the Verilated model.
    VL_IN8(csr_avmm_clk,0,0);
    VL_IN8(csr_avmm_rstn,0,0);
    VL_IN8(afu_clk,0,0);
    VL_IN8(afu_rstn,0,0);
    // VL_OUT8(csr_avmm_waitrequest,0,0);
    // VL_OUT8(csr_avmm_readdatavalid,0,0);
    VL_IN8(csr_avmm_write,0,0);
    VL_IN8(csr_avmm_read,0,0);
    VL_IN8(csr_avmm_byteenable,3,0);
    // VL_OUT(csr_avmm_readdata,31,0);
    VL_IN(csr_avmm_writedata,31,0);
    VL_IN(csr_avmm_address,21,0);
    
    VL_OUT8(iafu2cxlip_ready_eclk,1,0);
    VL_OUT8(iafu2cxlip_read_poison_eclk,1,0);
    VL_OUT8(iafu2cxlip_readdatavalid_eclk,1,0);
    VL_OUT8(iafu2cxlip_ecc_err_valid_eclk,1,0);
    VL_OUT8(iafu2cxlip_cxlmem_ready,1,0);
    VL_IN8(cxlip2iafu_read_eclk,1,0);
    VL_IN8(cxlip2iafu_write_eclk,1,0);
    VL_IN8(cxlip2iafu_write_poison_eclk,1,0);
    VL_IN8(cxlip2iafu_write_ras_sbe_eclk,1,0);
    VL_IN8(cxlip2iafu_write_ras_dbe_eclk,1,0);
    
    VL_OUT8(iafu2cxlip_ecc_err_corrected_eclk[2],7,0);
    VL_OUT8(iafu2cxlip_ecc_err_detected_eclk[2],7,0);
    VL_OUT8(iafu2cxlip_ecc_err_fatal_eclk[2],7,0);
    VL_OUT8(iafu2cxlip_ecc_err_syn_e_eclk[2],7,0);
    VL_OUTW(iafu2cxlip_readdata_eclk[2],511,0,16);
    VL_OUT16(iafu2cxlip_rsp_mdata_eclk[2],13,0);
    VL_INW(cxlip2iafu_writedata_eclk[2],511,0,16);
    VL_IN64(cxlip2iafu_byteenable_eclk[2],63,0);
    VL_IN64(cxlip2iafu_address_eclk[2],51,6);
    VL_IN16(cxlip2iafu_req_mdata_eclk[2],13,0);

    struct ip_request {
        char cxlip2iafu_read_eclk;
        char cxlip2iafu_write_eclk;
        VL_INW(cxlip2iafu_writedata_eclk,511,0,16);
        VL_IN64(cxlip2iafu_byteenable_eclk,63,0);
        VL_IN64(cxlip2iafu_address_eclk,51,6);
    };

    std::queue<struct ip_request> request_queue[2];

    int request_buffer_num[2];  // we can issue 7 more request after the iafu2cxlip_cxlmem_ready is deactivated

    int read_num[2] = {0};
    int write_num[2] = {0};
    int rsp_num[2] = {0};

    vluint64_t main_time; 
    Vafu_top* iafu;

    enum IP_status {IDLE, AVMM_READ, AVMM_WRITE} status;

    void issue_request(struct ip_request request, int channel){
        cxlip2iafu_read_eclk &= (~(1 << channel));
        cxlip2iafu_read_eclk |= (request.cxlip2iafu_read_eclk & (1 << channel));

        cxlip2iafu_write_eclk &= (~(1 << channel));
        cxlip2iafu_write_eclk |= (request.cxlip2iafu_write_eclk & (1 << channel));

        for (int i = 0; i < 16; i++){
            cxlip2iafu_writedata_eclk[channel][i] = request.cxlip2iafu_writedata_eclk[i];
        }

        cxlip2iafu_byteenable_eclk[channel] = request.cxlip2iafu_byteenable_eclk;
        cxlip2iafu_address_eclk[channel] = request.cxlip2iafu_address_eclk;
    }

    void clear_channel(int channel){

        cxlip2iafu_read_eclk &= (~(1 << channel));
        cxlip2iafu_write_eclk &= (~(1 << channel));

        cxlip2iafu_write_poison_eclk = 0;
        cxlip2iafu_write_ras_sbe_eclk = 0;
        cxlip2iafu_write_ras_dbe_eclk = 0;

        for (int i = 0; i < 16; i++){
            cxlip2iafu_writedata_eclk[channel][i] = 0;
        }

        cxlip2iafu_byteenable_eclk[channel] = 0;
        cxlip2iafu_address_eclk[channel] = 0;
        cxlip2iafu_req_mdata_eclk[channel] = 0;
    }

    void CXL_IP_clear(){
        // afu_clk = 0;
        afu_rstn = 1;
        
        cxlip2iafu_read_eclk = 0;
        cxlip2iafu_write_eclk = 0;
        cxlip2iafu_write_poison_eclk = 0;
        cxlip2iafu_write_ras_sbe_eclk = 0;
        cxlip2iafu_write_ras_dbe_eclk = 0;

        for (int i = 0; i < 16; i++){
            cxlip2iafu_writedata_eclk[0][i] = 0;
            cxlip2iafu_writedata_eclk[1][i] = 0;
        }
        cxlip2iafu_byteenable_eclk[0] = 0;
        cxlip2iafu_byteenable_eclk[1] = 0;
        cxlip2iafu_address_eclk[0] = 0;
        cxlip2iafu_address_eclk[1] = 0;
        cxlip2iafu_req_mdata_eclk[0] = 0;
        cxlip2iafu_req_mdata_eclk[1] = 0;
    }

    void CXL_IP_clear_avmm(){
        // csr_avmm_clk = 0;
        csr_avmm_rstn = 1;
        // csr_avmm_waitrequest = 0;
        // csr_avmm_readdatavalid = 0;
        csr_avmm_write = 0;
        csr_avmm_read = 0;
        csr_avmm_byteenable = 0;
        // csr_avmm_readdata = 0;
        csr_avmm_writedata = 0;
        csr_avmm_address = 0;
    }

    CXL_IP(Vafu_top* _iafu){
        status = IDLE;
        iafu = _iafu;
        main_time = 0;
        CXL_IP_clear();
        CXL_IP_clear_avmm();
        afu_rstn = 0;
        csr_avmm_rstn = 0;

        request_buffer_num[0] = 7;
        request_buffer_num[1] = 7;
    }

    void connect(){
        iafu->csr_avmm_clk = csr_avmm_clk;
        iafu->csr_avmm_rstn = csr_avmm_rstn;
        iafu->afu_clk = afu_clk;
        iafu->afu_rstn = afu_rstn;
        // iafu->csr_avmm_waitrequest = csr_avmm_waitrequest;
        // iafu->csr_avmm_readdatavalid = csr_avmm_readdatavalid;
        iafu->csr_avmm_write = csr_avmm_write;
        iafu->csr_avmm_read = csr_avmm_read;
        iafu->csr_avmm_byteenable = csr_avmm_byteenable;
        // iafu->csr_avmm_readdata = csr_avmm_readdata;
        iafu->csr_avmm_writedata = csr_avmm_writedata;
        iafu->csr_avmm_address = csr_avmm_address;
        iafu->cxlip2iafu_read_eclk = cxlip2iafu_read_eclk;
        iafu->cxlip2iafu_write_eclk = cxlip2iafu_write_eclk;
        iafu->cxlip2iafu_write_poison_eclk = cxlip2iafu_write_poison_eclk;
        iafu->cxlip2iafu_write_ras_sbe_eclk = cxlip2iafu_write_ras_sbe_eclk;
        iafu->cxlip2iafu_write_ras_dbe_eclk = cxlip2iafu_write_ras_dbe_eclk;

        for (int i = 0; i < 16; i++){
            iafu->cxlip2iafu_writedata_eclk[0][i] = cxlip2iafu_writedata_eclk[0][i];
            iafu->cxlip2iafu_writedata_eclk[1][i] = cxlip2iafu_writedata_eclk[1][i];
        }

        iafu->cxlip2iafu_byteenable_eclk[0] = cxlip2iafu_byteenable_eclk[0];
        iafu->cxlip2iafu_byteenable_eclk[1] = cxlip2iafu_byteenable_eclk[1];
        iafu->cxlip2iafu_address_eclk[0] = cxlip2iafu_address_eclk[0];
        iafu->cxlip2iafu_address_eclk[1] = cxlip2iafu_address_eclk[1];
        iafu->cxlip2iafu_req_mdata_eclk[0] = cxlip2iafu_req_mdata_eclk[0];
        iafu->cxlip2iafu_req_mdata_eclk[1] = cxlip2iafu_req_mdata_eclk[1];

        iafu2cxlip_ready_eclk = iafu->iafu2cxlip_ready_eclk;
        iafu2cxlip_read_poison_eclk = iafu->iafu2cxlip_read_poison_eclk;
        iafu2cxlip_readdatavalid_eclk = iafu->iafu2cxlip_readdatavalid_eclk;
        iafu2cxlip_ecc_err_valid_eclk = iafu->iafu2cxlip_ecc_err_valid_eclk;
        iafu2cxlip_cxlmem_ready = iafu->iafu2cxlip_cxlmem_ready;

        iafu2cxlip_ecc_err_corrected_eclk[0] = iafu->iafu2cxlip_ecc_err_corrected_eclk[0];
        iafu2cxlip_ecc_err_corrected_eclk[1] = iafu->iafu2cxlip_ecc_err_corrected_eclk[1];

        iafu2cxlip_ecc_err_detected_eclk[0] = iafu->iafu2cxlip_ecc_err_detected_eclk[0];
        iafu2cxlip_ecc_err_detected_eclk[1] = iafu->iafu2cxlip_ecc_err_detected_eclk[1];
        iafu2cxlip_ecc_err_fatal_eclk[0] = iafu->iafu2cxlip_ecc_err_fatal_eclk[0];
        iafu2cxlip_ecc_err_fatal_eclk[1] = iafu->iafu2cxlip_ecc_err_fatal_eclk[1];
        iafu2cxlip_ecc_err_syn_e_eclk[0] = iafu->iafu2cxlip_ecc_err_syn_e_eclk[0];
        iafu2cxlip_ecc_err_syn_e_eclk[1] = iafu->iafu2cxlip_ecc_err_syn_e_eclk[1];

        for (int i = 0; i < 16; i++){
            iafu2cxlip_readdata_eclk[0][i] = iafu->iafu2cxlip_readdata_eclk[0][i];
            iafu2cxlip_readdata_eclk[1][i] = iafu->iafu2cxlip_readdata_eclk[1][i];
        }

        iafu2cxlip_rsp_mdata_eclk[0] = iafu->iafu2cxlip_rsp_mdata_eclk[0];
        iafu2cxlip_rsp_mdata_eclk[1] = iafu->iafu2cxlip_rsp_mdata_eclk[1];
    }
    


    void update(IP_package package){
        CXL_IP_clear();
        afu_rstn = 1;

        for (int i = 0; i < 2; i++){
            if (iafu2cxlip_cxlmem_ready & (1 << i)){
                request_buffer_num[i] = 7;
            }

            if (request_queue[i].empty()){
                clear_channel(i);
            }
            else if (iafu2cxlip_cxlmem_ready & (1 << i)){ // this channel is ready now
                struct ip_request req = request_queue[i].front();
                request_queue[i].pop();

                issue_request(req, i);
            }
            else if (request_buffer_num[i] > 0){
                struct ip_request req = request_queue[i].front();
                request_queue[i].pop();
                request_buffer_num[i]--;

                issue_request(req, i);
            }
            else{
                clear_channel(i);
            }
        }

        if (package.act == IP_action::RESET){
            csr_avmm_rstn = 0;
            afu_rstn = 0;
        }
        else if (package.act == IP_action::AVMM_READ){
            csr_avmm_read = 1;
            csr_avmm_byteenable = 0xf;
            csr_avmm_address = package.csr_avmm_address;
            status = AVMM_READ;
        }
        else if (package.act == IP_action::AVMM_WRITE){
            csr_avmm_write = 1;
            csr_avmm_byteenable = 0xf;
            csr_avmm_address = package.csr_avmm_address;
            csr_avmm_writedata = package.csr_avmm_data;
            status = AVMM_WRITE;
        }
        else if (package.act == IP_action::READ){

            struct ip_request req[2];

            for (int i = 0; i < 2; i++){
                req[i].cxlip2iafu_read_eclk = ((1 << i) & package.cxlip2iafu_read_eclk);
                req[i].cxlip2iafu_write_eclk = 0;
                req[i].cxlip2iafu_address_eclk = package.cxlip2iafu_address_eclk[i];
                req[i].cxlip2iafu_byteenable_eclk = package.cxlip2iafu_byteenable_eclk[i];
                for (int j = 0; j < 16; j++){
                    req[i].cxlip2iafu_writedata_eclk[j] = package.cxlip2iafu_writedata_eclk[i][j];
                }
                request_queue[i].push(req[i]);

                read_num[i] ++;
#ifdef DEBUG
                printf("push read req\n");
#endif
            }
        }
        else if (package.act == IP_action::WRITE){
            struct ip_request req[2];

            for (int i = 0; i < 2; i++){
                req[i].cxlip2iafu_read_eclk = 0;
                req[i].cxlip2iafu_write_eclk = ((1 << i) & package.cxlip2iafu_write_eclk);
                req[i].cxlip2iafu_address_eclk = package.cxlip2iafu_address_eclk[i];
                req[i].cxlip2iafu_byteenable_eclk = package.cxlip2iafu_byteenable_eclk[i];
                for (int j = 0; j < 16; j++){
                    req[i].cxlip2iafu_writedata_eclk[j] = package.cxlip2iafu_writedata_eclk[i][j];
                }
                request_queue[i].push(req[i]);

                write_num[i] ++;
#ifdef DEBUG
                printf("push write req\n");
#endif
            }
        }
        else if (package.act = IP_action::NOP){
            // CXL_IP_clear();
        }

    }

    void update_avmm(IP_package package){

        csr_avmm_rstn = 1;

        switch (status){
            case CXL_IP::IP_status::IDLE: 
                if (package.act == IP_action::RESET){
                    csr_avmm_rstn = 0;
                    afu_rstn = 0;
                }
                else if (package.act == IP_action::AVMM_READ){
                    csr_avmm_read = 1;
                    csr_avmm_byteenable = 0xf;
                    csr_avmm_address = package.csr_avmm_address;
                    status = AVMM_READ;
                }
                else if (package.act == IP_action::AVMM_WRITE){
                    csr_avmm_write = 1;
                    csr_avmm_byteenable = 0xf;
                    csr_avmm_address = package.csr_avmm_address;
                    csr_avmm_writedata = package.csr_avmm_data;
                    status = AVMM_WRITE;
                }
                else if (package.act = IP_action::NOP){
                    CXL_IP_clear_avmm();
                }
                break;
            case CXL_IP::IP_status::AVMM_READ: 
                if (!iafu->csr_avmm_waitrequest){
                    csr_avmm_read = 0;
                    status = IDLE;
                }
                break;
            case CXL_IP::IP_status::AVMM_WRITE:
                if (!iafu->csr_avmm_waitrequest){
                    csr_avmm_write = 0;
                    status = IDLE;
                }
                break;
            default:;
        }
    }

    void clock(IP_package package){

        connect();

        main_time += 1;
        if (main_time % 2 == 0){
            afu_clk = !afu_clk;
            if (afu_clk){
                afu_clock_time++;
                update(package);  
                
                if (iafu2cxlip_readdatavalid_eclk & 1) {
                    rsp_num[0]++;
                }
                if (iafu2cxlip_readdatavalid_eclk & 2) {
                    rsp_num[1]++;
                }
            }  
        }

        if (main_time % 5 == 0){
            csr_avmm_clk = !csr_avmm_clk;
            if (csr_avmm_clk){
                update_avmm(package);
            }
        }

        connect();
    }

};

class MemoryController{
public:
    VL_IN8(mc2iafu_ready_eclk,1,0);
    VL_IN8(mc2iafu_read_poison_eclk,1,0);
    VL_IN8(mc2iafu_readdatavalid_eclk,1,0);
    VL_IN8(mc2iafu_ecc_err_valid_eclk,1,0);
    VL_IN8(mc2iafu_cxlmem_ready,1,0);
    VL_OUT8(iafu2mc_read_eclk,1,0);
    VL_OUT8(iafu2mc_write_eclk,1,0);
    VL_OUT8(iafu2mc_write_poison_eclk,1,0);
    VL_OUT8(iafu2mc_write_ras_sbe_eclk,1,0);
    VL_OUT8(iafu2mc_write_ras_dbe_eclk,1,0);
    VL_IN8(mc2iafu_ecc_err_corrected_eclk[2],7,0);
    VL_IN8(mc2iafu_ecc_err_detected_eclk[2],7,0);
    VL_IN8(mc2iafu_ecc_err_fatal_eclk[2],7,0);
    VL_IN8(mc2iafu_ecc_err_syn_e_eclk[2],7,0);
    VL_INW(mc2iafu_readdata_eclk[2],511,0,16);
    VL_IN16(mc2iafu_rsp_mdata_eclk[2],13,0);
    VL_OUTW(iafu2mc_writedata_eclk[2],511,0,16);
    VL_OUT64(iafu2mc_byteenable_eclk[2],63,0);
    VL_OUT64(iafu2mc_address_eclk[2],51,6);
    VL_OUT16(iafu2mc_req_mdata_eclk[2],13,0);

    VL_OUT8(rsp_read_eclk,1,0);
    VL_OUT8(rsp_write_eclk,1,0);
    VL_OUTW(rsp_writedata_eclk[2],511,0,16);
    VL_OUT64(rsp_byteenable_eclk[2],63,0);
    VL_OUT64(rsp_address_eclk[2],51,6);

    VL_IN8(pre_afu_clk,0,0);

    struct request{
        char iafu2mc_read_eclk;
        char iafu2mc_write_eclk;
        VL_OUTW(iafu2mc_writedata_eclk,511,0,16);
        VL_OUT64(iafu2mc_byteenable_eclk,63,0);
        VL_OUT64(iafu2mc_address_eclk,51,6);

        __uint64_t append_time;
    };
    struct request request_fifo[2][64];
    int fifo_start[2], fifo_end[2], fifo_usage[2];

    void fifo_push(int i){ // i = 0 or 1
        request_fifo[i][fifo_end[i]].iafu2mc_read_eclk = iafu2mc_read_eclk & (1 << i);
        request_fifo[i][fifo_end[i]].iafu2mc_write_eclk = iafu2mc_write_eclk & (1 << i);

        request_fifo[i][fifo_end[i]].iafu2mc_byteenable_eclk = iafu2mc_byteenable_eclk[i];
        request_fifo[i][fifo_end[i]].iafu2mc_address_eclk = iafu2mc_address_eclk[i];

        for (int j = 0; j < 16; j++){
            request_fifo[i][fifo_end[i]].iafu2mc_writedata_eclk[j] = iafu2mc_writedata_eclk[i][j];
        }

        request_fifo[i][fifo_end[i]].append_time = afu_clock_time;
        fifo_end[i] = (fifo_end[i] + 1) % 64;
        fifo_usage[i]++;

#ifdef DEBUG
        printf("fifo_push %d, fifo_start: %d, fifo_end: %d, fifo_usage: %d\n", i, fifo_start[i], fifo_end[i], fifo_usage[i]);
#endif
    }

    bool fifo_start_valid(int i){
        if (fifo_usage[i] <= 0)
            return false;

        return (request_fifo[i][fifo_start[i]].append_time + MC_REQ_WAIT_TIME) < afu_clock_time;
    }

    void fifo_pop(int i){
        fifo_start[i] = (fifo_start[i] + 1) % 64;
        fifo_usage[i]--;
#ifdef DEBUG
        printf("fifo_pop %d, fifo_start: %d, fifo_end: %d, fifo_usage: %d\n", i, fifo_start[i], fifo_end[i], fifo_usage[i]);
#endif
    }

    void set_rsp_msg(int i){
        if (fifo_start_valid(i)){
            
            rsp_read_eclk &= (~(1 << i));
            rsp_write_eclk &= (~(1 << i));

            rsp_read_eclk |= (request_fifo[i][fifo_start[i]].iafu2mc_read_eclk & (1 << i));
            rsp_write_eclk |= (request_fifo[i][fifo_start[i]].iafu2mc_write_eclk & (1 << i));


            for (int j = 0; j < 16; j++){
                rsp_writedata_eclk[i][j] = request_fifo[i][fifo_start[i]].iafu2mc_writedata_eclk[j];
            }

            rsp_byteenable_eclk[i] = request_fifo[i][fifo_start[i]].iafu2mc_byteenable_eclk;
            rsp_address_eclk[i] = request_fifo[i][fifo_start[i]].iafu2mc_address_eclk;

            fifo_pop(i);

#ifdef DEBUG
            printf("set_rsp_msg valid %d, fifo_start: %d, fifo_end: %d, fifo_usage: %d\n", i, fifo_start[i], fifo_end[i], fifo_usage[i]);
#endif
        }
        else{
            rsp_read_eclk &= (~(1 << i));
            rsp_write_eclk &= (~(1 << i));

            for (int j = 0; j < 16; j++){
                rsp_writedata_eclk[i][j] = 0;
            }

            rsp_byteenable_eclk[i] = 0;
            rsp_address_eclk[i] = 0;

        }
    }


    Vafu_top* iafu;
    unsigned char *mem;

    enum MC_status {IDLE} status;

    void MemoryController_clear(){
        mc2iafu_ready_eclk = 0;
        mc2iafu_read_poison_eclk = 0;
        mc2iafu_readdatavalid_eclk = 0;
        mc2iafu_ecc_err_valid_eclk = 0;
        mc2iafu_cxlmem_ready = 0x3;
        
        mc2iafu_ecc_err_corrected_eclk[0] = 0;
        mc2iafu_ecc_err_corrected_eclk[1] = 0;
        mc2iafu_ecc_err_detected_eclk[0] = 0;
        mc2iafu_ecc_err_detected_eclk[1] = 0;
        mc2iafu_ecc_err_fatal_eclk[0] = 0;
        mc2iafu_ecc_err_fatal_eclk[1] = 0;
        mc2iafu_ecc_err_syn_e_eclk[0] = 0;
        mc2iafu_ecc_err_syn_e_eclk[1] = 0;

        for (int i = 0; i < 16; i++){
            mc2iafu_readdata_eclk[0][i] = 0;
            mc2iafu_readdata_eclk[1][i] = 0;
        }

        mc2iafu_rsp_mdata_eclk[0] = 0;
        mc2iafu_rsp_mdata_eclk[1] = 0;
    }

    MemoryController(Vafu_top* _iafu){
        iafu = _iafu;
        status = IDLE;
        printf("allocating memory...\n");
        mem = (unsigned char*)malloc(MEM_SIZE);
        printf("finish allocating memory\n");
        memset(mem, 0, MEM_SIZE*sizeof(char));
        // for (__uint64_t i = 0; i < MEM_SIZE; i++){
        //     mem[i] = i % 256;
        //     if (i % (16*1024*1024) == 0){
        //         printf("%d MB init\n", i / (16*1024*1024));
        //     }
        // }
        MemoryController_clear();

        printf("finish init memory\n");

        rsp_read_eclk = 0;
        rsp_write_eclk = 0;
        for (int i = 0; i < 16; i++){
            rsp_writedata_eclk[0][i] = 0;
            rsp_writedata_eclk[1][i] = 0;
        }
        rsp_byteenable_eclk[0] = 0;
        rsp_byteenable_eclk[1] = 0;
        rsp_address_eclk[0] = 0;
        rsp_address_eclk[1] = 0;

        pre_afu_clk = 0;

        fifo_start[0] = 0;
        fifo_start[1] = 0;

        fifo_end[0] = 0;
        fifo_end[1] = 0;

        fifo_usage[0] = 0;
        fifo_usage[1] = 0;

        printf("finish init mc\n");
    }



    void connect(){
        iafu->mc2iafu_ready_eclk = mc2iafu_ready_eclk;
        iafu->mc2iafu_read_poison_eclk = mc2iafu_read_poison_eclk;
        iafu->mc2iafu_readdatavalid_eclk = mc2iafu_readdatavalid_eclk;
        iafu->mc2iafu_ecc_err_valid_eclk = mc2iafu_ecc_err_valid_eclk;
        iafu->mc2iafu_cxlmem_ready = mc2iafu_cxlmem_ready;
        iafu->mc2iafu_ecc_err_corrected_eclk[0] = mc2iafu_ecc_err_corrected_eclk[0];
        iafu->mc2iafu_ecc_err_corrected_eclk[1] = mc2iafu_ecc_err_corrected_eclk[1];
        iafu->mc2iafu_ecc_err_detected_eclk[0] = mc2iafu_ecc_err_detected_eclk[0];
        iafu->mc2iafu_ecc_err_detected_eclk[1] = mc2iafu_ecc_err_detected_eclk[1];
        iafu->mc2iafu_ecc_err_fatal_eclk[0] = mc2iafu_ecc_err_fatal_eclk[0];
        iafu->mc2iafu_ecc_err_fatal_eclk[1] = mc2iafu_ecc_err_fatal_eclk[1];
        iafu->mc2iafu_ecc_err_syn_e_eclk[0] = mc2iafu_ecc_err_syn_e_eclk[0];
        iafu->mc2iafu_ecc_err_syn_e_eclk[1] = mc2iafu_ecc_err_syn_e_eclk[1];

        for (int i = 0; i < 16; i++){
            iafu->mc2iafu_readdata_eclk[0][i] = mc2iafu_readdata_eclk[0][i];
            iafu->mc2iafu_readdata_eclk[1][i] = mc2iafu_readdata_eclk[1][i];
        }

        iafu->mc2iafu_rsp_mdata_eclk[0] = mc2iafu_rsp_mdata_eclk[0];
        iafu->mc2iafu_rsp_mdata_eclk[1] = mc2iafu_rsp_mdata_eclk[1];

        iafu2mc_read_eclk = iafu->iafu2mc_read_eclk;
        iafu2mc_write_eclk = iafu->iafu2mc_write_eclk;
        iafu2mc_write_poison_eclk = iafu->iafu2mc_write_poison_eclk;
        iafu2mc_write_ras_sbe_eclk = iafu->iafu2mc_write_ras_sbe_eclk;
        iafu2mc_write_ras_dbe_eclk = iafu->iafu2mc_write_ras_dbe_eclk;

        for (int i = 0; i < 16; i++){
            iafu2mc_writedata_eclk[0][i] = iafu->iafu2mc_writedata_eclk[0][i];
            iafu2mc_writedata_eclk[1][i] = iafu->iafu2mc_writedata_eclk[1][i];
        }

        iafu2mc_byteenable_eclk[0] = iafu->iafu2mc_byteenable_eclk[0];
        iafu2mc_byteenable_eclk[1] = iafu->iafu2mc_byteenable_eclk[1];
        iafu2mc_address_eclk[0] = iafu->iafu2mc_address_eclk[0];
        iafu2mc_address_eclk[1] = iafu->iafu2mc_address_eclk[1];
        iafu2mc_req_mdata_eclk[0] = iafu->iafu2mc_req_mdata_eclk[0];
        iafu2mc_req_mdata_eclk[1] = iafu->iafu2mc_req_mdata_eclk[1];
    }


    void update(){
        if ((iafu2mc_read_eclk & 0x1) || (iafu2mc_write_eclk & 0x1)){
            fifo_push(0);
        }
        if ((iafu2mc_read_eclk & 0x2) || (iafu2mc_write_eclk & 0x2)){
            fifo_push(1);
        }

        set_rsp_msg(0);
        set_rsp_msg(1);

        if (fifo_usage[0] <= 49){
            mc2iafu_cxlmem_ready |= 0x1;
        }
        else{
            mc2iafu_cxlmem_ready &= 0x2;
        }

        if (fifo_usage[1] <= 49){
            mc2iafu_cxlmem_ready |= 0x2;
        }
        else{
            mc2iafu_cxlmem_ready &= 0x1;
        }
        

        if (rsp_read_eclk & 0x1){
            __uint64_t address = rsp_address_eclk[0] * 128;
            for (int i = 0; i < 16; i++){
                mc2iafu_readdata_eclk[0][i] = (__uint32_t)mem[address+4*i] + (((__uint32_t)mem[address+1+4*i])<<8) + (((__uint32_t)mem[address+2+4*i])<<16) + (((__uint32_t)mem[address+3+4*i])<<24);
            }
            mc2iafu_readdatavalid_eclk = (mc2iafu_readdatavalid_eclk | 0x1);
        }
        else{
            mc2iafu_readdatavalid_eclk = (mc2iafu_readdatavalid_eclk & 0x2);
        }

        if (rsp_read_eclk & 0x2){
            __uint64_t address = rsp_address_eclk[1] * 128 + 64;
            for (int i = 0; i < 16; i++){
                mc2iafu_readdata_eclk[1][i] = (__uint32_t)mem[address+4*i] + (((__uint32_t)mem[address+1+4*i])<<8) + (((__uint32_t)mem[address+2+4*i])<<16) + (((__uint32_t)mem[address+3+4*i])<<24);
            }
            mc2iafu_readdatavalid_eclk = (mc2iafu_readdatavalid_eclk | 0x2);
        }
        else{
            mc2iafu_readdatavalid_eclk = (mc2iafu_readdatavalid_eclk & 0x1);
        }

        if (rsp_write_eclk & 0x1){
            __uint64_t address = rsp_address_eclk[0] * 128;
            for (int i = 0; i < 16; i++){
                mem[address+4*i] = rsp_writedata_eclk[0][i] & ((1 << 8) - 1);
                mem[address+4*i+1] = (rsp_writedata_eclk[0][i] >> 8) & ((1 << 8) - 1);
                mem[address+4*i+2] = (rsp_writedata_eclk[0][i] >> 16) & ((1 << 8) - 1);
                mem[address+4*i+3] = (rsp_writedata_eclk[0][i] >> 24) & ((1 << 8) - 1);
            }
        }
        if (rsp_write_eclk & 0x2){
            __uint64_t address = rsp_address_eclk[1] * 128 + 64;
            for (int i = 0; i < 16; i++){
                mem[address+4*i] = rsp_writedata_eclk[1][i] & ((1 << 8) - 1);
                mem[address+4*i+1] = (rsp_writedata_eclk[1][i] >> 8) & ((1 << 8) - 1);
                mem[address+4*i+2] = (rsp_writedata_eclk[1][i] >> 16) & ((1 << 8) - 1);
                mem[address+4*i+3] = (rsp_writedata_eclk[1][i] >> 24) & ((1 << 8) - 1);
            }
        }
    }

    void clock(){
        connect();
        if (iafu->afu_clk && !pre_afu_clk){
            update();
        }
        connect();
        pre_afu_clk = iafu->afu_clk;
    }


};


void init_cacheline(__uint32_t data[16], __uint32_t value){
    for (int i = 0; i < 16; i++){
        data[i] = value;
    }
}

bool ip_read_burst(CXL_IP* ip, __uint64_t start_time, int transaction_num, __uint64_t start_address, IP_package* package){
    __uint64_t address = start_address;

    for (int time = start_time; time < start_time + 4 * transaction_num; time += 4){

        address = (random() % 0x100000) + 0x1000000 + 0xc00000;

        if (ip->main_time == time){
            // package->read(0x3, address, address);
            package->read(0x3, address, address);
            return true;
        }
        // address = (address + 1) % 0x400000000;
        
    }

    return false;
}

bool ip_write_burst(CXL_IP* ip, __uint64_t start_time, int transaction_num, __uint64_t start_address, IP_package* package){
    __uint64_t address = start_address;

    for (int time = start_time; time < start_time + 4 * transaction_num; time += 4){
        if (ip->main_time == time){
            __uint32_t data0[16];
            __uint32_t data1[16];
            init_cacheline(data0, (address & 0xffff));
            init_cacheline(data1, (address & 0xffff));
            // ip->clock(*package->write(0x3,  address, adress, data0, data1));
            package->write(0x3, address, address, data0, data1);
            return true;
        }
        address = (address + 1) % 0x400000000;
        // address = random() % 0x2000000;
    }

    return false;
}



int main(int argc, char** argv, char** env) {
    // See a similar example walkthrough in the verilator manpage.
 
    // This is intended to be a minimal example.  Before copying this to start a
    // real project, it is better to start with a more complete example,
    // e.g. examples/c_tracing.
    printf("start simulation\n");
    srandom((unsigned int)33048);

    Verilated::commandArgs(argc,argv);
    Verilated::traceEverOn(true); 
    VerilatedVcdC* tfp = new VerilatedVcdC();

    // Construct the Verilated model, from Vtop.h generated from Verilating "top.v"
    Vafu_top* top = new Vafu_top;
    CXL_IP* ip = new CXL_IP(top);
    MemoryController* mc = new MemoryController(top);
    IP_package* package = new IP_package();

    top->trace(tfp, 0);
    tfp->open("wave.vcd");

    top->csr_avmm_clk = 0;
    top->afu_clk = 0;
    top->csr_avmm_rstn = 0;
    top->afu_rstn = 0;
    top->csr_avmm_writedata = 0;
    top->csr_avmm_address = 0;
    top->csr_avmm_write = 0;
    top->csr_avmm_read = 0;
    top->csr_avmm_byteenable = 0;
    top->eval();
    tfp->dump(ip->main_time);

    printf("end initialization\n");

    while(ip->main_time < MAX_TIME){
        if (ip->main_time < 10){
            ip->clock(*package->reset());
        }
        else if (ip->main_time == 14){
            ip->clock(*package->avmm_read(0x100));
        }
        else if (ip->main_time == 204){
            ip->clock(*package->avmm_write(0x200, 0xa00000));
        }
        else if (ip->main_time == 404){
            ip->clock(*package->avmm_write(0x300, 0xb00000));
        }
        else if (ip->main_time == 604){
            ip->clock(*package->avmm_write(0x400, 0xc00000));
        }
        else if (ip->main_time == 804){
            ip->clock(*package->avmm_write(0x500, 0));
        }
        else if (ip->main_time == 1004){
            ip->clock(*package->avmm_write(0x600, 32));
        }
        else if (ip->main_time == 1204){
            ip->clock(*package->avmm_write(0x700, 64));
        }
        else if (ip->main_time == 1404){
            ip->clock(*package->avmm_write(0x800, 128));
        }
        else if (ip->main_time == 1604){
            ip->clock(*package->avmm_read(0x200));
        }
        // else if (ip->main_time == 801){
        //     __uint32_t data0[16];
        //     __uint32_t data1[16];
        //     init_cacheline(data0, 0xdead);
        //     init_cacheline(data1, 0xbeef);
        //     ip->clock(*package->write(0x3, 0x1000000,  0x1000000, data0, data1));
        // }
        // else if (ip->main_time == 805){
        //     __uint32_t data0[16];
        //     __uint32_t data1[16];
        //     init_cacheline(data0, 0xbeef);
        //     init_cacheline(data1, 0xdead);
        //     ip->clock(*package->write(0x3,  0x1000001, 0x1000001, data0, data1));
        // }
        // else if (ip->main_time == 809){
        //     ip->clock(*package->read(0x3, 0x1000000, 0x1000000));
        // }
        // else if (ip->main_time == 813){
        //     ip->clock(*package->read(0x3, 0x1000001, 0x1000001));
        // }
        // else if (ip->main_time == 913){
        //     __uint32_t data0[16];
        //     __uint32_t data1[16];
        //     init_cacheline(data0, 0xffff);
        //     init_cacheline(data1, 0xeeee);
        //     ip->clock(*package->write(0x3, 0x0000001, 0x0000001,data0,data1));
        // }
        // else if (ip->main_time == 917){
        //     ip->clock(*package->read(0x3, 0x0000001, 0x1000001));
        // }
        // else if (ip->main_time == 2013){
        //     ip->clock(*package->read(0x3, 0x0000001, 0x0000001));
        // }
        // else if (ip_write_burst(ip, 5001, 0x200, 0x0ffff00, package)){
        //     ip->clock(*package);
        // }
        else if (ip_read_burst(ip, 8001, 0x400, 0x0ffff00, package)){
            ip->clock(*package);
        }
        else{
            ip->clock(*package->nop());
        }

        top->eval();
        mc->clock();
        top->eval();
        tfp->dump(ip->main_time);
        // printf("%lld\n", ip->main_time);
    }

    for (int i = 0; i < 2; i++){
        printf("channel %d\n", i);
        printf("read %d:, write: %d, read_rsp: %d\n", ip->read_num[i], ip->write_num[i], ip->rsp_num[i]);
    }
 
    // Final model cleanup
    top->final();
    tfp->close();
    // Destroy model
    delete top;
    // Return good completion status
    return 0;
}