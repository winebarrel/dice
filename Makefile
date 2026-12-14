SWIFT_BUILD       := swift build -c release --arch arm64 --arch x86_64
BIN_DIR            = $(shell $(SWIFT_BUILD) --show-bin-path)
BIN                = $(BIN_DIR)/dice
DIST_DIR          := dist
STAGE_DIR         := $(DIST_DIR)/stage
DIST              := $(DIST_DIR)/dice.zip
CHECKSUM          := $(DIST_DIR)/checksum.txt
SUBMISSION        := $(DIST_DIR)/submission.zip

# codesign resolves this by prefix, so the certificate owner stays out of the repo.
CODESIGN_IDENTITY ?= Developer ID Application
# Create with: xcrun notarytool store-credentials <profile>
NOTARY_PROFILE    ?= dice

.DEFAULT_GOAL := build

.PHONY: build
build:
	swift build

.PHONY: lint
lint:
	swiftlint --strict

# Universal binary for Apple Silicon and Intel.
.PHONY: release-build
release-build:
	$(SWIFT_BUILD)

# Signs with Developer ID and the hardened runtime, notarizes, and zips the
# result. A bare executable cannot be stapled, so Gatekeeper checks the
# notarization online the first time it runs.
.PHONY: dist
dist: release-build
	rm -rf $(STAGE_DIR) $(DIST) $(CHECKSUM) $(SUBMISSION)
	mkdir -p $(STAGE_DIR)
	cp $(BIN) $(STAGE_DIR)/dice
	codesign --force --options runtime --timestamp --sign "$(CODESIGN_IDENTITY)" $(STAGE_DIR)/dice
	codesign --verify --strict --verbose=2 $(STAGE_DIR)/dice
	zip -j $(SUBMISSION) $(STAGE_DIR)/dice
	xcrun notarytool submit $(SUBMISSION) --keychain-profile "$(NOTARY_PROFILE)" --wait
	zip -j $(DIST) $(STAGE_DIR)/dice
	rm -f $(SUBMISSION)
	cd $(DIST_DIR) && shasum -a 256 $(notdir $(DIST)) > $(notdir $(CHECKSUM))
	@echo
	@echo "Ready to distribute:"
	@cat $(CHECKSUM)

.PHONY: clean
clean:
	rm -rf .build $(DIST_DIR)
