transcript on
# stop (instead of hanging at the VSIM prompt) if any command fails
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/add_round_key.v testbench/tb_add_round_key.v
vsim -c work.tb_add_round_key
run -all
quit -f
