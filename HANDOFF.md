# 进度与交接

长期目标、优先级和当前待办见 [ROADMAP.md](ROADMAP.md)；验证方法见 [RUNTIME-REGRESSION.md](RUNTIME-REGRESSION.md)。实时发布状态以 `git log`、CI 运行记录与 GHCR 为准。

## 2026-11-30：定向回归 PR 检查

- 新增[独立工作流](.github/workflows/check-patch-regressions.yml)，在目标为 `main` 的 PR 改动 SiYuan 补丁、本工作流或[执行脚本](scripts/test-patch-regressions.sh)时触发，也可手动运行。仅有 `contents: read`，不保留 checkout 凭据，不使用发布或部署流程。
- 执行脚本固定上游 `v3.8.12` / `c901a60`，按现行 Docker 及上游预演的顺序逐项应用 7 个补丁。用 Node.js 24、上游声明的 pnpm 12.6.0 和冻结锁文件运行无头套件；安装跳过依赖构建脚本。重基线时同步更新上游 tag 和 commit。
- 本地从全新克隆执行完整脚本：Node.js `24.22.3`，43/43 无头回归通过；仓库脚本测试 30/30，Bash 语法、YAML 解析、触发规则、补丁顺序和非镜像路径分类均核对通过。`PATCH_REVISION=8` 不变；未提交、未推送，GitHub Actions runner 首跑仍待验证。

## p8 发布与生产验收结果

- 2026-11-29 14:38 UTC 回读：[版本闸门](https://github.com/LeonhardtHUST/siyuan-patch/actions/runs/46261881300)、[双架构发布](https://github.com/LeonhardtHUST/siyuan-patch/actions/runs/46262106612)均成功；发布源 `1abf72c`。
- GHCR `ghcr.io/leonhardthust/siyuan:v3.8.12-p8`：OCI index `sha256:430c0d5bd6c2c48a424ac836f7803d39a7bb4803af3f057d2b60a2c1a8cbb488`；`latest` 与 p8 同一摘要。
  - `linux/amd64` manifest `sha256:65e7583fdc758db8761031846c95ed7884ed0d065a51bec79c9450c403889e3c`，已核对 tag、上游版本、完整 revision、补丁号。
  - `linux/arm64` manifest `sha256:ed8a79d1b2f8b098ee2118a1437c064ff48dcd570aa450c21cb122be0e64d78a`，已核对 tag、上游版本、完整 revision、补丁号。
- [生产部署记录](https://github.com/LeonhardtHUST/config/actions/runs/46265478324)验证实际运行镜像是 `ghcr.io/leonhardthust/siyuan:v3.8.12-p8`，版本 API 返回 `3.8.12`。由已授权的部署流程切换。部署日志于 13:04:26 UTC 确认健康。本机轮询在派发后遇 GitHub API EOF；已回读原运行补齐凭证，未重新派发。

## p8 部署后图片预取复测

- 2026-11-29 14:44 UTC：在原 p7 隔离容器上验证 p8 未改动的预取补丁。375 段合成文档、10 张本地 PNG、模拟 1.5 Mbps / 150 ms RTT；默认关闭、命中、前台取消各复做 3 次。
- 默认关闭：0 个投机图片请求；开启：每段 8 个串行、不同 URL；前台动态加载取消正在进行的图片 Fetch，未继续发队列。实际图片渲染和 CDP 请求、响应均有回读。
- `off` 每轮图片响应传输字节（CDP encodedDataLength，不含请求开销/全页面流量）：498770, 498770, 498770 B；正文入 DOM 等待中位数 370 ms。
- `limit` 每轮图片响应传输字节（CDP encodedDataLength，不含请求开销/全页面流量）：502402, 502402, 502402 B；正文入 DOM 等待中位数 129 ms。
- `cancel` 每轮图片响应传输字节（CDP encodedDataLength，不含请求开销/全页面流量）：498770, 498770, 498770 B；正文入 DOM 等待中位数 127 ms。
- 本轮仅覆盖该夹具，并非 8 MiB/8 秒上限或所有缓存条件；[原始汇总](.scratch/p8-followup/image-summary.json)。
- CI 候选：在 v3.8.12 已打补丁源码上，PDF 属性、内容预取、索引请求和启动诊断的[定向套件](.scratch/p8-followup/ci-candidate.log)已通过。尚未修改或推送 CI 工作流。

## 2026-11-29：p8 生产部署已授权，等待镜像验收

- 用户授权部署目标 `ghcr.io/leonhardthust/siyuan:v3.8.12-p8`。生产侧最近一次成功的 [deploy-siyuan](https://github.com/LeonhardtHUST/config/actions/runs/46245183437) 表明当时仍是 p7，决策为跳过；截至 12:39 UTC，p8 两架构仍在构建，尚未发起部署。
- 本机[部署等待任务](.scratch/p8-release/deploy-after-release.py)已启动（[日志](.scratch/p8-release/deploy.log)），仅在远端发布成功并重新核对 GHCR 双架构身份后，才向现有 `config/deploy-siyuan@master` 派发一次，指定完整 tag 且 `force=false`。若自动部署已通过健康检查，不重复执行；若检测到更新版本或未明的生产状态，停止而不降级。
- 成功验收要求日志同时确认运行镜像完整 tag 与 `/api/system/version` 返回 `3.8.12`。发生失败时回读既有回滚结果，不自动重试。任务板 `task-5` 依赖 `task-4`。
- 已启动[部署后续任务](.scratch/p8-followup/run-after-deploy.sh)（[进度日志](.scratch/p8-followup/progress.log)）：有双架构与生产健康凭证才写回两份交接文档，随后在本地隔离环境重复三轮十图弱网测试，通过后试跑待接入 CI 的定向套件。准备期间单轮夹具试跑通过，未访问生产文档。任务板 `task-6` 依赖 `task-5`。

## 2026-11-29：恢复 p8 发布流程

- Actions 恢复后，旧提交 `7d9afe8` 的 push 检查未补跑。纯文档 [PR #6](https://github.com/LeonhardtHUST/siyuan-patch/pull/6) 通过 [PR 检查](https://github.com/LeonhardtHUST/siyuan-patch/actions/runs/46261799873) 后合并，不改补丁、工作流或 `PATCH_REVISION=8`。新 `main` 为 `1abf72cc2385b5319e53b203cdd873f95daa1f1a`，同一 SHA 的 [push 版本闸门](https://github.com/LeonhardtHUST/siyuan-patch/actions/runs/46261881300) 已成功。
- 已从 `main` 派发 [release-docker 46262106612](https://github.com/LeonhardtHUST/siyuan-patch/actions/runs/46262106612)，输入 `v3.8.12-p8`，核对 head SHA 匹配。准备阶段成功；截至 12:31 UTC，amd64/arm64 正在构建，尚未验收 GHCR。没有手动部署生产。
- 本机已启动 [watch.sh](.scratch/p8-release/watch.sh) 跟踪固定运行号。仅在远端发布及两个构建任务成功后，[verify.py](.scratch/p8-release/verify.py) 才匿名读 GHCR：确认两个 Linux 平台与各自配置里的 tag、版本、完整 commit 和补丁号，并比对 `latest` 的 index digest。结果写入本机 `.scratch/p8-release/registry-verification.json`（成功才生成）；任务板 `task-4` 在完成核对后关闭。

## 2026-11-29：p8 已合并，发布被 GitHub Actions 阻塞

- 用户已授权提交、推独立分支、开 PR、跟进 CI、合并和发布。提交 `ca0f9ef` 已推送至 `fix/p8-typst-pdf-export`，[PR #5](https://github.com/LeonhardtHUST/siyuan-patch/pull/5) 已 squash 合并到 `main`，SHA `7d9afe80bbdc69ac1538c11a924cbc33427b339d`。合并后回读确认其文件树与验收过的候选完全一致，本地 `main` 已快进。
- GitHub 没有生成 PR Actions 检查，仓库也未配置必需 PR 检查。本地在 GitHub 生成的 PR 临时合并提交 `c0fe85f` 上执行了工作流的同等步骤：30/30 测试、基线与当前 checker 验证 `7 → 8`、差异检查均成功；这不是远端 CI。合并后查询 `check-image-version`：在 `main` 精确 SHA 上无 `push` 运行。
- 派发 `release-docker`（`main`、`version=v3.8.12-p8`）返回 **HTTP 422 `Actions has been disabled for this repository`**，未创建运行。权限 API 同时返回 `enabled: true`、工作流显示 `active`，所以不能仅凭仓库开关确定禁用原因。GHCR 未发现 `v3.8.12-p8`。未改 Actions 配置、绕过闸门、手动推镜像或部署生产。
- **恢复步骤。** 仓库所有者检查 [Actions 页面](https://github.com/LeonhardtHUST/siyuan-patch/actions) 和 [Actions 设置](https://github.com/LeonhardtHUST/siyuan-patch/settings/actions) 并恢复执行；若权限已启用但仍拒绝，需检查账号或平台限制。恢复后先查 `main` 的 push 运行；若旧事件未补跑，可用一条经检查的纯文档合并产生新 push（补丁身份仍为 8），等该 SHA 的检查成功后再派发并验收发布。任务板 `task-3` 已完成；`task-4` 等恢复。

## 2026-11-29：p8 Electron 验收与发布停止点

- **真实应用通过。** 用 v3.8.12 Linux 内核、p8 本地 Electron 主进程和新编译的应用/导出资源，启动独立 HOME 和工作区（Electron 44.11.5、Xvfb）。安装与 p7 回归相同的 Typst 插件，在默认 `katex-first` 模式打开仅设 `custom-typstmath=1` 的测试文档。通过文档菜单 **Export → PDF → Confirm → 原生 Save** 完成保存，没有替换导出 IPC 或文件对话框。
- **关键证据。** PDF 预览的 Add title 未勾选，正文没有标题节点；一个 Typst SVG 的 viewBox 为 `0 0 94.000 34.000`，包含 26 个 `use/path`，预览未加载 KaTeX。保存得到 [p8-native.pdf](.scratch/p8-electron/p8-native.pdf)（单页、16,682 B，生产者为 SiYuan/pdfcpu，页面内容流含 474 个 Bézier 路径指令），[产物读数](.scratch/p8-electron/pdf-evidence.json)已落盘。仅验证此 Linux 单文档用例；未扩大到移动设备、合并子文档或已发布镜像。Electron 测试实例已关闭。
- **本地版本闸门通过。** 用当前基线独立校验 `PATCH_REVISION` **7 → 8**，身份解析为 `v3.8.12-p8`；仓库脚本 30/30 通过。随后只读确认远端 `main` 仍是 `ba1ca57`，GHCR 查询 p8 tag 返回 `not found`。本轮未提交、未推送，也未触发发布或部署。
- **接续。** 任务板 `task-1`（Electron）及 `task-2`（本地闸门）已完成；`task-3` 等待远端写授权；后续用户已明确授权候选 PR、合并和镜像发布。模型目录可读，但本轮没有办法用工具验证或指定 Team 成员的精确模型/effort，因此未分派，也未改变团队设置。

## 2026-11-29：Typst PDF 导出修复（p8 候选，未发布）

- 确认根因：`exportPreviewHTML` 已返回结构化的 `data.attrs`。用 p7 实例关闭 `addTitle` 后，正文不含 `custom-typstmath`，但响应属性仍有 `"custom-typstmath": "1"`。无需修改内核接口，也不必从导出标题猜测文档设置。
- [数学渲染补丁](patches/siyuan/math-renderer-registry.patch)把响应属性传给桌面 PDF 预览和桌面/移动端共用的导出烘焙。只在临时渲染根复制 `custom-typstmath` / `custom-katexmath`，保留原始字符串；不把其他属性带入渲染根。桌面预览用已有的安全脚本字面量函数嵌入烘焙结果。[PATCH_REVISION](PATCH_REVISION) 已从 7 升至 8。
- 补了 4 个回归用例：关闭标题仍输出 Typst、Typst-first 下强制 KaTeX、移动 PDF 传参、无属性及 `"false"` 保持原行为。把新测试单独放回 p7 源码，**4 个均失败**；修复后 **4 个均通过**。在干净 v3.8.12 上按 CI 顺序重打全部 7 个补丁通过；Electron/Xvfb 与 Node 定向套件 20/20、4 个 TypeScript 项目、改动文件 ESLint、Electron 与浏览器前端打包、仓库脚本 30/30 均通过。
- 在隔离 p7 内核上用新编译的浏览器 bundle 和真实 Typst 插件复测。关闭标题，默认 `katex-first` 下，只靠 `data.attrs` 即输出 Typst SVG，KaTeX 资源请求为 0；Chromium 打印的单页 PDF 含 237 个 Bézier 路径指令（p7 同用例为 0）。切换 `typst-first` 并给渲染属性加 `custom-katexmath=1`，则不生成 Typst SVG，并加载 KaTeX，反向对照通过。复测脚本与 PDF 样例留在本机 [L5 测试目录](.scratch/l5-p7/)（未跟踪）。
- 未构建或发布 p8 镜像，未部署生产。当时尚未从 Electron PDF 菜单完整导出；本地复测结果见上方记录。现行 Windows 发布工作流不应用此补丁。合并子文档时不同子文档各自选用渲染器也不在本轮验证范围内。

## 2026-11-29：p7 L5 隔离回归

**环境。** `v3.8.12-p7` 固定到 index digest `sha256:947edfd5a41b660fca8e66a77ec129da13c7cf94c90a0607b1b98e19c5968522`；Docker Linux x86_64、Chrome Headless `158.0.8127.88`。测试容器 `siyuan-l5-p7-serve` 用 tmpfs 挂载 `/siyuan/workspace`，显式运行 `serve --port=6806`，宿主只在 `127.0.0.1:16343` 暴露测试端口。已登录，`/api/system/version` 返回 `3.8.12`，浏览器冒烟到 `ready`（2.28 秒）。镜像入口需预建工作区，且传入服务参数时须保留 `serve` 子命令；缺前置条件的两次启动已退出。生产与远端状态未改动。供接手复核，活动容器仍留在本机；测试数据随 tmpfs 停止而丢失。

**慢启动：核心场景通过。** CDP 拦截发布镜像中的桌面主脚本，读取 `data-startup-state`、阶段和诊断文本：

| 注入条件 | 观察结果 |
|---|---|
| 无注入 | 2.28 秒到 `ready` |
| 延迟真实主脚本 42 秒 | 45.35 秒到 `ready`，未误报 30 秒超时 |
| 一直挂起主脚本 | `page` 约 120 秒后报错（导航起 120.97 秒，当时 DOM 仍为 `interactive`） |
| 约 4.8 秒后返回空脚本，不发送业务阶段 | DOM 加载完成后约 30.01 秒报错，阶段仍是 `page` |
| 约 4.8 秒后仅报告 `plugins` 阶段 | 进入阶段后约 29.99 秒报错，诊断标为 `plugins` |
| 注入主脚本网络失败 | 导航起 3.82 秒进入 `failed`，无需等超时 |

30 秒分支使用合成主脚本验证计时器，未重现真实业务卡死。未做上游镜像对照、可见性切换或真实 CDN 测试。

**弱网预取：文本用例通过。** 相同的 375 段纯文本、192 块动态分段、CDP 1.5 Mbps/150 ms RTT。关闭与命中组均先滚到距底部约 1.8 屏，再等 1.6 秒滚入前台加载区；取消组在投机请求刚发出后马上滚入。每组 3 次。按浏览器 `fetch` 的低优先级标记和 CDP 请求事件区分预取与前台。等待时间从进入前台加载区到末段入 DOM：

| 配置 | 每轮 `getDoc` 请求 | 等待中位数（3 次） |
|---|---|---:|
| 默认关闭 | 1 个前台，无投机请求 | 213 ms |
| 开启，预取完成 | 1 个低优先级预取命中，无重复前台请求 | 33 ms |
| 开启，预取未完成 | 1 个预取 `ERR_ABORTED`、1 个前台成功 | 227 ms |

三组每轮均收到 70,332 B 解压响应体，完成响应的 CDP `encodedDataLength` 均为 3,435 B；被取消请求无响应体，不等于没有请求开销。这只测了该文档分段的 `getDoc` 流量，不代表整个页面或含图片文档。

**Typst：编辑器通过，文档级导出未通过。** 在临时实例构建并安装 `siyuan-typst-plugin` 源码 `7082c6cbba3b751c5c8dd1cd01e9f9a69b01051f`（WASM ABI 自检通过）。给测试文档设置 `custom-typstmath=1`，默认 `katex-first` 下新浏览器会话成功生成 `.typst-doc` SVG（26 个 `use/path` 节点），`window.katex` 未定义，KaTeX 资源请求为 0。用真实 `exportPreviewHTML` 响应调用同一导出烘焙函数时，**相同文档却没有输出公式 SVG**，并发出 `katex.min.js`/CSS 等请求。返回片段把属性放在标题节点上，烘焙函数新建的 `.protyle-wysiwyg` 根没有该属性，而插件只读根上的文档级标记。这解释了默认档位下编辑器和导出的差异。

正向对照：在导出片段给公式加显式 `\t{…}`，或从无公式的新会话切换 `typst-first` 后导出，两种均得到 Typst SVG；后者从冷启动完成两份 WASM 请求、等待烘焙返回共约 2.62 秒，KaTeX 零请求。Chromium 将三种烘焙结果打印成 PDF，文档级属性单独使用的 PDF 页面内容流没有 Bézier 路径指令，两种正向对照各有 237 个。此处实测的是发布镜像的导出 HTML、烘焙函数和 Chromium 打印，**未测试 Electron 的 PDF 菜单或预览窗口**。

**接续。** 优先处理导出丢失文档级选择，不要把切换全局渲染模式当修复；增加含图片的弱网流量用例。复测入口和原始证据留在本机 [L5 测试目录](.scratch/l5-p7/)（未跟踪），主要脚本为 [startup.mjs](.scratch/l5-p7/startup.mjs)、[prefetch.mjs](.scratch/l5-p7/prefetch.mjs)、[typst.mjs](.scratch/l5-p7/typst.mjs) 和 [typst-cold.mjs](.scratch/l5-p7/typst-cold.mjs)。本轮复跑仓库脚本测试 30/30 通过；未改补丁、版本号或发布流程。

## 发布状态快照（2026-11-25）

### 当时的发布与部署

| 项 | 值 |
|---|---|
| main | 见 `git log -1` |
| 已发布镜像 | `ghcr.io/leonhardthust/siyuan:v3.8.12-p7`（amd64 + arm64，index digest `sha256:947edfd5…`，匿名可拉）；`latest` 已指向它；历史 p0/p1/p4/p5/p6 仍在 GHCR |
| `PATCH_REVISION` | `7`（对应 `v3.8.12-p7`，2026-11-25 构建发布；相对 p6 只改了测试夹具） |
| 线上部署 | 在 `LeonhardtHUST/config` 手动跑 `deploy-siyuan` 两次：`v3.8.11-p5` → `v3.8.12-p6` → `v3.8.12-p7`，两次健康检查都通过（镜像引用 = 目标完整 tag，`/api/system/version` = `3.8.12`） |
| 构建入口 | docker：`watch-upstream`（每 6 小时）→ `release-docker`；Windows 桌面端：`release-cron`（每天 12:00 UTC）→ `release-windows` → `release-checksums` |

### 2026-11-25 的变更

1. **恢复 Windows 桌面端 dist 构建**：新增 `release-windows.yml`（`windows-latest` x86_64 +
   `windows-11-arm` ARM64），重新引入 `release-cron.yml`（只派发 Windows）与
   `release-checksums.yml`。Windows 应用 5 个补丁（不含 `docker-build` / `math-renderer-registry`）。
   随后已在 Actions 实跑：x86_64 成功，ARM64 因 OCR 资源失败后暂停，见下文。
2. **补丁集修成 test-green**：`math-renderer-registry.patch` 与 `content-prefetch.patch` 现在同时更新上游那批
   「剔除 import + 手工注入依赖表」的隔离夹具（12 个测试文件），补上 `findMathRenderer` /
   `applyInlineMathBoundaries` / `invalidateContentPrefetchFor` 等桩。这样「打完 7 个补丁的 v3.8.12 树」
   跑 `pnpm test` 不再有补丁引入的红灯。`PATCH_REVISION` 因此 6 → 7。
3. **p7 已发布并上线**：`v3.8.12-p7`（index digest `sha256:947edfd5…`，labels `ref.name=v3.8.12-p7`、
   `revision=ea4f491`、`patch-revision=7`），`latest` 已指向它；`deploy-siyuan` 已切到 p7 并通过健康检查。
4. **临时架构 tag 改为自动清理**：新增独立的 `gc-staging-tags.yml`（每天 04:17）+ 
   `scripts/gc-staging-tags.py`，只删 `vX.Y.Z-pN-<arch>-<run_id>` 且不在稳定 tag 保护集合里的
   digest；因为不改 `release-docker.yml`，不需要递增 `PATCH_REVISION`。

### 2026-11-24 的两项变更

1. **CI 只保留 docker 构建**。`release-pc` / `release-ios` / `release-android` /
   `release-cron` / `release-checksums` 五个工作流已删除，平台侧补丁（`patches/siyuan-ios/`、
   `patches/siyuan-android/`、`patches/siyuan/ocr-arm64-recovery.patch`）与 `fix_mac.sh` 一并删除；
   仓库不再产出 dist 工件或上游语义 Release。
2. **`content-prefetch.patch` 重基线到 v3.8.12**（上游于 2026-11-24 发布）。冲突是上游在
   22 个语言包头部追加 22 个新键、`destroy.ts` 新增 `invalidateMobileEditorSheet` /
   `destroyAVHorizontalScrollbar`、`index.d.ts` 改写 `SettingEditing` / `SettingEditor` 等类型。
   本次按语义重放，上游改动全部保留；`PATCH_REVISION` 因此 5 → 6。

镜像身份已核对：`org.opencontainers.image.version=v3.8.12`、`ref.name=v3.8.12-p6`、
`revision=d5d2069`、`io.siyuan-patch.patch-revision=6`。CI 记录：`check-image-version` 在
`d5d2069` 上 success，`watch-upstream` 预演打补丁全通过并触发
[release-docker 45596790786](https://github.com/LeonhardtHUST/siyuan-patch/actions/runs/45596790786)，
两个架构 `Clone upstream and apply patches` 与 publish 均 success。

已接入 docker 构建的补丁，顺序固定为：`disable-update` → `default-config` → `mock-vip-user` →
`docker-build` → `math-renderer-registry` → `content-prefetch` → `startup-slow-loading`。
`watch-upstream` 的顺序必须与之一致。

### 当时的仓库布局

- `patches/siyuan/`：参与 docker 构建的 7 个补丁（平台侧补丁目录已删除）
- `wip/math-conversion/`：公式转换子系统 7 个补丁，已重基线到 v3.8.11 但**未接入构建**，
  且**没有任何调用方**，见该目录 README
- `scripts/`：版本 identity helper 与单测，`node --test scripts/` 30 项全绿
- [RUNTIME-REGRESSION.md](RUNTIME-REGRESSION.md)：L0–L5 运行时回归方法与证据
- [ROADMAP.md](ROADMAP.md)：长期目标与当前待办

### 版本纪律要点

`PATCH_REVISION` 是镜像身份的全局单调整数。`patches/**` 与 `release-docker.yml`、
`watch-upstream.yml`、`check-image-version.yml`、版本 helper 的改动都会强制递增 N，
`check-image-version.yml` 在每次 push 与 PR 上硬校验。

因此把「不参与构建的补丁」放进 `patches/` 会白白产出一个内容相同的新镜像。`wip/` 就是为此存在：
不触发 N 递增，也不误导 CI。

### 已知债务的历史背景（当前状态见待办）

1. **Windows 构建：x86_64 已跑通，ARM64 卡在上游 OCR 资源**。2026-11-25 实跑
   [release-windows 45609418100](https://github.com/LeonhardtHUST/siyuan-patch/actions/runs/45609418100)：
   x64 全流程成功并上传 `siyuan-v3.8.12-win.exe`；ARM64 在 `Building Electron` 阶段失败，
   原因是 `prepare-ocr.py` 去 `microsoft/onnxruntime` 下载 `windows-arm64` 运行时（整仓 404），
   而 v3.8.12 的 `runtimeRecovery` 只有 amd64/linux/ darwin，没有 windows-arm64。
   历史上由 `patches/siyuan/ocr-arm64-recovery.patch` 补这两处（runtimeRecovery 条目 +
   `app-arm64.7z` 成员名）；该补丁随平台清理被删除，恢复它需要把 URL/sha256 更新到 v3.8.12。
   修法二选一：恢复该补丁（属 `patches/**`，按纪律要递增 N）或在 `release-windows`
   构建前用脚本从上游安装包预置 runtime（改动只在 workflow/scripts，不动镜像身份）。
   `actions.lock` 也还没有该工作流的条目（机器生成，下一次 bot 更新补上）。
2. **临时架构 tag 清理需要 token**：`gc-staging-tags.yml` 只删 `vX.Y.Z-pN-<arch>-<run_id>` 且不在稳定
   tag 保护集合里的 digest，但 `GITHUB_TOKEN` 无权调 Packages API（实测 401），需要仓库 secret
   `GC_STAGING_TOKEN`（PAT，`read:packages`+`delete:packages`）。2026-11-25 已用带权限的 gh token 手工删掉
   p1/p4/p5/p6 的 8 个临时 tag（HTTP 204，canonical/latest 未受影响）；在该快照中 p7 仍有 2 个
   待清理，本轮未复查远端。实际删除前按 [GC 待办](ROADMAP.md#待办)先 dry run 并确认授权。
3. **`docker-build.patch` 里的 ONNX 源码回退链**在 v3.8.11 / v3.8.12 已走不到（构建用
   `--build-arg ONNX_IMAGE` 复用官方镜像产物），留着是为了将来没有 digest 的版本。
   上游若恢复 `microsoft/onnxruntime` 应重新评估。
4. **`wip/math-conversion/` 与 `content-prefetch` 尚未在 v3.8.12 上做组合重基线**。v3.8.11 上
   已验证组合后只剩两处同址冲突（22 个语言包、`app/src/protyle/util/destroy.ts`），v3.8.12
   需重做；且插件侧目前没有调用方，接入前应先确认产品需求。
5. **`sync-upstream` 推不了分支**：`GITHUB_TOKEN` 无权推送含 `.github/workflows/*.yml`
   的提交，该步骤已降级为告警，issue 正文给出不依赖分支的 `git fetch` + `git merge FETCH_HEAD`。

### 快照的验证边界

`v3.8.12-p7` 已构建发布，docker 镜像构建流程包含前端与内核编译，因此「补丁能编译进镜像」
这一层已验证。但**运行时行为没有专项回归**：`content-prefetch` 的弱网收益与额外流量、
Typst 渲染器认领、慢启动诊断在真实 CDN 下的表现，以及 `content-prefetch` 在 v3.8.12 上
那三处语义重放（语言包键、`destroy.ts` 清理调用、`index.d.ts` 类型成员）的实际效果，
都还需要真实使用验证。`deploy-siyuan` 的线上切换结果也不在本仓库可核对范围内。
