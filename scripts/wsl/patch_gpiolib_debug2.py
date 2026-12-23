from pathlib import Path

p = Path("/home/river/op9r/linux/drivers/gpio/gpiolib.c")
s = p.read_text()


def sub(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:160])
    s = s.replace(old, new, 1)


sub('\tpr_info("OP9R_GPIO_DIAG base=%d list add done\\n", base);\n\tif (gc->names)\n\t\tgpiochip_set_desc_names(gc);\n\n\tret = gpiochip_set_names(gc);\n\tif (ret)\n\t\tgoto err_remove_from_list;\n\tpr_info("OP9R_GPIO_DIAG set_names done\\n");\n',
    '\tpr_info("OP9R_GPIO_DIAG base=%d list add done names=%px\\n", base, gc->names);\n\tif (gc->names) {\n\t\tpr_info("OP9R_GPIO_DIAG set_desc_names begin\\n");\n\t\tgpiochip_set_desc_names(gc);\n\t\tpr_info("OP9R_GPIO_DIAG set_desc_names done\\n");\n\t}\n\n\tpr_info("OP9R_GPIO_DIAG set_names begin\\n");\n\tret = gpiochip_set_names(gc);\n\tpr_info("OP9R_GPIO_DIAG set_names ret=%d\\n", ret);\n\tif (ret)\n\t\tgoto err_remove_from_list;\n\tpr_info("OP9R_GPIO_DIAG set_names done\\n");\n')

sub('\tcount = device_property_string_array_count(dev, "gpio-line-names");\n\tif (count < 0)\n\t\treturn 0;\n',
    '\tpr_info("OP9R_GPIO_DIAG set_names enter dev=%s\\n", dev_name(dev));\n\tcount = device_property_string_array_count(dev, "gpio-line-names");\n\tpr_info("OP9R_GPIO_DIAG gpio-line-names count=%d\\n", count);\n\tif (count < 0)\n\t\treturn 0;\n')

p.write_text(s)
print("patched gpiolib.c second-stage diagnostic markers")
