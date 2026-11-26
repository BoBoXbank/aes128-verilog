transcript on
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/mix_columns.v testbench/tb_mix_columns.v
vsim -c work.tb_mix_columns
vcd file simulation/mix_columns.vcd
vcd add -r /tb_mix_columns/*
run -all
quit -f
