# scripts/build_sw.tcl  (Vitis 2019.2, run from repo root)
set xsa      [file normalize build/system.xsa]
set inc      [file normalize software/include]
set src      [file normalize software/src]
set stage    [file normalize build/sw_src]
set app      mmio_ss_test
set proc     u_cpu_unit_cpu_i_microblaze_mcs_0_microblaze_I

set sw_main "main_vanilla_test.cpp"
if {[info exists ::env(SW_MAIN)] && $::env(SW_MAIN) ne ""} {
    set sw_main $::env(SW_MAIN)
}

set chosen_main [file join $src $sw_main]
if {![file exists $chosen_main]} {
    puts "ERROR: selected main file not found: $chosen_main"
    exit 1
}

file delete -force $stage
file mkdir $stage

foreach f [glob -nocomplain -type f [file join $src *]] {
    set tail [file tail $f]
    # Skip all main_*.cpp files, then copy only the requested one
    if {[string match "main_*.cpp" $tail]} {
        if {$tail eq $sw_main} {
            file copy -force $f [file join $stage $tail]
        }
    } else {
        file copy -force $f [file join $stage $tail]
    }
}

setws vitis_ws
app create -name $app -hw $xsa -proc $proc -os standalone -lang c++ -template {Empty Application}
importsources -name $app -path $stage
app config -name $app -add include-path $inc
app build -name $app

if {![file exists vitis_ws/$app/Debug/$app.elf]} { puts "ERROR: build failed"; exit 1 }
exit 0