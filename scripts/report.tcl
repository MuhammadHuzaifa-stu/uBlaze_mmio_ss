# -----------------------
# Area            : FPGA "area" means the utilization numbers: LUTs, flip-flops, BRAM and DSP. 
#                   The percentages are in the "Utilization" column.
# Power           : it's a vectorless estimate that assumes default toggle rates, so treat it 
#                   as rough. Look at the "Confidence level" line in the report. Accuracy 
#                   improves with a SAIF file from simulation.
# Interactive use : to run commands one by one, use vivado -mode tcl, then open_checkpoint <dcp> 
#                   and any report_* command.
# CDC report      : after adding your synchronizers, report_cdc is a good check that the reset, 
#                   sw and uart_rx crossings show as safe. It will also flag the unsynchronized 
#                   miso and sda paths, which is expected for now.
# -----------------------

# ============================================================
# scripts/report.tcl
# Generate FPGA reports (Vivado 2019.2)
#
# Summary:
# - Resolves the project root, routed implementation checkpoint
#   path, and output report directory (build/reports).
# - Verifies that the routed checkpoint file exists and
#   instructs running 'make implementation' if missing.
# - Creates the report output folder and opens the routed
#   checkpoint in Vivado.
# - Generates utilization, power, timing summary, clock
#   utilization, CDC, methodology, and DRC reports in
#   build/reports.
# - Prints the output location on success or reports an error
#   and exits with status 1 on failure.
# ============================================================

# ------------------------------------------------------------
# Paths
set script_dir [file dirname [file normalize [info script]]]
set root       [file dirname $script_dir]

set checkpoint [file join $root uBlaze ublaze_mcs \
    ublaze_mcs.runs impl_1 mcs_top_vanilla_routed.dcp]

set report_dir [file join $root build reports]

# ------------------------------------------------------------
# Check implementation checkpoint
if {![file isfile $checkpoint]} {
    puts "ERROR: Implementation checkpoint not found:"
    puts "       $checkpoint"
    puts "Run 'make implementation' first."
    exit 1
}

file mkdir $report_dir

# ------------------------------------------------------------
# Open checkpoint and generate reports
if {[catch {
    open_checkpoint $checkpoint

    report_utilization -hierarchical \
        -file [file join $report_dir utilization.rpt]

    report_power \
        -file [file join $report_dir power.rpt]

    report_timing_summary -max_paths 10 \
        -file [file join $report_dir timing.rpt]

    report_clock_utilization \
        -file [file join $report_dir clocks.rpt]

    report_cdc \l
        -file [file join $report_dir cdc.rpt]

    report_methodology \
        -file [file join $report_dir methodology.rpt]

    report_drc \
        -file [file join $report_dir drc.rpt]

} err]} {
    puts "ERROR: Report generation failed: $err"
    exit 1
}

puts "INFO: Reports generated in $report_dir"
exit 0