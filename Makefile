TARGET := iphone:clang:16.5
INSTALL_TARGET_PROCESSES = TikTok
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Sovereign

# Every hook file (.x) and everything behind them.
# SovereignMove.m first: what is linked first starts first, and it has to run before anything reads a setting.
Sovereign_FILES = src/SovereignMove.m $(filter-out src/SovereignMove.m,$(wildcard src/*.x src/*.m src/*.c src/Settings/*.m))
Sovereign_FRAMEWORKS = UIKit Foundation CoreGraphics Photos CoreServices SystemConfiguration SafariServices Security QuartzCore AVFoundation LocalAuthentication UniformTypeIdentifiers Network ImageIO
Sovereign_LIBRARIES = sqlite3
Sovereign_CFLAGS = -fobjc-arc -Wno-unused-variable -Wno-unused-value -Wno-deprecated-declarations -Wno-nullability-completeness -Wno-unused-function -Wno-incompatible-pointer-types

# make package DIAG=1: same tweak with the feed recorder switched on.
ifdef DIAG
Sovereign_CFLAGS += -DSOV_DIAG=1
endif

# The Health screen looks up every hook in the running app, from a list in the tweak.
before-all::
	@python3 -I re/hooklist.py src --write


include $(THEOS_MAKE_PATH)/tweak.mk
