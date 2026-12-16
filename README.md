# ZeroTrust

面向 Apple Silicon 的 macOS 菜单栏代理客户端。原生 AppKit 界面，使用独立的 Mihomo 内核，支持简体中文和英语。

**R11 · 开发预览版**　|　macOS 13+　|　内置 Mihomo v1.19.35　|　[更新记录](CHANGELOG.md) · [维护手册](docs/MAINTENANCE.md) · [来源与许可](docs/THIRD_PARTY.md)

本项目基于 ClashX v1.140.0 独立维护。与上游项目及同名商业服务没有隶属关系。

## 界面

| 通用 | 网络与外观 |
| --- | --- |
| ![通用设置](docs/images/Pane0Dark.png) | ![网络与外观](docs/images/Pane1Light.png) |
| **DNS 与隧道** | **关于** |
| ![DNS 与隧道](docs/images/Pane2Dark.png) | ![关于](docs/images/Pane3Light.png) |

预览使用演示数据。界面中显示的内核版本会随内核升级变化，客户端版本以 Git 标签为准。

## 开始使用

1. 使用自行构建的 DMG，或从本仓库 Releases 获取维护者发布的安装包。校验 SHA-256 后，将 ZeroTrust.app 拖入 Applications。当前构建为本地临时签名，未经 Apple 公证。
2. 退出旧客户端，在「设置 → DNS 与隧道 → 管理 → 配置」点击当前配置名，选择「导入配置」。支持本地 `.yaml` 和 `.yml`。示例配置不含代理节点。
3. 从菜单栏云朵打开当前配置的节点列表，选择节点或测速。开启系统代理后云朵上的斜杠消失。正常退出可恢复之前的系统代理。
4. 「网络与外观」可切换代理模式、复制终端命令或检查网站响应。检测由用户手动触发，响应码无法证明账号权限或地区可用性。

R11 独立使用 `~/.config/zerotrust/`，不会迁移旧目录。请勿提交个人配置、订阅地址、API 密钥或连接日志。TUN 为实验性 IPv4 功能，会更改路由并请求管理员授权，使用前断开其他 VPN，切换网络前停止 TUN。

## 从源码构建

在 Apple Silicon Mac 上完成 Xcode 首次启动设置。准备 Go、Python 3、Ruby 和 Bundler 2.6.9。可用以下命令准备工具并在仓库根目录构建。

```sh
brew install go ruby
export PATH="$(brew --prefix ruby)/bin:$PATH"
gem install bundler -v 2.6.9 --no-document
make verify
```

首次构建需要联网。单独执行 `make build` 生成 `app/dist/*.dmg` 和摘要，`make test` 运行 Go 测试，`make smoke` 在构建后只读挂载镜像并检查中英文界面。完整流程见[维护手册](docs/MAINTENANCE.md)。

## 代码导航

- [AppKit 与菜单](app/ClashX/AppDelegate.swift) · [设置页](app/ClashX/ViewControllers/Settings) · [配置管理](app/ClashX/General/Managers)
- [内核生命周期及更新](app/ClashX/goClash/standalone.go) · [内核测试](app/ClashX/goClash) · [TUN 脚本](app/tun.sh)
- [依赖清单](scripts/assets.json) · [打包脚本](app/package.sh) · [贡献指南](CONTRIBUTING.md) · [安全报告](SECURITY.md)

保留上游 [GNU AGPL v3 许可证](LICENSE)及原始版权声明。第三方组件和图标的许可范围请单独核对。
