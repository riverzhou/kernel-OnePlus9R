from pathlib import Path

p = Path("/home/river/op9r/linux/drivers/base/dd.c")
s = p.read_text()

# Mark each deferred retry before bus_probe_device_deferred() so a device that
# blocks before really_probe()/initcall_debug is still visible by name.
old = "\t\tdev_dbg(dev, \"Retrying from deferred list\\n\");\n\t\tbus_probe_device_deferred(dev);\n"
new = ("\t\tdev_dbg(dev, \"Retrying from deferred list\\n\");\n"
       "\t\tprintk(KERN_DEBUG \"op9r-diag: deferred retry begin %s\\n\", dev_name(dev));\n"
       "\t\tbus_probe_device_deferred(dev);\n"
       "\t\tprintk(KERN_DEBUG \"op9r-diag: deferred retry end %s\\n\", dev_name(dev));\n")
if old not in s:
    raise SystemExit("deferred retry block not found")
s = s.replace(old, new, 1)

old = "\tdriver_deferred_probe_trigger();\n\t/* Sort as many dependencies as possible before exiting initcalls */\n\tflush_work(&deferred_probe_work);\n\tinitcalls_done = true;\n"
new = ("\tprintk(KERN_DEBUG \"op9r-diag: deferred initcall first trigger\\n\");\n"
       "\tdriver_deferred_probe_trigger();\n"
       "\t/* Sort as many dependencies as possible before exiting initcalls */\n"
       "\tprintk(KERN_DEBUG \"op9r-diag: deferred initcall first flush begin\\n\");\n"
       "\tflush_work(&deferred_probe_work);\n"
       "\tprintk(KERN_DEBUG \"op9r-diag: deferred initcall first flush end\\n\");\n"
       "\tinitcalls_done = true;\n")
if old not in s:
    raise SystemExit("first flush block not found")
s = s.replace(old, new, 1)

old = "\tdriver_deferred_probe_trigger();\n\tflush_work(&deferred_probe_work);\n\n\tif (driver_deferred_probe_timeout > 0) {"
new = ("\tprintk(KERN_DEBUG \"op9r-diag: deferred initcall second trigger\\n\");\n"
       "\tdriver_deferred_probe_trigger();\n"
       "\tprintk(KERN_DEBUG \"op9r-diag: deferred initcall second flush begin\\n\");\n"
       "\tflush_work(&deferred_probe_work);\n"
       "\tprintk(KERN_DEBUG \"op9r-diag: deferred initcall second flush end\\n\");\n\n"
       "\tif (driver_deferred_probe_timeout > 0) {")
if old not in s:
    raise SystemExit("second flush block not found")
s = s.replace(old, new, 1)

old = "\tif (!IS_ENABLED(CONFIG_MODULES))\n\t\tfw_devlink_probing_done();\n\n\treturn 0;\n}\nlate_initcall(deferred_probe_initcall);"
new = ("\tif (!IS_ENABLED(CONFIG_MODULES))\n\t\tfw_devlink_probing_done();\n\n"
       "\tprintk(KERN_DEBUG \"op9r-diag: deferred initcall return 0\\n\");\n"
       "\treturn 0;\n}\nlate_initcall(deferred_probe_initcall);")
if old not in s:
    raise SystemExit("deferred initcall end block not found")
s = s.replace(old, new, 1)

old = "static void deferred_probe_timeout_work_func(struct work_struct *work)\n{\n\tstruct device_private *p;\n\n\tfw_devlink_drivers_done();\n"
new = ("static void deferred_probe_timeout_work_func(struct work_struct *work)\n{\n\tstruct device_private *p;\n\n"
       "\tprintk(KERN_DEBUG \"op9r-diag: deferred timeout work start\\n\");\n"
       "\tfw_devlink_drivers_done();\n")
if old not in s:
    raise SystemExit("timeout work start not found")
s = s.replace(old, new, 1)

old = "\tdriver_deferred_probe_trigger();\n\tflush_work(&deferred_probe_work);\n\n\tmutex_lock(&deferred_probe_mutex);\n\tlist_for_each_entry(p, &deferred_probe_pending_list, deferred_probe)"
new = ("\tprintk(KERN_DEBUG \"op9r-diag: deferred timeout trigger\\n\");\n"
       "\tdriver_deferred_probe_trigger();\n"
       "\tprintk(KERN_DEBUG \"op9r-diag: deferred timeout flush begin\\n\");\n"
       "\tflush_work(&deferred_probe_work);\n"
       "\tprintk(KERN_DEBUG \"op9r-diag: deferred timeout flush end\\n\");\n\n"
       "\tmutex_lock(&deferred_probe_mutex);\n"
       "\tlist_for_each_entry(p, &deferred_probe_pending_list, deferred_probe)")
if old not in s:
    raise SystemExit("timeout work flush block not found")
s = s.replace(old, new, 1)

p.write_text(s)
print("patched deferred-probe diagnostic points")
