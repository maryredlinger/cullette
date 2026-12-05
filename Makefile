PROJECT = Cull.xcodeproj
SCHEME = Cull
DERIVED_DATA = build
APP_PATH = $(DERIVED_DATA)/Build/Products/Debug-iphonesimulator/Cull.app

.PHONY: run clean

run:
	@DEVICE_ID=$$(xcrun simctl list devices booted | sed -nE 's/.*\(([0-9A-F-]{36})\) \(Booted\).*/\1/p' | head -n1); \
	if [ -z "$$DEVICE_ID" ]; then \
		echo "No booted simulator found. Open Simulator and boot an iPhone first."; \
		exit 1; \
	fi; \
	echo "Building Cull..."; \
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Debug -destination "platform=iOS Simulator,id=$$DEVICE_ID" -derivedDataPath $(DERIVED_DATA) build && \
	echo "Installing Cull..."; \
	xcrun simctl install "$$DEVICE_ID" $(APP_PATH) && \
	APP_ID=$$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" $(APP_PATH)/Info.plist) && \
	echo "Launching Cull..." && \
	xcrun simctl launch "$$DEVICE_ID" "$$APP_ID"

clean:
	rm -rf $(DERIVED_DATA)
