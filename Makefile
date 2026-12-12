APP_NAME := kaiman-observer
BACKEND_DIR := Backend
FRONTEND_DIR := Frontend
DIST_DIR := dist
GO_LDFLAGS := -s -w

.PHONY: help backend-build backend-build-all backend-run backend-vet backend-test backend-tidy \
        frontend-deps frontend-analyze frontend-test frontend-apk frontend-web \
        install-service uninstall-service clean

help:
	@echo "Available targets:"
	@echo "  make backend-build       Build optimized backend binary at $(DIST_DIR)/$(APP_NAME)"
	@echo "  make backend-build-all   Cross-compile Linux binaries (amd64 and arm64) into $(DIST_DIR)/"
	@echo "  make backend-run         Run backend in development mode"
	@echo "  make backend-vet         Run go vet on backend"
	@echo "  make backend-test        Run backend Go tests"
	@echo "  make backend-tidy        Tidy Go dependencies"
	@echo "  make frontend-deps       Fetch Flutter dependencies (flutter pub get)"
	@echo "  make frontend-analyze    Run Flutter static analysis"
	@echo "  make frontend-test       Run Flutter tests"
	@echo "  make frontend-apk        Build release APKs split per ABI (Android)"
	@echo "  make frontend-web        Build Flutter Web release bundle"
	@echo "  make install-service     Install binary and systemd service (requires root/sudo)"
	@echo "  make uninstall-service   Remove binary and systemd service (requires root/sudo)"
	@echo "  make clean               Remove generated artifacts in $(DIST_DIR)/"

backend-build:
	@mkdir -p $(DIST_DIR)
	cd $(BACKEND_DIR) && CGO_ENABLED=0 go build -trimpath -ldflags="$(GO_LDFLAGS)" -o ../$(DIST_DIR)/$(APP_NAME) .

backend-build-all:
	@mkdir -p $(DIST_DIR)
	cd $(BACKEND_DIR) && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="$(GO_LDFLAGS)" -o ../$(DIST_DIR)/$(APP_NAME)-linux-amd64 .
	cd $(BACKEND_DIR) && CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -ldflags="$(GO_LDFLAGS)" -o ../$(DIST_DIR)/$(APP_NAME)-linux-arm64 .

backend-run:
	cd $(BACKEND_DIR) && go run .

backend-vet:
	cd $(BACKEND_DIR) && go vet ./...

backend-test:
	cd $(BACKEND_DIR) && go test -v ./...

backend-tidy:
	cd $(BACKEND_DIR) && go mod tidy

frontend-deps:
	cd $(FRONTEND_DIR) && flutter pub get

frontend-analyze:
	cd $(FRONTEND_DIR) && flutter analyze --no-fatal-infos

frontend-test:
	cd $(FRONTEND_DIR) && flutter test

frontend-apk:
	cd $(FRONTEND_DIR) && flutter build apk --release --split-per-abi

frontend-web:
	cd $(FRONTEND_DIR) && flutter build web --release

install-service: backend-build
	install -Dm755 $(DIST_DIR)/$(APP_NAME) /usr/local/bin/$(APP_NAME)
	install -Dm644 packaging/$(APP_NAME).service /etc/systemd/system/$(APP_NAME).service
	systemctl daemon-reload
	systemctl enable --now $(APP_NAME).service

uninstall-service:
	-systemctl disable --now $(APP_NAME).service
	rm -f /etc/systemd/system/$(APP_NAME).service
	rm -f /usr/local/bin/$(APP_NAME)
	systemctl daemon-reload

clean:
	rm -rf $(DIST_DIR)
