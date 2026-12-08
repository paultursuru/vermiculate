APP := Vermiculate.app
INSTALL_DIR ?= /Applications

.PHONY: build run install icon clean

build:
	cd mac && xcodegen generate --quiet
	cd mac && xcodebuild -project Vermiculate.xcodeproj -scheme Vermiculate -configuration Release -derivedDataPath .build -quiet build
	rm -rf mac/$(APP)
	cp -R mac/.build/Build/Products/Release/$(APP) mac/

run: build
	open mac/$(APP)

install: build
	mkdir -p "$(INSTALL_DIR)"
	rm -rf "$(INSTALL_DIR)/$(APP)"
	cp -R mac/$(APP) "$(INSTALL_DIR)/"

# Refait l’icône depuis mac/logo.png (ImageMagick).
icon:
	mac/make-icon.sh

clean:
	rm -rf mac/.build mac/$(APP) mac/Vermiculate.xcodeproj core/.build core/out
