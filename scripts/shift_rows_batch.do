transcript on
# stop (instead of hanging at the VSIM prompt) if any command fails
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/shift_rows.v testbench/tb_shift_rows.v
vsim -c work.tb_shift_rows
run -all
quit -f
