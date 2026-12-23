from pathlib import Path

p = Path("/home/river/op9r/linux/drivers/pinctrl/qcom/pinctrl-msm.c")
s = p.read_text()

def sub(old, new):
    global s
    assert s.count(old) == 1, (s.count(old), old[:120])
    s = s.replace(old, new, 1)

sub("\tint ret;\n\tint i;\n\n\tpctrl = devm_kzalloc(&pdev->dev, sizeof(*pctrl), GFP_KERNEL);\n",
    "\tint ret;\n\tint i;\n\n\tpr_info(\"OP9R_PINCTRL_DIAG probe enter %s\\n\", dev_name(&pdev->dev));\n\tpctrl = devm_kzalloc(&pdev->dev, sizeof(*pctrl), GFP_KERNEL);\n")

sub("\tmsm_pinctrl_setup_pm_reset(pctrl);\n\n\tpctrl->irq = platform_get_irq(pdev, 0);\n\tif (pctrl->irq < 0)\n\t\treturn pctrl->irq;\n",
    "\tpr_info(\"OP9R_PINCTRL_DIAG ioremap done\\n\");\n\tmsm_pinctrl_setup_pm_reset(pctrl);\n\tpr_info(\"OP9R_PINCTRL_DIAG pm reset setup done\\n\");\n\n\tpctrl->irq = platform_get_irq(pdev, 0);\n\tif (pctrl->irq < 0)\n\t\treturn pctrl->irq;\n\tpr_info(\"OP9R_PINCTRL_DIAG irq=%d\\n\", pctrl->irq);\n")

sub("\tret = devm_pinctrl_register_and_init(&pdev->dev, &pctrl->desc,\n\t\t\t\t\t     pctrl, &pctrl->pctrl);\n\tif (ret)\n\t\treturn dev_err_probe(&pdev->dev, ret,\n\t\t\t\t     \"Couldn't register pinctrl driver\\n\");\n",
    "\tret = devm_pinctrl_register_and_init(&pdev->dev, &pctrl->desc,\n\t\t\t\t\t     pctrl, &pctrl->pctrl);\n\tif (ret)\n\t\treturn dev_err_probe(&pdev->dev, ret,\n\t\t\t\t     \"Couldn't register pinctrl driver\\n\");\n\tpr_info(\"OP9R_PINCTRL_DIAG register_and_init done\\n\");\n")

sub("\t\tif (ret < 0)\n\t\t\treturn ret;\n\t}\n\n\tret = pinctrl_enable(pctrl->pctrl);\n\tif (ret)\n\t\treturn dev_err_probe(&pdev->dev, ret,\n\t\t\t\t     \"Couldn't enable pinctrl driver\\n\");\n\n\tret = msm_gpio_init(pctrl);\n\tif (ret)\n\t\treturn ret;\n",
    "\t\tif (ret < 0)\n\t\t\treturn ret;\n\t}\n\tpr_info(\"OP9R_PINCTRL_DIAG pinfunctions added\\n\");\n\n\tpr_info(\"OP9R_PINCTRL_DIAG pinctrl_enable begin\\n\");\n\tret = pinctrl_enable(pctrl->pctrl);\n\tif (ret)\n\t\treturn dev_err_probe(&pdev->dev, ret,\n\t\t\t\t     \"Couldn't enable pinctrl driver\\n\");\n\tpr_info(\"OP9R_PINCTRL_DIAG pinctrl_enable done\\n\");\n\n\tpr_info(\"OP9R_PINCTRL_DIAG msm_gpio_init begin\\n\");\n\tret = msm_gpio_init(pctrl);\n\tif (ret)\n\t\treturn ret;\n\tpr_info(\"OP9R_PINCTRL_DIAG msm_gpio_init done\\n\");\n")

sub("static int msm_gpio_init(struct msm_pinctrl *pctrl)\n{\n",
    "static int msm_gpio_init(struct msm_pinctrl *pctrl)\n{\n\tpr_info(\"OP9R_PINCTRL_DIAG msm_gpio_init enter\\n\");\n")

sub("\tret = devm_gpiochip_add_data(pctrl->dev, &pctrl->chip, pctrl);\n\tif (ret) {\n\t\tdev_err(pctrl->dev, \"Failed register gpiochip\\n\");\n\t\treturn ret;\n\t}\n",
    "\tpr_info(\"OP9R_PINCTRL_DIAG gpiochip_add_data begin\\n\");\n\tret = devm_gpiochip_add_data(pctrl->dev, &pctrl->chip, pctrl);\n\tif (ret) {\n\t\tdev_err(pctrl->dev, \"Failed register gpiochip\\n\");\n\t\treturn ret;\n\t}\n\tpr_info(\"OP9R_PINCTRL_DIAG gpiochip_add_data done\\n\");\n")

p.write_text(s)
print("patched pinctrl-msm.c diagnostic markers")
