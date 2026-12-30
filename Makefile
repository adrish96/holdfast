PROGRAMS = holdfastd holdfast holdfast-bridge
SWIFT_VERSION := $(shell cat .swift-version)
SHELL = /bin/bash -o pipefail
# Without this path, clean test builds sometimes cannot find the testing macros.
TESTING = -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
# The two builds use separate folders, so they can run at the same time.
RELEASE = swift build -c release --scratch-path .build/for-release
DEBUG = swift build --build-tests $(TESTING)
# Hides a harmless linker note about folders that exist only with Xcode.
QUIET = 2>&1 | grep -vE "ld: warning: search path|^\[|^Building|^$$" || [ $${PIPESTATUS[0]} -eq 0 ]

.PHONY: build debug toolchain test count stage install verify-privacy test-swift test-brave
build: toolchain
	@$(RELEASE) $(QUIET)
	@scripts/sign.sh "$$($(RELEASE) --show-bin-path)" .build/signed/release $(PROGRAMS)
	@scripts/bundle.sh "$$($(RELEASE) --show-bin-path)/HoldfastApp" .build/signed/release/Holdfast.app

debug: toolchain
	@$(DEBUG) $(QUIET)
	@scripts/sign.sh "$$($(DEBUG) --show-bin-path)" .build/signed/debug $(PROGRAMS) Caller
	@scripts/bundle.sh "$$($(DEBUG) --show-bin-path)/HoldfastApp" .build/signed/debug/Holdfast.app

toolchain:
	@swift --version 2>&1 | grep -q "Swift version $(SWIFT_VERSION) " || { echo "Holdfast is built with Swift $(SWIFT_VERSION), and this Mac has another version. Change .swift-version only after every test passes with the new one."; exit 1; }

# FILTER=name runs only the Swift tests whose names match. "make test-brave" runs the ones in a throwaway Brave.
test:
	@$(MAKE) --no-print-directory -j2 build debug
	@# The installer's tests make hundreds of pretend installs. They have their own turn, because other tests measure how fast Holdfast is.
	@before=$$(cksum < /etc/hosts); $(if $(FILTER),$(MAKE) --no-print-directory test-swift,$(MAKE) --no-print-directory -j2 test-swift test-brave SKIP=Installing && $(MAKE) --no-print-directory test-swift FILTER=Installing); result=$$?; \
	if [ "$$before" != "$$(cksum < /etc/hosts)" ]; then echo "The real hosts file changed while the tests ran. No test may do that."; exit 1; fi; exit $$result

test-swift:
	@swift test --skip-build $(TESTING) $(if $(FILTER),--filter "$(FILTER)") $(if $(SKIP),--skip "$(SKIP)") 2>&1 | grep -vE "started\.$$|^.{0,8}(Test [^r]|Suite ).* passed after|^↳|^$$"; exit $${PIPESTATUS[0]}

test-brave:
	@# Two files at a time. Each starts up to four Braves, and more would measure the load and not Holdfast.
	@node --test --test-concurrency=2 --test-reporter=dot --test-reporter-destination=stdout --test-reporter=tap --test-reporter-destination=.build/brave.log Tests/brave/*.test.mjs || { grep -E "^ *not ok|error:" -A3 .build/brave.log; exit 1; }
	@grep -E "^# \\\\?# " .build/brave.log | sed 's/^# .*# //' ; grep -E "^# (pass|fail) " .build/brave.log | tr '\n' ' '; echo "in Brave"

count:
	@cat Sources/HoldfastCore/*.swift Sources/holdfastd/*.swift | wc -l

stage: build
	@scripts/stage.sh .build/signed/release build/stage

# Builds as you, then asks for your password once, to put the files in place.
install:
	@if [ "$$(id -u)" = 0 ]; then echo "Run this without sudo: make install"; exit 1; fi
	@if grep -q '\.package(' Package.swift; then echo "Package.swift uses outside code, which Holdfast never does. Nothing was installed."; exit 1; fi
	@$(MAKE) --no-print-directory stage
	@echo "macOS now asks for your password, to put Holdfast's files where only an administrator can change them."
	@# The script is read before the password question, so it cannot be changed while you type. sudo -k forgets the password again.
	@sudo /bin/sh -c "$$(cat scripts/install.sh)" install.sh "$(CURDIR)/build/stage" "$$(/sbin/sha256sum build/stage.txt | cut -d ' ' -f 1)"; result=$$?; sudo -k; exit $$result
	@/usr/local/bin/holdfast status
	@# Shows setup the first time, and the status after that. -g: the keyboard stays in Terminal, which may still ask for a password.
	@open -g /usr/local/libexec/holdfast/Holdfast.app

# Checks that nothing in Holdfast uses the network. Takes about 90 seconds.
verify-privacy:
	@$(MAKE) --no-print-directory -j2 build debug
	@scripts/verify-privacy.sh "$(CURDIR)"
