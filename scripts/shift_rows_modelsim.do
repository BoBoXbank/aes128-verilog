transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/shift_rows.v testbench/tb_shift_rows.v
vsim -gui work.tb_shift_rows +GUI
view wave
add wave -divider "Testbench"
add wave -radix hex /tb_shift_rows/data_in
add wave -divider "Outputs"
add wave -radix hex /tb_shift_rows/data_out
run -all
wave zoom full
