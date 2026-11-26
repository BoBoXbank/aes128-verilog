transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/add_round_key.v testbench/tb_add_round_key.v
vsim -gui work.tb_add_round_key +GUI
view wave
add wave -divider "Testbench"
add wave -radix hex /tb_add_round_key/data_in
add wave -radix hex /tb_add_round_key/round_key
add wave -divider "Outputs"
add wave -radix hex /tb_add_round_key/data_out
run -all
wave zoom full
