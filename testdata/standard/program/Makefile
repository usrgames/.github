check: fmtcheck test vet mancheck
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

mancheck:
	mandoc -T lint -W warning man/program.1
