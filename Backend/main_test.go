package main

import (
	"context"
	"encoding/json"
	"math"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"
)

func TestParseProcStat(t *testing.T) {
	sample := "cpu  100 20 30 400 50 10 5 0 0 0\ncpu0 50 10 15 200 25 5 2 0 0 0\n"
	idle, total, ok := parseProcStat(sample)
	if !ok {
		t.Fatal("expected parseProcStat to succeed")
	}
	if idle != 450 {
		t.Errorf("expected idle=450, got %v", idle)
	}
	if total != 615 {
		t.Errorf("expected total=615, got %v", total)
	}

	if _, _, ok := parseProcStat("invalid content"); ok {
		t.Error("expected parseProcStat to fail on invalid content")
	}
}

func TestParseProcMeminfo(t *testing.T) {
	t.Run("uses MemAvailable when present", func(t *testing.T) {
		sample := "MemTotal:       16777216 kB\nMemFree:         2097152 kB\nMemAvailable:   10485760 kB\n"
		used, total, ok := parseProcMeminfo(sample)
		if !ok {
			t.Fatal("expected parseProcMeminfo to succeed")
		}
		if math.Abs(total-16.0) > 0.001 {
			t.Errorf("expected total=16 GiB, got %v", total)
		}
		if math.Abs(used-6.0) > 0.001 {
			t.Errorf("expected used=6 GiB, got %v", used)
		}
	})

	t.Run("falls back when MemAvailable is absent", func(t *testing.T) {
		sample := "MemTotal:       8388608 kB\nMemFree:        1048576 kB\nBuffers:         524288 kB\nCached:         1572864 kB\nSReclaimable:    524288 kB\n"
		used, total, ok := parseProcMeminfo(sample)
		if !ok {
			t.Fatal("expected parseProcMeminfo to succeed")
		}
		if math.Abs(total-8.0) > 0.001 {
			t.Errorf("expected total=8 GiB, got %v", total)
		}
		if math.Abs(used-4.5) > 0.001 {
			t.Errorf("expected used=4.5 GiB, got %v", used)
		}
	})
}

func TestSystemStateJSONContract(t *testing.T) {
	state := SystemState{
		CPUInfo: CPUInfo{
			CpuTotal:    42.5,
			CpuCores:    16,
			CoreFreqs:   []float64{3.6, 3.8},
			TempCurrent: 61.2,
			TempMin:     55.0,
			TempMax:     70.0,
			TempAvg:     60.5,
		},
		RAMInfo: RAMInfo{
			RamUsed:  8.5,
			RamTotal: 32.0,
		},
		GPUInfo: GPUInfo{
			GpuWatts:     120.0,
			GpuTemp:      64.0,
			GpuVramUsed:  4.0,
			GpuVramTotal: 12.0,
		},
	}

	raw, err := json.Marshal(state)
	if err != nil {
		t.Fatalf("marshal failed: %v", err)
	}

	var decoded map[string]map[string]any
	if err := json.Unmarshal(raw, &decoded); err != nil {
		t.Fatalf("unmarshal failed: %v", err)
	}

	for _, key := range []string{"CPU_INFO", "RAM_INFO", "GPU_INFO"} {
		if _, exists := decoded[key]; !exists {
			t.Errorf("missing expected top-level key %q", key)
		}
	}
	if decoded["CPU_INFO"]["CpuCores"] != float64(16) {
		t.Errorf("unexpected CpuCores value: %v", decoded["CPU_INFO"]["CpuCores"])
	}
	if decoded["RAM_INFO"]["RamTotal"] != float64(32) {
		t.Errorf("unexpected RamTotal value: %v", decoded["RAM_INFO"]["RamTotal"])
	}
	if decoded["GPU_INFO"]["GpuVramTotal"] != float64(12) {
		t.Errorf("unexpected GpuVramTotal value: %v", decoded["GPU_INFO"]["GpuVramTotal"])
	}
}

func TestHealthAndWebSocketBroadcast(t *testing.T) {
	manager := NewManager()
	collector := NewCollector()
	srv := httptest.NewServer(newHandler(manager))
	defer srv.Close()

	// Test /health endpoint
	resp, err := http.Get(srv.URL + "/health")
	if err != nil {
		t.Fatalf("GET /health failed: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 OK, got %d", resp.StatusCode)
	}

	// Test /ws receives broadcast payload
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	go broadcastLoop(ctx, manager, collector, 50*time.Millisecond)

	wsURL := "ws" + strings.TrimPrefix(srv.URL, "http") + "/ws"
	conn, _, err := websocket.Dial(ctx, wsURL, nil)
	if err != nil {
		t.Fatalf("websocket dial failed: %v", err)
	}
	defer conn.Close(websocket.StatusNormalClosure, "test done")

	_, msg, err := conn.Read(ctx)
	if err != nil {
		t.Fatalf("websocket read failed: %v", err)
	}

	var payload SystemState
	if err := json.Unmarshal(msg, &payload); err != nil {
		t.Fatalf("invalid JSON payload from /ws: %v", err)
	}
	if payload.RAMInfo.RamTotal <= 0 {
		t.Errorf("expected positive RamTotal on Linux host, got %v", payload.RAMInfo.RamTotal)
	}
}
