transcript on
# stop (instead of hanging at the VSIM prompt) if any command fails
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/round_controller.v testbench/tb_round_controller.v
vsim -c work.tb_round_controller
run -all
quit -f
