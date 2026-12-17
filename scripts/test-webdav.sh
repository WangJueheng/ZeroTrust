set -eu
mkdir -p app/build
swiftc -module-cache-path app/build/SwiftCache app/ClashX/General/Managers/WebDAVBackup.swift tests/main.swift -o app/build/test-dav
app/build/test-dav
