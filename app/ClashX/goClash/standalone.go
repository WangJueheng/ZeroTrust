package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/metacubex/mihomo/constant"
	"gopkg.in/yaml.v3"
)

// The original embedded Go library remains for legacy conversion and GeoIP UI
// utilities. Only the standalone process owns proxy listeners and traffic.
var engine struct {
	sync.Mutex
	bundle, addr, token, version, binary string
	port                                 int
	lan, ipv6                            bool
	proc                                 *exec.Cmd
	stdin                                io.WriteCloser
	done                                 chan struct{}
	lock                                 *os.File
}
var updateMu sync.Mutex
var localHTTP = &http.Client{Timeout: 8 * time.Second, Transport: &http.Transport{Proxy: nil}}

func home() string             { return constant.Path.HomeDir() }
func coreDir() string          { return filepath.Join(home(), ".core") }
func currentCore() string      { return filepath.Join(coreDir(), "mihomo-current") }
func pendingCore() string      { return filepath.Join(coreDir(), "mihomo-pending") }
func previousCore() string     { return filepath.Join(coreDir(), "mihomo-previous") }
func existsFile(p string) bool { s, e := os.Stat(p); return e == nil && s.Mode().IsRegular() }

//export configureStandaloneCore
func configureStandaloneCore(path *C.char) {
	engine.Lock()
	defer engine.Unlock()
	engine.bundle = C.GoString(path)
}

func yamlMap(data []byte) (map[string]interface{}, error) {
	var m map[string]interface{}
	if err := yaml.Unmarshal(data, &m); err != nil {
		return nil, err
	}
	if m == nil {
		return nil, fmt.Errorf("empty YAML mapping")
	}
	return m, nil
}
func deepMerge(dst, src map[string]interface{}) {
	for k, v := range src {
		if a, ok := v.(map[string]interface{}); ok {
			if b, ok := dst[k].(map[string]interface{}); ok {
				deepMerge(b, a)
				continue
			}
		}
		dst[k] = v
	}
}
func overlayAllowed(k string) bool {
	switch k {
	case "dns", "sniffer", "tcp-concurrent", "unified-delay", "keep-alive-interval", "keep-alive-idle", "disable-keep-alive":
		return true
	}
	return false
}
func intValue(v interface{}) int {
	if n, ok := v.(int); ok && n > 0 && n <= 65535 {
		return n
	}
	return 0
}
func render(data []byte, port int, addr, token string, lan, ipv6 bool) ([]byte, error) {
	m, err := yamlMap(data)
	if err != nil {
		return nil, err
	}
	overlayPath := filepath.Join(home(), ".network-overrides.yaml")
	if b, e := os.ReadFile(overlayPath); e == nil {
		o, e := yamlMap(b)
		if e != nil {
			return nil, fmt.Errorf("network overrides: %w", e)
		}
		for k := range o {
			if !overlayAllowed(k) {
				return nil, fmt.Errorf("network overrides: unsupported key %s", k)
			}
		}
		deepMerge(m, o)
	} else if !os.IsNotExist(e) {
		return nil, e
	}
	if data, err := os.ReadFile(filepath.Join(coreDir(), "dns.json")); err == nil {
		var dns struct {
			Mode    string
			Servers []string
		}
		if err = json.Unmarshal(data, &dns); err != nil {
			return nil, err
		}
		switch dns.Mode {
		case "off":
			m["dns"] = map[string]interface{}{"enable": false}
		case "fake-ip", "redir-host":
			if len(dns.Servers) == 0 {
				return nil, fmt.Errorf("empty DNS list")
			}
			deepMerge(m, map[string]interface{}{"dns": map[string]interface{}{"enable": true, "enhanced-mode": dns.Mode, "nameserver": dns.Servers}})
		case "inherit":
		default:
			return nil, fmt.Errorf("unsupported DNS mode")
		}
	} else if !os.IsNotExist(err) {
		return nil, err
	}
	// A subscription cannot enable the separate privileged tunnel.
	// Reserve a single mixed listener; do not let a subscription replace the
	// private controller, enable TUN, or silently change the local proxy port.
	for _, k := range []string{"external-controller-tls", "external-controller-unix", "external-controller-pipe", "external-ui-url", "external-ui-name", "external-controller-cors", "port", "socks-port", "redir-port", "tproxy-port", "listeners", "interface-name", "ss-config", "vmess-config", "tcptun-config", "udptun-config", "tuic-server", "iptables"} {
		delete(m, k)
	}
	m["mixed-port"] = port
	if pinnedInterface != "" {
		m["interface-name"] = pinnedInterface
	}
	m["external-controller"] = addr
	m["secret"] = token
	m["allow-lan"] = false
	m["ipv6"] = ipv6
	m["bind-address"] = "127.0.0.1"
	m["tun"] = map[string]interface{}{"enable": false}
	delete(m, "external-ui")
	if dns, ok := m["dns"].(map[string]interface{}); ok {
		delete(dns, "listen")
	}
	if _, ok := m["tcp-concurrent"]; !ok {
		m["tcp-concurrent"] = true
	}
	if _, ok := m["unified-delay"]; !ok {
		m["unified-delay"] = true
	}
	profile, _ := m["profile"].(map[string]interface{})
	if profile == nil {
		profile = map[string]interface{}{}
	}
	profile["store-selected"] = false
	m["profile"] = profile
	return yaml.Marshal(m)
}
func writePrivate(p string, b []byte) error {
	f, e := os.CreateTemp(filepath.Dir(p), ".runtime-*")
	if e != nil {
		return e
	}
	defer os.Remove(f.Name())
	if _, e = f.Write(b); e != nil {
		f.Close()
		return e
	}
	if e = f.Close(); e != nil {
		return e
	}
	return os.Rename(f.Name(), p)
}
func validateWith(binary string, b []byte) error {
	if !existsFile(binary) {
		return fmt.Errorf("standalone Mihomo not found: build the app with build_ClashXProMax.sh")
	}
	if e := os.MkdirAll(coreDir(), 0700); e != nil {
		return e
	}
	f, e := os.CreateTemp(coreDir(), "validate-*.yaml")
	if e != nil {
		return e
	}
	defer os.Remove(f.Name())
	if _, e = f.Write(b); e != nil {
		f.Close()
		return e
	}
	if e = f.Close(); e != nil {
		return e
	}
	ctx, cancel := context.WithTimeout(context.Background(), 25*time.Second)
	defer cancel()
	cmd := exec.CommandContext(ctx, binary, "-t", "-d", home(), "-f", f.Name())
	cmd.Dir = home()
	// Do not return raw validator output, which can contain subscription secrets.
	if e = cmd.Run(); e != nil {
		if ctx.Err() != nil {
			return fmt.Errorf("Mihomo configuration validation timed out")
		}
		return fmt.Errorf("Mihomo rejected configuration; inspect YAML or run mihomo -t locally (%v)", e)
	}
	return nil
}
func request(method, path string, body []byte) (*http.Response, error) {
	r, e := http.NewRequest(method, "http://"+engine.addr+path, bytes.NewReader(body))
	if e != nil {
		return nil, e
	}
	r.Header.Set("Authorization", "Bearer "+engine.token)
	r.Header.Set("Content-Type", "application/json")
	return localHTTP.Do(r)
}
func readVersion() (string, error) {
	res, e := request("GET", "/version", nil)
	if e != nil {
		return "", e
	}
	defer res.Body.Close()
	if res.StatusCode != 200 {
		return "", fmt.Errorf("controller status %d", res.StatusCode)
	}
	var v struct {
		Version string `json:"version"`
	}
	e = json.NewDecoder(io.LimitReader(res.Body, 4096)).Decode(&v)
	if e != nil || v.Version == "" {
		return "", fmt.Errorf("invalid version response")
	}
	return v.Version, nil
}
func stopProcess() {
	if engine.proc == nil {
		return
	}
	if engine.stdin != nil {
		engine.stdin.Close()
	}
	select {
	case <-engine.done:
	case <-time.After(4 * time.Second):
		_ = syscall.Kill(-engine.proc.Process.Pid, syscall.SIGKILL)
		<-engine.done
	}
	engine.proc = nil
	engine.stdin = nil
	engine.done = nil
	engine.version = ""
	engine.binary = ""
}
func startProcess(binary string, b []byte) error {
	if err := validateWith(binary, b); err != nil {
		return err
	}
	path := filepath.Join(coreDir(), "runtime.yaml")
	if e := writePrivate(path, b); e != nil {
		return e
	}
	logPath := filepath.Join(coreDir(), "mihomo.log")
	logFile, e := os.OpenFile(logPath, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0600)
	if e != nil {
		return e
	}
	defer logFile.Close()
	// Pipe watchdog: if the GUI exits or crashes its stdin pipe closes, and
	// the supervisor terminates the child. No sudo / privileged code here.
	const supervisor = `exec 3<&0
"$@" & child=$!
( IFS= read -r _ <&3; kill -TERM "$child" 2>/dev/null || : ) & watcher=$!
trap 'kill -TERM "$child" 2>/dev/null || :' TERM INT HUP
wait "$child"; rc=$?
kill "$watcher" 2>/dev/null || :
wait "$watcher" 2>/dev/null || :
exit "$rc"`
	cmd := exec.Command("/bin/sh", "-c", supervisor, "zerotrust-supervisor", binary, "-d", home(), "-f", path)
	cmd.Dir = home()
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Stdout = logFile
	cmd.Stderr = logFile
	stdin, e := cmd.StdinPipe()
	if e != nil {
		return e
	}
	if e = cmd.Start(); e != nil {
		stdin.Close()
		return e
	}
	done := make(chan struct{})
	go func() { _ = cmd.Wait(); close(done) }()
	engine.proc = cmd
	engine.stdin = stdin
	engine.done = done
	deadline := time.Now().Add(10 * time.Second)
	for time.Now().Before(deadline) {
		select {
		case <-done:
			stopProcess()
			return fmt.Errorf("Mihomo exited; check .core/mihomo.log")
		default:
		}
		if v, e := readVersion(); e == nil && !portAvailable(engine.port) {
			engine.version = v
			engine.binary = binary
			return nil
		}
		time.Sleep(150 * time.Millisecond)
	}
	stopProcess()
	return fmt.Errorf("Mihomo controller did not become ready; check .core/mihomo.log")
}
func freeLocalPort() (int, error) {
	l, e := net.Listen("tcp", "127.0.0.1:0")
	if e != nil {
		return 0, e
	}
	defer l.Close()
	return l.Addr().(*net.TCPAddr).Port, nil
}
func portAvailable(p int) bool {
	l, e := net.Listen("tcp", fmt.Sprintf("127.0.0.1:%d", p))
	if e != nil {
		return false
	}
	l.Close()
	return true
}
func releaseEngineLock() {
	if engine.lock != nil {
		_ = syscall.Flock(int(engine.lock.Fd()), syscall.LOCK_UN)
		engine.lock.Close()
		engine.lock = nil
	}
}
func standaloneStart(lan, ipv6 bool, override uint32, controller string) (string, error) {
	engine.Lock()
	defer engine.Unlock()
	if engine.proc != nil {
		select {
		case <-engine.done:
			stopProcess()
			releaseEngineLock()
		default:
			return "", fmt.Errorf("Mihomo is already running")
		}
	}
	if e := os.MkdirAll(coreDir(), 0700); e != nil {
		return "", e
	}
	lock, e := os.OpenFile(filepath.Join(coreDir(), "instance.lock"), os.O_CREATE|os.O_RDWR, 0600)
	if e != nil {
		return "", e
	}
	if e = syscall.Flock(int(lock.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); e != nil {
		lock.Close()
		return "", fmt.Errorf("another ZeroTrust instance is running")
	}
	engine.lock = lock
	started := false
	defer func() {
		if !started {
			stopProcess()
			releaseEngineLock()
		}
	}()
	data, e := os.ReadFile(constant.Path.Config())
	if e != nil {
		return "", e
	}
	m, e := yamlMap(data)
	if e != nil {
		return "", e
	}
	port := int(override)
	if port == 0 {
		port = intValue(m["mixed-port"])
	}
	if port == 0 {
		port = intValue(m["port"])
	}
	if port == 0 {
		port = intValue(m["socks-port"])
	}
	if port == 0 {
		port = 17890
	}
	if port < 1 || port > 65535 || !portAvailable(port) {
		return "", fmt.Errorf("local mixed port %d unavailable; close other proxy or change port", port)
	}
	apiPort, e := freeLocalPort()
	if e != nil {
		return "", e
	}
	// Explicit controller setting is accepted only on loopback, never LAN.
	if controller != "" {
		_, p, e := net.SplitHostPort(controller)
		if e == nil {
			var requested int
			if _, e = fmt.Sscanf(p, "%d", &requested); e == nil && requested > 0 && requested <= 65535 {
				apiPort = requested
			}
		}
	}
	if apiPort == port || !portAvailable(apiPort) {
		return "", fmt.Errorf("local controller port unavailable")
	}
	if secretOverride == "" {
		return "", fmt.Errorf("controller secret not configured")
	}
	engine.addr = fmt.Sprintf("127.0.0.1:%d", apiPort)
	engine.token = secretOverride
	engine.port = port
	engine.lan = lan
	engine.ipv6 = ipv6
	b, e := render(data, port, engine.addr, engine.token, lan, ipv6)
	if e != nil {
		return "", e
	}
	warning := ""
	candidates := []string{pendingCore(), currentCore(), previousCore(), engine.bundle}
	var last error
	for _, candidate := range candidates {
		if !existsFile(candidate) {
			continue
		}
		if last = startProcess(candidate, b); last != nil {
			if candidate == pendingCore() {
				_ = os.Rename(candidate, filepath.Join(coreDir(), "mihomo-rejected"))
			}
			warning = "A core failed validation/startup; fallback attempted. " + last.Error()
			continue
		}
		if candidate == pendingCore() {
			if existsFile(currentCore()) {
				_ = os.Remove(previousCore())
				if e = os.Rename(currentCore(), previousCore()); e != nil {
					warning = "New core running, but previous version could not be backed up"
				}
			}
			if e = os.Rename(pendingCore(), currentCore()); e == nil {
				engine.binary = currentCore()
			} else {
				warning = "New core running, but activation could not be persisted"
			}
		}
		started = true
		out, _ := json.Marshal(map[string]string{"externalController": engine.addr, "secret": engine.token, "version": engine.version, "warning": warning})
		return string(out), nil
	}
	if last == nil {
		last = fmt.Errorf("No bundled or installed Mihomo binary found")
	}
	return "", last
}
func standaloneReload(path string) error {
	engine.Lock()
	defer engine.Unlock()
	if engine.proc == nil {
		return fmt.Errorf("Mihomo not running")
	}
	data, e := os.ReadFile(path)
	if e != nil {
		return e
	}
	b, e := render(data, engine.port, engine.addr, engine.token, engine.lan, engine.ipv6)
	if e != nil {
		return e
	}
	if e = validateWith(engine.binary, b); e != nil {
		return e
	}
	// PUT payload avoids passing an arbitrary subscription file path to the API.
	payload, _ := json.Marshal(map[string]string{"payload": string(b)})
	resp, e := request("PUT", "/configs?force=true", payload)
	if e != nil {
		return e
	}
	defer resp.Body.Close()
	if resp.StatusCode != 204 {
		return fmt.Errorf("Mihomo reload rejected (HTTP %d)", resp.StatusCode)
	}
	return writePrivate(filepath.Join(coreDir(), "runtime.yaml"), b)
}

//export stopStandaloneCore
func stopStandaloneCore() { engine.Lock(); defer engine.Unlock(); stopProcess(); releaseEngineLock() }

//export standaloneCoreVersion
func standaloneCoreVersion() *C.char {
	engine.Lock()
	defer engine.Unlock()
	return C.CString(engine.version)
}

//export standaloneCoreAlive
func standaloneCoreAlive() C.int {
	engine.Lock()
	defer engine.Unlock()
	if engine.proc == nil {
		return 0
	}
	select {
	case <-engine.done:
		return 0
	default:
		return 1
	}
}

func activeValidator() string {
	engine.Lock()
	defer engine.Unlock()
	if engine.binary != "" {
		return engine.binary
	}
	if existsFile(currentCore()) {
		return currentCore()
	}
	return engine.bundle
}
func verifyStandalone(data []byte) error {
	b, e := render(data, 17890, "127.0.0.1:19090", "validation-only", false, false)
	if e != nil {
		return e
	}
	return validateWith(activeValidator(), b)
}

var stableTag = regexp.MustCompile(`^v[0-9]+\.[0-9]+\.[0-9]+$`)

//export standaloneMixedPort
func standaloneMixedPort() C.int {
	engine.Lock()
	defer engine.Unlock()
	return C.int(engine.port)
}

func newer(a, b string) bool {
	a = "v" + strings.TrimPrefix(a, "v")
	b = "v" + strings.TrimPrefix(b, "v")
	if !stableTag.MatchString(a) || !stableTag.MatchString(b) {
		return false
	}
	x, y := strings.Split(a[1:], "."), strings.Split(b[1:], ".")
	for i := range x {
		m, e := strconv.Atoi(x[i])
		n, f := strconv.Atoi(y[i])
		if e != nil || f != nil {
			return false
		}
		if m != n {
			return m > n
		}
	}
	return false
}
func extractCore(r io.Reader, w io.Writer) error {
	gz, e := gzip.NewReader(r)
	if e != nil {
		return e
	}
	defer gz.Close()
	t := tar.NewReader(io.LimitReader(gz, 768<<20))
	for {
		h, e := t.Next()
		if e != nil {
			return fmt.Errorf("verge-mihomo: %w", e)
		}
		parts := strings.Split(strings.TrimPrefix(h.Name, "./"), "/")
		if len(parts) == 4 && strings.HasSuffix(parts[0], ".app") && strings.Join(parts[1:], "/") == "Contents/MacOS/verge-mihomo" && h.Typeflag == tar.TypeReg && h.Size > 0 && h.Size < 128<<20 {
			_, e = io.CopyN(w, t, h.Size)
			return e
		}
	}
}
func vergeUpdate() (string, error) {
	updateMu.Lock()
	defer updateMu.Unlock()
	engine.Lock()
	current := engine.version
	port := engine.port
	engine.Unlock()
	if current == "" {
		return "", fmt.Errorf("Mihomo offline")
	}
	if existsFile(pendingCore()) {
		return "pending", nil
	}
	proxyURL, _ := url.Parse(fmt.Sprintf("http://127.0.0.1:%d", port))
	client := http.Client{Timeout: 4 * time.Minute, Transport: &http.Transport{Proxy: http.ProxyURL(proxyURL)}}
	return checkRelease(&client, current)
}
func checkRelease(client *http.Client, current string) (string, error) {
	const repo = "clash-verge-rev/clash-verge-rev"
	res, e := client.Get("https://api.github.com/repos/" + repo + "/releases/latest")
	if e != nil {
		return "", e
	}
	defer res.Body.Close()
	if res.StatusCode != 200 {
		return "", fmt.Errorf("GitHub HTTP %d", res.StatusCode)
	}
	var rel struct {
		Tag               string `json:"tag_name"`
		Body              string
		Draft, Prerelease bool
		Assets            []struct{ Name, Digest string }
	}
	if e = json.NewDecoder(io.LimitReader(res.Body, 4<<20)).Decode(&rel); e != nil {
		return "", e
	}
	if rel.Draft || rel.Prerelease || !stableTag.MatchString(rel.Tag) {
		return "", fmt.Errorf("invalid stable release")
	}
	if rel.Tag == "v2.6.0" && !newer("v1.19.35", current) {
		return "current", nil
	}
	key := "verge-checked-" + runtime.GOARCH
	stamp := filepath.Join(coreDir(), key)
	seen, _ := os.ReadFile(stamp)
	if string(seen) == rel.Tag+" "+current {
		return "current", nil
	}
	arch := map[string]string{"arm64": "aarch64", "amd64": "x64"}[runtime.GOARCH]
	name := "Clash.Verge_" + rel.Tag[1:] + "_" + arch + ".app.tar.gz"
	digest := ""
	for _, a := range rel.Assets {
		if a.Name == name {
			digest = strings.TrimPrefix(a.Digest, "sha256:")
		}
	}
	if _, e = hex.DecodeString(digest); e != nil || len(digest) != 64 {
		return "", fmt.Errorf("no SHA-256 for %s", name)
	}
	resp, e := client.Get("https://github.com/" + repo + "/releases/download/" + rel.Tag + "/" + name)
	if e != nil {
		return "", e
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return "", fmt.Errorf("archive HTTP %d", resp.StatusCode)
	}
	tmp, e := os.CreateTemp(coreDir(), ".verge-*")
	if e != nil {
		return "", e
	}
	defer os.Remove(tmp.Name())
	defer tmp.Close()
	h := sha256.New()
	n, e := io.Copy(io.MultiWriter(tmp, h), io.LimitReader(resp.Body, 256<<20+1))
	if e != nil || n > 256<<20 || hex.EncodeToString(h.Sum(nil)) != digest {
		return "", fmt.Errorf("archive SHA-256 mismatch")
	}
	if _, e = tmp.Seek(0, 0); e != nil {
		return "", e
	}
	f, e := os.CreateTemp(coreDir(), ".candidate-*")
	if e != nil {
		return "", e
	}
	defer os.Remove(f.Name())
	e = extractCore(tmp, f)
	ce := f.Close()
	if e != nil {
		return "", e
	}
	if ce != nil {
		return "", ce
	}
	if e = os.Chmod(f.Name(), 0700); e != nil {
		return "", e
	}
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	out, e := exec.CommandContext(ctx, f.Name(), "-v").Output()
	fields := strings.Fields(string(out))
	if e != nil || len(fields) < 5 || fields[0] != "Mihomo" || !stableTag.MatchString(fields[2]) || fields[3] != "darwin" || fields[4] != runtime.GOARCH {
		return "", fmt.Errorf("unexpected core version or architecture")
	}
	if !newer(fields[2], current) {
		return "current", writePrivate(stamp, []byte(rel.Tag+" "+current))
	}
	if e = os.Rename(f.Name(), pendingCore()); e != nil {
		return "", e
	}
	return "pending", nil
}

//export checkVergeCore
func checkVergeCore() *C.char {
	s, e := vergeUpdate()
	if e != nil {
		s = e.Error()
	}
	return C.CString(s)
}

//export pinInterface
func pinInterface(name *C.char) C.int {
	engine.Lock()
	defer engine.Unlock()
	iface := C.GoString(name)
	if iface != "" && !regexp.MustCompile("^en[0-9]+$").MatchString(iface) {
		return 0
	}
	b, _ := json.Marshal(map[string]string{"interface-name": iface})
	res, e := request("PATCH", "/configs", b)
	if e != nil {
		return 0
	}
	defer res.Body.Close()
	if res.StatusCode != 204 {
		return 0
	}
	pinnedInterface = iface
	return 1
}

var pinnedInterface string
