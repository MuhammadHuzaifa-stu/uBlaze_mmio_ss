
# scripts/program.tcl
# Program FPGA over JTAG (Vivado 2019.2)

if {$argc < 1} {
    puts "ERROR: No bitstream file provided."
    exit 1
}

set bit_file [file normalize [lindex $argv 0]]

if {![file isfile $bit_file]} {
    puts "ERROR: Bitstream not found: $bit_file"
    exit 1
}

open_hw_manager

if {[catch {
    connect_hw_server
    open_hw_target

    set devices [get_hw_devices -quiet xc7a35t*]

    if {[llength $devices] == 0} {
        error "No compatible xc7a35t FPGA found."
    }

    set dev [lindex $devices 0]
    current_hw_device $dev

    set_property PROGRAM.FILE $bit_file $dev
    program_hw_devices $dev

} err]} {
    puts "ERROR: FPGA programming failed: $err"
    catch {close_hw_manager}
    exit 1
}

close_hw_manager
puts "INFO: FPGA programming completed successfully."
exit 0
