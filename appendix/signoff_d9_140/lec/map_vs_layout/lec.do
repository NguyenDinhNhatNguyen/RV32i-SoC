set dofile abort off
set undefined cell black_box -noascend -both
add notranslate modules -library -both sram_2k_macro
read library -liberty -both /home/<user>/PDK_GPDK45/lib/slow_vdd1v0_basiccells.lib /home/<user>/PDK_GPDK45/lib/sram_2k_macro.lib
read design -golden -verilog fv_map.v
read design -revised -verilog /home/<user>/dual_runs/eco/d9_555_7uacz894_eco2/tree/pnr/out_soc_dual/soc_top_pnr.v
set root module soc_top -both
report black box -both
set flatten model -seq_constant
set flatten model -seq_constant_x_to 0
set flatten model -nodff_to_dlat_zero
set flatten model -nodff_to_dlat_feedback
set flatten model -hier_seq_merge
set flatten model -gated_clock
set system mode lec
set compare effort high
add compared points -all
compare
report compare data -class nonequivalent -verbose > rpt/lec_noneq.rpt
report compare data -class abort > rpt/lec_abort.rpt
report verification > rpt/lec_verification.rpt
report unmapped points > rpt/lec_unmapped.rpt
exit -force
