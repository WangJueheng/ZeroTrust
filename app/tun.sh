#!/bin/sh
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
port=$1
stack=$2
parent=$3
flag=$4
source=$5
case "$stack" in system|mixed|gvisor) ;; *) exit 2;; esac
case "$port" in ''|*[!0-9]*) exit 2;; esac
[ "$port" -gt 0 ] && [ "$port" -le 65535 ] || exit 2
d=$(mktemp -d /private/tmp/MaxTun.XXXXXXXX)
cd "$d"
child=''
cleanup() {
 if [ -n "$child" ]; then kill -TERM "$child" 2>/dev/null || true; wait "$child" || true; fi
 cd /
 rm -rf "$d"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
cp "$source" core
echo '1242e5816e0a6d07459fe1f26d0c6ded8ed4b464cf120b818b9ef39c55f913c5  core' | shasum -a 256 -c - >/dev/null
chmod 700 core
cat >config.yaml <<CFG
mode: rule
allow-lan: false
ipv6: false
tun:
  enable: true
  auto-route: true
  auto-detect-interface: true
  stack: $stack
  route-exclude-address: [127.0.0.0/8]
proxies:
  - {name: local, type: socks5, server: 127.0.0.1, port: $port, udp: true}
rules: ["MATCH,local"]
CFG
[ -f "$flag" ] && kill -0 "$parent" || exit 1
./core -d "$d" -f "$d/config.yaml" >log 2>&1 &
child=$!
for i in 1 2 3 4 5 6 7 8; do
 grep -q 'Tun adapter listening' log && break
 kill -0 "$child" || exit 1
 sleep 1
done
grep -q 'Tun adapter listening' log || exit 1
while [ -f "$flag" ] && kill -0 "$parent" && kill -0 "$child"; do sleep 1; done
