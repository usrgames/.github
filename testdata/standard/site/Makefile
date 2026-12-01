check: fmtcheck test vet shellcheck
	@echo "All checks passed!"

fmtcheck:
	@test -z "$$(gofmt -l .)" || { echo "not formatted:"; gofmt -l .; exit 1; }

RACE ?= -race
TESTFLAGS ?=
test:
	go test $(RACE) $(TESTFLAGS) ./...

vet:
	go vet ./...

STATICCHECK ?= honnef.co/go/tools/cmd/staticcheck@2026.2.2
lint:
	go run $(STATICCHECK) ./...

shellcheck:
	shellcheck -s sh install.sh
