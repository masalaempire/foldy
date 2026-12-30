STAGE := .build/bundle/Foldy.app
APP := $(STAGE)/Contents

.PHONY: app test
app:
	swift build -c release
	mkdir -p $(APP)/MacOS $(APP)/Resources dist
	cp .build/release/Foldy $(APP)/MacOS/
	cp Info.plist $(APP)/
	swift Tools/Icon.swift .build/Foldy.iconset
	iconutil -c icns .build/Foldy.iconset -o $(APP)/Resources/Foldy.icns
	codesign --force --sign - $(STAGE)
	codesign --verify --strict $(STAGE)
	swift Tools/PublishLocal.swift $(STAGE) dist/Foldy.app
	codesign --verify --strict dist/Foldy.app

test:
	swift test
