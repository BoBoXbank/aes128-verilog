transcript on
# stop (instead of hanging at the VSIM prompt) if any command fails
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/sub_bytes.v testbench/tb_sub_bytes.v
vsim -c work.tb_sub_bytes
run -all
quit -f
