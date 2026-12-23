from pathlib import Path

p = Path("/home/river/op9r/linux/drivers/gpio/gpiolib.c")
s = p.read_text()
old = '\tfor (desc_index = 0; desc_index < gc->ngpio; desc_index++) {\n\t\tstruct gpio_desc *desc = &gdev->descs[desc_index];\n\n\t\tdesc->gdev = gdev;\n'
new = '\tfor (desc_index = 0; desc_index < gc->ngpio; desc_index++) {\n\t\tstruct gpio_desc *desc = &gdev->descs[desc_index];\n\n\t\tif (gc->get_direction && gpiochip_line_is_valid(gc, desc_index))\n\t\t\tpr_info("OP9R_GPIO_DIAG desc %u call get_direction\\n", desc_index);\n\t\tdesc->gdev = gdev;\n'
assert s.count(old) == 1, s.count(old)
p.write_text(s.replace(old, new, 1))
print("patched gpiolib desc-loop per-index marker")
