# 维护和发布

## 本地开发

- 从干净检出运行 `make verify`。首次构建后打开 `app/ClashX.xcworkspace`。ClashX 是历史模块名，Storyboard 和 Swift 绑定依赖它。安装包显示 ZeroTrust，应用标识为 `org.zerotrust.client`。
- `scripts/prepare.py` 从锁定的 Clash Verge Rev macOS 压缩包提取稳定内核，并恢复 8 个依赖归档和对应 podspec。下载文件缓存在根目录 `.build-cache/`，校验不符会停止。不要为通过构建直接接受新摘要。根目录 vendor 是生成目录，app/ClashX/Vendor 是受版本控制的源码。
- CocoaPods 使用 Gemfile.lock 和 app/Podfile.lock。Go 桥接库依赖由 go.mod 和 go.sum 管理。GeoIP 在缺失时从上游 latest 下载并核对同版摘要，因此不同日期的构建未必逐字节相同。每个版本记录实际使用的数据库摘要。不要将预编译内核、GeoIP、签名证书和个人配置放进 Git。
- 构建与测试面向原生 arm64。测试使用临时目录和本地回环地址。冒烟测试输出位于 app/build/previews。自动检查不涵盖真实订阅、管理员授权、外网速度或断网恢复。

## 定期检查

每月或上游发布重要修复时检查 Clash Verge Rev 稳定版、Mihomo、Go 和 CocoaPods 依赖。每次只升级一组依赖，单独提交并保留上个可用标签。应用自身可按设置检查上游稳定内核，仓库的内置版本需要手动更新。

1. 对照上游发布记录核实归档、架构和摘要，同时更新 scripts/assets.json、app/ClashX/goClash/verge.json、app/package.sh 中的版本及内核摘要。检查 app/ClashX/goClash/standalone.go 和 release_test.go 对 v2.6.0 的特殊处理。
2. 同步 Info.plist 的 coreVersion、AppDelegate.swift 中的自检期望值和文档。桥接库与实际转发内核分开维护。涉及 TUN 时检查 app/tun.sh 中的内核校验以及 SettingTabViewController.swift 固定的脚本摘要。勿跳过校验。
3. 运行 make verify。用无敏感内容的测试配置检查导入、节点切换、代理恢复、DNS 重载、双语和外观。TUN 另在可恢复环境验证。确认只升级内核时旧配置仍可加载。

## 发布步骤

1. 在新分支修改，更新 CHANGELOG.md、Xcode 的 CURRENT_PROJECT_VERSION、app/package.sh 的文件名和 scripts/smoke.sh 的镜像匹配规则。每次使用空的 app/dist 目录。版本以客户端迭代为准，例如下一版使用 r12。
2. 从干净检出运行 make verify，检查 git status、第三方许可、图标授权、签名状态及变更记录。仓库不含发布凭据，工作流不会上传安装包。
3. 合并后执行 `git tag -a r12 -m "ZeroTrust R12"`，按需推送 main 和新标签。将对应构建的 DMG、校验文件及必要的第三方源码和声明放在 GitHub Release。临时签名构建标为预览版，注明未公证。
4. 出现回归时先备份本地配置，从前一个标签构建或使用已验证的旧镜像。不要移动已发布的标签。

## 首次推送

在 GitHub 新建空仓库，不自动生成 README 或许可证。在本地仓库执行以下命令，替换 OWNER。首次可设为私有，核对发布材料后再决定可见性。

```sh
git remote add origin https://github.com/OWNER/ZeroTrust.git
git push -u origin main
git push origin r11
```

若从 Git bundle 恢复，先执行 `git clone ZeroTrust-r11.bundle ZeroTrust`，然后用 `git remote set-url origin https://github.com/OWNER/ZeroTrust.git` 替代上面的 add 命令。
