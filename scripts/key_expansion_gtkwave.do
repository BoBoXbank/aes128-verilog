transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/key_expansion.v testbench/tb_key_expansion.v
vsim -c work.tb_key_expansion
vcd file simulation/key_expansion.vcd
vcd add -r /tb_key_expansion/*
run -all
quit -f