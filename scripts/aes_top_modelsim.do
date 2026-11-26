transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/key_expansion.v rtl/sub_bytes.v rtl/shift_rows.v rtl/mix_columns.v rtl/add_round_key.v rtl/round_controller.v rtl/aes_top.v testbench/tb_aes_top.v
vsim -gui work.tb_aes_top +GUI
view wave
add wave -divider "Top-level interface (spec section 2 order)"
add wave /tb_aes_top/clk
add wave /tb_aes_top/rst_n
add wave -radix hex /tb_aes_top/key_in
add wave /tb_aes_top/key_valid
add wave -radix hex /tb_aes_top/data_in
add wave /tb_aes_top/start
add wave /tb_aes_top/busy
add wave -radix hex /tb_aes_top/data_out
add wave /tb_aes_top/done
add wave -divider "DUT internal"
add wave -radix unsigned /tb_aes_top/DUT/u_ctrl/state
add wave -radix unsigned /tb_aes_top/DUT/round_num
add wave /tb_aes_top/DUT/mc_bypass
add wave /tb_aes_top/DUT/rk_valid
add wave -radix unsigned /tb_aes_top/DUT/rk_index
add wave /tb_aes_top/DUT/rk_done
add wave -radix hex /tb_aes_top/DUT/pt_reg
add wave -radix hex /tb_aes_top/DUT/state_reg
run -all
wave zoom full
