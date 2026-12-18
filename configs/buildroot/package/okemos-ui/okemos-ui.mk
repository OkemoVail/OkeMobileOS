# Only the exclusively copied, hash-verified snapshot; never the live checkout.
OKEMOS_UI_VERSION = snapshot-20261218
OKEMOS_UI_SITE = $(BASE_DIR)/../okemos-ui-target/source
OKEMOS_UI_SITE_METHOD = local
OKEMOS_UI_SUBDIR = ui
OKEMOS_UI_LICENSE = unknown (application), OFL-1.1 (Barlow font), custom (Satoshi font)
OKEMOS_UI_DEPENDENCIES = qt6base qt6declarative qt6svg qt6wayland host-python3
OKEMOS_UI_CONF_OPTS = -DBUILD_TESTING=OFF -DQT_HOST_PATH=$(HOST_DIR) -DPython3_EXECUTABLE=$(HOST_DIR)/bin/python3
$(eval $(cmake-package))
