transcript on
# stop (instead of hanging at the VSIM prompt) if any command fails
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/key_expansion.v rtl/sub_bytes.v rtl/shift_rows.v rtl/mix_columns.v rtl/add_round_key.v rtl/round_controller.v rtl/aes_top.v testbench/tb_aes_top.v
vsim -c work.tb_aes_top
run -all
quit -f
