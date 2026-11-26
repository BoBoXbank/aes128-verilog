transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/sub_bytes.v testbench/tb_sub_bytes.v
vsim -c work.tb_sub_bytes
vcd file simulation/sub_bytes.vcd
vcd add -r /tb_sub_bytes/*
run -all
quit -f