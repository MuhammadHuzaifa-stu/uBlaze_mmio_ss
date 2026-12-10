# ============================================================
# scripts/build_sw.tcl
# Vitis 2019.2 software build
#
# Summary:
# - Resolves the project root and software/build paths.
# - Selects the C++ entry file (defaulting to main_vanilla_test.cpp,
#   or using SW_MAIN if set) and checks that the hardware XSA inside
#   build/ and a single matching application file at apps/ exist.
# - Clears and prepares a clean staging folder build/swsrc containing 
#   the selected main file along with driver and platform C++ sources.
# - Gathers platform and driver header include directories.
# - Sets up the Vitis workspace vitis_ws, creates a standalone C++
#   application for the target processor, imports staged sources,
#   adds header paths, and builds the project.
# - Verifies that the final ELF binary is generated and exits.
# ============================================================

# ------------------------------------------------------------
# Paths and configuration
set script_dir [file dirname [file normalize [info script]]]
set root       [file dirname $script_dir]

cd $root

set sw_dir     [file join $root software]
set apps_dir   [file join $sw_dir apps]
set drivers_dir [file join $sw_dir drivers]
set platform_dir [file join $sw_dir platform]

set xsa        [file join $root build system.xsa]
set stage      [file join $root build sw_src]
set workspace  [file join $root vitis_ws]

set app        mmio_ss_test
set proc       u_cpu_unit_cpu_i_microblaze_mcs_0_microblaze_I

# Select application
set sw_main "main_vanilla_test.cpp"
if {[info exists ::env(SW_MAIN)] && $::env(SW_MAIN) ne ""} {
    set sw_main $::env(SW_MAIN)
}

# ------------------------------------------------------------
# Check inputs
if {![file isfile $xsa]} {
    puts "ERROR: XSA not found: $xsa"
    exit 1
}

set main_files [glob -directory $apps_dir */$sw_main]

if {[llength $main_files] != 1} {
    puts "ERROR: Could not uniquely locate application: $sw_main"
    exit 1
}

set chosen_main [lindex $main_files 0]

# ------------------------------------------------------------
# Prepare staging directory
file delete -force $stage
file mkdir $stage

# Copy the selected application entry point
file copy -force $chosen_main [file join $stage $sw_main]

# Copy all driver source files
foreach driver_dir [glob -types d -directory $drivers_dir *] {
    set src_dir [file join $driver_dir src]

    foreach f [glob -types f -directory $src_dir *.cpp] {
        file copy -force $f [file join $stage [file tail $f]]
    }
}

# Copy platform source files
set platform_src [file join $platform_dir src]

# foreach f [glob -nocomplain -types f -directory $platform_src *.cpp] --> here nocomplain supresses the error
foreach f [glob -types f -directory $platform_src *.cpp] {
    file copy -force $f [file join $stage [file tail $f]]
}

# ------------------------------------------------------------
# Collect include directories
set include_dirs [list [file join $platform_dir include]]

foreach driver_dir [glob -types d -directory $drivers_dir *] {
    set inc_dir [file join $driver_dir include]

    if {[file isdirectory $inc_dir]} {
        lappend include_dirs $inc_dir
    }
}

# ------------------------------------------------------------
# Create and build Vitis application
setws $workspace

app create -name $app -hw $xsa -proc $proc \
    -os standalone -lang c++ -template {Empty Application}

importsources -name $app -path $stage

foreach inc_dir $include_dirs {
    app config -name $app -add include-path $inc_dir
}

app build -name $app

# ------------------------------------------------------------
# Verify output
set elf [file join $workspace $app Debug $app.elf]

if {![file isfile $elf]} {
    puts "ERROR: ELF not generated: $elf"
    exit 1
}

puts "INFO: Software build successful: $elf"
exit 0
