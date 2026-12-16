# Standalone out-of-context synthesis of the Epoch Galaxy II machine (top = egal2_core; no registration needed): run from the repo's host/ directory, e.g.
#   docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v <TRX64U-MultiCore checkout>:/w -w /w/host vivado-env:2024.1 \
#     vivado -mode batch -nojournal -nolog -source /w/cores/egal2/synth_check.tcl 2>&1 | grep -E "ERROR|CRITICAL|=== egal2|Finished Synth"
set part xc7a50tfgg484-1
set bdir /w/egal2-synth-out
file mkdir $bdir
set eg ../cores/egal2
create_project -in_memory -part $part
set_property target_language Verilog [current_project]
read_verilog -sv $eg/rtl/src/ucom43.v
read_verilog $eg/rtl/trx/egal2_core.v
synth_design -top egal2_core -part $part -mode out_of_context
write_checkpoint -force $bdir/egal2_core_ooc.dcp
report_utilization -file $bdir/utilization_egal2_synth.rpt
report_utilization -hierarchical -hierarchical_depth 3 -file $bdir/utilization_egal2_hier_synth.rpt
foreach f {utilization_egal2_synth.rpt utilization_egal2_hier_synth.rpt} {
  set fh [open $bdir/$f]
  foreach ln [split [read $fh] "\n"] {
    if {[regexp {^\| (Slice LUTs\*?|Slice Registers|Block RAM Tile|RAMB36|RAMB18|DSPs) } $ln] || [regexp {^\|\s*(egal2\w*|ucom\w*)\s+\|} $ln]} { puts "=== egal2 synth $ln" }
  }
  close $fh
}
close_project
puts "=== Epoch Galaxy II machine synthesized out of context ($bdir/egal2_core_ooc.dcp)"
