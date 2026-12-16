package main

import (
	"fmt"
	"github.com/metacubex/mihomo/constant"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestLocalForward(t *testing.T) {
	bin := os.Getenv("TEST_MIHOMO")
	if bin == "" {
		t.Skip()
	}
	d := setupRenderTest(t)
	old := constant.Path.Config()
	defer constant.SetConfig(old)
	path := filepath.Join(d, "config.yaml")
	constant.SetConfig(path)
	if err := os.WriteFile(path, []byte("mode: rule\nrules: ['MATCH,DIRECT']\n"), 0600); err != nil {
		t.Fatal(err)
	}
	engine.bundle = bin
	secretOverride = "test-local-only"
	p, err := freeLocalPort()
	if err != nil {
		t.Fatal(err)
	}
	if _, err = standaloneStart(false, false, uint32(p), ""); err != nil {
		t.Fatal(err)
	}
	defer stopStandaloneCore()
	if int(standaloneMixedPort()) != p {
		t.Fatal("port mismatch")
	}
	if err = standaloneReload(path); err != nil {
		t.Fatal(err)
	}
	s := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { w.WriteHeader(201) }))
	defer s.Close()
	for _, scheme := range []string{"http", "socks5"} {
		u, _ := url.Parse(fmt.Sprintf("%s://127.0.0.1:%d", scheme, p))
		c := http.Client{Transport: &http.Transport{Proxy: http.ProxyURL(u)}, Timeout: 4 * time.Second}
		r, e := c.Get(s.URL)
		if e != nil {
			t.Fatal(e)
		}
		r.Body.Close()
		if r.StatusCode != 201 {
			t.Fatal(r.Status)
		}
		t.Log(scheme, "OK")
	}
}

func TestConcurrentDefaultAndOverride(t *testing.T) {
	setupRenderTest(t)
	for _, tc := range []struct {
		body     string
		expected bool
	}{{"mode: rule", true}, {"tcp-concurrent: false", false}} {
		out, err := render([]byte(tc.body), 17890, "127.0.0.1:19090", "test", false, false)
		if err != nil {
			t.Fatal(err)
		}
		cfg, err := yamlMap(out)
		if err != nil || cfg["tcp-concurrent"] != tc.expected || cfg["unified-delay"] != true {
			t.Fatal("unexpected performance defaults")
		}
	}
}
