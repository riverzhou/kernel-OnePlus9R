from pathlib import Path

p = Path("/home/river/op9r/linux/drivers/base/dd.c")
s = p.read_text()
bad = 'printk(KERN_DEBUG "op9r-diag: probe start of %s with driver %s\n",\n\t\t       dev_name(dev), drv->name);'
good = r'''printk(KERN_DEBUG "op9r-diag: probe start of %s with driver %s\n",
		       dev_name(dev), drv->name);'''
if bad not in s:
    raise SystemExit("expected broken diagnostic printk not found")
p.write_text(s.replace(bad, good))
print("fixed diagnostic printk")
