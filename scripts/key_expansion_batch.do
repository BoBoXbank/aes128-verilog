transcript on
# stop (instead of hanging at the VSIM prompt) if any command fails
onerror {quit -f}
if {[file exists work]} { vdel -all }
vlib work
vlog rtl/key_expansion.v testbench/tb_key_expansion.v
vsim -c work.tb_key_expansion
run -all
quit -f
