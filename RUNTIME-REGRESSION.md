# 运行时回归：分层做法与现状

本仓库的补丁改动都是「注入点 + 行为开关」，`git apply` 成功只说明上下文没漂移。要判断它们**在运行时是对的**，
需要分层验证。下面按「成本从低到高、覆盖从弱到强」列出 L0–L5 六层。

> L0、L1 与 L4 有流水线入口；L2 是产物人工抽检；L3 的定向套件独立于发布流程。
> L5 需要隔离实例和可控网络，建议在补丁行为有实质变化时实测。当前待办见 [ROADMAP.md](ROADMAP.md)。

## L0 补丁可应用（自动）

```bash
git clone --depth=1 --branch vX.Y.Z https://github.com/siyuan-note/siyuan.git
cd siyuan
for p in disable-update default-config mock-vip-user docker-build \
         math-renderer-registry content-prefetch startup-slow-loading; do
  git apply /path/to/siyuan-patch/patches/siyuan/$p.patch
done
```

覆盖：上下文漂移、补丁顺序依赖。
不覆盖：语义正确性（上游可能把逻辑整体搬家，打上能编译但行为错）。

流水线位置：`watch-upstream` 的「预演打补丁」步骤，失败即开 issue、不构建。

## L1 编译进镜像 / 安装包（自动）

- docker：`release-docker` 的两个架构 job 都会在打过补丁的源码树上完整构建（前端 + Go kernel）。
- Windows：`release-windows` 的 `windows-latest` job 同样从打过补丁的源码树构建；`windows-11-arm` 已暂停。

覆盖：编译期错误、缺依赖、平台条件编译（如 `/// #if !MOBILE`）。

## L2 产物里真的有补丁（人工抽检）

从已发布镜像里直接核对标记物，不需要跑容器：

```bash
# 取 amd64 镜像 → 逐层下载 → 检查 langs 与前端 bundle
# 2026-11-25 对 v3.8.12-p6 的实测结果：
#   appearance/langs/en.json / zh-CN.json：各有 contentPrefetch + contentPrefetchTip
#   stage/build/app/*.js：contentPrefetch ×33、registerMathRenderer ×6、canRender ×6
#   stage/build/app/*.js：siyuan-startup-stage ×15、data-startup-stage ×10
#   stage/build/app/*.js：mathConversion / convertMath = 0（wip 未接入的反向证据）
```

覆盖：补丁内容确实进了产物、未接入的 wip 没有误入。
不覆盖：运行时分支是否被走到。

## L3 打过补丁的源码树里跑定向测试

[独立 PR 检查](.github/workflows/check-patch-regressions.yml)只在目标为 `main` 且 SiYuan 补丁、执行脚本或该工作流有变更时触发，也可手动运行。它不参与构建、发布和部署，不改变 `PATCH_REVISION`。

本地复现（Node.js 24，在本仓库根目录运行，与 CI 同入口）：

```bash
bash scripts/test-patch-regressions.sh
```

[执行脚本](scripts/test-patch-regressions.sh)重新克隆已固定的上游 tag 和提交，按 Docker 构建顺序应用 7 个补丁，用上游指定的 pnpm 版本和冻结锁文件安装依赖，不下载 Electron。重基线时同步更新脚本里的上游 tag 和提交。覆盖 PDF 导出公式属性、预取策略与取消、索引请求和启动诊断；不覆盖运行时环境或 Electron UI。
注意：这些测试是补丁自带的，要用**反向验证**确认它们不是空转——在未打补丁的源码树上这些文件不存在或无法运行。

2026-11-25 在真实 v3.8.12 + 全部 7 个补丁的源码树上实测（**p7 之后**：`math-renderer-registry` 与
`content-prefetch` 已同步更新 12 个隔离夹具的依赖表，下面这条回归已修）：

| 测试文件 | 结果 |
|---|---|
| `src/protyle/scroll/contentPrefetch.test.ts`（补丁新增，21 用例，含 9 个 `node:vm` 真跑 dynamic load） | ✅ 21/21 |
| `src/protyle/scroll/indexRequest.test.ts` | ✅ 2/2 |
| `src/boot/startupError.test.ts`（补丁把用例从 10 扩到 16） | ✅ 16/16 |
| `src/protyle/render/mathRenderSecurity.test.ts` | ✅ 11/11 |
| 4 个 `transaction*.test.ts` | ✅ 91/91 |
| `src/protyle/render/mathLayout.test.ts` | ❌ **1/1 失败**（见下） |

**已修的回归（p7）**：`mathRender.ts` 等模块被一批隔离夹具用 `transpileModule` 单独编译并注入固定依赖表；
补丁新增的跨模块调用（`findMathRenderer` / `applyInlineMathBoundaries` / `bakeMathInHtml` /
`invalidateContentPrefetchFor`）原先没补进这些表，导致 12 个测试文件报 `ReferenceError`（全量 25 fail 中
13 个由补丁引入）。修法是把「渲染器注册表为空 → 走 KaTeX」的桩加进各自依赖表；p7 之后
12 个夹具文件 + 3 个定向文件共 **94 个用例全部通过**，`typecheck` 4 个 tsc 项目 exit 0。

反向验证：未打补丁的 worktree 里 `contentPrefetch.test.ts` 不存在、直接拒跑，`indexRequest/startupError` 只有 12 个用例
（10+2）；打过补丁后变 18 个 → 测试确实随补丁新增，不是把旧用例重跑一遍。

`pnpm run typecheck`（4 个 tsc 项目）✅；补丁触及的 12 个文件 eslint ✅；`pnpm run api:check` 无法运行（需要 Go 解析
kernel apicontract，本机无 Go）。

## L4 部署烟测（自动，已在生产跑过）

`deploy-siyuan`（私有 config 仓库 `LeonhardtHUST/config`）每 30 分钟轮询 GHCR，切换后要求：

```bash
# /api/system/version 返回上游 X.Y.Z
curl -s http://<host>:6806/api/system/version
# 运行容器镜像引用必须等于目标完整 tag（否则同版本不同 pN 会假通过）
docker inspect -f '{{.Config.Image}}' siyuan
```

2026-11-25 实测：`v3.8.11-p5` → `v3.8.12-p6` 切换成功，健康检查通过（镜像引用 + `3.8.12`）。
覆盖：镜像能启动、kernel 能响应、版本契约正确。
不覆盖：前端功能与收益。

## L5 行为与收益回归（未自动化，需要真实实例）

三条改动各自需要不同的验收方式：

### 5.1 content-prefetch：弱网收益与额外流量

验收标准：
- 关（默认）时：滚动到区块边界不产生「投机」请求；只有真实加载。
- 开时：产生投机请求，但前台真实加载开始后投机请求被取消；单编辑器最多 1 个投机请求、
  间隔 ≥800ms、单次 ≤512 块 / 2MiB / 8s；图片串行、每段 ≤8 张、单张 ≤8MiB / 8s。
- 流量代价可接受：同一文档走完，开启后总字节数增量在预期范围内。

做法（任选其一）：
```bash
# A. 浏览器侧（推荐）：CDP 采集请求，比较开/关两轮
#    - Network.enable → 录制请求，按 URL/时序分类“真实加载 / 投机预取”
#    - 断言：开启时存在投机请求；真实加载开始后其被取消（requestWillBeSent + loadingFailed）
# B. 服务端侧：对比两次滚动会话在 /api/filetree/getDoc* 上的请求数与字节数
```
弱网条件用 CDP `Network.emulateNetworkConditions`（如 1.5Mbps / 150ms RTT，或 Slow 3G 预设）制造。

### 5.2 math-renderer-registry：插件认领后 KaTeX 完全不加载

验收标准：含 Typst 公式的文档打开后，`window.katex === undefined`、`katex.min.js` 请求数 = 0、
导出 PDF 时渲染器 Promise 被等待（PDF 里是 Typst 渲染结果而不是 KaTeX）。

做法：
1. 装 [siyuan-typst-plugin](https://github.com/LeonhardtHUST/siyuan-typst-plugin)，创建含公式的文档；
2. CDP 录制网络：断言 `katex.min.js` / katex CSS 请求为 0；
3. 导出 PDF，检查目标区域渲染来源。

### 5.3 startup-slow-loading：120 秒预算与阶段标签

验收标准：
1. 页面资源阶段拿满 120 秒预算，业务阶段仍是 30 秒；
2. `DOMContentLoaded` 时阶段仍为 `page` → 预算收窄为 30 秒并从 DOM ready 重计；
3. 主脚本 `error` 仍立即失败；页面隐藏时暂停计时，`ready`/`dispose` 清理计时器。

做法：用 CDP/本地反向代理给 `app/stage/build/*.js` 注入 30–130 秒延迟，观察错误页的
`data-startup-stage` / 阶段标签与失败时刻；对照未打补丁的镜像确认 30 秒即失败。

## 频率建议

| 触发条件 | 需要跑 |
|---|---|
| 上游小版本（补丁只需重基线） | L0/L1/L4 流水线 + L2 抽检；补丁 PR 跑独立 L3 检查 |
| 补丁行为有实质改动（如新增分支/阈值） | L0–L4 + 对应那条 L5 |
| 部署端/镜像构建方式改动 | L0–L4 + 5.1 流量对比 |
| 大版本升级 | L0–L5 全量 |

## 现状缺口（2026-11-25）

- L5 未接入自动流水线；L3 只覆盖前端单测，Go 侧（`kernel/mathconversion`、`kernel/model` 事务）**未跑**
  （本机无 Go 工具链；docker 构建只编译不测试），`pnpm run api:check` 因此也未验证。
- 全量 `pnpm test` 的基线仍有 12 个与本机环境相关的既有失败（无 Go、WSL 差异等），不是补丁引入的；
  每次改补丁后仍建议跑一次全量并对照这份基线。
- 2026-11-29 更新：p7 已在隔离实例完成 L5 核心启动场景与文本弱网测试；Typst 编辑器验证通过，但发现文档级导出问题。
  结果与覆盖边界见 [HANDOFF.md](HANDOFF.md#2026-11-29p7-l5-隔离回归)。
