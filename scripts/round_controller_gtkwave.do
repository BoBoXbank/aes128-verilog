transcript on
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/round_controller.v testbench/tb_round_controller.v
vsim -c work.tb_round_controller
vcd file simulation/round_controller.vcd
vcd add -r /tb_round_controller/*
run -all
quit -f
