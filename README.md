# 拾遗

专用 Mac 剪贴板历史工具。打开后直接显示历史记录，可搜索和按类型筛选，左侧选择，右侧预览。

## 功能

- 自动记录文字、图片、文件、链接、邮箱、颜色及其他格式，复制时保留原格式。
- 搜索：支持字面匹配和中文拼音首字母（如“会议”可用 `hy` 搜到），命中处高亮。
- 按类型筛选；列表副信息显示类型、大小、来源应用和时间。
- 详情预览：文本、图片、颜色各有专用展示。单击右侧图片打开预览，拖动窗口边缘或四角调整大小，双指捏合缩放，放大后可拖动查看。双击放大或还原，按空格或 Esc 收起。
- 置顶：记录排在列表最前，不受保留天数清理。
- 贴屏：把图片记录悬浮在屏幕上，拖动图片可移动位置，拖动边缘或四角可等比例调整大小。指针放在图片上双指捏合或张开即可缩放，蓝框表示当前选中，缩放时短暂显示比例。双击恢复初始大小，Esc 关闭选中的贴图，右键菜单可调大小与透明度。
- 删除可撤销；粘贴时可选择纯文本。
- 设置：暂停记录、保留天数、自定义呼出与删除快捷键、明暗主题、清空历史。

## 使用

构建并运行：

```sh
bash build.sh          # 生成 build/拾遗.app 与 build/shiyi-<版本>.dmg
open build/拾遗.app     # 或拖入 /Applications 安装
```

- 开机自启动（macOS 13 及以上）：将拾遗安装到「应用程序」后，在「通用设置」中开启。默认关闭。开启后，登录 Mac 时拾遗在后台运行，可从菜单栏或用快捷键呼出。
- Option + Space：呼出或收起（可在设置中自定义快捷键）；Esc：收起。
- 自动粘贴需要授予辅助功能权限；未授权时只重新复制，不会自动粘贴。
- 默认保留 30 天，可选 7 天、15 天、30 天、90 天、半年、一年。
- 单次内容上限 20MB，历史总量上限 100MB。跳过来源应用主动标记为敏感或临时的内容。
- 文件历史只保留文件位置，不备份文件。原文件移动或删除后无法从历史恢复。

### 面板内快捷键

面板右下角的“快捷键”按钮（或 ⌘ /）可随时查看下表。

| 分组 | 操作 | 快捷键 |
|---|---|---|
| 导航 | 选择上一条 / 下一条 | ↑ ↓ |
| 导航 | 聚焦搜索 | ⌘ K |
| 导航 | 收起窗口 | Esc |
| 粘贴 | 粘贴选中内容 | ↵ |
| 粘贴 | 粘贴为纯文本 | ⌥ ↵ |
| 管理 | 置顶 / 取消置顶 | ⌘ P |
| 管理 | 贴屏图片 | ⇧ ⌘ P |
| 管理 | 删除选中记录 | ⌃ X（可在设置中自定义） |
| 管理 | 撤销删除 | ⌘ Z |

## 构建与发布

- 需要 macOS 12 或以上版本与 Apple Command Line Tools（`xcode-select --install`）。
- 版本号维护在仓库根目录的 `VERSION` 文件中（一行，如 `0.6.0`），构建时写入应用的 `Info.plist` 并作为 DMG 文件名的一部分。
- 签名：本机钥匙串中存在 `shiyi-dev` 代码签名证书时用它签名，否则回退为 ad-hoc 签名。用固定证书签名后，重新构建不需要重新授予辅助功能权限。
- 发布：推送 `v<版本>` 标签触发 GitHub Actions，校验标签与 `VERSION` 一致后构建，并创建 Release 上传 DMG。也可以在 Actions 页面手动运行。
- CI 签名需要在仓库的 Actions Secrets 中配置 `SHIYI_CERT_P12`（证书的 base64）和 `SHIYI_CERT_PASSWORD`；未配置时回退为 ad-hoc 签名。
- 应用标识为 `com.shiyi.launcher`。

## 运行时产生的文件

应用启动并使用后会在本机产生以下文件，全部可安全删除（删除即清空设置与历史）：

- `~/Library/Preferences/com.shiyi.launcher.plist`：历史与设置，包含以下键。
  - `clipboardItems`：历史记录。每条含内容数据、时间、来源和置顶状态。
  - `clipboardEnabled`：是否记录剪贴板。
  - `clipboardRetentionDays`：保留天数。
  - `toggleHotKey`：呼出快捷键。
  - `deleteHotKey`：删除快捷键，自定义后才出现。
  - `shiyi_theme_mode`：主题模式。
- `~/Library/Preferences/` 下的 `shiyi.*.tests.*.plist`：仅在运行 `bash test.sh` 后可能出现的小空壳文件，由系统 cfprefsd 重建，可直接删除。
- `~/Library/Caches/com.shiyi.launcher/`：系统缓存目录，由 macOS 自动管理。

贴屏状态只在内存中，不写入上述文件，应用退出后消失。

历史记录按固定字段读写，不做旧格式兼容。不要同时运行旧版本的应用，它写出的记录新版无法读取，表现为历史列表为空。

卸载应用后如需彻底清理：

```sh
rm ~/Library/Preferences/com.shiyi.launcher.plist
killall cfprefsd
```

## 目录结构

- `Sources/App/`：应用入口（`main.swift`）、主面板调度（`Launcher.swift`）、开发用截图流程（`PreviewCapture.swift`，仅 `--render-preview` 参数启动时执行）
- `Sources/Core/`：历史存储（`ClipboardStore.swift`）、快捷键（`HotKey.swift`）、主题与调色板（`Theme.swift`）
- `Sources/System/`：辅助功能权限与自动粘贴（`AutoPaste.swift`）
- `Sources/UI/`：通用控件（`Appearance.swift`）、矢量图标（`Icons.swift`）、分类栏、图片预览与文字识别、快捷键面板、贴屏窗口与右键菜单（`ImagePin.swift`）、设置窗口
- `Resources/`：应用图标（`logo.svg`）与菜单栏图标（`icon.svg`）
- `Tests/`：核心逻辑单元测试
- `.github/workflows/release.yml`：打标签或手动触发的构建发布流程
- `VERSION`：版本号

## 检查

```sh
bash test.sh
```
