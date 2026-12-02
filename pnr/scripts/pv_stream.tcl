# pv_stream.tcl - write a GDS for Pegasus DRC from a routed database (run by pnr/run_pv_stream.sh).
# Same streamOut settings as the PD-08 export of soc_top_final.gds (map file of the PDK, standard
# cell GDS merged, units 2000, mode ALL), plus -outputMacros: the sram_2k_macro cells have no GDS,
# so their LEF pins (and obstructions, if the map file keeps LEFOBS) are written as the cell content. Without it Pegasus stops
# with "missing_reference exception for cell sram_2k_macro".
# Environment: PV_DB (.enc.dat), PV_TOP, PV_OUTGDS, PV_MAP, PV_MERGE. Only reads the database.
proc env_or {name def} { if {[info exists ::env($name)]} { return $::env($name) } ; return $def }
set DB     [env_or PV_DB ""]
set TOP    [env_or PV_TOP soc_top]
set OUTGDS [env_or PV_OUTGDS ""]
set MAP    [env_or PV_MAP ""]
set MERGE  [env_or PV_MERGE ""]

proc pvlog {msg} { puts "PV: $msg" }

if {[catch {restoreDesign $DB $TOP} err]} {
    pvlog "STOP: restoreDesign failed: $err"
    exit
}
pvlog "restored $DB"

set cmd [list streamOut $OUTGDS -mapFile $MAP -units 2000 -mode ALL -outputMacros]
if {$MERGE ne ""} { lappend cmd -merge $MERGE }
pvlog "running: $cmd"
if {[catch {eval $cmd} err]} {
    pvlog "STOP: streamOut failed: $err"
    exit
}
pvlog "done: $OUTGDS"
exit
