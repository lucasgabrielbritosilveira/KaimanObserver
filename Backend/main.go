package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/coder/websocket"
	"github.com/shirou/gopsutil/v3/cpu"
)

type Manager struct {
	clients map[*websocket.Conn]bool
	sync.Mutex
}

type CPUInfo struct {
	CpuTotal    float64
	CpuCores    int8
	CoreFreqs   []float64
	TempCurrent float64
	TempMin     float64
	TempMax     float64
	TempAvg     float64
}

type RAMInfo struct {
	RamUsed  float64
	RamTotal float64
}

type GPUInfo struct {
	GpuWatts     float64
	GpuTemp      float64
	GpuVramUsed  float64
	GpuVramTotal float64
}

type SystemState struct {
	mu       sync.Mutex
	CPU_INFO CPUInfo
	RAM_INFO RAMInfo
	GPU_INFO GPUInfo
}

var manager = Manager{clients: make(map[*websocket.Conn]bool)}

func dataCollector(state *SystemState) {
	var TempCount int64 = 1
	var TempSum float64 = 0
	var prevIdleTime float64 = 0
	var prevTotalTime float64 = 0

	for {

		var currentCpuUsage float64 = 0
		if data, err := os.ReadFile("/proc/stat"); err == nil {
			lines := strings.Split(string(data), "\n")
			if len(lines) > 0 && strings.HasPrefix(lines[0], "cpu ") {
				fields := strings.Fields(lines[0])
				if len(fields) >= 9 {
					user, _ := strconv.ParseFloat(fields[1], 64)
					nice, _ := strconv.ParseFloat(fields[2], 64)
					system, _ := strconv.ParseFloat(fields[3], 64)
					idle, _ := strconv.ParseFloat(fields[4], 64)
					iowait, _ := strconv.ParseFloat(fields[5], 64)
					irq, _ := strconv.ParseFloat(fields[6], 64)
					softirq, _ := strconv.ParseFloat(fields[7], 64)
					steal, _ := strconv.ParseFloat(fields[8], 64)

					idleTime := idle + iowait
					totalTime := user + nice + system + idle + iowait + irq + softirq + steal

					if prevTotalTime > 0 {
						deltaIdle := idleTime - prevIdleTime
						deltaTotal := totalTime - prevTotalTime
						if deltaTotal > 0 {
							currentCpuUsage = (1.0 - (deltaIdle / deltaTotal)) * 100.0
						}
					}
					prevIdleTime = idleTime
					prevTotalTime = totalTime
				}
			}
		}

		cCores, _ := cpu.Percent(0, true)
		cInfo, _ := cpu.Info()

		freqs := make([]float64, len(cCores))
		for i := 0; i < len(cCores); i++ {
			path := fmt.Sprintf("/sys/devices/system/cpu/cpu%d/cpufreq/scaling_cur_freq", i)
			data, err := os.ReadFile(path)
			if err == nil {
				val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64)
				if errParse == nil {
					freqs[i] = val / 1000000.0
					continue
				}
			}
			if i < len(cInfo) {
				freqs[i] = cInfo[i].Mhz / 1000.0
			}
		}

		memData := make(map[string]float64)
		if data, err := os.ReadFile("/proc/meminfo"); err == nil {
			for _, line := range strings.Split(string(data), "\n") {
				fields := strings.Fields(line)
				if len(fields) >= 2 {
					val, _ := strconv.ParseFloat(fields[1], 64)
					memData[strings.TrimSuffix(fields[0], ":")] = val
				}
			}
		}

		mTotal := memData["MemTotal"]
		mFree := memData["MemFree"]
		mCached := memData["Cached"]
		mBuffers := memData["Buffers"]
		mSReclaim := memData["SReclaimable"]
		realUsedKB := mTotal - mFree - mCached - mBuffers - mSReclaim

		var currentTemp float64 = 0
		hwmonDirs, _ := filepath.Glob("/sys/class/hwmon/hwmon*")
		for _, dir := range hwmonDirs {
			nameData, err := os.ReadFile(filepath.Join(dir, "name"))
			if err == nil {
				sensorName := strings.TrimSpace(string(nameData))

				if sensorName == "k10temp" || sensorName == "coretemp" || sensorName == "zenpower" || sensorName == "cpu_thermal" {
					tempFiles, _ := filepath.Glob(filepath.Join(dir, "temp*_input"))
					for _, tempFile := range tempFiles {
						if data, err := os.ReadFile(tempFile); err == nil {
							if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
								t := val / 1000.0
								if t > currentTemp {
									currentTemp = t
								}
							}
						}
					}
					if currentTemp > 0 {
						break
					}
				}
			}
		}

		var gpuW, gpuT, gpuVU, gpuVT float64

		cards, _ := filepath.Glob("/sys/class/drm/card*")
		for _, cardDir := range cards {
			devDir := filepath.Join(cardDir, "device")

			vramTotalFile := filepath.Join(devDir, "mem_info_vram_total")
			if _, err := os.Stat(vramTotalFile); err == nil {

				if data, err := os.ReadFile(vramTotalFile); err == nil {
					if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
						gpuVT = val / (1024 * 1024 * 1024)
					}
				}

				vramUsedFile := filepath.Join(devDir, "mem_info_vram_used")
				if data, err := os.ReadFile(vramUsedFile); err == nil {
					if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
						gpuVU = val / (1024 * 1024 * 1024)
					}
				}

				hwmonPaths, _ := filepath.Glob(filepath.Join(devDir, "hwmon/hwmon*"))
				if len(hwmonPaths) > 0 {
					hwmonDir := hwmonPaths[0]

					if data, err := os.ReadFile(filepath.Join(hwmonDir, "temp1_input")); err == nil {
						if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
							gpuT = val / 1000.0
						}
					}

					pwrFile := filepath.Join(hwmonDir, "power1_average")
					if _, err := os.Stat(pwrFile); os.IsNotExist(err) {
						pwrFile = filepath.Join(hwmonDir, "power1_input")
					}
					if data, err := os.ReadFile(pwrFile); err == nil {
						if val, errParse := strconv.ParseFloat(strings.TrimSpace(string(data)), 64); errParse == nil {
							gpuW = val / 1000000.0
						}
					}
				}
				break
			}
		}

		state.mu.Lock()

		state.CPU_INFO.CpuTotal = currentCpuUsage
		state.CPU_INFO.CpuCores = int8(len(cCores))
		state.CPU_INFO.CoreFreqs = freqs

		if mTotal > 0 {
			state.RAM_INFO.RamUsed = realUsedKB / 1024.0 / 1024.0
			state.RAM_INFO.RamTotal = mTotal / 1024.0 / 1024.0
		}

		state.CPU_INFO.TempCurrent = currentTemp
		if currentTemp > 0 {
			if state.CPU_INFO.TempMin == 0 || currentTemp < state.CPU_INFO.TempMin {
				state.CPU_INFO.TempMin = currentTemp
			}
			if currentTemp > state.CPU_INFO.TempMax {
				state.CPU_INFO.TempMax = currentTemp
			}
			TempSum += currentTemp

			state.CPU_INFO.TempAvg = TempSum / float64(TempCount)
			TempCount++
		}

		state.GPU_INFO.GpuWatts = gpuW
		state.GPU_INFO.GpuTemp = gpuT
		state.GPU_INFO.GpuVramUsed = gpuVU
		state.GPU_INFO.GpuVramTotal = gpuVT

		state.mu.Unlock()

		time.Sleep(1 * time.Second)
	}
}

func handleConnection(w http.ResponseWriter, r *http.Request) {
	options := &websocket.AcceptOptions{
		InsecureSkipVerify: true,
	}

	conn, err := websocket.Accept(w, r, options)
	if err != nil {
		fmt.Println("Erro ao aceitar conexão WebSocket:", err)
		return
	}

	manager.Lock()
	manager.clients[conn] = true
	fmt.Printf("Aplicativo conectado! Consumidores ativos: %d\n", len(manager.clients))
	manager.Unlock()

	ctx := r.Context()

	for {
		_, _, err := conn.Read(ctx)
		if err != nil {
			manager.Lock()
			delete(manager.clients, conn)
			fmt.Printf("Aplicativo desconectou. Consumidores restantes: %d\n", len(manager.clients))
			manager.Unlock()

			conn.Close(websocket.StatusNormalClosure, "Conexão encerrada pelo client")
			break
		}
	}
}

func loopDeAtualizacaoDeDados(ctx context.Context) {
	state := &SystemState{}

	go dataCollector(state)

	ticker := time.NewTicker(1 * time.Second)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			manager.Lock()
			numConsumidores := len(manager.clients)
			manager.Unlock()

			if numConsumidores > 0 {
				state.mu.Lock()
				jsonBytes, _ := json.Marshal(state)
				state.mu.Unlock()

				manager.Lock()
				for client := range manager.clients {
					writeCtx, cancel := context.WithTimeout(ctx, 2*time.Second)

					err := client.Write(writeCtx, websocket.MessageText, jsonBytes)
					cancel()

					if err != nil {
						fmt.Println("Erro ao enviar dados para um client, removendo...")
						client.Close(websocket.StatusGoingAway, "Erro de escrita")
						delete(manager.clients, client)
					}
				}
				manager.Unlock()
			}
		}
	}
}

func main() {
	ctx := context.Background()

	go loopDeAtualizacaoDeDados(ctx)

	http.HandleFunc("/ws", handleConnection)

	fmt.Println("Servidor WebSocket (Coder) rodando na porta :8080...")
	if err := http.ListenAndServe(":8080", nil); err != nil {
		fmt.Println("Erro ao iniciar servidor:", err)
	}
}
