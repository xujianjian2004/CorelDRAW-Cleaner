<p align="center">
  <img src="public/logo.png" width="112" alt="CorelDRAW Cleaner">
</p>

<h1 align="center">CorelDRAW 安装与卸载清理工具</h1>

<p align="center">
  WOSAI STUDIO@穿山阅海 ·
  <a href="https://github.com/xujianjian2004/CorelDRAW-Cleaner/releases">下载</a> ·
  MIT License
</p>

基于 **Corel 官方知识库** 整理的 Windows 工具，覆盖 X3 ~ 2026 全系列的彻底卸载、残留清理与安装失败修复。

## 下载

到 [Releases](https://github.com/xujianjian2004/CorelDRAW-Cleaner/releases) 下载任意一种：

| 文件 | 说明 |
|---|---|
| `CorelDRAW-Cleaner.exe` | 单文件双击运行，内置 UAC 提权清单，自动请求管理员权限（无需 `.cmd` 启动器） |
| `CorelDRAW-Cleaner-v*.zip` | 便携包：`.ps1` + `以管理员身份运行.cmd` + `README.md` + `LICENSE`，源码完全可见，适合不信任 exe 的用户 |
| `SHA256SUMS.txt` | 校验值，用 `certutil -hashfile <文件> SHA256` 比对 |

exe 由 **PS2EXE** 编译，**脚本以明文内嵌**（`CorelDRAW-Cleaner.exe -extract:out.ps1` 可还原），不是加密壳；未做代码签名，首次运行可能出现 SmartScreen「未知发布者」，选择「更多信息 → 仍要运行」即可。

> 命令行参数在 exe 下同样可用，例如 `CorelDRAW-Cleaner.exe -Mode Full -Version 2026 -DryRun`。

## 四步彻底卸载法（与工具功能对应）

| 步骤 | 官方要求 | 工具对应功能 |
|---|---|---|
| 1 | 卸载主程序：CorelDRAW Graphics Suite、Corel Graphics - Windows Shell Extension、Ghostscript 等 | 主菜单 **1**（一键清理）；按官方顺序：Shell 扩展 → Ghostscript → 主程序 → 其它组件 |
| 2 | 删除残留文件夹：`C:\Program Files\Corel\`、`C:\ProgramData\Corel\`、`%APPDATA%\Corel\`、`%LOCALAPPDATA%\Corel\` | 主菜单 **1** / **3**；另含 Documents\Corel、Public 文档、任意盘符的自定义安装目录、ICA 日志 |
| 3 | 全盘搜索并删除所有 "Corel" 相关文件；无法删除的用工具处理 | 主菜单 **1** 自动包含；仍占用的文件**安排重启后删除**（无需第三方粉碎工具） |
| 4 | 清理注册表残留，操作前先备份 | 主菜单 **1** / **3** 与卸载前都会先备份；删除前导出注册表分支到 `Backup\<时间戳>\` |

> **注意**：步骤 3 的全盘扫描在标准模式下只匹配**名称含 "CorelDRAW"** 的文件/文件夹（版本号级别的精确匹配在已知 Corel 目录内完成），避免误删 CorelCAD / Paint Shop Pro 等其它 Corel 产品；彻底模式（`-Aggressive`）才匹配所有 "Corel" 名称。标准模式还会自动跳过 `\Adobe\`、`\Autodesk\` 等第三方软件目录。

## 文件

| 文件 | 说明 |
|---|---|
| `以管理员身份运行.cmd` | 双击运行，自动请求管理员权限，中文交互菜单 |
| `CorelDRAW-Cleaner.ps1` | 主程序（PowerShell 5.1+），支持命令行参数 |
| `build\Build-Release.ps1` | 构建脚本：编译 exe + 打 zip + 生成 SHA256SUMS（本地/CI 共用） |
| `.github\workflows\release.yml` | 推 `v*` tag 自动构建并发布 Release |
| `public\` | 图标与品牌素材：`icon.ico`（exe 图标）、`logo.*`、QQ 群/微信二维码 |
| `LICENSE` | MIT 许可证 |
| `Backup\` | 注册表备份目录（运行后生成） |
| `CorelDRAW-Cleaner-YYYYMMDD.log` | 操作日志 |

## 快速开始

1. 关闭所有 Corel 程序（CorelDRAW、Photo-Paint、Corel Font Manager 等）。
2. 双击 `以管理员身份运行.cmd`（只会出现一个蓝色 PowerShell 窗口）。
3. 若检测到**多个 CorelDRAW 版本**，会先让你选目标版本（只装一个版本则直接跳过这步）。
4. 直接按回车选择 **1. 一键清理**（推荐）：自动完成扫描 → 备份 → 卸载 → 删残留 → 全盘搜索 → 清注册表。
5. 完成后**重启电脑**，再运行一次「2. 扫描一下」确认无残留。
6. 若 CorelDRAW 已经卸载、只想清残留，选 **3**；重装前清理和报错排错在 **4. 高级选项**里（只有 2 项）；想换版本选 **5. 切换版本**（仅多版本共存时出现）。

> 主菜单只有 4 个常用选项（多版本时多一个「切换版本」），高级选项只有 2 项，普通用户直接选 1 即可。进阶用法请用命令行参数（见下）。

## 多版本共存：只卸载其中一个版本

工具支持**只处理某一个版本**，其它版本的卸载项、安装目录、注册表键都保持不动。

| 方式 | 操作 |
|---|---|
| 交互菜单 | 启动时按检测结果选序号；之后可随时用主菜单 **5. 切换版本** 更换，菜单顶部会显示「目标版本」 |
| 命令行 | `CorelDRAW-Cleaner.exe -Mode Full -Version 2022`（也接受 `24.0` / `X8` 写法） |
| 不指定版本 | `-Version all`（默认）：所有版本的 CorelDRAW 一起卸载，并处理 Shell 扩展 / 更新管理器等共享组件 |

**执行前的判断依据**：`-Mode Scan -Version 2022` 的扫描报告里，带 `*` 的行就是本次会被处理的目标，确认无误再执行。

需要注意三点：

1. **共享组件只在「全部版本」时才处理**。指定单一版本时，Shell 扩展、Ghostscript、Corel Update Manager、VSTA 不会被选中（避免破坏其它版本依赖）。如果这是最后一个版本，建议卸完再用默认的「全部版本」清一次。
2. **不要加 `-Aggressive`**：彻底模式会忽略版本过滤，把所有 Corel 残留一起删。
3. **公共目录可能残留**：`Program Files\Corel\Shared`、`Corel\CUH` 这类无版本号的目录不会在单版本模式下去动，属于预期行为。

## 命令行用法

```powershell
# 交互菜单
powershell.exe -ExecutionPolicy Bypass -File .\CorelDRAW-Cleaner.ps1

# 一键清理（含步骤 1/2/3/4）
powershell.exe -ExecutionPolicy Bypass -File .\CorelDRAW-Cleaner.ps1 -Mode Full -Version 2026

# 预演（只打印不改动，强烈建议先跑一次）
powershell.exe -ExecutionPolicy Bypass -File .\CorelDRAW-Cleaner.ps1 -Mode Full -Version 2026 -DryRun

# 单独执行步骤 3：全盘搜索并清理 Corel 文件
powershell.exe -ExecutionPolicy Bypass -File .\CorelDRAW-Cleaner.ps1 -Mode DeepScan

# 安装前预清理
powershell.exe -ExecutionPolicy Bypass -File .\CorelDRAW-Cleaner.ps1 -Mode PreInstall

# VC++ 运行库排错（非常规卸载步骤，见下节）
powershell.exe -ExecutionPolicy Bypass -File .\CorelDRAW-Cleaner.ps1 -Mode VCRedist
```

### 参数

| 参数 | 取值 | 说明 |
|---|---|---|
| `-Mode` | `Menu`(默认) / `Scan` / `Backup` / `Uninstall` / `Clean` / `Full` / `PreInstall` / `DeepScan` / `VCRedist` | 运行模式 |
| `-Version` | `all`(默认) 或 `13.0`/`X3`/`2017`/`24.0`/`2022`/`27.0` 等 | 版本过滤；交互菜单会在多版本共存时自动询问 |
| `-Aggressive` | 开关 | 彻底模式：匹配所有 Corel 残留（**会影响其它 Corel 产品**） |
| `-DeepScan` | 开关 | 在一键清理中强制执行步骤 3 全盘搜索 |
| `-DryRun` | 开关 | 预演模式，不实际删除 |
| `-AutoConfirm` | 开关 | 跳过所有确认提示 |
| `-BackupPath` | 路径 | 自定义注册表备份目录 |
| `-SkipBackup` | 开关 | 跳过自动备份（不推荐） |

## 从源码构建 exe / 便携包

需要 PowerShell 5.1+ 与 `ps2exe` 模块（缺失时构建脚本会自动从 PSGallery 安装）。

```powershell
# 一次产出 dist\CorelDRAW-Cleaner.exe + dist\CorelDRAW-Cleaner-v1.2.1.zip + dist\SHA256SUMS.txt
powershell -ExecutionPolicy Bypass -File .\build\Build-Release.ps1 -Version 1.2.1

# 只打便携包（不编译 exe）
powershell -ExecutionPolicy Bypass -File .\build\Build-Release.ps1 -Version 1.2.1 -NoExe
```

**发版流程**：改好代码 → `git tag v1.2.1` → `git push origin v1.2.1`，GitHub Actions（`windows-latest`）会自动编译 exe、打包 zip、生成校验值并创建 Release（三个附件）。也可在 Actions 页面手动 `Run workflow` 只构建不发布。

> 构建脚本会校验脚本内的 `$script:ToolVersion` 与 `-Version` 参数是否一致（它同时决定启动横幅、日志头与 exe 文件属性），不一致直接报错，避免版本信息互相矛盾。

## 关于 Visual C++ 2017 运行库（检索复核结论）

**Corel 官方标准卸载文档并未要求卸载 VC++ 运行库。** 官方列出的额外组件只有 Shell Extension、Ghostscript、VSTA（Technical 版还有 XVL）。

VC++ 出现在以下两种**特定场景**：

1. **Corel KB 131017**（"Entry Point Not Found / DLL-MSVCP 损坏" 修复）：仅在出现该报错时才执行——完全卸载 CorelDRAW → 卸载 `Microsoft Visual C++ Redistributable (x64)` 和 `(x86)` → 重启 → DISM/SFC 修复系统文件 → **重新安装最新版 VC++ 运行库** → 重装 CorelDRAW。注意官方明确要求**装回去**。
2. 第三方教程解决 "another version is already installed" 安装报错时才会建议卸载 VC++ 2015/2017 x86+x64，**不是 Corel 官方标准步骤**。

⚠️ **VC++ 运行库是系统共享组件**，卸载后游戏、办公软件等大量程序可能无法启动。因此工具把它做成**独立的排错模式（主菜单 4 → 高级选项 2 / `-Mode VCRedist`）**，绝不默认执行。该模式会：
- 检测所有已安装的 VC++ Redistributable（年份/架构/GUID）
- 经二次确认后卸载，并自动先备份注册表
- 可选执行 `DISM /Online /Cleanup-Image /RestoreHealth` 与 `sfc /scannow`
- 结束时给出微软官方下载链接，提醒必须装回

## 安全设计

- **单窗口**：启动器只负责提权并立即退出，不会留下额外的 cmd 黑窗口，也不会出现乱码。
- **备份优先**：删除前导出 `HKLM/HKCU\SOFTWARE\Corel` 与 Uninstall 分支到 `Backup\<时间戳>\`，可双击 `.reg` 恢复。
- **标准 vs 彻底**：标准模式只处理匹配版本的残留，保留 CUH/DIM/PCU 等共享键；彻底模式会删除全部 Corel 内容，影响其它 Corel 产品。
- **预演模式**：`-DryRun` 只打印不执行。
- **顺序正确**：Shell Extension → Ghostscript → 主程序 → 其它组件。
- **按版本精确匹配**：支持 `27` 这种短版本目录名（新版 Corel 常在 `...\CorelDRAW Graphics Suite\27\`）。
- **多版本定向处理**：指定版本时，卸载、残留目录、注册表都只针对该版本，其它版本的安装与配置不受影响（共享组件除外，见上）。
- **自动去重**：`{GUID}` 与 `_{GUID}` 重复卸载项合并。
- **任意盘符**：读取 `InstallLocation`/`DisplayIcon`/卸载命令推导真实安装路径，并枚举所有固定磁盘的常见 Corel 位置。
- **占用文件处理**：取得所有权 + 授权管理员后重试；仍失败则通过 `MoveFileEx` 安排重启后删除。
- **全盘搜索的速度与安全**：只扫描各盘根目录、`Program Files`、`ProgramData`、`Users`、AppData、文档与临时目录（有限深度），不遍历整个 Windows 目录；并自动排除工具自身目录、回收站，以及标准模式下 Adobe/Autodesk 等第三方软件目录（它们自带 CorelDRAW 格式插件，删除会损坏对方）。实测 4 个固定盘约 30 秒，结果按路径去重。

## 版本对照表

| 内部版本 | 年份/代号 | 内部版本 | 年份/代号 |
|---|---|---|---|
| 13.0 | X3 | 20.0 | 2018 |
| 14.0 | X4 | 21.0 | 2019 |
| 15.0 | X5 | 22.0 | 2020 |
| 16.0 | X6 | 23.0 | 2021 |
| 17.0 | X7 | 24.0 | 2022 |
| 18.0 | X8 | 24.3 | 2023 |
| 19.0 | 2017 | 25.0 | 2024 |
| — | — | 26.0 | 2025 |
| — | — | 27.0 | 2026 |

## 参考来源

- Corel KB 128900 / 131018 — 2022 / 2024-2025 手动卸载（组件顺序、残留位置）
- Corel KB 128152 / 128017 / 128806 / 128022 — 2017 / 2019 / Technical Suite / 旧版卸载
- Corel KB 131017 — Entry Point Not Found (DLL/MSVCP Corruption)：VC++ 排错流程
- CorelDRAW 官方用户指南 — "Uninstall CorelDRAW Graphics Suite"
- Microsoft Learn — Redistributing Visual C++ Files

## 交流与反馈

遇到清理不干净、误删、提权失败等问题，欢迎来群里反馈（附上日志 `CorelDRAW-Cleaner-YYYYMMDD.log` 会更快定位）。

<p align="center">
  <img src="public/QQ群.webp" width="290" alt="QQ 群：穿山阅海 AI 交流群 981188085">
  &nbsp;&nbsp;&nbsp;
  <img src="public/微信号.webp" width="290" alt="微信搜一搜：穿山阅海">
</p>

<p align="center">
  QQ 群：穿山阅海 AI 交流群 · 981188085 &nbsp;|&nbsp; 微信搜一搜：穿山阅海
</p>

## 许可证

[MIT](LICENSE) © 2026 WOSAI STUDIO

> 删除这些文件和注册表项可能影响其它 Corel 产品；卸载 VC++ 运行库会影响大量其它软件。请根据实际场景选择模式，并在操作前做好备份。
