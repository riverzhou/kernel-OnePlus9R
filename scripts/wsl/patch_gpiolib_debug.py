from pathlib import Path

p = Path("/home/river/op9r/linux/drivers/gpio/gpiolib.c")
s = p.read_text()


def sub(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:140])
    s = s.replace(old, new, 1)


sub("\tgc->gpiodev = gdev;\n\tgpiochip_set_data(gc, data);\n\n\tret = ida_alloc(&gpio_ida, GFP_KERNEL);\n",
    "\tgc->gpiodev = gdev;\n\tgpiochip_set_data(gc, data);\n\tpr_info(\"OP9R_GPIO_DIAG allocate gdev done\\n\");\n\n\tret = ida_alloc(&gpio_ida, GFP_KERNEL);\n")

sub("\tdevice_initialize(&gdev->dev);\n",
    "\tpr_info(\"OP9R_GPIO_DIAG setup gdev name/srcu done\\n\");\n\tdevice_initialize(&gdev->dev);\n\tpr_info(\"OP9R_GPIO_DIAG device_initialize done\\n\");\n")

sub("\tret = gpiochip_get_ngpios(gc, &gdev->dev);\n\tif (ret)\n\t\tgoto err_put_device;\n\tgdev->ngpio = gc->ngpio;\n",
    "\tret = gpiochip_get_ngpios(gc, &gdev->dev);\n\tif (ret)\n\t\tgoto err_put_device;\n\tgdev->ngpio = gc->ngpio;\n\tpr_info(\"OP9R_GPIO_DIAG ngpios=%u\\n\", gc->ngpio);\n")

sub("\tif (gc->parent && gc->parent->driver)\n\t\tgdev->owner = gc->parent->driver->owner;\n",
    "\tpr_info(\"OP9R_GPIO_DIAG desc/label allocated\\n\");\n\tif (gc->parent && gc->parent->driver)\n\t\tgdev->owner = gc->parent->driver->owner;\n")

sub("\tif (gc->names)\n\t\tgpiochip_set_desc_names(gc);\n",
    "\tpr_info(\"OP9R_GPIO_DIAG base=%d list add done\\n\", base);\n\tif (gc->names)\n\t\tgpiochip_set_desc_names(gc);\n")

sub("\tret = gpiochip_set_names(gc);\n\tif (ret)\n\t\tgoto err_remove_from_list;\n\n\tret = gpiochip_init_valid_mask(gc);\n",
    "\tret = gpiochip_set_names(gc);\n\tif (ret)\n\t\tgoto err_remove_from_list;\n\tpr_info(\"OP9R_GPIO_DIAG set_names done\\n\");\n\n\tret = gpiochip_init_valid_mask(gc);\n")

sub("\tret = gpiochip_init_valid_mask(gc);\n\tif (ret)\n\t\tgoto err_remove_from_list;\n\n\tfor (desc_index = 0; desc_index < gc->ngpio; desc_index++) {\n",
    "\tret = gpiochip_init_valid_mask(gc);\n\tif (ret)\n\t\tgoto err_remove_from_list;\n\tpr_info(\"OP9R_GPIO_DIAG init_valid_mask done\\n\");\n\n\tfor (desc_index = 0; desc_index < gc->ngpio; desc_index++) {\n")

sub("\tret = of_gpiochip_add(gc);\n\tif (ret)\n\t\tgoto err_free_valid_mask;\n\n\tret = gpiochip_add_pin_ranges(gc);\n",
    "\tpr_info(\"OP9R_GPIO_DIAG desc loop done\\n\");\n\tret = of_gpiochip_add(gc);\n\tif (ret)\n\t\tgoto err_free_valid_mask;\n\tpr_info(\"OP9R_GPIO_DIAG of_gpiochip_add done\\n\");\n\n\tret = gpiochip_add_pin_ranges(gc);\n")

sub("\tret = gpiochip_add_pin_ranges(gc);\n\tif (ret)\n\t\tgoto err_remove_of_chip;\n\n\tacpi_gpiochip_add(gc);\n",
    "\tret = gpiochip_add_pin_ranges(gc);\n\tif (ret)\n\t\tgoto err_remove_of_chip;\n\tpr_info(\"OP9R_GPIO_DIAG pin_ranges done\\n\");\n\n\tacpi_gpiochip_add(gc);\n\tpr_info(\"OP9R_GPIO_DIAG acpi add done\\n\");\n")

sub("\tret = gpiochip_hog_lines(gc);\n\tif (ret)\n\t\tgoto err_free_hogs;\n\n\tret = gpiochip_irqchip_init_valid_mask(gc);\n",
    "\tret = gpiochip_hog_lines(gc);\n\tif (ret)\n\t\tgoto err_free_hogs;\n\tpr_info(\"OP9R_GPIO_DIAG hog_lines done\\n\");\n\n\tret = gpiochip_irqchip_init_valid_mask(gc);\n")

sub("\tret = gpiochip_irqchip_init_hw(gc);\n\tif (ret)\n\t\tgoto err_remove_irqchip_mask;\n\n\tret = gpiochip_add_irqchip(gc, lock_key, request_key);\n",
    "\tret = gpiochip_irqchip_init_hw(gc);\n\tif (ret)\n\t\tgoto err_remove_irqchip_mask;\n\tpr_info(\"OP9R_GPIO_DIAG irqchip_init_hw done\\n\");\n\n\tret = gpiochip_add_irqchip(gc, lock_key, request_key);\n")

sub("\tret = gpiochip_add_irqchip(gc, lock_key, request_key);\n\tif (ret)\n\t\tgoto err_remove_irqchip_mask;\n\n\tret = gpiochip_setup_shared(gc);\n",
    "\tret = gpiochip_add_irqchip(gc, lock_key, request_key);\n\tif (ret)\n\t\tgoto err_remove_irqchip_mask;\n\tpr_info(\"OP9R_GPIO_DIAG add_irqchip done\\n\");\n\n\tret = gpiochip_setup_shared(gc);\n")

sub("\tif (gpiolib_initialized) {\n\t\tret = gpiochip_setup_dev(gc);\n\t\tif (ret)\n\t\t\tgoto err_teardown_shared;\n\t}\n\n\treturn 0;\n",
    "\tpr_info(\"OP9R_GPIO_DIAG setup_shared done\\n\");\n\tif (gpiolib_initialized) {\n\t\tpr_info(\"OP9R_GPIO_DIAG setup_dev begin\\n\");\n\t\tret = gpiochip_setup_dev(gc);\n\t\tif (ret)\n\t\t\tgoto err_teardown_shared;\n\t\tpr_info(\"OP9R_GPIO_DIAG setup_dev done\\n\");\n\t}\n\n\tpr_info(\"OP9R_GPIO_DIAG gpiochip_add_data return 0\\n\");\n\treturn 0;\n")

p.write_text(s)
print("patched gpiolib.c diagnostic markers")
