APP_NAME := kaiman-observer
BACKEND_DIR := Backend
FRONTEND_DIR := Frontend
DIST_DIR := dist
GO_LDFLAGS := -s -w

.PHONY: help backend-build backend-build-all backend-run backend-vet backend-test backend-tidy \
        frontend-deps frontend-analyze frontend-test frontend-apk frontend-web \
        install-service uninstall-service clean

help:
	@echo "Targets disponíveis:"
	@echo "  make backend-build       Compila o backend otimizado em $(DIST_DIR)/$(APP_NAME)"
	@echo "  make backend-build-all   Compila binários Linux para amd64 e arm64 em $(DIST_DIR)/"
	@echo "  make backend-run         Executa o backend em modo de desenvolvimento"
	@echo "  make backend-vet         Executa go vet no backend"
	@echo "  make backend-test        Executa os testes Go do backend"
	@echo "  make backend-tidy        Limpa dependências com go mod tidy"
	@echo "  make frontend-deps       Baixa dependências do Flutter (flutter pub get)"
	@echo "  make frontend-analyze    Executa análise estática do Flutter"
	@echo "  make frontend-test       Executa os testes do Flutter"
	@echo "  make frontend-apk        Compila APKs de release por ABI (Android)"
	@echo "  make frontend-web        Compila a versão Web do Flutter"
	@echo "  make install-service     Instala binário e serviço systemd (requer root/sudo)"
	@echo "  make uninstall-service   Remove binário e serviço systemd (requer root/sudo)"
	@echo "  make clean               Remove artefatos gerados em $(DIST_DIR)/"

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
