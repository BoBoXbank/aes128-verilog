transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/key_expansion.v testbench/tb_key_expansion.v
vsim -gui work.tb_key_expansion +GUI
view wave
add wave -divider "Testbench"
add wave /tb_key_expansion/clk
add wave /tb_key_expansion/rst_n
add wave /tb_key_expansion/key_valid
add wave -radix hex /tb_key_expansion/key_in
add wave -divider "Outputs"
add wave /tb_key_expansion/rk_valid
add wave -radix unsigned /tb_key_expansion/rk_index
add wave -radix hex /tb_key_expansion/rk_data
add wave /tb_key_expansion/rk_done
add wave -divider "Internal"
add wave /tb_key_expansion/DUT/expansion_active
add wave -radix unsigned /tb_key_expansion/DUT/round_counter
add wave -radix hex /tb_key_expansion/DUT/round_key_reg
add wave -radix hex /tb_key_expansion/DUT/rotated_word
add wave -radix hex /tb_key_expansion/DUT/round_constant
run -all
wave zoom full