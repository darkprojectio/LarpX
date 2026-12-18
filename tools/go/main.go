// LarpX Next — Go helper: runtime probe + optional SHA-256 of a file.
package main

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"runtime"
	"time"
)

type result struct {
	OK        bool   `json:"ok"`
	Language  string `json:"language"`
	GoVersion string `json:"go_version"`
	OS        string `json:"os"`
	Arch      string `json:"arch"`
	CPUs      int    `json:"cpus"`
	UptimeSec int64  `json:"uptime_sec"`
	File      string `json:"file,omitempty"`
	SHA256    string `json:"sha256,omitempty"`
	Error     string `json:"error,omitempty"`
}

func main() {
	start := time.Now()
	r := result{
		OK:        true,
		Language:  "Go",
		GoVersion: runtime.Version(),
		OS:        runtime.GOOS,
		Arch:      runtime.GOARCH,
		CPUs:      runtime.NumCPU(),
		UptimeSec: int64(time.Since(start).Seconds()),
	}
	if len(os.Args) > 1 {
		data, err := os.ReadFile(os.Args[1])
		if err != nil {
			r.OK = false
			r.Error = err.Error()
			r.UptimeSec = int64(time.Since(start).Seconds())
			out, _ := json.Marshal(r)
			fmt.Println(string(out))
			os.Exit(1)
		}
		sum := sha256.Sum256(data)
		r.File = os.Args[1]
		r.SHA256 = hex.EncodeToString(sum[:])
		r.UptimeSec = int64(time.Since(start).Seconds())
	}
	out, _ := json.Marshal(r)
	fmt.Println(string(out))
}
