export BUNDLE_GEMFILE := $(CURDIR)/Gemfile
export BUNDLE_PATH ?= $(CURDIR)/.build-cache/gems
.PHONY: build prepare test smoke verify
build: prepare
	bash app/package.sh
prepare:
	python3 scripts/prepare.py
test: prepare
	bash scripts/test-webdav.sh
	cd app/ClashX/goClash && TEST_MIHOMO="$(CURDIR)/app/build/verge-mihomo" TEST_VERGE="$(CURDIR)/.build-cache/verge.tgz" go test -count=1 -v .
smoke:
	bash scripts/smoke.sh
verify: build test
	$(MAKE) smoke
