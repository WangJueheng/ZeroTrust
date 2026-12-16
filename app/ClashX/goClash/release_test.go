package main

import (
	"bytes"
	"crypto/sha256"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

type mockTransport func(*http.Request) (*http.Response, error)

func (m mockTransport) RoundTrip(r *http.Request) (*http.Response, error) { return m(r) }
func TestRelease(t *testing.T) {
	if !newer("v1.20.0", "1.19.99") || newer("v1.2.3", "v1.2.3") || newer("v1.20.0-alpha", "1.19.99") {
		t.Fatal("version order")
	}
	dir := setupRenderTest(t)
	os.MkdirAll(filepath.Join(dir, ".core"), 0700)
	meta, err := os.ReadFile("verge.json")
	if err != nil {
		t.Fatal(err)
	}
	bad := false
	c := &http.Client{Transport: mockTransport(func(r *http.Request) (*http.Response, error) {
		var body io.ReadCloser
		if strings.HasSuffix(r.URL.Path, "/latest") {
			body = io.NopCloser(bytes.NewReader(meta))
		} else if bad {
			body = io.NopCloser(strings.NewReader("broken"))
		} else {
			f, e := os.Open(os.Getenv("TEST_VERGE"))
			if e != nil {
				return nil, e
			}
			body = f
		}
		return &http.Response{StatusCode: 200, Body: body}, nil
	})}
	if got, e := checkRelease(c, "v1.19.35"); e != nil || got != "current" {
		t.Fatal(got, e)
	}
	bad = true
	if _, e := checkRelease(c, "v1.19.34"); e == nil || existsFile(pendingCore()) {
		t.Fatal("digest")
	}
	if os.Getenv("TEST_VERGE") == "" {
		return
	}
	bad = false
	if got, e := checkRelease(c, "v1.19.34"); e != nil || got != "pending" {
		t.Fatal(got, e)
	}
	data, _ := os.ReadFile(pendingCore())
	if fmt.Sprintf("%x", sha256.Sum256(data)) != "1242e5816e0a6d07459fe1f26d0c6ded8ed4b464cf120b818b9ef39c55f913c5" {
		t.Fatal("core mismatch")
	}
}
func TestDNSOverlay(t *testing.T) {
	setupRenderTest(t)
	os.MkdirAll(coreDir(), 0700)
	for _, mode := range []string{"inherit", "off", "fake-ip", "redir-host"} {
		if e := os.WriteFile(filepath.Join(coreDir(), "dns.json"), []byte(fmt.Sprintf(`{"mode":"%s","servers":["1.1.1.1"]}`, mode)), 0600); e != nil {
			t.Fatal(e)
		}
		out, e := render([]byte("dns: {enable: true, listen: '0.0.0.0:53'}"), 17890, "127.0.0.1:19090", "test", false, false)
		if e != nil {
			t.Fatal(e)
		}
		m, _ := yamlMap(out)
		dns := m["dns"].(map[string]interface{})
		if dns["listen"] != nil || dns["enable"] != (mode != "off") || (mode != "inherit" && mode != "off" && dns["enhanced-mode"] != mode) {
			t.Fatal(mode)
		}
	}
}
