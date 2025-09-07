script_dir="$(cd "$(dirname $0)" && pwd)"
sim_afu_dir="$(dirname "$script_dir")"
afu_dir="$(dirname "$sim_afu_dir")"

echo "script_dir: $script_dir"
echo "sim_afu_dir: $sim_afu_dir"
echo "afu_dir: $afu_dir"

if [ -d "$script_dir/build" ]; then
    echo "removing $script_dir/build ..."
    rm -rf $script_dir/build
else
    echo "$script_dir/build do not exist"
    mkdir -p $script_dir/build
fi

rm -f $script_dir/wave.vcd

find $sim_afu_dir -maxdepth 1 -type f ! -name 'cxlip_top_pkg.sv' ! -name 'iopll.sv' ! -name 'clock_control.sv' -exec rm -f {} +
find $afu_dir -maxdepth 1 -type f \( -name "*.sv" -o -name "*.svh" \) -exec cp {} $sim_afu_dir \;

verilator --cc --trace  --exe -Mdir ${script_dir}/build --top-module  afu_top \
                                         cust_afu_pkg.sv cxlip_top_pkg.sv afu_top.sv afu2mc_wrapper.sv  async_fifo.sv fifo_v3.sv cdc_module.sv iopll.sv \
                                        afu_csr_avmm_slave.sv cust_afu_cdc_fifo.sv add_latency_interface.sv cust_afu_cdc_fifo_vcd.sv sim_main.cpp \
                                         -I${sim_afu_dir}

make -j -C ${script_dir}/build -f Vafu_top.mk Vafu_top

cd $script_dir && ./build/Vafu_top

find $sim_afu_dir -maxdepth 1 -type f ! -name 'cxlip_top_pkg.sv' ! -name 'iopll.sv' ! -name 'clock_control.sv' -exec rm -f {} +