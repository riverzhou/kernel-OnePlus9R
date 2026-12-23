from pathlib import Path

p = Path("/home/river/op9r/linux/drivers/base/dd.c")
s = p.read_text()
old = """\tpm_runtime_get_suppliers(dev);
\tif (dev->parent)
\t\tpm_runtime_get_sync(dev->parent);

\tpm_runtime_barrier(dev);
\tif (initcall_debug)
\t\tret = really_probe_debug(dev, drv);
"""
new = """\tif (driver_deferred_probe_enable)
\t\tprintk(KERN_DEBUG "op9r-diag: pre-probe A %s\\n", dev_name(dev));
\tpm_runtime_get_suppliers(dev);
\tif (driver_deferred_probe_enable)
\t\tprintk(KERN_DEBUG "op9r-diag: pre-probe B %s\\n", dev_name(dev));
\tif (dev->parent)
\t\tpm_runtime_get_sync(dev->parent);
\tif (driver_deferred_probe_enable)
\t\tprintk(KERN_DEBUG "op9r-diag: pre-probe C %s\\n", dev_name(dev));

\tpm_runtime_barrier(dev);
\tif (driver_deferred_probe_enable)
\t\tprintk(KERN_DEBUG "op9r-diag: pre-probe D %s\\n", dev_name(dev));
\tif (initcall_debug)
\t\tret = really_probe_debug(dev, drv);
"""
if old not in s:
    raise SystemExit("pre-probe PM block not found")
s = s.replace(old, new, 1)
p.write_text(s)
print("patched pre-probe PM diagnostic points")
