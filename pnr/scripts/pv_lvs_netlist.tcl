# pv_lvs_netlist.tcl - writes the source Verilog for Pegasus LVS from a routed database
# (run by pnr/run_pv_lvs.sh). Only reads the database.
# -includePowerGround: VDD and VSS pins on every cell, as in the layout.
# -includePhysicalInst: well taps, decaps and antenna diodes have devices in the GDS, so they must
#   be in the source too.
# -excludeCellInst: fillers have no device, so the layout extraction gives nothing for them while the
#   source keeps one instance each (V1: 21,058 unmatched FILL1..FILL64, every MOS and net matched).
# -excludeLeafCell: cell definitions come from the standard cell CDL and the macro stub.
# Environment: PV_DB, PV_TOP, PV_OUTV, PV_LVS_EXCLUDE (cells left out, default the gsclib045 fillers).
proc env_or {name def} { if {[info exists ::env($name)]} { return $::env($name) } ; return $def }
set DB   [env_or PV_DB ""]
set TOP  [env_or PV_TOP soc_top]
set OUTV [env_or PV_OUTV ""]
set EXCL [env_or PV_LVS_EXCLUDE "FILL1 FILL2 FILL4 FILL8 FILL16 FILL32 FILL64"]
proc pvlog {msg} { puts "PV: $msg" }

if {[catch {restoreDesign $DB $TOP} err]} { pvlog "STOP: restoreDesign failed: $err" ; exit }
pvlog "restored $DB"
set cmd [list saveNetlist $OUTV -includePowerGround -includePhysicalInst -excludeLeafCell \
             -excludeCellInst $EXCL]
pvlog "running: $cmd"
if {[catch {eval $cmd} err]} { pvlog "STOP: saveNetlist failed: $err" ; exit }
pvlog "done: $OUTV"
exit
