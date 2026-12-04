# scripts/flist.tcl -- recursive file-list parser (plain Tcl, no Vivado commands)
#
# Supported syntax (one or more tokens per line):
#   path.sv|.v|.vhd      source file, relative to the directory of the flist that lists it
#   -F <flist>           nested flist; <flist> is relative to the including flist's dir,
#                        and paths INSIDE it are relative to that nested flist's own dir
#   -f <flist>           nested flist; <flist> and its contents are relative to the cwd (repo root)
#   +incdir+a+b          include directories (relative to the flist's base dir)
#   +define+X=1+Y        defines
#   //@data file.txt    data/memory file (relative to the flist's base dir)
#   // ... or # ...      comments (a trailing comment is also fine)
#
# Usage:  set r [fl::load /abs/hardware/flist.f /abs/repo_root]
#         dict get $r srcs | data | incs | defs     (all absolute, ordered, de-duplicated)
# Errors go through ::fail (defined by the caller).

namespace eval fl {
    variable cwd
    variable srcs
    variable data
    variable incs
    variable defs
    variable seen_lists
    variable seen_files
}

proc fl::resolve {path base} {
    if {[file pathtype $path] eq "absolute"} { return [file normalize $path] }
    return [file normalize [file join $base $path]]
}

proc fl::add_unique {listvar item} {
    upvar 1 $listvar l
    if {[lsearch -exact $l $item] < 0} { lappend l $item }
}

proc fl::load {top cwd_dir} {
    variable cwd
    variable srcs
    variable data
    variable incs
    variable defs
    variable seen_lists
    variable seen_files
    set cwd  [file normalize $cwd_dir]
    set srcs {}
    set data {}
    set incs {}
    set defs {}
    array unset seen_lists
    array unset seen_files
    set top [file normalize $top]
    parse $top [file dirname $top] 0
    return [dict create srcs $srcs data $data incs $incs defs $defs]
}

proc fl::parse {flist base depth} {
    variable cwd
    variable srcs
    variable data
    variable incs
    variable defs
    variable seen_lists
    variable seen_files

    if {$depth > 32}            { ::fail "flist nesting deeper than 32 levels at $flist" }
    if {![file isfile $flist]}  { ::fail "flist not found: $flist" }
    if {[info exists seen_lists($flist)]} {
        puts "INFO: flist already processed, skipping: $flist"
        return
    }
    set seen_lists($flist) 1
    set dir [file dirname $flist]

    set fp [open $flist r]
    set text [read $fp]
    close $fp

    set n 0
    foreach raw [split $text "\n"] {
        incr n
        set where "$flist:$n"
        set line [string trim $raw]

        # //@data must be checked before comment stripping
        if {[regexp {^//@data\s+(\S+)} $line -> name]} {
            set f [resolve $name $base]
            if {![file isfile $f]} { ::fail "$where: data file not found: $name (resolved $f)" }
            add_unique data $f
            continue
        }

        regsub {//.*$} $line {} line
        regsub {#.*$}  $line {} line
        set toks [regexp -all -inline {\S+} $line]

        for {set i 0} {$i < [llength $toks]} {incr i} {
            set t [lindex $toks $i]
            switch -glob -- $t {
                -F - -f {
                    incr i
                    if {$i >= [llength $toks]} { ::fail "$where: $t needs a file argument" }
                    set sub [lindex $toks $i]
                    if {$t eq "-F"} {
                        set subfile [resolve $sub $dir]
                        parse $subfile [file dirname $subfile] [expr {$depth + 1}]
                    } else {
                        set subfile [resolve $sub $cwd]
                        parse $subfile $cwd [expr {$depth + 1}]
                    }
                }
                +incdir+* {
                    foreach d [lrange [split $t +] 2 end] {
                        if {$d eq ""} { continue }
                        set p [resolve $d $base]
                        if {![file isdirectory $p]} { ::fail "$where: incdir not found: $d (resolved $p)" }
                        add_unique incs $p
                    }
                }
                +define+* {
                    foreach d [lrange [split $t +] 2 end] {
                        if {$d ne ""} { add_unique defs $d }
                    }
                }
                +* - -* {
                    ::fail "$where: unsupported option '$t'"
                }
                default {
                    set f [resolve $t $base]
                    if {![file isfile $f]} { ::fail "$where: file not found: $t (resolved $f)" }
                    switch -- [string tolower [file extension $f]] {
                        .sv - .v - .vhd - .vhdl {
                            if {[info exists seen_files($f)]} {
                                puts "INFO: duplicate source skipped: $f"
                            } else {
                                set seen_files($f) 1
                                lappend srcs $f
                            }
                        }
                        default {
                            ::fail "$where: unsupported file type '$t' (data files need //@data)"
                        }
                    }
                }
            }
        }
    }
}