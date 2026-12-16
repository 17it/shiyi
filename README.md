# 拾遗

专用 Mac 剪贴板历史工具。打开后直接显示历史记录，可搜索和按类型筛选，左侧选择，右侧预览。

## 使用

构建并运行：

```sh
bash build.sh          # 生成 build/拾遗.app 与 build/shiyi-<版本>.dmg
open build/拾遗.app     # 或拖入 /Applications 安装
```

版本号维护在仓库根目录的 `VERSION` 文件中（一行，如 `0.1.0`），构建时自动写入应用的 `Info.plist` 并作为 DMG 文件名的一部分。发新版本时改 `VERSION` 再重新构建即可。

- Option + Space：呼出或收起（可在设置中自定义快捷键）；Esc：收起。
- Control + X：删除选中的记录（可在设置中自定义）。
- 上下箭头选择，回车或双击自动粘贴到当前应用（需授予辅助功能权限；未授权时仅重新复制）。
- 支持文字、图片、文件、链接、邮箱、颜色及其他格式，复制时保留原格式。
- 右上角或菜单栏打开设置，可暂停记录、调整保留天数、自定义呼出快捷键、清空历史。
- 默认保留 30 天，可选 7 天、15 天、30 天、90 天、半年、一年。设置和历史只保存在本机，重启后保留。

文件历史保留文件位置，不备份文件。原文件移动或删除后无法从历史恢复。其他格式可保存和重新复制，但不保证提供专用预览。单次内容上限 20MB，历史总量上限 100MB。跳过来源应用主动标记为敏感或临时的内容。

## 构建要求

- macOS + Apple Command Line Tools（`xcode-select --install`）。
- 当前生成本机可运行的版本，未作跨电脑分发签名。
- 应用标识为 `com.shiyi.launcher`。

## 运行时产生的文件

应用启动并使用后会在本机产生以下文件，全部可安全删除（删除即清空设置与历史）：

- `~/Library/Preferences/com.shiyi.launcher.plist`：剪贴板历史与全部设置（保留天数、快捷键、主题等）的主体数据。
- `~/Library/Preferences/` 下的 `shiyi.*.tests.*.plist`：仅在运行 `bash test.sh` 后可能出现的小空壳文件，由系统 cfprefsd 重建，可直接删除。
- `~/Library/Caches/com.shiyi.launcher/`：系统缓存目录，由 macOS 自动管理。

卸载应用后如需彻底清理：

```sh
rm ~/Library/Preferences/com.shiyi.launcher.plist
killall cfprefsd
```

## 目录结构

- `Sources/App/`：应用入口（`main.swift`）与主面板调度（`Launcher.swift`）
- `Sources/Core/`：剪贴板历史存储（`ClipboardStore.swift`）与全局快捷键（`HotKey.swift`）
- `Sources/System/`：辅助功能权限与自动粘贴（`AutoPaste.swift`）
- `Sources/UI/`：界面样式组件（`Appearance.swift`、`Icons.swift`、`FilterPopover.swift`）与设置窗口（`SettingsWindow.swift`）
- `Resources/`：应用图标（`logo.svg`）与菜单栏图标（`icon.svg`）
- `Tests/`：核心逻辑单元测试
- `VERSION`：版本号，`build.sh` 读取后写入 Info.plist 并用于 DMG 命名

## 检查

```sh
bash test.sh
```
