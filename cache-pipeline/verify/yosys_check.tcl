# Structural check for the cache package. Run it from the package root:
#
#   yowasp-yosys -p "script verify/yosys_check.tcl"
#   yowasp-yosys -s verify/yosys_check.tcl
#   python -m yowasp_yosys -p "script verify/yosys_check.tcl"
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\run.ps1 yosys
#
# `-p` takes a yosys command string rather than a file path, which is why the
# file is handed to yosys's own `script` command. The last form picks a runner,
# writes the full log to results/yosys.log and exits 3 when neither yowasp
# form resolves.
#
# Nothing is synthesised and no timing is claimed. The check proves that the
# six rtl files parse together, that cache_top and its five submodules
# elaborate with no missing module or duplicate driver, and that the
# resulting netlist survives `check -assert`. Keep this script to plain yosys
# commands so it runs under yosys's own script frontend as well as Tcl.

read_verilog -sv -I rtl rtl/cache_pipeline.sv rtl/mshr_controller.sv rtl/bank_arbiter.sv rtl/replay_queue.sv rtl/store_buffer.sv rtl/cache_top.sv
hierarchy -check -top cache_top
proc
opt -fast
check -assert
stat
