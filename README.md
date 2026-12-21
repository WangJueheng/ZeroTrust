# NetTrust

面向 Apple Silicon 的 macOS 菜单栏代理客户端。原生 AppKit 界面，使用独立的 Mihomo 内核，支持简体中文和英语。

**R17 · 开发预览版**　|　macOS 13+　|　内置 Mihomo v1.19.35　|　[更新记录](CHANGELOG.md) · [维护手册](docs/MAINTENANCE.md) · [来源与许可](docs/THIRD_PARTY.md)

本项目基于 ClashX v1.140.0 独立维护。与上游项目及同名商业服务没有隶属关系。

## 界面

| 通用 | 设置 |
| --- | --- |
| ![通用设置](docs/images/Pane0Dark.png) | ![设置](docs/images/Pane1Light.png) |
| **网络** | **关于** |
| ![网络](docs/images/Pane2Dark.png) | ![关于](docs/images/Pane3Light.png) |

预览使用演示数据。界面中显示的内核版本会随内核升级变化，客户端版本以 Git 标签为准。

## 开始使用

1. 使用自行构建的 DMG，或从本仓库 Releases 获取维护者发布的安装包。校验 SHA-256 后，将 NetTrust.app 拖入 Applications。当前构建为本地临时签名，未经 Apple 公证。
2. 退出旧客户端，在「设置 → 网络 → 管理 → 配置」点击当前配置名，选择「导入配置」。支持本地 `.yaml` 和 `.yml`。示例配置不含代理节点。
3. 从菜单栏云朵打开当前配置的节点列表，选择节点或测速。开启系统代理后云朵上的斜杠消失。正常退出可恢复之前的系统代理。
4. 「设置」可切换代理模式、复制终端命令或检查网站响应。检测由用户手动触发，响应码无法证明账号权限或地区可用性。

R17 独立使用 `~/.config/zerotrust/`，不会迁移旧目录。请勿提交个人配置、订阅地址、API 密钥或连接日志。TUN 为实验性 IPv4 功能，会更改路由并请求管理员授权，使用前断开其他 VPN，切换网络前停止 TUN。

## 从源码构建

在 Apple Silicon Mac 上完成 Xcode 26 或更新版本的首次启动设置。准备 Go、Python 3、Ruby 和 Bundler 2.6.9。可用以下命令准备工具并在仓库根目录构建。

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

## 坚果云 WebDAV

在第二个标签「设置 → WebDAV → 配置」输入坚果云邮箱和单独生成的第三方应用密码。点击「验证并保存」会检查或创建 `https://dav.jianguoyun.com/dav/ZeroTrust/`，验证通过后将凭据存入 macOS 钥匙串。账号名和开关状态也会存入本机偏好设置。[坚果云应用密码说明](https://help.jianguoyun.com/?p=5677)

- 验证成功后再次打开配置，邮箱和掩码密码会自动回填。更换邮箱会清空密码框。蓝点表示最近一次验证或上传成功，灰点表示尚未连通或检查失败。启动时和运行期间每两分钟检查一次。
- R13 首次使用及从 R12 升级均默认手动。点击「立即备份」可批量覆盖。开启「自动」后会立即扫描，此后每两分钟及订阅更新后按内容摘要上传新增或变更文件。如需恢复云端误删的文件，请手动备份。
- 仅扫描 `~/.config/zerotrust/` 顶层非空的可见 YAML 普通文件，跳过符号链接、子目录及隐藏文件。同名优先 .yaml。
- 两种扩展名统一存为 `名称.yaml`，同名 PUT 覆盖。云端保留可读取的原始 YAML，可能包含节点凭据和令牌，请勿共享该目录。应用没有额外加密文件。
- 单向备份，无双向同步或删除传播。失败时查看 WebDAV 状态并手动重试。恢复时从坚果云下载文件并在「网络 → 管理 → 配置」重新导入。断开账号不会删除云端文件。
- 本地模拟回归可运行 `bash scripts/test-webdav.sh`，不访问外网。实际部署需用自己的测试账号确认服务器读写权限及覆盖结果。

## 系统代理与图标

在「设置 → 系统代理 → 本次运行授权」点击「授权」。代理开关复用本次运行的网络设置会话。「恢复并撤销」先恢复代理，再释放授权。应用不会保存管理员密码。系统可能重新要求验证，尤其是在退出或权限过期后。TUN 独立授权。

运行中的 Dock 图标跟随外观设置。支持 Icon Composer 的系统可在未启动时按系统图标外观选择深浅版本，旧系统的图标回退行为尚未实测。菜单栏开关需要先在设置中取得本次运行授权，授权不可用时在原菜单内提示，不自动跳转。

在「设置 → 界面 → 网速排列」选择上下排列或左右并排。未授权时，开关在菜单内提示授权。TUN 启动时检查新建的 198.18 网段 utun 及两个 IPv4 目标的路由，路由检查不代表互联网可达。
