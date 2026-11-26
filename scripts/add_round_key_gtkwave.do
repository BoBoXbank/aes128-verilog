transcript on
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/add_round_key.v testbench/tb_add_round_key.v
vsim -c work.tb_add_round_key
vcd file simulation/add_round_key.vcd
vcd add -r /tb_add_round_key/*
run -all
quit -f
