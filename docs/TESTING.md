# 测试

## 本地回归

```sh
./script/test.sh
FHCPE_KEYCHAIN_SMOKE=1 ./script/test.sh
python3 -m unittest discover -s script -p 'test_*.py'
```

默认测试使用合成数据和本地模拟 CPE，不连接真实设备。钥匙串专项使用随机测试服务名，完成后删除，不读取用户保存的连接。

覆盖范围包括协议编解码、认证与续期、瞬断草稿保留与显式断开清理、重启 RPC、设置刷新、锁定互斥、DHCP 基础校验、设备图标身份、短信合并与已读状态、密码半角归一化、即时提醒及发布排除规则。

应用层测试使用隔离偏好设置和本地模拟 CPE，验证轮询 / 操作的单次静默续期、失败返回登录页，以及重启命令只发送一次并自动重连。窗口测试检查 DDNS 和端口映射编辑弹窗在 live→stale 后仍然存在，且草稿未被清空。

## 界面与性能

```sh
swift run UIRender render/light
swift run UIRender render/dark --dark
swift run UIRender render/narrow-en --lang=en --dark --size=860x560 --always-scrollbars
swift run UIRender --interactive-preview
```

渲染器复用与成品应用一致的 `DesktopShellView.makeWindow(size:)` 窗口工厂，并通过 `ScreenCaptureKit` 仅截取自身合成窗口，确保液态玻璃、原生红黄绿按钮与布局指标和成品 `.app` 保持一致；同时自动校验窗口尺寸、滚动视图边界与横向溢出。

`script/ui_matrix.sh` 是可选的真实鼠标验证，需要运行器的 macOS 辅助功能权限。授权不足会返回退出码 2，不能计作通过。只在明确选用连接参数时才进入真机路径。

文档图片从模拟渲染结果中选取，只提交 PNG；不要提交 `layout.json`、调试日志或真实桌面截图。

## 真机验证

探针通过 `CPE_HOST`、`CPE_USER`、`CPE_PASS` 环境变量获取临时连接参数，不能将真实密码写进源码或命令历史。`--keepalive-audit 360` 至少持续 6 分钟，只输出耗时与采样次数，不自动重新登录。

写入类专项必须明确选择，并在结束后读回或恢复。普通单元测试和截图生成不执行设备写入。

## 发布检查

```sh
python3 script/check_privacy.py --history
./script/build_dmg.sh
```

打包流程检查公开文件与 Git 历史、构建 arm64 Release、校验签名与架构，最后挂载 DMG 检查实际内容与 Applications 链接，并生成 SHA256SUMS。
