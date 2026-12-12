package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/coder/websocket"
	"github.com/shirou/gopsutil/v3/cpu"
)

type Manager struct {
	mu      sync.RWMutex
	clients map[*websocket.Conn]struct{}
}

func NewManager() *Manager {
	return &Manager{
		clients: make(map[*websocket.Conn]struct{}),
	}
}

func (m *Manager) Add(conn *websocket.Conn) int {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.clients[conn] = struct{}{}
	return len(m.clients)
}

func (m *Manager) Remove(conn *websocket.Conn) int {
	m.mu.Lock()
	defer m.mu.Unlock()
	delete(m.clients, conn)
	return len(m.clients)
}

func (m *Manager) Count() int {
	m.mu.RLock()
	defer m.mu.RUnlock()
	return len(m.clients)
}

func (m *Manager) Snapshot() []*websocket.Conn {
	m.mu.RLock()
	defer m.mu.RUnlock()
	list := make([]*websocket.Conn, 0, len(m.clients))
	for conn := range m.clients {
		list = append(list, conn)
	}
	return list
}

func (m *Manager) CloseAll(reason string) {
	for _, conn := range m.Snapshot() {
		m.Remove(conn)
		_ = conn.Close(websocket.StatusGoingAway, reason)
	}
}

type CPUInfo struct {
	CpuTotal    float64   `json:"CpuTotal"`
	CpuCores    int       `json:"CpuCores"`
	CoreFreqs   []float64 `json:"CoreFreqs"`
	TempCurrent float64   `json:"TempCurrent"`
	TempMin     float64   `json:"TempMin"`
	TempMax     float64   `json:"TempMax"`
	TempAvg     float64   `json:"TempAvg"`
}

type RAMInfo struct {
	RamUsed  float64 `json:"RamUsed"`
	RamTotal float64 `json:"RamTotal"`
}

type GPUInfo struct {
	GpuWatts     float64 `json:"GpuWatts"`
	GpuTemp      float64 `json:"GpuTemp"`
	GpuVramUsed  float64 `json:"GpuVramUsed"`
	GpuVramTotal float64 `json:"GpuVramTotal"`
}

type SystemState struct {
	CPUInfo CPUInfo `json:"CPU_INFO"`
	RAMInfo RAMInfo `json:"RAM_INFO"`
	GPUInfo GPUInfo `json:"GPU_INFO"`
}

type Collector struct {
	mu            sync.Mutex
	state         SystemState
	tempCount     int64
	tempSum       float64
	prevIdleTime  float64
	prevTotalTime float64
}

func NewCollector() *Collector {
	c := &Collector{}
	// Seed initial CPU counters so the first client snapshot has a valid delta.
	if data, err := os.ReadFile("/proc/stat"); err == nil {
		if idle, total, ok := parseProcStat(string(data)); ok {
			c.prevIdleTime = idle
			c.prevTotalTime = total
		}
	}
	return c
}

func parseProcStat(content string) (idleTime, totalTime float64, ok bool) {
	lines := strings.Split(content, "\n")
	if len(lines) == 0 || !strings.HasPrefix(lines[0], "cpu ") {
		return 0, 0, false
	}

	fields := strings.Fields(lines[0])
	if len(fields) < 9 {
		return 0, 0, false
	}

	user, _ := strconv.ParseFloat(fields[1], 64)
	nice, _ := strconv.ParseFloat(fields[2], 64)
	system, _ := strconv.ParseFloat(fields[3], 64)
	idle, _ := strconv.ParseFloat(fields[4], 64)
	iowait, _ := strconv.ParseFloat(fields[5], 64)
	irq, _ := strconv.ParseFloat(fields[6], 64)
	softirq, _ := strconv.ParseFloat(fields[7], 64)
	steal, _ := strconv.ParseFloat(fields[8], 64)

	idleTime = idle + iowait
	totalTime = user + nice + system + idle + iowait + irq + softirq + steal
	return idleTime, totalTime, totalTime > 0
}

func parseProcMeminfo(content string) (usedGiB, totalGiB float64, ok bool) {
	memData := make(map[string]float64)
	for _, line := range strings.Split(content, "\n") {
		fields := strings.Fields(line)
		if len(fields) >= 2 {
			val, err := strconv.ParseFloat(fields[1], 64)
			if err == nil {
				memData[strings.TrimSuffix(fields[0], ":")] = val
			}
		}
	}

	mTotal := memData["MemTotal"]
	if mTotal <= 0 {
		return 0, 0, false
	}

	var usedKB float64
	if mAvailable, exists := memData["MemAvailable"]; exists {
		usedKB = mTotal - mAvailable
	} else {
		usedKB = mTotal - memData["MemFree"] - memData["Cached"] - memData["Buffers"] - memData["SReclaimable"]
	}
	if usedKB < 0 {
		usedKB = 0
	}

	return usedKB / 1024.0 / 1024.0, mTotal / 1024.0 / 1024.0, true
}

func readCPUTemp() float64 {
	var currentTemp float64
	hwmonDirs, _ := filepath.Glob("/sys/class/hwmon/hwmon*")
	for _, dir := range hwmonDirs {
		nameData, err := os.ReadFile(filepath.Join(dir, "name"))
		if err != nil {
			continue
		}
		sensorName := strings.TrimSpace(string(nameData))
		if sensorName != "k10temp" && sensorName != "coretemp" && sensorName != "zenpower" && sensorName != "cpu_thermal" {
			continue
		}

		tempFiles, _ := filepath.Glob(filepath.Join(dir, "temp*_input"))
		for _, tempFile := range tempFiles {
			data, err := os.ReadFile(tempFile)
			if err != nil {
				continue
			}
			val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64)
			if errParse == nil {
				t := val / 1000.0
				if t > currentTemp {
					currentTemp = t
				}
			}
		}
		if currentTemp > 0 {
			break
		}
	}
	return currentTemp
}

func readGPUInfo() GPUInfo {
	var info GPUInfo
	cards, _ := filepath.Glob("/sys/class/drm/card*")
	for _, cardDir := range cards {
		devDir := filepath.Join(cardDir, "device")
		vramTotalFile := filepath.Join(devDir, "mem_info_vram_total")
		if _, err := os.Stat(vramTotalFile); err != nil {
			continue
		}

		if data, err := os.ReadFile(vramTotalFile); err == nil {
			if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
				info.GpuVramTotal = val / (1024 * 1024 * 1024)
			}
		}

		if data, err := os.ReadFile(filepath.Join(devDir, "mem_info_vram_used")); err == nil {
			if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
				info.GpuVramUsed = val / (1024 * 1024 * 1024)
			}
		}

		hwmonPaths, _ := filepath.Glob(filepath.Join(devDir, "hwmon/hwmon*"))
		if len(hwmonPaths) > 0 {
			hwmonDir := hwmonPaths[0]

			if data, err := os.ReadFile(filepath.Join(hwmonDir, "temp1_input")); err == nil {
				if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
					info.GpuTemp = val / 1000.0
				}
			}

			pwrFile := filepath.Join(hwmonDir, "power1_average")
			if _, err := os.Stat(pwrFile); os.IsNotExist(err) {
				pwrFile = filepath.Join(hwmonDir, "power1_input")
			}
			if data, err := os.ReadFile(pwrFile); err == nil {
				if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
					info.GpuWatts = val / 1000000.0
				}
			}
		}
		break
	}
	return info
}

func (c *Collector) Collect() SystemState {
	var currentCpuUsage float64
	if data, err := os.ReadFile("/proc/stat"); err == nil {
		if idleTime, totalTime, ok := parseProcStat(string(data)); ok {
			c.mu.Lock()
			if c.prevTotalTime > 0 {
				deltaIdle := idleTime - c.prevIdleTime
				deltaTotal := totalTime - c.prevTotalTime
				if deltaTotal > 0 {
					usage := (1.0 - (deltaIdle / deltaTotal)) * 100.0
					if usage < 0 {
						usage = 0
					} else if usage > 100 {
						usage = 100
					}
					currentCpuUsage = usage
				}
			}
			c.prevIdleTime = idleTime
			c.prevTotalTime = totalTime
			c.mu.Unlock()
		}
	}

	cCores, _ := cpu.Percent(0, true)
	cInfo, _ := cpu.Info()

	freqs := make([]float64, len(cCores))
	for i := range cCores {
		path := fmt.Sprintf("/sys/devices/system/cpu/cpu%d/cpufreq/scaling_cur_freq", i)
		if data, err := os.ReadFile(path); err == nil {
			if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
				freqs[i] = val / 1000000.0
				continue
			}
		}
		if i < len(cInfo) {
			freqs[i] = cInfo[i].Mhz / 1000.0
		}
	}

	var ramUsed, ramTotal float64
	if data, err := os.ReadFile("/proc/meminfo"); err == nil {
		if u, t, ok := parseProcMeminfo(string(data)); ok {
			ramUsed = u
			ramTotal = t
		}
	}

	currentTemp := readCPUTemp()
	gpuInfo := readGPUInfo()

	c.mu.Lock()
	defer c.mu.Unlock()

	c.state.CPUInfo.CpuTotal = currentCpuUsage
	c.state.CPUInfo.CpuCores = len(cCores)
	c.state.CPUInfo.CoreFreqs = freqs

	if ramTotal > 0 {
		c.state.RAMInfo.RamUsed = ramUsed
		c.state.RAMInfo.RamTotal = ramTotal
	}

	c.state.CPUInfo.TempCurrent = currentTemp
	if currentTemp > 0 {
		if c.state.CPUInfo.TempMin == 0 || currentTemp < c.state.CPUInfo.TempMin {
			c.state.CPUInfo.TempMin = currentTemp
		}
		if currentTemp > c.state.CPUInfo.TempMax {
			c.state.CPUInfo.TempMax = currentTemp
		}
		c.tempSum += currentTemp
		c.tempCount++
		c.state.CPUInfo.TempAvg = c.tempSum / float64(c.tempCount)
	}

	c.state.GPUInfo = gpuInfo

	return c.state
}

func newHandler(manager *Manager) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"status":"ok"}`))
	})
	mux.HandleFunc("/ws", func(w http.ResponseWriter, r *http.Request) {
		handleConnection(manager, w, r)
	})
	return mux
}

func handleConnection(manager *Manager, w http.ResponseWriter, r *http.Request) {
	options := &websocket.AcceptOptions{
		InsecureSkipVerify: true,
	}

	conn, err := websocket.Accept(w, r, options)
	if err != nil {
		log.Printf("Erro ao aceitar conexão WebSocket: %v", err)
		return
	}

	active := manager.Add(conn)
	log.Printf("Aplicativo conectado! Consumidores ativos: %d", active)

	ctx := r.Context()
	for {
		if _, _, err := conn.Read(ctx); err != nil {
			remaining := manager.Remove(conn)
			log.Printf("Aplicativo desconectou. Consumidores restantes: %d", remaining)
			_ = conn.Close(websocket.StatusNormalClosure, "Conexão encerrada pelo client")
			return
		}
	}
}

func broadcastLoop(ctx context.Context, manager *Manager, collector *Collector, interval time.Duration) {
	ticker := time.NewTicker(interval)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if manager.Count() == 0 {
				continue
			}

			snapshot := collector.Collect()
			jsonBytes, err := json.Marshal(snapshot)
			if err != nil {
				log.Printf("Erro ao serializar métricas: %v", err)
				continue
			}

			for _, client := range manager.Snapshot() {
				writeCtx, cancel := context.WithTimeout(ctx, 2*time.Second)
				err := client.Write(writeCtx, websocket.MessageText, jsonBytes)
				cancel()

				if err != nil {
					log.Printf("Erro ao enviar dados para um client, removendo: %v", err)
					manager.Remove(client)
					_ = client.Close(websocket.StatusGoingAway, "Erro de escrita")
				}
			}
		}
	}
}

func defaultAddr() string {
	if addr := strings.TrimSpace(os.Getenv("KAIMAN_ADDR")); addr != "" {
		return addr
	}
	return ":8080"
}

func main() {
	addr := flag.String("addr", defaultAddr(), "Endereço de escuta HTTP/WebSocket (ex: :8080 ou 127.0.0.1:8080)")
	interval := flag.Duration("interval", time.Second, "Intervalo de coleta e envio de métricas")
	flag.Parse()

	if *interval <= 0 {
		log.Fatal("O intervalo deve ser maior que zero")
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	manager := NewManager()
	collector := NewCollector()

	go broadcastLoop(ctx, manager, collector, *interval)

	server := &http.Server{
		Addr:              *addr,
		Handler:           newHandler(manager),
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		<-ctx.Done()
		log.Println("Encerrando servidor...")
		manager.CloseAll("Servidor encerrado")
		shutdownCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		if err := server.Shutdown(shutdownCtx); err != nil {
			log.Printf("Erro no shutdown gracioso: %v", err)
		}
	}()

	log.Printf("Kaiman Observer rodando em %s (intervalo: %s)", *addr, *interval)
	if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Fatalf("Erro ao iniciar servidor: %v", err)
	}
}
