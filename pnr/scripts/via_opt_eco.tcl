# via_opt_eco.tcl - Tries to turn single-cut vias into multi-cut vias on a routed database
# for the Pegasus rule VIAk.X.3_VIAk.X.4 (V2-31). The database is restored and saved to a new
# folder, the original is not touched.
# Environment: VIA_DB (database .enc.dat), VIA_OUT (output folder).
set DB  $::env(VIA_DB)
set OUT $::env(VIA_OUT)
file mkdir $OUT

proc try_cmd {cmd} {
    if {[catch {uplevel 1 $cmd} msg]} { puts "WARNING: command \"$cmd\" failed: $msg" }
}

restoreDesign $DB soc_top
try_cmd {verify_drc -report $OUT/drc_before.rpt}

try_cmd {setNanoRouteMode -drouteUseMultiCutViaEffort high}
try_cmd {routeDesign -viaOpt}

try_cmd {verify_drc -report $OUT/drc_after.rpt}
try_cmd {verifyConnectivity -report $OUT/connectivity_after.rpt}
try_cmd {timeDesign -postRoute -outDir $OUT/postroute_setup}
saveDesign $OUT/route_viaopt.enc
exit
