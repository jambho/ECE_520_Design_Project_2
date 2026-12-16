# 
# Usage: To re-create this platform project launch xsct with below options.
# xsct C:\Users\Jamal\Classes2026\ECE520\DesignProjects\DesignProjectPart2\spi_ctrl_soc_jb_Vitis\spi_ctrl_plat\platform.tcl
# 
# OR launch xsct and run below command.
# source C:\Users\Jamal\Classes2026\ECE520\DesignProjects\DesignProjectPart2\spi_ctrl_soc_jb_Vitis\spi_ctrl_plat\platform.tcl
# 
# To create the platform in a different location, modify the -out option of "platform create" command.
# -out option specifies the output directory of the platform project.

platform create -name {spi_ctrl_plat}\
-hw {C:\Users\Jamal\Classes2026\ECE520\DesignProjects\DesignProjectPart2\spi_ctrl_soc_jb\spi_ctrl_bd_jb_wrapper.xsa}\
-proc {ps7_cortexa9_0} -os {standalone} -out {C:/Users/Jamal/Classes2026/ECE520/DesignProjects/DesignProjectPart2/spi_ctrl_soc_jb_Vitis}

platform write
platform generate -domains 
platform active {spi_ctrl_plat}
domain active {zynq_fsbl}
bsp reload
bsp setdriver -ip spi_controller_0 -driver none -ver {}
bsp write
bsp reload
catch {bsp regenerate}
domain active {standalone_domain}
bsp reload
bsp setdriver -ip spi_controller_0 -driver none -ver {}
bsp write
bsp reload
catch {bsp regenerate}
platform generate
