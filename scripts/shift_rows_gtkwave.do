transcript on
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/shift_rows.v testbench/tb_shift_rows.v
vsim -c work.tb_shift_rows
vcd file simulation/shift_rows.vcd
vcd add -r /tb_shift_rows/*
run -all
quit -f
