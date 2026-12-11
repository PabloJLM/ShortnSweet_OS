include $(sort $(wildcard $(BR2_EXTERNAL_SHORTNSWEET_PATH)/package/*/*.mk))

SHORTNSWEET_LOGO ?= sabrina1

define SHORTNSWEET_LINUX_LOGO
	cp $(BR2_EXTERNAL_SHORTNSWEET_PATH)/board/common/logo/$(SHORTNSWEET_LOGO).ppm $(@D)/drivers/video/logo/logo_linux_clut224.ppm
endef
LINUX_PRE_BUILD_HOOKS += SHORTNSWEET_LINUX_LOGO
