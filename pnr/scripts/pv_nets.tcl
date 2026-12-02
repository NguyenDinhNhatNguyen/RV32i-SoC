# pv_nets.tcl - names the nets at each Pegasus result box (run by pnr/run_pv_nets.sh).
# Reads PV_BOXES (lines "<rule> <x0> <y0> <x1> <y1>" in um, from pnr/pv_drc_report.py --boxes),
# restores PV_DB read only and asks Innovus which wires and vias are inside each box grown by
# PV_GROW um. Writes PV_OUT: "<rule> <box> <object type> <layer or via> <net>", one line per object.
# The dbQuery object type names differ between Innovus versions, so each type is tried and the
# ones Innovus rejects are listed once.
proc env_or {name def} { if {[info exists ::env($name)]} { return $::env($name) } ; return $def }
set DB    [env_or PV_DB ""]
set TOP   [env_or PV_TOP soc_top]
set BOXES [env_or PV_BOXES ""]
set OUT   [env_or PV_OUT pv_nets.txt]
set GROW  [env_or PV_GROW 0.05]

proc pvlog {msg} { puts "PV: $msg" }

if {[catch {restoreDesign $DB $TOP} err]} { pvlog "STOP: restoreDesign failed: $err" ; exit }
pvlog "restored $DB"

set types {wire via sWire sVia sViaInst viaInst}
set bad_types {}
set fo [open $OUT w]
set fi [open $BOXES r]
set n 0
while {[gets $fi line] >= 0} {
    if {[llength $line] < 5} { continue }
    lassign $line rule x0 y0 x1 y1
    set box [list [expr {$x0 - $GROW}] [expr {$y0 - $GROW}] [expr {$x1 + $GROW}] [expr {$y1 + $GROW}]]
    incr n
    set found 0
    foreach t $types {
        if {[lsearch $bad_types $t] >= 0} { continue }
        if {[catch {dbQuery -area $box -objType $t} objs]} { lappend bad_types $t ; continue }
        foreach o $objs {
            set net "?"  ; catch {set net [dbGet $o.net.name]}
            set lay "?"  ; catch {set lay [dbGet $o.layer.name]}
            if {$lay eq "?" || $lay eq "0x0"} { catch {set lay [dbGet $o.via.name]} }
            puts $fo "$rule {$x0 $y0 $x1 $y1} $t $lay $net"
            incr found
        }
    }
    if {$found == 0} { puts $fo "$rule {$x0 $y0 $x1 $y1} none - -" }
}
close $fi
close $fo
pvlog "boxes: $n, object types rejected by dbQuery: [expr {[llength $bad_types] ? $bad_types : {none}}]"
pvlog "done: $OUT"
exit
