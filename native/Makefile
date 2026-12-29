mode ?= release
dir := build/native/$(mode)
webp := native/vendor/libwebp-1.6.0
sources := $(wildcard native/*.m $(webp)/sharpyuv/*.c $(webp)/src/*/*.c) native/process.c
objects := $(addprefix $(dir)/,$(addsuffix .o,$(sources)))
frameworks := AppKit AudioToolbox Foundation ScreenCaptureKit AVFoundation CoreAudio CoreMedia CoreVideo CoreImage CoreGraphics CoreText ImageIO UniformTypeIdentifiers Vision Carbon Security QuartzCore VideoToolbox Accelerate ApplicationServices SystemConfiguration
flags := -mmacosx-version-min=15.0
opt.release := -O3
strip.release := -Wl,-x
opt.dev := -O0
opt.probe := -O1
opt.asan := -O1 -fsanitize=address -fno-omit-frame-pointer -g
flags += $(opt.$(mode))
icons := build/native/icons
link := -lz -Wl,-sectcreate,__TEXT,__icons,$(icons) $(addprefix -framework ,$(frameworks))

.PHONY: $(dir)/ShatterNative.dylib
$(dir)/ShatterNative.dylib: $(objects) build/Shatter $(icons)
	uuid=$$(xcrun dwarfdump --uuid build/Shatter | awk 'NR == 1 {print $$2}'); test -n "$$uuid" && \
	clang $(flags) -dynamiclib $(strip.$(mode)) -Wl,-install_name,@executable_path/../Frameworks/ShatterNative.dylib,-dead_strip \
	  -Wl,-alias,_ShatterNative_v1,_ShatterNative_v1_$$uuid,-exported_symbol,_ShatterNative_v1_$$uuid -o $@ $(objects) $(link)

$(icons): $(wildcard app/icons/color/*.svg app/icons/solid/*.svg)
	@mkdir -p $(@D)
	awk 'FNR == 1 {printf "\f%s\n", FILENAME} 1' $^ > $@

$(dir)/probe: $(dir)/native/probe.c.o $(objects) | $(icons)
	clang $(flags) -o $@ $^ $(link)

$(dir)/%.o: % native/Makefile
	@mkdir -p $(@D)
	clang $(flags) -fobjc-arc -Wall -Werror -Wblock-capture-autoreleasing -Warc-unsafe-retained-assign -I$(webp) -MMD -MP -c $< -o $@

-include $(objects:.o=.d)
