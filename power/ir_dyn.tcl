# ir_dyn.tcl - V2-10: vectorless dynamic IR drop of soc_top in Innovus/Voltus.
# Run through power/run_ir_dyn.sh (innovus -batch). Reads the routed database, writes only to the run folder.
# Same structure as power/ir_static.tcl (static ERA, LEC-06), with:
#   power  : set_power_analysis_mode -method dynamic_vectorless (per-cell current waveforms over one clock
#            period, no VCD needed)
#   rail   : set_rail_analysis_mode -method era_dynamic ("help set_rail_analysis_mode" on this server lists
#            static, dynamic, era_static, era_dynamic, 04/12)
# The PDK has no power-grid (PGV) library of the cells, only celtic/*.cdb. ERA builds its technology data
# from the QRC tech file and models every cell and the SRAM macro with the "Tech" power-grid view
# (VDD.pgv_table.rpt), i.e. current sources at the power pins, no intrinsic cell decap. The dynamic drop
# is therefore on the pessimistic side. First run on route_viaopt of V2-09, 04/12 (docs/implementation/ir_drop.md section 10).
# Every step is wrapped in catch and logged with "DYN:".
# Env (set by run_ir_dyn.sh): IR_DB (routed .enc.dat, read only), IR_TECH (QRC tech file), IR_PADS (pad
#      file of the static run, power/run_ir_act0.1/reports/VDD.pp), IR_PERIOD (ns), IR_ACT (input activity),
#      IR_OUT (report folder), IR_VIEW (default av_setup), IR_VOLT (default 0.9),
#      IR_RES (dynamic time step in ps, default 50)

proc env_or {name def} { if {[info exists ::env($name)] && $::env($name) ne ""} { return $::env($name) } ; return $def }
proc dlog {msg} {
    puts "DYN: $msg"
    if {[catch {set fp [open $::OUT/steps.txt a] ; puts $fp "DYN: $msg" ; close $fp}]} { }
}
proc step {name body} {
    if {[catch {uplevel 1 $body} msg]} { dlog "FAIL  $name : $msg" ; return 0 }
    dlog "OK    $name" ; return 1
}
set DB     [env_or IR_DB ""]
set TECH   [env_or IR_TECH ""]
set PADS   [env_or IR_PADS ""]
set PERIOD [env_or IR_PERIOD 6.667]
set ACT    [env_or IR_ACT 0.1]
set OUT    [env_or IR_OUT reports]
set VIEW   [env_or IR_VIEW av_setup]
set VOLT   [env_or IR_VOLT 0.9]
set RES    [env_or IR_RES 50]
file mkdir $OUT
file delete -force $OUT/steps.txt

if {![step "restoreDesign $DB" {restoreDesign $DB soc_top}]} { dlog "STOP: cannot open the database" ; exit }
if {$PADS eq "" || ![file exists $PADS]} { dlog "STOP: IR_PADS not found ($PADS)" ; exit }

# 1. Vectorless dynamic power: per-cell current waveforms over one clock period
step "power mode dynamic_vectorless, view $VIEW" {
    catch {set_power_analysis_mode -reset}
    if {[catch {set_power_analysis_mode -method dynamic_vectorless -analysis_view $VIEW -corner max -create_binary_db true -write_dynamic_currents true -write_static_currents true -honor_negative_energy true -ignore_control_signals true} m]} {
        dlog "retry without -corner: $m"
        set_power_analysis_mode -method dynamic_vectorless -analysis_view $VIEW -create_binary_db true -write_dynamic_currents true -write_static_currents true -honor_negative_energy true -ignore_control_signals true
    }
}
step "reset activity" {set_default_switching_activity -reset}
step "default activity $ACT, period $PERIOD ns" {set_default_switching_activity -input_activity $ACT -period $PERIOD}
step "dynamic time step $RES ps" {set_dynamic_power_simulation -resolution ${RES}ps}
step "power output dir" {file mkdir $OUT/power ; set_power_output_dir $OUT/power}
step "report_power (dynamic)" {report_power -rail_analysis_format VS -outfile $OUT/power/power_dyn.rpt}
set CUR [lsort -unique [glob -nocomplain $OUT/power/*.ptiavg $OUT/power/*/*.ptiavg $OUT/power/*.ptivec $OUT/power/*/*.ptivec ./*.ptiavg]]
dlog "current files: $CUR"
set DYN [lsearch -all -inline $CUR *dynamic*VDD*]
if {[llength $DYN] == 0} { set DYN [lsearch -all -inline $CUR *VDD*] ; dlog "no dynamic_VDD file, using: $DYN" }

# 2. Dynamic early rail analysis
set mode [list set_rail_analysis_mode -method era_dynamic -accuracy xd -analysis_view $VIEW]
if {$TECH ne ""} { lappend mode -extraction_tech_file $TECH }
if {![step "rail mode era_dynamic" {eval $mode}]} { dlog "STOP: era_dynamic refused" ; exit }

set THR [format %.4f [expr {$VOLT * 0.95}]]
step "set_pg_nets VDD $VOLT V, threshold $THR V" {set_pg_nets -net VDD -voltage $VOLT -threshold $THR}
step "set_pg_nets VSS" {set_pg_nets -net VSS -voltage 0 -threshold [format %.4f [expr {$VOLT * 0.05}]]}
step "rail analysis domain" {set_rail_analysis_domain -name PD_core -pwrnets VDD -gndnets VSS}
if {[llength $DYN] > 0} {
    step "set_power_data dynamic" {catch {set_power_data -reset} ; set_power_data -format current -scale 1 $DYN}
} else {
    dlog "FAIL  no current file from report_power"
}
step "set_power_pads VDD (xy file of the static run)" {set_power_pads -reset ; set_power_pads -net VDD -format xy -file $PADS}
step "analyze_rail VDD (era_dynamic)" {
    analyze_rail -type net -results_directory $OUT/rail VDD
    set n [llength [glob -nocomplain -directory $OUT/rail -type f */* * */*/* */*/*/*]]
    if {$n == 0} { error "no result files in $OUT/rail, see **ERROR in innovus.log" }
    dlog "$n result files in $OUT/rail"
}
dlog "done, reports in $OUT"
exit
