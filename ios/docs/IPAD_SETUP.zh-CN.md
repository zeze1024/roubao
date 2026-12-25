# 肉包 2.0 · iPadOS 26.7.4 傻瓜安装说明（Windows 用户）

本分支基于 `Turbo1123/roubao` 改造，目标设备：**iPad（iPadOS 26.7.4）**。
首次配置需要 Windows 电脑 + 数据线，配好之后拔掉线、关掉电脑，iPad 可以自己跑任务。

## 先说清楚三件事

1. **本项目是 iPhone 版移植到 iPad**：上游工程只写了 `TARGETED_DEVICE_FAMILY = 1`，本分支改为 `1,2`，并把界面提示改成设备中性；CoreDevice / 本机 VPN / DDI 在 iPadOS 上的完整真机验收尚未由上游做过，需要你的 iPad 实测。
2. **豆包会员扫码登录只能做「纯文字聊天副槽」**：豆包网页接口不支持图片输入和标准工具调用，而肉包驱动屏幕每一步都要传截图并要模型返回工具调用。所以驱动屏幕的主模型必须选支持「视觉 + 工具调用」的兼容接口（推荐火山方舟新用户免费额度，同一个 Key 还能调它托管的 DeepSeek）。设置里「豆包会员扫码」是独立聊天测试入口，不影响主模型。
3. **配对文件含设备私钥**：绝对不要发给别人、不要传到公开网盘、不要贴进 GitHub Issue。

## 第 1 步｜Windows 生成配对文件（只做一次）

1. Windows 先安装 **iTunes**（提供 Apple 移动设备驱动）。
2. iPad 用支持数据传输的 USB 线连 Windows，解锁，点「信任此电脑」，输入设备密码。
3. 下载免费开源 `idevice_pair` Windows 版：<https://github.com/jkcoxson/idevice_pair/releases/latest>
4. 打开工具 → 选你的 iPad → 选 **Remote pairing (RPPairing)** → 点 **Create** → 点 **Validate**，显示 **Works** 后再点 **Save to file…**，保存为 `pairingFile.plist`。
   - 不要选 Lockdown；普通 SideStore 配对文件不能用于本 App。
   - 生成时保持 iPad 解锁并停留在主屏幕。
5. 把 `pairingFile.plist` 传到 iPad 的「文件」App（可用隔空投送或数据线文件共享）。

## 第 2 步｜GitHub 免费编译出未签名 IPA

1. 打开本仓库 → **Actions** → 左侧 **Build unsigned iPad IPA (肉包 2.0)** → 右上 **Run workflow** → 点绿色 **Run workflow**。
2. 等约 10–20 分钟，构建完成后在本次运行页面底部 **Artifacts** 下载 `Roubao-2.0-iPad-unsigned`，解压得到 `Roubao-2.0-iPad-unsigned.ipa`。
3. 公开仓库的 macOS 构建机免费，不需要你有 Mac。若构建失败，把 Actions 报错日志发给我，我按报错修。

## 第 3 步｜Windows 免费签名并装进 iPad

1. Windows 下载安装 **Sideloadly**（免费）：<https://sideloadly.io/>
2. 把 `Roubao-2.0-iPad-unsigned.ipa` 拖进 Sideloadly，填你的**免费 Apple ID**，点 **Start**，按提示输入账号密码与设备密码。
3. iPad 上依次完成：
   - 设置 → 通用 → VPN 与设备管理 → 点你的 Apple ID → **信任**
   - 设置 → 隐私与安全性 → **开发者模式** → 开启并重启
   - App Store 安装免费的 **LocalDevVPN**
4. 打开肉包 → 设置 → 配对文件 → 导入第 1 步的 `pairingFile.plist`；设置 → 手机连接 → VPN 选 **LocalDevVPN** → 点「重新连接」，按提示启动 LocalDevVPN 并允许「本地网络」权限。
5. 首次联网会下载并挂载 Developer Disk Image（DDI），等状态显示「已连接」。

## 第 4 步｜配置模型（三种免费额度，按槽位选）

设置 → 模型配置：

| 槽位 | 服务商 | 去哪拿 Key | 填什么模型 |
|---|---|---|---|
| ① 主力（必须视觉+工具调用） | ① 豆包·火山方舟 | 火山引擎控制台 → 方舟 → API Key，新用户有免费额度 | 点「刷新」从列表选带 vision/工具能力的豆包 Seed 模型，如 `doubao-seed-2-1-pro-260915` |
| ② DeepSeek | ② DeepSeek（方舟同 Key） | 与 ① 同一个 Key | 从方舟模型列表选它托管的 DeepSeek 模型 |
| ③ 备用免费 | ③ 备用免费模型 | 硅基流动注册送免费额度 | 从 `/models` 列表选支持视觉与工具调用的模型 |
| 副槽（仅聊天） | 设置 → 豆包会员扫码 | 你的豆包会员账号 | 扫码登录后做纯文字问答测试 |

填完点「测试连接」，必须通过「图片输入与工具调用」双检；不过就换模型 ID。

## 第 5 步｜验收和 7 天续签

- 发送：**「打开计算器，清空后计算 23×17，读取结果。」** 预期 **391**。
- 拔掉 USB、关掉电脑，再跑一次；保持屏幕解锁、iPad 联网。
- 免费 Apple ID 签名 **7 天到期，数据不丢**。到期前用 Sideloadly 覆盖安装即可；也可在 iPad 上装 **SideStore** 用同一份配对文件自签续期（SideStore 路线依赖后台唤醒，同样需实测）。

## 常见问题

| 现象 | 处理 |
|---|---|
| idevice_pair 找不到 iPad | 确认已装 iTunes、解锁在主屏幕、点了「信任此电脑」 |
| Validate 不显示 Works | 重新 Create 一次，确认选的是 Remote pairing |
| 模型测试提示「没有返回工具调用」 | 该模型不支持 function calling 或视觉，换 ① 槽的豆包 Seed 模型 |
| 豆包会员聊天提示 710022004 | 触发人机验证，属非官方接口风险；等风控缓解或在豆包 App 内完成验证 |
| 提示 pairing invalid / expired | 按第 1 步重新生成配对文件并导入 |
| DDI 下载失败 | 检查 iPad 到下载源的网络，稍后重试 |

本分支沿用上游 iPhone 版 **AGPL-3.0** 许可；与豆包、字节跳动、Apple 均无官方关联。
