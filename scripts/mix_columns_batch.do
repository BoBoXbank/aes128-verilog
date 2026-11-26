transcript on
# stop (instead of hanging at the VSIM prompt) if any command fails
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/mix_columns.v testbench/tb_mix_columns.v
vsim -c work.tb_mix_columns
run -all
quit -f
