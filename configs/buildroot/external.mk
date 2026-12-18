include $(sort $(wildcard $(BR2_EXTERNAL_OKEMOS_PATH)/package/*/*.mk))

# wlroots 0.20 builds Pixman unconditionally; select it at guest runtime.
