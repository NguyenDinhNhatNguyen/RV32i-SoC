set dofile abort off
set multiplier option -auto -cdp_info -verbose
set undefined cell black_box -noascend -both
add notranslate modules -library -both sram_2k_macro
read library -liberty -both /home/<user>/PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib /home/<user>/PDK_GPDK45/lib/sram_2k_macro.lib
set undriven signal 0 -golden
set naming style genus -golden
set naming rule "%s[%d]" -instance_array -golden
set naming rule "%s_reg" -register -golden
set naming rule "%L.%s" "%L[%d].%s" "%s" -instance -golden
set naming rule "%L.%s" "%L[%d].%s" "%s" -variable -golden
set naming rule -ungroup_separator "_" -golden
add search path /home/<user>/v214_s63/rtl/core /home/<user>/v214_s63/rtl/bus /home/<user>/v214_s63/rtl/mem -design -golden
read design -define SYNTHESIS -merge bbox -golden -verilog2k \
  /home/<user>/v214_s63/rtl/core/rv32_alu.v \
  /home/<user>/v214_s63/rtl/core/rv32_btb.v \
  /home/<user>/v214_s63/rtl/core/rv32_core.v \
  /home/<user>/v214_s63/rtl/core/rv32_csr.v \
  /home/<user>/v214_s63/rtl/core/rv32_decoder.v \
  /home/<user>/v214_s63/rtl/core/rv32_imm_gen.v \
  /home/<user>/v214_s63/rtl/core/rv32_lsu_align.v \
  /home/<user>/v214_s63/rtl/core/rv32_muldiv.v \
  /home/<user>/v214_s63/rtl/core/rv32_regfile.v \
  /home/<user>/v214_s63/rtl/bus/apb_bridge.v \
  /home/<user>/v214_s63/rtl/bus/dma_apb.v \
  /home/<user>/v214_s63/rtl/bus/reset_sync.v \
  /home/<user>/v214_s63/rtl/bus/soc_top.v \
  /home/<user>/v214_s63/rtl/bus/sys_bus.v \
  /home/<user>/v214_s63/rtl/mem/boot_rom.v \
  /home/<user>/v214_s63/rtl/mem/imem_port.v \
  /home/<user>/v214_s63/rtl/mem/sram_array.v \
  /home/<user>/v214_s63/rtl/mem/sram_wrap.v \
  /home/<user>/v214_s63/rtl/periph/crc32_apb.v \
  /home/<user>/v214_s63/rtl/periph/gpio_apb.v \
  /home/<user>/v214_s63/rtl/periph/i2c_apb.v \
  /home/<user>/v214_s63/rtl/periph/irqc_apb.v \
  /home/<user>/v214_s63/rtl/periph/pwm_apb.v \
  /home/<user>/v214_s63/rtl/periph/spi_apb.v \
  /home/<user>/v214_s63/rtl/periph/sysctrl_apb.v \
  /home/<user>/v214_s63/rtl/periph/timer_apb.v \
  /home/<user>/v214_s63/rtl/periph/uart_apb.v \
  /home/<user>/v214_s63/rtl/periph/uart_fifo.v \
  /home/<user>/v214_s63/rtl/accel/pe.v \
  /home/<user>/v214_s63/rtl/accel/accelerator_top.v \
  /home/<user>/v214_s63/rtl/accel/accel_wrapper.v \
  /home/<user>/v214_s63/rtl/accel/accel_apb.v
read design -revised -verilog fv_map.v
set root module soc_top -both
report black box -both
set flatten model -seq_constant
set flatten model -seq_constant_x_to 0
set flatten model -nodff_to_dlat_zero
set flatten model -nodff_to_dlat_feedback
set flatten model -hier_seq_merge
set flatten model -gated_clock
set flatten model -balanced_modeling
set system mode lec
dofile fv/soc_top/fv_map.map.do
analyze multiplier -cdp_info
set compare effort high
add compared points -all
compare
report compare data -class nonequivalent -verbose > rpt/lec_noneq.rpt
report compare data -class abort > rpt/lec_abort.rpt
report verification > rpt/lec_verification.rpt
report unmapped points > rpt/lec_unmapped.rpt
exit -force
