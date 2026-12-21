APP := Vermiculate.app
INSTALL_DIR ?= /Applications

VERSION := $(shell sed -n 's/.*MARKETING_VERSION: "\(.*\)"/\1/p' mac/project.yml)
DMG := mac/Vermiculate-$(VERSION).dmg

# Distribution (make release). À fournir en ligne de commande ou en variables d’environnement :
#   DEVELOPER_ID   = "Developer ID Application: Prénom Nom (TEAMID)"
#   TEAM_ID        = TEAMID
#   NOTARY_PROFILE = nom du profil créé avec `xcrun notarytool store-credentials`
NOTARY_PROFILE ?= vermiculate-notary

XCODEBUILD := xcodebuild -project mac/Vermiculate.xcodeproj -scheme Vermiculate -configuration Release -derivedDataPath mac/.build -quiet

.PHONY: build run install icon clean dmg release check-release

build:
	cd mac && xcodegen generate --quiet
	$(XCODEBUILD) build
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

# Image disque avec l’app et un raccourci vers Applications.
# Signature locale (ad hoc) : Gatekeeper demandera « Ouvrir quand même » au premier lancement.
dmg: build
	rm -rf mac/.dmg-staging $(DMG)
	mkdir -p mac/.dmg-staging
	cp -R mac/$(APP) mac/.dmg-staging/
	ln -s /Applications mac/.dmg-staging/Applications
	hdiutil create -volname "Vermiculate" -srcfolder mac/.dmg-staging -ov -format UDZO $(DMG)
	rm -rf mac/.dmg-staging
	@echo "→ $(DMG)"

check-release:
	@test -n "$(DEVELOPER_ID)" || (echo "DEVELOPER_ID manquant (ex. \"Developer ID Application: Prénom Nom (TEAMID)\")"; exit 1)
	@test -n "$(TEAM_ID)" || (echo "TEAM_ID manquant"; exit 1)
	@xcrun notarytool history --keychain-profile "$(NOTARY_PROFILE)" >/dev/null 2>&1 || \
		(echo "Profil notarytool \"$(NOTARY_PROFILE)\" introuvable : xcrun notarytool store-credentials \"$(NOTARY_PROFILE)\""; exit 1)

# Build signé Developer ID, .dmg, notarisation et agrafage.
release: check-release
	cd mac && xcodegen generate --quiet
	$(XCODEBUILD) clean build \
		CODE_SIGN_STYLE=Manual \
		CODE_SIGN_IDENTITY="$(DEVELOPER_ID)" \
		DEVELOPMENT_TEAM="$(TEAM_ID)" \
		OTHER_CODE_SIGN_FLAGS="--timestamp" \
		ENABLE_HARDENED_RUNTIME=YES \
		CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
	rm -rf mac/$(APP)
	cp -R mac/.build/Build/Products/Release/$(APP) mac/
	codesign --verify --deep --strict --verbose=2 mac/$(APP)
	rm -rf mac/.dmg-staging $(DMG)
	mkdir -p mac/.dmg-staging
	cp -R mac/$(APP) mac/.dmg-staging/
	ln -s /Applications mac/.dmg-staging/Applications
	hdiutil create -volname "Vermiculate" -srcfolder mac/.dmg-staging -ov -format UDZO $(DMG)
	rm -rf mac/.dmg-staging
	codesign --sign "$(DEVELOPER_ID)" --timestamp $(DMG)
	xcrun notarytool submit $(DMG) --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple $(DMG)
	spctl --assess --type open --context context:primary-signature --verbose $(DMG)
	@echo "→ $(DMG) prêt à distribuer"

clean:
	rm -rf mac/.build mac/$(APP) mac/Vermiculate.xcodeproj mac/.dmg-staging mac/*.dmg core/.build core/out
