package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/metacubex/mihomo/constant"
)

func setupRenderTest(t *testing.T) string {
	t.Helper()
	old := constant.Path.HomeDir()
	dir := t.TempDir()
	constant.SetHomeDir(dir)
	t.Cleanup(func() { constant.SetHomeDir(old) })
	return dir
}

func TestRenderPreservesSubscriptionAndSecuresController(t *testing.T) {
	dir := setupRenderTest(t)
	if err := os.WriteFile(filepath.Join(dir, ".network-overrides.yaml"), []byte("tcp-concurrent: true\ndns:\n  enable: true\n"), 0600); err != nil {
		t.Fatal(err)
	}
	original := []byte("mixed-port: 7890\nexternal-controller: '0.0.0.0:9999'\nsecret: provider-token\nallow-lan: true\ndns:\n  nameserver: [1.1.1.1]\n  listen: '0.0.0.0:53'\nrules: ['MATCH,DIRECT']\n")
	out, err := render(original, 17890, "127.0.0.1:19090", "local-token", false, false)
	if err != nil {
		t.Fatal(err)
	}
	m, err := yamlMap(out)
	if err != nil {
		t.Fatal(err)
	}
	if m["external-controller"] != "127.0.0.1:19090" || m["secret"] != "local-token" || m["allow-lan"] != false || m["mixed-port"] != 17890 || m["tcp-concurrent"] != true {
		t.Fatalf("unexpected forced runtime fields: %v", m)
	}
	dns := m["dns"].(map[string]interface{})
	if dns["enable"] != true || dns["nameserver"] == nil || dns["listen"] != nil {
		t.Fatalf("unexpected DNS merge: %v", dns)
	}
	if !strings.Contains(string(original), "provider-token") {
		t.Fatal("original mutated")
	}
}
func TestRenderRejectsUnknownOverrideAndTUN(t *testing.T) {
	dir := setupRenderTest(t)
	path := filepath.Join(dir, ".network-overrides.yaml")
	if err := os.WriteFile(path, []byte("secret: injected\n"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := render([]byte("mode: rule\n"), 17890, "127.0.0.1:19090", "local-token", false, false); err == nil {
		t.Fatal("unexpected override accepted")
	}
	if err := os.Remove(path); err != nil {
		t.Fatal(err)
	}
	if out, err := render([]byte("tun:\n  enable: true\n"), 17890, "127.0.0.1:19090", "local-token", false, false); err != nil || !strings.Contains(string(out), "enable: false") {
		t.Fatal("subscription must not activate TUN")
	}
}
