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

布局尺寸、窗口最小边界、各工作区零溢出与设置弹窗固定尺寸由 `Tests/FHCPECoreTests/DesktopAndDockModeTests.swift` 直接挂载真实 `DesktopShellView` 与 `DesktopSettingsSheet` 进行自动回归校验；界面视觉核验直接以本地构建出的 `build/FiberHomeCPEManager.app` 为准。

## 真机验证

探针通过 `CPE_HOST`、`CPE_USER`、`CPE_PASS` 环境变量获取临时连接参数，不能将真实密码写进源码或命令历史。`--keepalive-audit 360` 至少持续 6 分钟，只输出耗时与采样次数，不自动重新登录。

写入类专项必须明确选择，并在结束后读回或恢复。普通单元测试和截图生成不执行设备写入。

## 发布检查

```sh
python3 script/check_privacy.py --history
./script/build_dmg.sh
```

打包流程检查公开文件与 Git 历史、构建 arm64 Release、校验签名与架构，最后挂载 DMG 检查实际内容与 Applications 链接，并生成 SHA256SUMS。
