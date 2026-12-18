OKEMOS_SWAYLOCK_VERSION = 1.8.6
OKEMOS_SWAYLOCK_SOURCE = swaylock-$(OKEMOS_SWAYLOCK_VERSION).tar.gz
OKEMOS_SWAYLOCK_SITE = https://github.com/swaywm/swaylock/releases/download/v$(OKEMOS_SWAYLOCK_VERSION)
OKEMOS_SWAYLOCK_LICENSE = MIT
OKEMOS_SWAYLOCK_LICENSE_FILES = LICENSE
OKEMOS_SWAYLOCK_DEPENDENCIES = host-pkgconf host-wayland wayland wayland-protocols libxkbcommon cairo linux-pam
OKEMOS_SWAYLOCK_CONF_OPTS = -Dpam=enabled -Dgdk-pixbuf=disabled -Dman-pages=disabled
$(eval $(meson-package))
