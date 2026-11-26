transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/mix_columns.v testbench/tb_mix_columns.v
vsim -gui work.tb_mix_columns +GUI
view wave
add wave -divider "Testbench"
add wave /tb_mix_columns/bypass
add wave -radix hex /tb_mix_columns/data_in
add wave -divider "Outputs"
add wave -radix hex /tb_mix_columns/data_out
add wave -divider "Internal"
add wave -radix hex /tb_mix_columns/DUT/mixed
run -all
wave zoom full
