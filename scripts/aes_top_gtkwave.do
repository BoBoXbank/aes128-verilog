transcript on
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/key_expansion.v rtl/sub_bytes.v rtl/shift_rows.v rtl/mix_columns.v rtl/add_round_key.v rtl/round_controller.v rtl/aes_top.v testbench/tb_aes_top.v
vsim -c work.tb_aes_top
vcd file simulation/aes_top.vcd
vcd add -r /tb_aes_top/*
run -all
quit -f
