# Tier 0 runs anywhere (no Xcode): graph check + contract check + node tests + deno edge tests.
# Tier 1 (verify-ios) needs a Mac; it only echoes the commands.
# On Windows use scripts/verify.ps1, or `make verify PYTHON=python`.
PYTHON ?= python3

.PHONY: graph graph-check verify verify-ios

graph:
	$(PYTHON) tools/verify_graph.py

graph-check:
	$(PYTHON) tools/verify_graph.py --check

verify:
	$(PYTHON) tools/verify_graph.py --check
	$(PYTHON) tools/check_contracts.py
	npm test
	@if command -v deno >/dev/null 2>&1; then \
		echo "==> deno edge tests"; \
		deno test --allow-env supabase/functions/; \
	else \
		echo "==> deno not found; skipping edge tests"; \
	fi

# Stub: echo only, run nothing. Mirrors the packages job in
# .github/workflows/ci.yml: scheme <Pkg> (use <Pkg>-Package when
# `xcodebuild -list` shows it), action test when the package has a
# Tests/ directory else build, one job per package in parallel.
verify-ios:
	@echo "verify-ios stub: run these on a Mac with Xcode 26 (see .github/workflows/ci.yml)."
	@echo "cd Packages/DesignKit && xcodebuild test -scheme DesignKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/AccountKit && xcodebuild test -scheme AccountKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/DataKit && xcodebuild test -scheme DataKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/BillingKit && xcodebuild test -scheme BillingKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/TelemetryKit && xcodebuild test -scheme TelemetryKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/NotifyKit && xcodebuild test -scheme NotifyKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/UXKit && xcodebuild test -scheme UXKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/SharedStore && xcodebuild test -scheme SharedStore -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/AppConfigKit && xcodebuild test -scheme AppConfigKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/ShellKit && xcodebuild test -scheme ShellKit -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "cd Packages/WidgetCore && xcodebuild test -scheme WidgetCore -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData -skipPackagePluginValidation -skipMacroValidation"
	@echo "xcodegen && xcodebuild build-for-testing -project Sill.xcodeproj -scheme App -destination 'generic/platform=iOS Simulator' -destination-timeout 120 -derivedDataPath .derivedData CODE_SIGNING_ALLOWED=NO -skipPackagePluginValidation -skipMacroValidation"
	@echo "xcodebuild test-without-building -project Sill.xcodeproj -scheme App -destination 'platform=iOS Simulator,name=<Device>' -destination-timeout 120 -derivedDataPath .derivedData CODE_SIGNING_ALLOWED=NO -skipPackagePluginValidation -skipMacroValidation"
