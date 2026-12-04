# run_tb_b.do - Questa/ModelSim: SCENARIO 1 (hang_prot_main2mcu_mon)
# usage (from sim/):  vsim -c -do run_tb_b.do
# coverage: statement/branch/condition/fsm/toggle -> cov_b.ucdb
onerror {quit -f}
quit -sim

vlib work_b
vmap work work_b

vlog -sv +define+DG_SIM +define+HW_VP -cover bsftc \
    ../rtl/hang_prot_wskid.sv \
    ../rtl/hang_prot_bdry_in.sv \
    ../rtl/hang_prot_core.sv \
    ../../common_modules/rtl/reg_wrap.sv \
    ../rtl/hang_prot_regfile.sv \
    ../rtl/hang_prot_main2mcu_top.sv \
    ../tb_hang_prot_b_wrap.sv

vsim -coverage -c work_b.tb_hang_prot_b_wrap
add wave -recursive *
run -all
coverage save cov_b.ucdb
quit -f
