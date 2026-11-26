transcript on
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/sub_bytes.v testbench/tb_sub_bytes.v
vsim -gui work.tb_sub_bytes +GUI
view wave
add wave -divider "Testbench"
add wave -radix hex /tb_sub_bytes/data_in
add wave -divider "Outputs"
add wave -radix hex /tb_sub_bytes/data_out
run -all
wave zoom full