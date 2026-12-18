// LarpX Next — Go helper: runtime probe, file checksums and directory statistics.
package main

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

var (
	kernel32             = syscall.NewLazyDLL("kernel32.dll")
	getDiskFreeSpaceExW  = kernel32.NewProc("GetDiskFreeSpaceExW")
)

func diskUsage(path string) (uint64, uint64, bool) {
	ptr, err := syscall.UTF16PtrFromString(path)
	if err != nil {
		return 0, 0, false
	}
	var freeAvailable, totalBytes, totalFree uint64
	ok, _, _ := getDiskFreeSpaceExW.Call(
		uintptr(unsafe.Pointer(ptr)),
		uintptr(unsafe.Pointer(&freeAvailable)),
		uintptr(unsafe.Pointer(&totalBytes)),
		uintptr(unsafe.Pointer(&totalFree)),
	)
	if ok == 0 {
		return 0, 0, false
	}
	return freeAvailable, totalBytes, true
}

type diskEntry struct {
	Letter  string  `json:"letter"`
	TotalGB float64 `json:"total_gb"`
	FreeGB  float64 `json:"free_gb"`
	UsedPct float64 `json:"used_pct"`
}

type fileInfo struct {
	Path      string `json:"path"`
	SizeBytes int64  `json:"size_bytes"`
	Mode      string `json:"mode"`
	ModTime   string `json:"mod_time"`
	SHA256    string `json:"sha256,omitempty"`
}

type result struct {
	OK        bool        `json:"ok"`
	Language  string      `json:"language"`
	GoVersion string      `json:"go_version"`
	OS        string      `json:"os"`
	Arch      string      `json:"arch"`
	CPUs      int         `json:"cpus"`
	Hostname  string      `json:"hostname,omitempty"`
	UptimeSec int64       `json:"uptime_sec"`
	Command   string      `json:"command,omitempty"`
	File      string      `json:"file,omitempty"`
	SHA256    string      `json:"sha256,omitempty"`
	Files     []fileInfo  `json:"files,omitempty"`
	Drives    []diskEntry `json:"drives,omitempty"`
	Error     string      `json:"error,omitempty"`
}

func drives() []diskEntry {
	var out []diskEntry
	for _, letter := range "CDEFGHIJKLMNOPQRSTUVWXYZ" {
		root := fmt.Sprintf("%c:\\", letter)
		info, err := os.Stat(root)
		if err != nil || !info.IsDir() {
			continue
		}
		free, total, ok := diskUsage(root)
		if !ok || total == 0 {
			continue
		}
		entry := diskEntry{Letter: string(letter) + ":", TotalGB: bytesToGB(total), FreeGB: bytesToGB(free)}
		entry.UsedPct = round2((1.0 - float64(free)/float64(total)) * 100.0)
		out = append(out, entry)
	}
	return out
}

func bytesToGB(value uint64) float64 {
	return float64(value) / (1024.0 * 1024.0 * 1024.0)
}

func round2(value float64) float64 {
	return float64(int(value*100+0.5)) / 100.0
}

func sha256File(path string) (string, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return "", err
	}
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:]), nil
}

func fileMetadata(path string) (fileInfo, error) {
	info, err := os.Stat(path)
	if err != nil {
		return fileInfo{}, err
	}
	return fileInfo{
		Path:      filepath.ToSlash(path),
		SizeBytes: info.Size(),
		Mode:      info.Mode().String(),
		ModTime:   info.ModTime().UTC().Format(time.RFC3339),
	}, nil
}

func scanDirectory(dir string) ([]fileInfo, error) {
	var files []fileInfo
	err := filepath.Walk(dir, func(path string, info os.FileInfo, err error) error {
		if err != nil {
			return nil
		}
		if info.IsDir() {
			name := info.Name()
			if name == "node_modules" || name == "target" || name == ".git" {
				return filepath.SkipDir
			}
			return nil
		}
		meta, metaErr := fileMetadata(path)
		if metaErr == nil {
			files = append(files, meta)
		}
		return nil
	})
	if err != nil {
		return nil, err
	}
	sort.Slice(files, func(i, j int) bool { return files[i].Path < files[j].Path })
	if len(files) > 200 {
		files = files[:200]
	}
	return files, nil
}

func main() {
	start := time.Now()
	host, _ := os.Hostname()
	r := result{
		OK:        true,
		Language:  "Go",
		GoVersion: runtime.Version(),
		OS:        runtime.GOOS,
		Arch:      runtime.GOARCH,
		CPUs:      runtime.NumCPU(),
		Hostname:  host,
	}
	if len(os.Args) > 1 {
		command := strings.ToLower(os.Args[1])
		r.Command = command
		switch command {
		case "sha256":
			if len(os.Args) < 3 {
				r.OK = false
				r.Error = "usage: larpx-probe-go sha256 <file>"
				break
			}
			r.File = os.Args[2]
			sum, err := sha256File(r.File)
			if err != nil {
				r.OK = false
				r.Error = err.Error()
			} else {
				r.SHA256 = sum
			}
		case "stat":
			if len(os.Args) < 3 {
				r.OK = false
				r.Error = "usage: larpx-probe-go stat <file>"
				break
			}
			meta, err := fileMetadata(os.Args[2])
			if err != nil {
				r.OK = false
				r.Error = err.Error()
			} else {
				r.File = meta.Path
				r.Files = []fileInfo{meta}
			}
			sum, err := sha256File(os.Args[2])
			if err == nil {
				r.SHA256 = sum
			}
		case "scan":
			target := "."
			if len(os.Args) >= 3 {
				target = os.Args[2]
			}
			files, err := scanDirectory(target)
			if err != nil {
				r.OK = false
				r.Error = err.Error()
			} else {
				r.File = target
				r.Files = files
			}
		case "disks":
			r.Drives = drives()
		default:
			r.OK = false
			r.Error = "unknown command: " + command
		}
	} else {
		r.Drives = drives()
	}
	r.UptimeSec = int64(time.Since(start).Seconds())
	out, _ := json.Marshal(r)
	fmt.Println(string(out))
	if !r.OK {
		os.Exit(1)
	}
}
