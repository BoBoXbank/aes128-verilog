transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/round_controller.v testbench/tb_round_controller.v
vsim -gui work.tb_round_controller +GUI
view wave
add wave -divider "Testbench"
add wave /tb_round_controller/clk
add wave /tb_round_controller/rst_n
add wave /tb_round_controller/key_valid
add wave /tb_round_controller/start
add wave /tb_round_controller/rk_done
add wave -divider "Outputs"
add wave /tb_round_controller/key_start
add wave /tb_round_controller/pt_capture
add wave /tb_round_controller/busy
add wave /tb_round_controller/state_load
add wave /tb_round_controller/round_en
add wave -radix unsigned /tb_round_controller/round_num
add wave /tb_round_controller/mc_bypass
add wave /tb_round_controller/done
add wave -divider "Internal"
add wave -radix unsigned /tb_round_controller/DUT/state
add wave /tb_round_controller/DUT/key_loaded
run -all
wave zoom full
