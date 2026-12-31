<#
.SYNOPSIS
    V3 最终版：文档状态总线 + 多 Worktree 并发调度 + 硬门禁校验 + 自动解锁归档引擎
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 doctor
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 dispatch
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 sync
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 collect T01
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\orchestrate.ps1 drop T01
#>

param(
    [Parameter(Position = 0)]
    [ValidateSet("dispatch", "sync", "collect", "drop", "doctor", "gc", "tag", "help")]
    [string]$Command = "help",

    [Parameter(Position = 1)]
    [string]$TargetTaskId,

    [switch]$NoAutoMerge,

    # gc 默认只预览；加 -Apply 才真正删除。sync 的自动回收固定走 Apply。
    [switch]$Apply,
    [switch]$NoGC
)

$ErrorActionPreference = "Stop"

# PowerShell 5.1 中，外部命令写 stderr 即使 2>$null 也会在 Stop 模式下升级为终止异常。
# 所有可能写 stderr 的外部命令统一走此函数，临时降级为 Continue，避免误炸停。
function Invoke-QuietNative {
    param([scriptblock]$ScriptBlock)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        return & $ScriptBlock 2>$null
    } finally {
        $ErrorActionPreference = $previous
    }
}

# ======================== 用户项目个性化配置区 ========================
# 1. Worktree 启动时自动通过 Windows 目录联接秒复用的依赖目录（免重复 install）
$SharedDepDirs = @("node_modules", ".venv", "venv")

# 2. Worktree 启动时自动复制的测试环境变量文件（严禁放生产密钥 .env）
$CopyEnvFiles = @(".env.test", ".env.example")

# 3. 合并回 main 提交前自动执行的全量冒烟/回归命令（留空 "" 则跳过；如 "pytest" 或 "python evals/run.py"）
$SmokeTestCmd = ""

# 4. 可选：无头并发 CLI Agent 命令模板（留空 "" 则只建沙盒并打印一键口令）
#    示例（Claude Code 熔断限 25 步）：
#    $HeadlessAgentCmd = 'claude -p "{PROMPT}" --max-turns 25 --allowedTools "Edit,Write,Bash,Read"'
$HeadlessAgentCmd = ""

# 5. 日志无响应判定为 STALLED（疑似卡死）的超时分钟数
$StallMinutes = 10

# 6. 轻量化体量预算（只打印 [WARN]，不参与 PASS/FAIL，也不阻断合并）
$BudgetAgentsLines = 200
$BudgetSkillLines  = 150
$BudgetScriptLines = 2500
$BudgetDiffLines   = 400
$BudgetDiffFiles   = 8
# ======================================================================

$RepoRoot = (Invoke-QuietNative { git rev-parse --show-toplevel })
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($RepoRoot)) {
    Write-Host "[ERROR] 当前目录不在 Git 仓库内。" -ForegroundColor Red
    exit 1
}
$RepoRoot = (Resolve-Path $RepoRoot).Path
if (Test-Path (Join-Path $RepoRoot ".git") -PathType Leaf) {
    Write-Host "[ERROR] 请切回主仓库根目录执行此脚本，勿在子 Worktree 内运行。" -ForegroundColor Red
    exit 1
}

$RepoName   = Split-Path $RepoRoot -Leaf
$ParentDir  = Split-Path $RepoRoot -Parent
$TasksDir   = Join-Path $RepoRoot "docs\tasks"
$ArchiveDir = Join-Path $RepoRoot "docs\archive"
$StateFile  = Join-Path $RepoRoot "docs\STATE.md"
$MapFile    = Join-Path $RepoRoot "docs\PROJECT_MAP.md"
$SessionLogFile = Join-Path $RepoRoot "context\SESSION_LOG.md"
$LogsDir    = Join-Path $RepoRoot ".ai\logs"

# ---------------- 垃圾回收（gc）配置：只清可再生成或已失效的本地文件 ----------------
# 保留天数：早于该天数的日志、备份、孤儿沙盒与开发测试残留才会被回收
$GcRetentionDays = 7
# 允许回收的缓存/测试产物/临时目录名（仅当已被 .gitignore 忽略且未被 Git 跟踪时才回收，源码目录一律不碰）
$GcCacheNames = @(
    "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".tox",
    "coverage", "htmlcov", ".nyc_output", "test-results", "test-output", "playwright-report", "blob-report",
    "dist", "build", "release", "out", "artifacts", "obj", "target",
    ".next", ".nuxt", ".turbo", ".parcel-cache", ".vite", ".svelte-kit", ".angular", ".cache",
    "tmp", "temp", ".tmp", ".temp"
)
# 允许回收的临时/测试文件通配符（仅当已被 .gitignore 忽略且未被 Git 跟踪时才回收）
$GcFilePatterns = @(
    "*.tmp", "*.temp", "*.bak", "*.orig", "*.rej", "*.log", "*.swp", "*.swo", "*~",
    "*.tsbuildinfo", ".coverage", ".eslintcache", ".stylelintcache", ".DS_Store", "Thumbs.db"
)
# 受保护路径前缀：即使被忽略也绝不进入回收清单（项目记忆、文档、上下文与身份/技能文件）
$GcProtectedRelPaths = @(".git", ".workbuddy", "docs", "context", ".ai\scripts", ".ai\skills", ".ai\hooks")
# 允许按「已合并且任务卡已归档」回收的分支前缀
$GcBranchPrefixes = @("feat", "fix")
# 旧构建产物路径模式（相对仓库根目录；仅回收已被 .gitignore 忽略、无 tracked 文件且超保留期的目录；支持通配符，例如 backend\dist\*、backend\build*）
$GcLegacyBuildPatterns = @("dist-*", "build-*")
# 旧构建产物中始终保留的路径（相对仓库根目录，精确或父子包含关系；例如当前构建输出 backend\dist\workbench-backend）
$GcKeepBuildPaths = @()
# 根目录旧安装包目录前缀（例如 release-v；留空关闭；始终保留版本号最高/最新修改的目录与 package.json 的 build.directories.output）
$GcReleaseDirPrefix = "release-v"
# 工作流系统临时区（留空关闭；示例：Join-Path ([IO.Path]::GetTempPath()) "opencode"；只回收其中超期旧目录与本仓库注册的干净旧 worktree）
$GcTempWorkspaceDir = ""
# 仅匹配仓库根目录（不含子目录）、已被 .gitignore 忽略的旧测试产物通配符（留空关闭；示例：".agent-browser-*.html", "*.png"）
$GcRootTestFilePatterns = @()

# 所有终端提示与 STATE.md 下一步指令统一使用可直接复制的完整命令
$RunPrefix  = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$RepoRoot\.ai\scripts\orchestrate.ps1`""

# Markdown 表格单元格防呆：竖线转义，换行压成空格，避免撑坏表格列数
function Format-MarkdownCell {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return "" }
    $safe = $Text -replace '[\r\n]+', ' '
    $safe = $safe -replace '\|', '\|'
    return $safe
}

# 调研课题结构校验：防「只写一句话就算调研完成」的假门禁
# 判定口径与 .ai/skills/research-open-source/SKILL.md 第四节完全一致
function Test-ResearchSection {
    param([string]$Content, [string]$Rid)

    $result = @{ Ok = $false; Reason = ""; HasPlanB = $false; Candidates = 0 }

    $pattern = '(?ms)^##\s+' + [regex]::Escape($Rid) + '\b(.*?)(?=^##\s|\z)'
    $m = [regex]::Match($Content, $pattern)
    if (-not $m.Success) {
        $result.Reason = "未找到以「## $Rid」开头的课题段落"
        return $result
    }
    $section = $m.Groups[1].Value
    $result.HasPlanB = ($section -match 'Plan\s*B')

    # S 级调研（官方已明确推荐、无备选争议）豁免候选数量校验
    if ($section -match '(?m)^\s*[-*]\s*\*\*调研深度\*\*\s*[:：]\s*S\b') {
        if ($section -match '\*\*选用[：:]') {
            $result.Ok = $true
        } else {
            $result.Reason = "S 级课题缺少「**选用：**」结论"
        }
        return $result
    }

    # 候选数量：取段内第一条表格分隔行，按竖线数推列数，第一列为「维度」
    $candidateCount = 0
    foreach ($line in ($section -split '\r?\n')) {
        if ($line -match '^\s*\|' -and $line -match ':---') {
            $cells = @($line.Trim().Trim('|').Split('|'))
            if ($cells.Count -ge 2) { $candidateCount = $cells.Count - 1 }
            break
        }
    }
    $result.Candidates = $candidateCount

    if ($candidateCount -lt 2) {
        $result.Reason = "对比表候选不足 2 个（当前 $candidateCount 个），或表格写成了候选在行的竖排"
        return $result
    }
    if ($candidateCount -gt 3) {
        $result.Reason = "对比表候选 $candidateCount 个，超出 3 个上限，请精简到 2 到 3 个"
        return $result
    }
    if ($section -notmatch '\*\*选用[：:]') {
        $result.Reason = "缺少「**选用：<方案> <版本>**」取舍结论"
        return $result
    }

    $result.Ok = $true
    return $result
}

# 契约冻结结构校验：防未填模板就拆卡派发（fix/* 快速通道豁免）
function Test-SpecContent {
    param([string]$Content)
    if ([string]::IsNullOrWhiteSpace($Content)) {
        return @{ Ok = $false; Reason = "docs/02_SPEC.md 不存在或为空" }
    }
    if ($Content -match '待填写') {
        return @{ Ok = $false; Reason = "docs/02_SPEC.md 仍含「待填写」占位" }
    }
    foreach ($sec in @('冻结的数据模型', '冻结的接口签名', '错误码约定')) {
        $m = [regex]::Match($Content, '(?ms)^##\s+[^\r\n]*' + [regex]::Escape($sec) + '[^\r\n]*\r?\n(.*?)(?=^##\s|\z)')
        if (-not $m.Success) {
            return @{ Ok = $false; Reason = "docs/02_SPEC.md 缺少「$sec」章节" }
        }
        $body = ($m.Groups[1].Value -replace '[#>\-\*\s`|:]', '').Trim()
        if ($body.Length -lt 4) {
            return @{ Ok = $false; Reason = "docs/02_SPEC.md「$sec」章节内容为空" }
        }
    }
    return @{ Ok = $true; Reason = "" }
}

function Extract-JsonSection {
    param([string]$Content, [string]$StartTag, [string]$EndTag)
    $pattern = "(?s)$([regex]::Escape($StartTag)).*?```json\s*(.*?)\s*```.*?$([regex]::Escape($EndTag))"
    if ($Content -match $pattern) {
        try {
            return ($Matches[1] | ConvertFrom-Json)
        } catch {
            Write-Host "[WARN] 解析 $StartTag JSON 失败: $_" -ForegroundColor Yellow
            return $null
        }
    }
    return $null
}

function Parse-TaskDoc {
    param([string]$FilePath)
    $raw = Get-Content $FilePath -Raw -Encoding UTF8
    $info = [ordered]@{
        file_path = $FilePath
        file_name = (Split-Path $FilePath -Leaf)
        task_id   = ""
        title     = ""
        wave      = "1"
        status    = "UNKNOWN"
        branch    = ""
        config    = $null
        handover  = $null
    }

    if ($raw -match '(?s)^---\r?\n(.*?)\r?\n---') {
        foreach ($line in ($Matches[1] -split '\r?\n')) {
            if ($line -match '^([a-z_]+):\s*(.+)$') {
                $k = $Matches[1].Trim()
                $v = ($Matches[2] -replace '\s+#.*$', '').Trim()
                if ($info.Contains($k)) { $info[$k] = $v }
            }
        }
    }
    $info.config   = Extract-JsonSection -Content $raw -StartTag "<!-- TASK-CONFIG-START -->" -EndTag "<!-- TASK-CONFIG-END -->"
    $info.handover = Extract-JsonSection -Content $raw -StartTag "<!-- HANDOVER-START -->"    -EndTag "<!-- HANDOVER-END -->"
    return [PSCustomObject]$info
}

# ---------- 自动并行分组：读 whitelist 与 depends_on，贪心分波 ----------
# 规则：同波内白名单零重叠、且任务之间无 depends_on 依赖；否则排到后续波次。
function Get-TaskFiles {
    param($Doc)
    $files = @()
    if ($Doc.config -and $Doc.config.whitelist) {
        foreach ($w in $Doc.config.whitelist) {
            $norm = ($w.ToString() -replace '\\', '/') -replace '^\./', ''
            $files += $norm.ToLower()
        }
    }
    return $files
}

function Get-ParallelGroups {
    param([array]$Docs)
    $remaining = @($Docs)
    $groups = @()
    $doneIds = New-Object 'System.Collections.Generic.HashSet[string]'
    $guard = 0
    while ($remaining.Count -gt 0 -and $guard -lt 100) {
        $guard++
        $current = @()
        $currentFiles = New-Object 'System.Collections.Generic.HashSet[string]'
        $nextRound = @()

        foreach ($d in $remaining) {
            # 依赖必须全部在前序波次完成，否则留到下一轮
            $depsReady = $true
            if ($d.config -and $d.config.depends_on) {
                foreach ($dep in @($d.config.depends_on)) {
                    if (-not $doneIds.Contains($dep.ToString().ToUpper())) {
                        $depsReady = $false
                        break
                    }
                }
            }
            if (-not $depsReady) {
                $nextRound += $d
                continue
            }

            # 白名单与当前波已占文件零重叠，有重叠则留到下一轮
            $files = @(Get-TaskFiles -Doc $d)
            $conflict = $false
            foreach ($f in $files) {
                if ($currentFiles.Contains($f)) {
                    $conflict = $true
                    break
                }
            }
            if ($conflict) {
                $nextRound += $d
                continue
            }

            foreach ($f in $files) { [void]$currentFiles.Add($f) }
            $current += $d
        }

        if ($current.Count -eq 0) {
            # 无法推进说明存在循环依赖：直接拒绝，禁止降级为并行或整批同时派发
            Write-Host ("[BLOCKED] 任务存在循环依赖，无法分波: " + (($remaining | ForEach-Object { $_.task_id }) -join ", ")) -ForegroundColor Red
            return $null
        }

        $groups += ,@($current)
        foreach ($d in $current) { [void]$doneIds.Add($d.task_id.ToUpper()) }
        $remaining = @($nextRound)
    }
    if ($remaining.Count -gt 0) {
        Write-Host ("[BLOCKED] 分波超过保护上限，剩余任务: " + (($remaining | ForEach-Object { $_.task_id }) -join ", ")) -ForegroundColor Red
        return $null
    }
    return ,$groups
}

# 两个任务的白名单交集（用于解释为何无法并行）
function Get-WhitelistOverlap {
    param($DocA, $DocB)
    $fa = @(Get-TaskFiles -Doc $DocA)
    $fb = @(Get-TaskFiles -Doc $DocB)
    $shared = @()
    foreach ($f in $fa) {
        if ($fb -contains $f) { $shared += $f }
    }
    return @($shared | Select-Object -Unique)
}

# 派发前并行机会校验：明确给出可并行数量，串行时逐波说明受限原因与拆分建议
function Write-ParallelPlanReport {
    param([array]$Groups)
    $allDocs = @()
    foreach ($g in @($Groups)) { $allDocs += @($g) }
    $total = $allDocs.Count
    $waveCount = @($Groups).Count
    $maxWave = 0
    foreach ($g in @($Groups)) {
        if (@($g).Count -gt $maxWave) { $maxWave = @($g).Count }
    }
    if ($total -le 1) {
        Write-Host "[SERIAL] 当前仅 $total 个 READY 任务，没有可并行任务；想提速可把后续工作拆成 whitelist 互不重叠的多个任务卡一起派发。" -ForegroundColor Yellow
        return
    }
    if ($maxWave -ge 2) {
        Write-Host "[PARALLEL] 并行校验通过：$total 个任务最多可同时并行 $maxWave 个（共 $waveCount 波），请同波次同时开多个会话执行，不要排队。" -ForegroundColor Green
    } else {
        Write-Host "[SERIAL] 并行校验提醒：$total 个 READY 任务被排成 $waveCount 波，每波只能跑 1 个，当前没有可并行任务。" -ForegroundColor Yellow
    }
    $earlier = @()
    for ($i = 0; $i -lt $waveCount; $i++) {
        $g = @($Groups[$i])
        $ids = ($g | ForEach-Object { $_.task_id }) -join ", "
        if ($g.Count -ge 2) {
            Write-Host ("  [WAVE {0}] 可并行 {1} 个: {2}" -f ($i + 1), $g.Count, $ids) -ForegroundColor Green
        } elseif ($earlier.Count -gt 0) {
            $d = $g[0]
            $reasons = @()
            foreach ($prev in $earlier) {
                $shared = @(Get-WhitelistOverlap -DocA $d -DocB $prev)
                if ($shared.Count -gt 0) {
                    $reasons += ("与 " + $prev.task_id + " 重叠文件 " + ($shared -join ", "))
                }
            }
            $reasonText = ($reasons | Select-Object -Unique) -join "；"
            if ([string]::IsNullOrWhiteSpace($reasonText)) { $reasonText = "受前序波次限制" }
            Write-Host ("  [WAVE {0}] 仅 1 个任务 {1}，串行原因: whitelist 重叠（{2}）。建议让重叠文件只归属一个任务，或拆成多个互不重叠的小任务卡，避免一轮只跑一个任务拖慢开发。" -f ($i + 1), $d.task_id, $reasonText) -ForegroundColor Yellow
        } else {
            Write-Host ("  [WAVE {0}] 可并行 {1} 个: {2}" -f ($i + 1), $g.Count, $ids) -ForegroundColor DarkCyan
        }
        $earlier += $g
    }
}

# ---------- 自动版本 tag：版本号只认 main 主干，合并成功后 patch 自动加一 ----------
# 从仓库最高 vX.Y.Z 递增，返回新 tag 名；无历史 tag 时用 v1.0.1 起步（v1.0.0 为宪法基线）
function Get-NextVersionTag {
    $tags = @(Invoke-QuietNative { git tag -l "v*" })
    $major = 1; $minor = 0; $patch = 0
    foreach ($t in $tags) {
        $tv = "$t".Trim()
        if ($tv -match '^v(\d+)\.(\d+)\.(\d+)$') {
            $a = [int]$Matches[1]; $b = [int]$Matches[2]; $c = [int]$Matches[3]
            if (($a -gt $major) -or ($a -eq $major -and $b -gt $minor) -or ($a -eq $major -and $b -eq $minor -and $c -gt $patch)) {
                $major = $a; $minor = $b; $patch = $c
            }
        }
    }
    return "v$major.$minor.$($patch + 1)"
}

function New-VersionTag {
    param([string]$Tag, [string]$TaskId)
    if ([string]::IsNullOrWhiteSpace($Tag)) { $Tag = Get-NextVersionTag }
    Invoke-QuietNative { git tag -a $Tag -m "feat: $TaskId 合并提交后自动递增版本" } | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] 版本 tag $Tag 创建失败，未收尾。请手动执行: git tag -a $Tag -m `"feat: $TaskId 合并提交后自动递增版本`" 后重跑 doctor。" -ForegroundColor Red
        return $false
    }
    Write-Host "  [TAG] 主干版本已自动递增至 $Tag" -ForegroundColor Green
    return $true
}

# 把 context/CURRENT.md 的版本行改成指定 tag；行缺失返回 $false
function Update-ReadmeVersion {
    param([string]$Tag)
    # README 若声明了「当前版本：`vX.Y.Z`」，同步为新 tag，避免发版后门面版本号漂移
    $readmeFile = Join-Path $RepoRoot "README.md"
    if (-not (Test-Path $readmeFile)) { return $false }
    $readmeRaw = Get-Content -LiteralPath $readmeFile -Raw -Encoding UTF8
    $readmePattern = '(当前版本[：:]\s*)`v\d+\.\d+\.\d+`'
    if ($readmeRaw -notmatch $readmePattern) { return $false }
    $newReadme = [regex]::Replace($readmeRaw, $readmePattern, { param($m) $m.Groups[1].Value + '`' + $Tag + '`' })
    if ($newReadme -eq $readmeRaw) { return $false }
    [IO.File]::WriteAllText($readmeFile, $newReadme, (New-Object Text.UTF8Encoding($false)))
    return $true
}

function Update-CurrentVersionFile {
    param([string]$Tag)
    $curFile = Join-Path $RepoRoot "context\CURRENT.md"
    if (-not (Test-Path $curFile)) { return $false }
    $raw = Get-Content $curFile -Raw -Encoding UTF8
    $pattern = '(\*\*当前版本\s*tag\*\*[：:]\s*)`v\d+\.\d+\.\d+`'
    if ($raw -notmatch $pattern) { return $false }
    $updated = [regex]::Replace($raw, $pattern, { param($m) $m.Groups[1].Value + '`' + $Tag + '`' })
    [IO.File]::WriteAllText($curFile, $updated, (New-Object Text.UTF8Encoding($false)))
    [void](Update-ReadmeVersion -Tag $Tag)
    return $true
}

# ---------- 自动合并：sync 巡检发现 READY_FOR_MERGE 时自动跑 collect ----------
# 通过 -NoAutoMerge 开关阻断 collect 末尾 sync 的递归回环
function Invoke-AutoMergeReady {
    param([array]$ReadyIds)
    foreach ($rid in $ReadyIds) {
        Write-Host "[AUTO-MERGE] 检测到任务 $rid 已完成验证，自动执行门禁合并..." -ForegroundColor Magenta
        & $PSCommandPath collect $rid -NoAutoMerge
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[AUTO-MERGE] 任务 $rid 自动合并未通过门禁或被打断，停止后续自动合并。" -ForegroundColor Yellow
            return
        }
    }
}

function Init-WorktreeEnv {
    param([string]$WtPath)
    # 1. 创建目录联接（Junction），零拷贝、免管理员权限复用依赖目录
    foreach ($dir in $SharedDepDirs) {
        $src = Join-Path $RepoRoot $dir
        $dst = Join-Path $WtPath $dir
        if ((Test-Path $src -PathType Container) -and (-not (Test-Path $dst))) {
            Invoke-QuietNative { cmd /c mklink /J "`"$dst`"" "`"$src`"" } | Out-Null
            if ($LASTEXITCODE -eq 0) {
                Write-Host "  [ENV] 已零拷贝映射依赖目录: $dir" -ForegroundColor DarkCyan
            }
        }
    }
    # 2. 复制测试环境文件
    foreach ($ef in $CopyEnvFiles) {
        $src = Join-Path $RepoRoot $ef
        $dst = Join-Path $WtPath $ef
        if ((Test-Path $src -PathType Leaf) -and (-not (Test-Path $dst))) {
            Copy-Item -Path $src -Destination $dst -Force
            Write-Host "  [ENV] 已复制测试配置文件: $ef" -ForegroundColor DarkCyan
        }
    }
}

# 关键安全动作：先用 rmdir 解除 Junction 映射，防止删除目录时误伤主仓库依赖
function Remove-JunctionLinks {
    param([string]$BasePath)
    foreach ($dir in $SharedDepDirs) {
        $dst = Join-Path $BasePath $dir
        if (Test-Path $dst) {
            $item = Get-Item $dst -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                Invoke-QuietNative { cmd /c rmdir "`"$dst`"" } | Out-Null
            }
        }
    }
}

function Remove-WorktreeSafely {
    param([string]$WtPath, [switch]$Force)
    if (-not (Test-Path $WtPath)) { return $true }
    Remove-JunctionLinks -BasePath $WtPath
    # 默认不带 --force：有未跟踪或未提交内容时 Git 会拒绝移除，避免静默丢代码
    if ($Force) {
        Invoke-QuietNative { git worktree remove --force $WtPath } | Out-Null
    } else {
        Invoke-QuietNative { git worktree remove $WtPath } | Out-Null
    }
    return (-not (Test-Path $WtPath))
}

# 合并或销毁后彻底清理任务分支残留：沙盒目录、本地分支、远端同名分支与 worktree 元数据
function Remove-TaskBranchArtifacts {
    param([string]$WtPath, [string[]]$Branches, [switch]$ForceBranch)
    $root = $RepoRoot
    $removedWt = @()
    $removedLocal = @()
    $removedRemote = @()
    $warnings = @()

    if (-not [string]::IsNullOrWhiteSpace($WtPath) -and (Test-Path -LiteralPath $WtPath)) {
        if (Remove-WorktreeSafely -WtPath $WtPath -Force) {
            $removedWt += $WtPath
        } elseif (Test-Path -LiteralPath $WtPath) {
            $warnings += "沙盒目录未能移除: $WtPath（可重试 drop <Txx> 或手动删除该目录）"
        }
    }
    Invoke-QuietNative { git -C $root worktree prune } | Out-Null

    $hasOrigin = $false
    Invoke-QuietNative { git -C $root remote get-url origin } | Out-Null
    if ($LASTEXITCODE -eq 0) { $hasOrigin = $true }

    foreach ($b in @($Branches)) {
        if ([string]::IsNullOrWhiteSpace($b)) { continue }
        Invoke-QuietNative { git -C $root show-ref --verify --quiet "refs/heads/$b" } | Out-Null
        if ($LASTEXITCODE -eq 0) {
            if ($ForceBranch) {
                Invoke-QuietNative { git -C $root branch -D $b } | Out-Null
            } else {
                Invoke-QuietNative { git -C $root branch -d $b } | Out-Null
            }
            Invoke-QuietNative { git -C $root show-ref --verify --quiet "refs/heads/$b" } | Out-Null
            if ($LASTEXITCODE -eq 0) {
                $warnings += "本地分支未删除: $b（可能被其他工作树占用或仍有未合并提交，可手动执行 git branch -D $b）"
            } else {
                $removedLocal += $b
            }
        }
        if ($hasOrigin) {
            $remoteHit = (Invoke-QuietNative { git -C $root ls-remote --heads origin $b }) | Out-String
            if (-not [string]::IsNullOrWhiteSpace($remoteHit)) {
                Invoke-QuietNative { git -C $root push origin --delete $b } | Out-Null
                if ($LASTEXITCODE -eq 0) {
                    $removedRemote += $b
                } else {
                    $warnings += "远端分支删除失败: origin/$b（可手动执行 git push origin --delete $b）"
                }
            }
        }
    }

    return [pscustomobject]@{
        Worktree       = @($removedWt)
        LocalBranches  = @($removedLocal)
        RemoteBranches = @($removedRemote)
        Warnings       = @($warnings)
    }
}

function Get-ArchivedTaskIds {
    $ids = New-Object System.Collections.Generic.HashSet[string]
    if (Test-Path $ArchiveDir) {
        Get-ChildItem -Path $ArchiveDir -Filter "T*.md" -Recurse | ForEach-Object {
            if ($_.BaseName -match '^(T\d+)') { [void]$ids.Add($Matches[1].ToUpper()) }
        }
    }
    if (Test-Path $TasksDir) {
        Get-ChildItem -Path $TasksDir -Filter "T*.md" | ForEach-Object {
            $d = Parse-TaskDoc -FilePath $_.FullName
            if ($d.status -eq "ARCHIVED" -and $d.task_id) { [void]$ids.Add($d.task_id.ToUpper()) }
        }
    }
    # 跨迭代复用 Txx 编号时，归档区旧任务号不得误判本轮同号任务已完成
    if (Test-Path $TasksDir) {
        Get-ChildItem -Path $TasksDir -Filter "T*.md" | ForEach-Object {
            $d = Parse-TaskDoc -FilePath $_.FullName
            if ($d.task_id -and $d.status -ne "ARCHIVED") { [void]$ids.Remove($d.task_id.ToUpper()) }
        }
    }
    return $ids
}

function Unlock-DependentTasks {
    if (-not (Test-Path $TasksDir)) { return @() }
    # PowerShell 会把集合返回值按管道枚举，单元素会退化为字符串，必须显式收成数组
    $archived = @(Get-ArchivedTaskIds)
    $unlocked = @()

    Get-ChildItem -Path $TasksDir -Filter "T*.md" | Sort-Object Name | ForEach-Object {
        $doc = Parse-TaskDoc -FilePath $_.FullName
        if ($doc.status -ne "WAITING") { return }

        $deps = @()
        if ($doc.config -and $doc.config.depends_on) { $deps = @($doc.config.depends_on) }
        $allMet = $true
        foreach ($dep in $deps) {
            if (-not $archived.Contains($dep.ToString().ToUpper())) {
                $allMet = $false
                break
            }
        }

        if ($allMet) {
            $raw = Get-Content $_.FullName -Raw -Encoding UTF8
            $updated = $raw -replace '(?m)^status:\s*WAITING\b', 'status: READY'
            Set-Content -Path $_.FullName -Value $updated -Encoding UTF8
            $unlocked += $doc.task_id
            Write-Host "  [UNLOCKED] $($doc.task_id) 前置依赖已全部归档，自动解锁为 READY！" -ForegroundColor Green
        }
    }
    return $unlocked
}

function Update-ProjectMap {
    param($Doc, [string]$ArchiveRelPath = "")
    $utf8NoBom = New-Object Text.UTF8Encoding($false)
    if (-not (Test-Path $MapFile)) {
        $header = "# PROJECT_MAP — 项目模块与接口地图`n`n<!-- MAP-TABLE-START -->`n| 归档日期 | 任务号 | 核心模块与交付文件 | 对外暴露接口 / 能力摘要 |`n| :--- | :--- | :--- | :--- |`n<!-- MAP-TABLE-END -->`n"
        [IO.File]::WriteAllText($MapFile, $header, $utf8NoBom)
    }
    $files = if ($Doc.handover -and $Doc.handover.delivered_files) { ($Doc.handover.delivered_files -join ", ") } else { "见归档文档" }
    $iface = if ($Doc.handover -and $Doc.handover.public_interface) { $Doc.handover.public_interface } else { $Doc.title }
    # 修复任务的根因追加进展望摘要，后续排障可直接按关键词在项目地图里检索
    $rootCause = ""
    if ($Doc.handover -and ($Doc.handover.PSObject.Properties.Name -contains "root_cause")) {
        $rootCause = "$($Doc.handover.root_cause)".Trim()
    }
    if (-not [string]::IsNullOrWhiteSpace($rootCause)) {
        $iface = "根因: $rootCause；接口: $iface"
    }
    $filesCell = Format-MarkdownCell $files
    $ifaceCell = Format-MarkdownCell $iface
    # 任务号单元格链接到归档任务卡，便于从项目地图一键回看 HANDOVER 回执
    $taskCell = "``$($Doc.task_id)``"
    if (-not [string]::IsNullOrWhiteSpace($ArchiveRelPath)) {
        $segments = @((($ArchiveRelPath -replace '\\', '/').TrimStart('/') -split '/') |
            Where-Object { $_ -ne "" } |
            ForEach-Object { ([System.Uri]::EscapeDataString($_)).Replace("(", "%28").Replace(")", "%29") })
        if ($segments.Count -gt 0) {
            $taskCell = "[$taskCell]($($segments -join '/'))"
        }
    }
    $row = "| $(Get-Date -Format 'yyyy-MM-dd') | $taskCell | ``$filesCell`` | $ifaceCell |"

    $existing = Get-Content $MapFile -Raw -Encoding UTF8
    if ($existing -match '(?s)(<!-- MAP-TABLE-START -->)(.*?)(<!-- MAP-TABLE-END -->)') {
        $startTag = $Matches[1]
        $innerRaw = $Matches[2]
        $endTag   = $Matches[3]
        $innerLines = ($innerRaw -split '\r?\n') | Where-Object {
            -not [string]::IsNullOrWhiteSpace($_) -and ($_ -notmatch '暂无业务模块')
        }
        $updatedInner = ($innerLines + $row) -join "`n"
        $replacement = "$startTag`n$updatedInner`n$endTag"
        $updated = [regex]::Replace($existing, '(?s)<!-- MAP-TABLE-START -->.*?<!-- MAP-TABLE-END -->', { param($m) $replacement })
        [IO.File]::WriteAllText($MapFile, $updated, $utf8NoBom)
    } else {
        Add-Content -Path $MapFile -Value $row -Encoding UTF8
    }
    Write-Host "  [MAP] 已自动更新项目现状地图: docs/PROJECT_MAP.md" -ForegroundColor DarkCyan
}

function Update-SessionLog {
    param($Doc)
    $utf8NoBom = New-Object Text.UTF8Encoding($false)
    $contextDir = Split-Path $SessionLogFile -Parent
    if (-not (Test-Path $contextDir)) {
        New-Item -ItemType Directory -Force -Path $contextDir | Out-Null
    }
    if (-not (Test-Path $SessionLogFile)) {
        $header = "# SESSION_LOG — 跨 Agent 开发与交接流水账`n`n> 按时间倒序记录。每次有效开发、排障或 collect 归档收尾时追加一条。`n"
        [IO.File]::WriteAllText($SessionLogFile, $header, $utf8NoBom)
    }

    $files = if ($Doc.handover -and $Doc.handover.delivered_files) { ($Doc.handover.delivered_files -join ", ") } else { "见归档文档" }
    $iface = if ($Doc.handover -and $Doc.handover.public_interface) { $Doc.handover.public_interface } else { "无" }
    $notes = if ($Doc.handover -and $Doc.handover.context_notes) { $Doc.handover.context_notes } else { "无" }
    $nextAct = if ($Doc.handover -and $Doc.handover.next_action) { $Doc.handover.next_action } else { "运行 sync 检查后续波次" }
    $fixLine = ""
    $rootCauseLog = ""
    $reproLog = ""
    if ($Doc.handover -and ($Doc.handover.PSObject.Properties.Name -contains "root_cause")) {
        $rootCauseLog = "$($Doc.handover.root_cause)".Trim()
    }
    if ($Doc.handover -and ($Doc.handover.PSObject.Properties.Name -contains "repro_cmd")) {
        $reproLog = "$($Doc.handover.repro_cmd)".Trim()
    }
    if ($rootCauseLog -or $reproLog) {
        $fixLine = "- **根因与复现**：根因：$rootCauseLog；复现命令：$reproLog`n"
    }
    $entry = @"
## $(Get-Date -Format 'yyyy-MM-dd HH:mm') | Agent: Sub-Agent ($($Doc.task_id)) | 归档 $($Doc.title)
- **改动摘要**：交付文件 ``$files``；对外接口：$iface
$fixLine- **交接与坑点备注**：$notes
- **验证结果**：门禁 3 白名单与门禁 4 ``verify_cmd`` 实测通过，已 Squash 合并至 ``main``。
- **遗留 / 下一步**：$nextAct
"@

    $existing = Get-Content $SessionLogFile -Raw -Encoding UTF8
    $firstSection = $existing.IndexOf("`n## ")
    if ($firstSection -ge 0) {
        $updated = $existing.Insert($firstSection + 1, "$entry`n`n")
    } else {
        $updated = $existing.TrimEnd() + "`n`n$entry`n"
    }
    [IO.File]::WriteAllText($SessionLogFile, $updated, $utf8NoBom)
    Write-Host "  [CONTEXT] 已自动追加交接流水账: context/SESSION_LOG.md" -ForegroundColor DarkCyan
}

# ---------------- 用户文档分片：任务专属分片 + collect 自动汇总到 README / 小白操作手册 ----------------
# 共享汇总文档禁止写进任务白名单；任务只写自己的功能分片，collect 串行汇总，避免并行任务互相冲突。
function Get-TaskUserDoc {
    param($Doc)
    if ($null -eq $Doc -or $null -eq $Doc.config) { return "" }
    $prop = $Doc.config.PSObject.Properties["user_doc"]
    if ($null -eq $prop) { return "" }
    $val = "$($prop.Value)".Trim()
    # 缺失字段与显式空串一律返回 ""，交给 dispatch 拦截；禁止把空串当作 N/A 放行
    if ([string]::IsNullOrWhiteSpace($val)) { return "" }
    if ($val -ieq "N/A") { return "N/A" }
    return ($val -replace '\\', '/')
}

function Test-UserDocPathValid {
    param([string]$PathValue)
    return ($PathValue -match '^docs/user-docs/[a-z0-9][a-z0-9-]*\.md$')
}

# 分片格式校验：一级标题 + 「## README 摘要」+ 「## 小白操作手册」，三处均非空
function Test-UserDocFragment {
    param([string]$Path)
    $res = @{ Ok = $false; Reason = ""; Title = ""; Readme = ""; Guide = "" }
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) {
        $res.Reason = "文件不存在"
        return $res
    }
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $titleMatch = [regex]::Match($raw, '(?m)^#\s+(.+?)\s*$')
    if (-not $titleMatch.Success -or [string]::IsNullOrWhiteSpace($titleMatch.Groups[1].Value)) {
        $res.Reason = "缺少一级标题（如「# 登录命令」）"
        return $res
    }
    $readmeMatch = [regex]::Match($raw, '(?ms)^##\s+README\s*摘要\s*$(.*?)(?=^##\s+|\z)')
    if (-not $readmeMatch.Success) {
        $res.Reason = "缺少「## README 摘要」章节"
        return $res
    }
    $guideMatch = [regex]::Match($raw, '(?ms)^##\s+小白操作手册\s*$(.*?)(?=^##\s+|\z)')
    if (-not $guideMatch.Success) {
        $res.Reason = "缺少「## 小白操作手册」章节"
        return $res
    }
    $readmeBody = $readmeMatch.Groups[1].Value.Trim()
    $guideBody = $guideMatch.Groups[1].Value.Trim()
    if ([string]::IsNullOrWhiteSpace($readmeBody)) {
        $res.Reason = "「## README 摘要」内容为空"
        return $res
    }
    if ([string]::IsNullOrWhiteSpace($guideBody)) {
        $res.Reason = "「## 小白操作手册」内容为空"
        return $res
    }
    $res.Ok = $true
    $res.Title = $titleMatch.Groups[1].Value.Trim()
    $res.Readme = $readmeBody
    $res.Guide = $guideBody
    return $res
}

# 汇总 docs/user-docs/*.md 分片到 README.md 与 docs/小白操作手册.md 的自动标记区块
function Update-UserDocs {
    param($Doc)
    $utf8NoBom = New-Object Text.UTF8Encoding($false)
    $userDocsDir = Join-Path $RepoRoot "docs\user-docs"
    $readmePath  = Join-Path $RepoRoot "README.md"
    $guidePath   = Join-Path $RepoRoot "docs\小白操作手册.md"
    if (-not (Test-Path -LiteralPath $readmePath) -or -not (Test-Path -LiteralPath $guidePath)) {
        Write-Host "[ERROR] 缺少 README.md 或 docs/小白操作手册.md，无法汇总用户文档。" -ForegroundColor Red
        return $false
    }
    $fragments = @()
    if (Test-Path -LiteralPath $userDocsDir) {
        $fragments = @(Get-ChildItem -LiteralPath $userDocsDir -Filter "*.md" -File | Sort-Object Name)
    }
    $readmeItems = @()
    $guideItems = @()
    foreach ($f in $fragments) {
        $chk = Test-UserDocFragment -Path $f.FullName
        if (-not $chk.Ok) {
            Write-Host "[ERROR] 用户文档分片不合格：docs/user-docs/$($f.Name)（$($chk.Reason)）" -ForegroundColor Red
            return $false
        }
        $rel = "docs/user-docs/$($f.Name)"
        $readmeItems += "### $($chk.Title)`n`n$($chk.Readme)`n`n详见 [$rel]($rel)。"
        $guideItems += "### $($chk.Title)`n`n$($chk.Guide)"
    }
    $readmeInner = if ($readmeItems.Count -gt 0) { $readmeItems -join "`n`n" } else { "（暂无用户功能）" }
    $guideInner  = if ($guideItems.Count -gt 0) { $guideItems -join "`n`n" } else { "（暂无用户功能）" }

    $readmePattern = '(?s)<!-- AUTO-USER-DOCS-README-START -->.*?<!-- AUTO-USER-DOCS-README-END -->'
    $readmeRaw = Get-Content -LiteralPath $readmePath -Raw -Encoding UTF8
    if ($readmeRaw -notmatch $readmePattern) {
        Write-Host "[ERROR] README.md 缺少自动汇总标记区块（AUTO-USER-DOCS-README-START / END）。" -ForegroundColor Red
        return $false
    }
    $newReadmeBlock = "<!-- AUTO-USER-DOCS-README-START -->`n$readmeInner`n<!-- AUTO-USER-DOCS-README-END -->"
    $updatedReadme = [regex]::Replace($readmeRaw, $readmePattern, { param($m) $newReadmeBlock })
    [IO.File]::WriteAllText($readmePath, $updatedReadme, $utf8NoBom)

    $guidePattern = '(?s)<!-- AUTO-USER-DOCS-GUIDE-START -->.*?<!-- AUTO-USER-DOCS-GUIDE-END -->'
    $guideRaw = Get-Content -LiteralPath $guidePath -Raw -Encoding UTF8
    if ($guideRaw -notmatch $guidePattern) {
        Write-Host "[ERROR] docs/小白操作手册.md 缺少自动汇总标记区块（AUTO-USER-DOCS-GUIDE-START / END）。" -ForegroundColor Red
        return $false
    }
    $newGuideBlock = "<!-- AUTO-USER-DOCS-GUIDE-START -->`n$guideInner`n<!-- AUTO-USER-DOCS-GUIDE-END -->"
    $updatedGuide = [regex]::Replace($guideRaw, $guidePattern, { param($m) $newGuideBlock })
    [IO.File]::WriteAllText($guidePath, $updatedGuide, $utf8NoBom)

    Write-Host "  [USERDOC] 已汇总 $($fragments.Count) 篇用户文档分片到 README.md 与 docs/小白操作手册.md" -ForegroundColor DarkCyan
    return $true
}

# ---------------- 垃圾回收：日志/备份/孤儿沙盒/孤立分支/构建缓存 ----------------
# 设计原则：只回收「可再生成」或「已合并且任务已归档」的本地文件；默认预览，-Apply 才删除。
# 活跃任务（READY/WAITING/RUNNING/READY_FOR_MERGE/BLOCKED）的沙盒与分支永不回收。
function Invoke-GarbageCollection {
    param(
        [switch]$Apply,
        [switch]$Quiet,
        [switch]$SummaryOnly
    )

    $cutoff = (Get-Date).AddDays(-$GcRetentionDays)
    $root = (Resolve-Path $RepoRoot).Path
    $repoLeaf = Split-Path $root -Leaf
    $parentDir = Split-Path $root -Parent
    $targets = New-Object System.Collections.ArrayList
    $skips = New-Object System.Collections.ArrayList

    function Get-DirSizeSafe {
        param([string]$Path)
        $rootItem = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if ($null -eq $rootItem) { return [int64]0 }
        if (-not $rootItem.PSIsContainer) { return [int64]$rootItem.Length }
        if ($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint) { return [int64]0 }
        $total = [int64]0
        $stack = New-Object System.Collections.Stack
        $stack.Push($rootItem.FullName)
        while ($stack.Count -gt 0) {
            $dir = $stack.Pop()
            foreach ($child in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)) {
                if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                if ($child.PSIsContainer) { $stack.Push($child.FullName) } else { $total += [int64]$child.Length }
            }
        }
        return $total
    }

    function Add-Target {
        param([string]$Path, [string]$Kind, [string]$Method, [string]$Ref = "")
        if (-not (Test-Path -LiteralPath $Path)) { return }
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if ($null -eq $item) { return }
        $size = [int64]0
        if ($item.PSIsContainer) {
            $size = Get-DirSizeSafe -Path $Path
        } else {
            $size = [int64]$item.Length
        }
        [void]$targets.Add([pscustomobject]@{ Path = $Path; Kind = $Kind; Method = $Method; Ref = $Ref; Size = $size })
    }

    function Get-RelPath {
        param([string]$Path)
        $full = [IO.Path]::GetFullPath($Path)
        $prefix = $root.TrimEnd('\') + '\'
        if ($full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
            return $full.Substring($prefix.Length)
        }
        return $full
    }

    function Get-LatestWriteTime {
        param([string]$Path)
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if ($null -eq $item) { return [datetime]::MinValue }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $item.LastWriteTime }
        $latest = $item.LastWriteTime
        if ($item.PSIsContainer) {
            $stack = New-Object System.Collections.Stack
            $stack.Push($item.FullName)
            while ($stack.Count -gt 0) {
                $dir = $stack.Pop()
                foreach ($child in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)) {
                    if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                    if ($child.LastWriteTime -gt $latest) { $latest = $child.LastWriteTime }
                    if ($child.PSIsContainer) { $stack.Push($child.FullName) }
                }
            }
        }
        return $latest
    }

    function Test-HasReparsePoint {
        param([string]$Path)
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if ($null -eq $item) { return $false }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $true }
        if (-not $item.PSIsContainer) { return $false }
        $stack = New-Object System.Collections.Stack
        $stack.Push($item.FullName)
        while ($stack.Count -gt 0) {
            $dir = $stack.Pop()
            foreach ($child in @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)) {
                if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { return $true }
                if ($child.PSIsContainer) { $stack.Push($child.FullName) }
            }
        }
        return $false
    }

    function Test-ProtectedRelPath {
        param([string]$RelPath)
        $norm = $RelPath.Trim().TrimEnd('/').Replace('/', '\')
        foreach ($p in $GcProtectedRelPaths) {
            if ($norm -ieq $p -or $norm.StartsWith($p + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        return $false
    }

    function Get-NormalizedPath {
        param([string]$Path)
        try { return [IO.Path]::GetFullPath($Path.Replace('/', '\')).TrimEnd('\').ToLowerInvariant() }
        catch { return $Path.Replace('/', '\').TrimEnd('\').ToLowerInvariant() }
    }

    function Test-IgnoredUntrackedPath {
        param([string]$RelPath)
        $norm = $RelPath.Trim().TrimEnd('/').Replace('/', '\')
        Invoke-QuietNative { git -C $root check-ignore -q -- $norm } | Out-Null
        if ($LASTEXITCODE -ne 0) { return $false }
        $tracked = ((Invoke-QuietNative { git -C $root ls-files -- $norm }) | Out-String).Trim()
        return [string]::IsNullOrWhiteSpace($tracked)
    }

    $rootNorm = Get-NormalizedPath $root

    # 0) 只在主干执行，避免在沙盒内误删共享资源（空仓库首次提交前 HEAD 为游离状态，视同 main）
    $branch = ((Invoke-QuietNative { git -C $root rev-parse --abbrev-ref HEAD }) | Out-String).Trim()
    if ($branch -ne "main" -and $branch -ne "HEAD") {
        if ($SummaryOnly) { return [pscustomobject]@{ Count = 0; Size = [int64]0; Skipped = 0 } }
        if (-not $Quiet) { Write-Host "[GC-SKIP] 当前分支为 '$branch'，垃圾回收仅在 main 执行。" -ForegroundColor Yellow }
        return
    }

    # 1) 超期会话日志与 -Force 备份；skill-gap.log 属长期缺口记录，永不回收
    if (Test-Path $LogsDir) {
        Get-ChildItem -LiteralPath $LogsDir -File -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $cutoff -and $_.Name -like "*.log" -and $_.Name -ne "skill-gap.log" } |
            ForEach-Object { Add-Target $_.FullName "超期日志" "file" }
        Get-ChildItem -LiteralPath $LogsDir -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $cutoff -and $_.Name -like "backup-*" } |
            ForEach-Object { Add-Target $_.FullName "旧备份" "file" }
        $allow = Join-Path $LogsDir ".squash_allowlist"
        if ((Test-Path $allow) -and ((Get-Item $allow -Force).LastWriteTime -lt (Get-Date).AddDays(-1))) {
            Add-Target $allow "失效合并凭据" "file"
        }
    }

    # 2) 活跃任务号集合：这些任务的沙盒与分支一律保留
    $activeIds = @{}
    $busyStatus = @("READY", "WAITING", "RUNNING", "READY_FOR_MERGE", "BLOCKED")
    if (Test-Path $TasksDir) {
        Get-ChildItem -LiteralPath $TasksDir -Filter "T*.md" -File | ForEach-Object {
            $doc = Parse-TaskDoc -FilePath $_.FullName
            if (-not [string]::IsNullOrWhiteSpace($doc.task_id)) {
                $activeIds["$($doc.task_id)".ToUpper()] = "$($doc.status)".ToUpper()
            }
        }
    }

    # 3) 孤儿与废弃沙盒（同级目录 <repo>-wt-Txx）与系统临时工作区内的外部 worktree
    $tempWorkspaceNorm = ""
    if (-not [string]::IsNullOrWhiteSpace($GcTempWorkspaceDir)) {
        $tempWorkspaceNorm = Get-NormalizedPath $GcTempWorkspaceDir
    }
    $externalWorktreePaths = New-Object System.Collections.ArrayList
    $registered = @{}
    $wtRaw = ((Invoke-QuietNative { git -C $root worktree list --porcelain }) | Out-String)
    foreach ($line in ($wtRaw -split '\r?\n')) {
        if ($line -match '^worktree\s+(.+)$') {
            $p = $Matches[1].Trim().Replace('/', '\').TrimEnd('\')
            $registered[$p.ToLower()] = $true
            if ($tempWorkspaceNorm -ne "" -and (Test-Path -LiteralPath $p) -and (Get-NormalizedPath $p).StartsWith($tempWorkspaceNorm + '\', [StringComparison]::OrdinalIgnoreCase)) {
                [void]$externalWorktreePaths.Add($p)
            }
        }
    }
    if (Test-Path $parentDir) {
        $wtPattern = "(?i)^" + [regex]::Escape($repoLeaf) + "-wt-T\d+$"
        Get-ChildItem -LiteralPath $parentDir -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match $wtPattern } |
            ForEach-Object {
                $dir = $_
                $tid = ($dir.Name -replace ("(?i)^" + [regex]::Escape($repoLeaf) + "-wt-"), "").ToUpper()
                if ($activeIds.ContainsKey($tid) -and ($busyStatus -contains $activeIds[$tid])) {
                    [void]$skips.Add("$($dir.Name)（任务 $tid 仍为 $($activeIds[$tid])）")
                    return
                }
                $key = $dir.FullName.Replace('/', '\').TrimEnd('\').ToLower()
                if ($registered.ContainsKey($key)) {
                    $dirty = ((Invoke-QuietNative { git -C $dir.FullName status --porcelain }) | Out-String).Trim()
                    if (-not [string]::IsNullOrWhiteSpace($dirty)) {
                        [void]$skips.Add("$($dir.Name)（沙盒有未提交改动）")
                        return
                    }
                    Add-Target $dir.FullName "废弃沙盒" "worktree"
                } elseif (Test-Path (Join-Path $dir.FullName ".ai\scripts\orchestrate.ps1")) {
                    # 未注册且确属本骨架产物才考虑回收；必须先核验干净，无法核验一律保留
                    $orphanCheckOk = $false
                    $orphanDirty = ""
                    if (Test-Path (Join-Path $dir.FullName ".git")) {
                        $orphanRaw = ((Invoke-QuietNative { git -C $dir.FullName status --porcelain }) | Out-String)
                        if ($LASTEXITCODE -eq 0) {
                            $orphanCheckOk = $true
                            $orphanDirty = $orphanRaw.Trim()
                        }
                    }
                    if (-not $orphanCheckOk) {
                        [void]$skips.Add("$($dir.Name)（孤儿沙盒无法核验未提交改动，保留待人工确认）")
                        return
                    }
                    if (-not [string]::IsNullOrWhiteSpace($orphanDirty)) {
                        $dirtyCount = @($orphanDirty -split '\r?\n').Count
                        [void]$skips.Add("$($dir.Name)（孤儿沙盒有 $dirtyCount 项未提交改动，保留待人工确认）")
                        return
                    }
                    Add-Target $dir.FullName "孤儿沙盒" "orphan"
                }
            }
    }

    # 3.5) 注册在系统临时工作区内的外部旧沙盒：必须干净且超期才回收，否则保留待人工确认
    $externalWorktreeSkip = New-Object System.Collections.Generic.HashSet[string]
    foreach ($wtPath in $externalWorktreePaths) {
        $wtNorm = Get-NormalizedPath $wtPath
        if ($wtNorm -ieq $rootNorm) { continue }
        if (-not (Test-Path -LiteralPath $wtPath)) { continue }
        $wtStatusRaw = ((Invoke-QuietNative { git -C $wtPath status --porcelain }) | Out-String)
        $wtStatusOk = ($LASTEXITCODE -eq 0)
        $wtDirty = $wtStatusRaw.Trim()
        if (-not $wtStatusOk -or -not [string]::IsNullOrWhiteSpace($wtDirty)) {
            [void]$externalWorktreeSkip.Add($wtNorm)
            [void]$skips.Add("$(Split-Path -Leaf $wtPath)（外部沙盒有未提交改动或无法核验，保留待人工确认）")
            continue
        }
        if ((Get-LatestWriteTime -Path $wtPath) -lt $cutoff) {
            [void]$externalWorktreeSkip.Add($wtNorm)
            Add-Target $wtPath "外部旧沙盒" "externalWorktree"
        }
    }

    # 4) 已合并且任务卡已归档的孤立分支；未合并分支只提示不动
    $mergedRaw = ((Invoke-QuietNative { git -C $root branch --merged main "--format=%(refname:short)" }) | Out-String)
    foreach ($line in ($mergedRaw -split '\r?\n')) {
        $bn = $line.Trim()
        if ($bn -match '^(feat|fix)/(T\d+)-') { $tid = $Matches[2].ToUpper() } else { continue }
        if ($activeIds.ContainsKey($tid) -and ($busyStatus -contains $activeIds[$tid])) { continue }
        [void]$targets.Add([pscustomobject]@{ Path = "(branch) $bn"; Kind = "已合并分支"; Method = "branch"; Ref = $bn; Size = [int64]0 })
    }
    $allBranchRaw = ((Invoke-QuietNative { git -C $root branch --format="%(refname:short)" }) | Out-String)
    foreach ($line in ($allBranchRaw -split '\r?\n')) {
        $bn = $line.Trim()
        if ($bn -match '^(feat|fix)/(T\d+)-') {
            $mergedHit = @($targets | Where-Object { $_.Method -eq "branch" -and $_.Ref -eq $bn }).Count -gt 0
            if (-not $mergedHit) { [void]$skips.Add("$bn（未合并到 main，保留）") }
        }
    }

    # 4.5) 可再生成的旧构建产物与旧安装包目录（仅回收已忽略、无 tracked 文件且超保留期的目录；当前构建与最新/当前输出始终保留）
    $seenTargetPaths = New-Object System.Collections.Generic.HashSet[string]
    foreach ($existingTarget in $targets) {
        if ($existingTarget.Method -ne "branch") { [void]$seenTargetPaths.Add((Get-NormalizedPath $existingTarget.Path)) }
    }
    $keepBuildNorms = @()
    foreach ($kp in $GcKeepBuildPaths) {
        if (-not [string]::IsNullOrWhiteSpace($kp)) { $keepBuildNorms += Get-NormalizedPath (Join-Path $root $kp) }
    }
    foreach ($buildPattern in $GcLegacyBuildPatterns) {
        if ([string]::IsNullOrWhiteSpace($buildPattern)) { continue }
        # 含通配符时按模式匹配子目录；不含通配符时目录自身就是候选（Get-ChildItem 对精确目录只会列出内容）
        $matchedDirs = @()
        if ($buildPattern -match '[*?\[]') {
            $matchedDirs = @(Get-ChildItem -Path (Join-Path $root $buildPattern) -Directory -Force -ErrorAction SilentlyContinue)
        } else {
            $exactBuildPath = Join-Path $root $buildPattern
            if (Test-Path -LiteralPath $exactBuildPath -PathType Container) { $matchedDirs = @(Get-Item -LiteralPath $exactBuildPath -Force) }
        }
        foreach ($buildDir in $matchedDirs) {
            if ($buildDir.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            $buildNorm = Get-NormalizedPath $buildDir.FullName
            if (-not $buildNorm.StartsWith($rootNorm + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }
            $keepHit = $false
            foreach ($kn in $keepBuildNorms) {
                if ($buildNorm -eq $kn -or $kn.StartsWith($buildNorm + '\') -or $buildNorm.StartsWith($kn + '\')) { $keepHit = $true; break }
            }
            if ($keepHit) { continue }
            if ($seenTargetPaths.Contains($buildNorm)) { continue }
            $buildRel = $buildDir.FullName.Substring($root.TrimEnd('\').Length + 1)
            if (-not (Test-IgnoredUntrackedPath $buildRel)) { continue }
            if ((Get-LatestWriteTime -Path $buildDir.FullName) -lt $cutoff) {
                [void]$seenTargetPaths.Add($buildNorm)
                Add-Target $buildDir.FullName "旧构建产物" "file"
            }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($GcReleaseDirPrefix)) {
        $releaseDirs = @(Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name.StartsWith($GcReleaseDirPrefix, [StringComparison]::OrdinalIgnoreCase) -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
        if ($releaseDirs.Count -gt 0) {
            $pkgOutNorm = ""
            $pkgVersion = ""
            try {
                $packagePath = Join-Path $root "package.json"
                if (Test-Path -LiteralPath $packagePath) {
                    $pkgData = Get-Content -LiteralPath $packagePath -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($pkgData.version) { $pkgVersion = [string]$pkgData.version }
                    $outDir = [string]$pkgData.build.directories.output
                    if (-not [string]::IsNullOrWhiteSpace($outDir)) {
                        $outPath = Join-Path $root ($outDir.Replace('/', '\'))
                        if (Test-Path -LiteralPath $outPath) { $pkgOutNorm = Get-NormalizedPath $outPath }
                    }
                }
            } catch { }
            $sortedRelease = @($releaseDirs | Sort-Object @{ Expression = {
                $verText = $_.Name.Substring($GcReleaseDirPrefix.Length)
                $verMatch = [regex]::Match($verText, '(\d+(?:\.\d+){0,3})')
                if ($verMatch.Success) { try { [version]$verMatch.Groups[1].Value } catch { [version]"0.0.0" } } else { [version]"0.0.0" }
            }; Descending = $true }, @{ Expression = { $_.LastWriteTime }; Descending = $true })
            $keepRelease = New-Object System.Collections.Generic.HashSet[string]
            if ($sortedRelease.Count -gt 0) { [void]$keepRelease.Add((Get-NormalizedPath $sortedRelease[0].FullName)) }
            if ($pkgOutNorm -ne "") { [void]$keepRelease.Add($pkgOutNorm) }
            if ($pkgVersion -ne "") {
                $verDir = Join-Path $root ($GcReleaseDirPrefix + $pkgVersion)
                if (Test-Path -LiteralPath $verDir) { [void]$keepRelease.Add((Get-NormalizedPath $verDir)) }
            }
            foreach ($rd in $sortedRelease) {
                $rdNorm = Get-NormalizedPath $rd.FullName
                if ($keepRelease.Contains($rdNorm)) { continue }
                if ($seenTargetPaths.Contains($rdNorm)) { continue }
                $rdRel = $rd.FullName.Substring($root.TrimEnd('\').Length + 1)
                if (-not (Test-IgnoredUntrackedPath $rdRel)) { continue }
                if ((Get-LatestWriteTime -Path $rd.FullName) -lt $cutoff) {
                    [void]$seenTargetPaths.Add($rdNorm)
                    Add-Target $rd.FullName "旧安装包目录" "file"
                }
            }
        }
    }

    # 4.8) 系统临时工作区中的旧目录（已注册 worktree 单独处理；含 .git 的其他仓库目录一律保留，避免跨项目误删）
    if ($tempWorkspaceNorm -ne "" -and (Test-Path -LiteralPath $GcTempWorkspaceDir)) {
        foreach ($tempDir in @(Get-ChildItem -LiteralPath $GcTempWorkspaceDir -Directory -Force -ErrorAction SilentlyContinue)) {
            if ($tempDir.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            $tempNorm = Get-NormalizedPath $tempDir.FullName
            if ($seenTargetPaths.Contains($tempNorm)) { continue }
            if ($externalWorktreeSkip.Contains($tempNorm)) { continue }
            $registeredHere = $false
            foreach ($wtPath in $externalWorktreePaths) {
                if ((Get-NormalizedPath $wtPath) -eq $tempNorm) { $registeredHere = $true; break }
            }
            if ($registeredHere) { continue }
            if (Test-Path -LiteralPath (Join-Path $tempDir.FullName ".git")) { continue }
            if ((Get-LatestWriteTime -Path $tempDir.FullName) -lt $cutoff) {
                [void]$seenTargetPaths.Add($tempNorm)
                Add-Target $tempDir.FullName "旧临时目录" "file"
            }
        }
    }

    # 5) 已被 git 忽略的开发与测试残留：缓存/报告目录、临时文件与根目录测试产物；超过保留期才删，受保护路径与 tracked 一律不碰
    $ignoredText = ((Invoke-QuietNative { git -C $root -c core.quotepath=false ls-files --others --ignored --exclude-standard --directory }) | Out-String)
    foreach ($rel in ($ignoredText -split '\r?\n')) {
        $item = $rel.Trim().TrimEnd('/')
        if ([string]::IsNullOrWhiteSpace($item)) { continue }
        if (Test-ProtectedRelPath $item) { continue }
        $full = Join-Path $root $item
        if (-not (Test-Path -LiteralPath $full)) { continue }
        $info = Get-Item -LiteralPath $full -Force -ErrorAction SilentlyContinue
        if ($null -eq $info) { continue }
        if ($seenTargetPaths.Contains((Get-NormalizedPath $full))) { continue }
        # 与配置的保留构建路径存在包含关系时整项跳过，避免父目录（如 backend\dist）被当作缓存整目录回收
        $keepConflict = $false
        $itemNorm = Get-NormalizedPath $full
        foreach ($kn in $keepBuildNorms) {
            if ($itemNorm -eq $kn -or $kn.StartsWith($itemNorm + '\', [StringComparison]::OrdinalIgnoreCase) -or $itemNorm.StartsWith($kn + '\', [StringComparison]::OrdinalIgnoreCase)) { $keepConflict = $true; break }
        }
        if ($keepConflict) { continue }
        $leaf = Split-Path $item -Leaf
        $kind = ""
        if ($info.PSIsContainer) {
            if ($GcCacheNames -contains $leaf) { $kind = "缓存/临时目录" }
        } else {
            foreach ($pat in $GcFilePatterns) {
                if ($leaf -like $pat) { $kind = "临时文件"; break }
            }
            if ([string]::IsNullOrWhiteSpace($kind) -and ($item -notmatch '[\\/]')) {
                foreach ($pat in $GcRootTestFilePatterns) {
                    if ($leaf -like $pat) { $kind = "根目录测试产物"; break }
                }
            }
        }
        if ([string]::IsNullOrWhiteSpace($kind)) { continue }
        if ((Get-LatestWriteTime -Path $full) -lt $cutoff) {
            Add-Target $full $kind "file"
        }
    }

    # 6) 预览或执行
    $totalBytes = [int64]0
    foreach ($t in $targets) { $totalBytes += $t.Size }
    if ($SummaryOnly) {
        return [pscustomobject]@{ Count = $targets.Count; Size = $totalBytes; Skipped = $skips.Count }
    }
    if ($targets.Count -eq 0) {
        if (-not $Quiet) {
            $skipNote = ""
            if ($skips.Count -gt 0) { $skipNote = "；跳过 $($skips.Count) 项活跃或需人工确认的资源" }
            Write-Host "[GC] 无需回收，工程干净（保留期 $GcRetentionDays 天$skipNote）。" -ForegroundColor Green
            if ($skips.Count -gt 0) {
                Write-Host "[GC] 跳过项明细：" -ForegroundColor DarkCyan
                foreach ($s in $skips) { Write-Host "  [KEEP] $s" -ForegroundColor DarkCyan }
            }
        }
        return
    }
    $sizeText = "{0:N2} MB" -f ($totalBytes / 1MB)
    if (-not $Apply) {
        Write-Host "[GC-PREVIEW] 可回收 $($targets.Count) 项 / $sizeText（保留期 $GcRetentionDays 天）" -ForegroundColor Cyan
        foreach ($t in $targets) {
            if ($t.Method -eq "branch") {
                Write-Host ("  [{0}] {1}" -f $t.Kind, $t.Ref)
            } else {
                Write-Host ("  [{0}] {1}  {2:N2} MB" -f $t.Kind, (Get-RelPath $t.Path), ($t.Size / 1MB))
            }
        }
        Write-Host "[GC-PREVIEW] 仅预览，未删除任何文件。执行清理请加 -Apply。" -ForegroundColor Yellow
        if ($skips.Count -gt 0) {
            Write-Host "[GC-PREVIEW] 另有 $($skips.Count) 项活跃资源将保留：" -ForegroundColor DarkCyan
            foreach ($s in $skips) { Write-Host "  [KEEP] $s" -ForegroundColor DarkCyan }
        }
        return
    }

    $removed = 0
    $failed = 0
    $freed = [int64]0
    foreach ($t in $targets) {
        try {
            switch ($t.Method) {
                "worktree" {
                    $wtRemoved = Remove-WorktreeSafely -WtPath $t.Path -Force
                    if (-not $wtRemoved) { throw "worktree remove 未生效" }
                }
                "externalWorktree" {
                    $wtRemoved = Remove-WorktreeSafely -WtPath $t.Path -Force
                    if (-not $wtRemoved) { throw "外部 worktree remove 未生效" }
                }
                "orphan" {
                    # 已核验干净的孤儿沙盒：先解除 Junction 再删除，避免误伤主仓库依赖
                    Remove-JunctionLinks -BasePath $t.Path
                    Remove-Item -LiteralPath $t.Path -Recurse -Force -ErrorAction Stop
                    if (Test-Path -LiteralPath $t.Path) { throw "孤儿沙盒目录删除未生效" }
                }
                "branch" {
                    Invoke-QuietNative { git -C $root branch -d $t.Ref } | Out-Null
                    $still = ((Invoke-QuietNative { git -C $root branch --list $t.Ref }) | Out-String).Trim()
                    if (-not [string]::IsNullOrWhiteSpace($still)) { throw "branch -d 未生效，可能仍有未合并提交" }
                }
                default {
                    Remove-JunctionLinks -BasePath $t.Path
                    if (Test-HasReparsePoint -Path $t.Path) {
                        throw "目标是目录联接/符号链接，或目录内仍含联接/符号链接，保留待人工确认"
                    }
                    Remove-Item -LiteralPath $t.Path -Recurse -Force -ErrorAction Stop
                }
            }
            $removed++
            $freed += [int64]$t.Size
            if (-not $Quiet) {
                if ($t.Method -eq "branch") {
                    Write-Host ("  [DEL] {0}: {1}" -f $t.Kind, $t.Ref) -ForegroundColor DarkGray
                } else {
                    Write-Host ("  [DEL] {0}: {1}" -f $t.Kind, (Get-RelPath $t.Path)) -ForegroundColor DarkGray
                }
            }
        } catch {
            $failed++
            Write-Host ("  [KEEP] {0}: {1}（{2}）" -f $t.Kind, $t.Path, $_.Exception.Message) -ForegroundColor Yellow
        }
    }
    Invoke-QuietNative { git -C $root worktree prune } | Out-Null
    if ($removed -gt 0 -or -not $Quiet) {
        Write-Host ("[GC] 已回收 {0} 项 / {1:N2} MB，失败 {2} 项。" -f $removed, ($freed / 1MB), $failed) -ForegroundColor Green
    }
    if (-not $Quiet -and $skips.Count -gt 0) {
        Write-Host "[GC] 跳过 $($skips.Count) 项活跃资源：" -ForegroundColor DarkCyan
        foreach ($s in $skips) { Write-Host "  [SKIP] $s" -ForegroundColor DarkCyan }
    }
}

switch ($Command) {
    "help" {
        Write-Host "`n用法: $RunPrefix <命令> [任务编号]`n" -ForegroundColor Cyan
        Write-Host "  doctor          只读体检 9 项核心环境健康度（钩子/换行/BOM/忽略规则/上下文/入口/调研/技能库/版本号）"
        Write-Host "  dispatch        批量创建 READY 任务的并发 Worktree（含任务卡配置、依赖归档、契约冻结、调研结构四道门禁，并校验可并行任务、提示串行原因）"
        Write-Host "  sync            跨目录巡检文档状态、分支提交数与卡死日志，局部刷新 docs/STATE.md（含自动垃圾回收）"
        Write-Host "  collect <Txx>   执行白名单与验收命令硬核验 -> 合并 -> 冒烟 -> 移入归档 -> 更新 CURRENT 版本 -> 打 tag -> 清理沙盒与本地/远端分支"
        Write-Host "  drop    <Txx>   安全卸载映射并销毁指定任务沙盒、本地分支与远端同名分支"
        Write-Host "  tag             主会话直接提交到 main 后补写 CURRENT.md 版本号并打新版本 tag"
        Write-Host "  gc              回收超期日志/缓存/测试报告/临时文件/根目录测试产物/孤儿沙盒/已合并分支/旧构建/旧安装包/旧外部沙盒与临时目录（默认预览，加 -Apply 才删除；sync 与 dispatch 自动执行）`n"
    }

    "doctor" {
        Write-Host "`n正在执行跨 Agent 工程环境体检 (doctor)...`n" -ForegroundColor Cyan
        $failures = 0

        function Report-Check {
            param([bool]$Ok, [string]$Name, [string]$FixHint)
            if ($Ok) {
                Write-Host "  [PASS] $Name" -ForegroundColor Green
            } else {
                Write-Host "  [FAIL] $Name" -ForegroundColor Red
                if ($FixHint) { Write-Host "         修复建议: $FixHint" -ForegroundColor Yellow }
                $script:failures++
            }
        }

        $hooksPath = (Invoke-QuietNative { git config --get core.hooksPath })
        Report-Check ($LASTEXITCODE -eq 0 -and "$hooksPath".Trim() -eq ".ai/hooks") "Git core.hooksPath 指向 .ai/hooks" "git config core.hooksPath .ai/hooks"

        $hookFile = Join-Path $RepoRoot ".ai\hooks\pre-commit"
        $hookOk = $false
        if (Test-Path $hookFile) {
            $hb = [IO.File]::ReadAllBytes($hookFile)
            $hookOk = -not ($hb -contains 0x0D)
        }
        Report-Check $hookOk "pre-commit 钩子存在且为纯 LF 换行" "确保 .gitattributes 包含 '.ai/hooks/pre-commit text eol=lf' 并转换为 LF"

        $selfBytes = [IO.File]::ReadAllBytes($PSCommandPath)
        $hasBom = ($selfBytes.Length -ge 3 -and $selfBytes[0] -eq 0xEF -and $selfBytes[1] -eq 0xBB -and $selfBytes[2] -eq 0xBF)
        $tks = $null; $prsErr = $null
        [System.Management.Automation.Language.Parser]::ParseFile($PSCommandPath, [ref]$tks, [ref]$prsErr) | Out-Null
        Report-Check ($hasBom -and $prsErr.Count -eq 0) "orchestrate.ps1 具备 UTF-8 BOM 且语法无误" "以 UTF-8 with BOM 重新保存 .ai/scripts/orchestrate.ps1"

        Invoke-QuietNative { git check-ignore -q docs/STATE.md } | Out-Null
        $isIgnored = ($LASTEXITCODE -eq 0)
        $trackedState = (Invoke-QuietNative { git ls-files docs/STATE.md })
        Report-Check ($isIgnored -and [string]::IsNullOrWhiteSpace($trackedState)) "docs/STATE.md 已被 .gitignore 忽略且未受 Git 跟踪" "在 .gitignore 加入 docs/STATE.md 并执行 git rm --cached docs/STATE.md"

        $curFile = Join-Path $RepoRoot "context\CURRENT.md"
        $curOk = $false; $curCount = 0
        if (Test-Path $curFile) {
            $curCount = @(Get-Content $curFile -Encoding UTF8).Count
            $curOk = ($curCount -le 100)
        }
        Report-Check $curOk "context/CURRENT.md 存在且未超 100 行 (当前 $curCount 行)" "精简 context/CURRENT.md 至 100 行以内"
        $slogFile = Join-Path $RepoRoot "context\SESSION_LOG.md"
        if (Test-Path $slogFile) {
            $slogCount = @(Get-Content -LiteralPath $slogFile -Encoding UTF8).Count
            if ($slogCount -gt 300) {
                Write-Host "  [WARN] context/SESSION_LOG.md 已有 $slogCount 行（超过 300 行），建议把最早条目归档到 docs/archive/session-log-YYYY.md。" -ForegroundColor Yellow
            }
        }

        # 轻量化体量提醒：文档与脚本超出预算时只警告，不改变 9 项 PASS/FAIL 计数
        $agentsBudgetFile = Join-Path $RepoRoot "AGENTS.md"
        if (Test-Path $agentsBudgetFile) {
            $agentsLines = @(Get-Content -LiteralPath $agentsBudgetFile -Encoding UTF8).Count
            if ($agentsLines -gt $BudgetAgentsLines) {
                Write-Host "  [WARN] AGENTS.md 已有 $agentsLines 行（预算 $BudgetAgentsLines 行），建议把细节下沉到 docs/WORKFLOW_REF.md 或技能。" -ForegroundColor Yellow
            }
        }
        $selfLines = @(Get-Content -LiteralPath $PSCommandPath -Encoding UTF8).Count
        if ($selfLines -gt $BudgetScriptLines) {
            Write-Host "  [WARN] orchestrate.ps1 已有 $selfLines 行（预算 $BudgetScriptLines 行），建议精简或按命令拆分。" -ForegroundColor Yellow
        }
        $skillBudgetDir = Join-Path $RepoRoot ".ai\skills"
        if (Test-Path $skillBudgetDir) {
            foreach ($sd in @(Get-ChildItem -Path $skillBudgetDir -Directory)) {
                $sm = Join-Path $sd.FullName "SKILL.md"
                if (Test-Path $sm) {
                    $sLines = @(Get-Content -LiteralPath $sm -Encoding UTF8).Count
                    if ($sLines -gt $BudgetSkillLines) {
                        Write-Host "  [WARN] .ai/skills/$($sd.Name)/SKILL.md 已有 $sLines 行（预算 $BudgetSkillLines 行），建议精简或把细节移到 references/。" -ForegroundColor Yellow
                    }
                }
            }
        }

        $requiredPaths = @(
            "AGENTS.md", "CLAUDE.md", "GEMINI.md", "WORKBUDDY.md", "CODEBUDDY.md", "QWEN.md", "opencode.json",
            ".cursor\rules\00-context.mdc", ".trae\rules\project_rules.md", ".lingma\rules\project_rule.md", ".comate\rules\project_rules.md", ".dsh\rules\00-context.md",
            "context\DECISIONS.md", "context\SESSION_LOG.md", "context\ENV.md", "docs\WORKFLOW_REF.md",
            "docs\03_RESEARCH.md", "docs\04_REVIEW.md", "docs\references\INDEX.md", ".ai\skills\INDEX.md", ".ai\scripts\research-probe.ps1",
            "README.md", "docs\小白操作手册.md"
        )
        $missing = @($requiredPaths | Where-Object { -not (Test-Path (Join-Path $RepoRoot $_)) })
        # 用户文档汇总链路预检：共享文档必须带自动汇总标记，现存分片必须格式合格（提前暴露，避免拖到 collect 才拦）
        $userDocIssues = @()
        $readmeDoc = Join-Path $RepoRoot "README.md"
        $guideDoc  = Join-Path $RepoRoot "docs\小白操作手册.md"
        if (Test-Path $readmeDoc) {
            $readmeDocRaw = Get-Content -LiteralPath $readmeDoc -Raw -Encoding UTF8
            if ($readmeDocRaw -notmatch '(?s)<!-- AUTO-USER-DOCS-README-START -->.*?<!-- AUTO-USER-DOCS-README-END -->') {
                $userDocIssues += "README.md 缺少 AUTO-USER-DOCS-README 标记区块"
            }
        }
        if (Test-Path $guideDoc) {
            $guideDocRaw = Get-Content -LiteralPath $guideDoc -Raw -Encoding UTF8
            if ($guideDocRaw -notmatch '(?s)<!-- AUTO-USER-DOCS-GUIDE-START -->.*?<!-- AUTO-USER-DOCS-GUIDE-END -->') {
                $userDocIssues += "docs/小白操作手册.md 缺少 AUTO-USER-DOCS-GUIDE 标记区块"
            }
        }
        $userDocsDir = Join-Path $RepoRoot "docs\user-docs"
        if (Test-Path $userDocsDir) {
            foreach ($frag in @(Get-ChildItem -LiteralPath $userDocsDir -Filter "*.md" -File)) {
                $fragChk = Test-UserDocFragment -Path $frag.FullName
                if (-not $fragChk.Ok) { $userDocIssues += "docs/user-docs/$($frag.Name) $($fragChk.Reason)" }
            }
        }
        $refIssues = @()
        $refIndex = Join-Path $RepoRoot "docs\references\INDEX.md"
        if (Test-Path $refIndex) {
            $refRaw = Get-Content -LiteralPath $refIndex -Raw -Encoding UTF8
            if ($refRaw -notmatch '\|\s*文件\s*\|[^\r\n]*来源') {
                $refIssues += "docs/references/INDEX.md 缺少「文件 | 来源」索引表头"
            }
        }
        $entryOk = ($missing.Count -eq 0 -and $userDocIssues.Count -eq 0 -and $refIssues.Count -eq 0)
        $entryDetail = @()
        if ($missing.Count -gt 0) { $entryDetail += ("缺失: " + ($missing -join ", ")) }
        if ($userDocIssues.Count -gt 0) { $entryDetail += ("用户文档问题: " + ($userDocIssues -join "; ")) }
        if ($refIssues.Count -gt 0) { $entryDetail += ("参考索引问题: " + ($refIssues -join "; ")) }
        Report-Check $entryOk "多端入口、核心上下文、参考索引与用户文档汇总齐全" ($entryDetail -join "；")

        # 调研冻结区：存在且至少一节课题已给出「选用」结论（AGENTS.md 红线 7 的物理支撑）
        $researchDoc = Join-Path $RepoRoot "docs\03_RESEARCH.md"
        $researchOk = $false
        if (Test-Path $researchDoc) {
            $researchBody = Get-Content $researchDoc -Raw -Encoding UTF8
            $researchOk = ($researchBody -match '(?m)^##\s+RC-\d+') -and ($researchBody -match '\*\*选用[：:]')
        }
        Report-Check $researchOk "docs/03_RESEARCH.md 含 RC 课题与取舍结论" "按模板补一节 RC 课题，并写出「**选用：<方案> <版本>**」及三条理由"

        # 第 8 项：技能库索引与元数据一致性（按需加载层不失效的前提）
        $skillsDir = Join-Path $RepoRoot ".ai\skills"
        $skillIssues = @()
        $skillDirCount = 0
        $indexCount = -1
        $indexSkillVersions = @{}
        $indexFile = Join-Path $skillsDir "INDEX.md"
        if (Test-Path $indexFile) {
            $indexRaw = Get-Content $indexFile -Raw -Encoding UTF8
            $indexCount = ([regex]::Matches($indexRaw, '\]\(([a-z0-9\-]+)/SKILL\.md\)')).Count
            # 解析 INDEX 技能清单表：| 阶段 | 技能 | 触发条件 | 版本 | 路径 |，用于与各 SKILL.md frontmatter 版本比对
            foreach ($line in ($indexRaw -split '\r?\n')) {
                if ($line -match '^\|\s*S?\d+\s*\|') {
                    $cells = @($line.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
                    if ($cells.Count -ge 5) {
                        $linkMatch = [regex]::Match($cells[$cells.Count - 1], '^\[[^\]]+\]\(([a-z0-9\-]+)/SKILL\.md\)$')
                        if ($linkMatch.Success -and $cells[$cells.Count - 2] -match '^[0-9]+\.[0-9]+$') {
                            $indexSkillVersions[$linkMatch.Groups[1].Value] = $cells[$cells.Count - 2]
                        }
                    }
                }
            }
        } else {
            $skillIssues += "缺少 .ai/skills/INDEX.md"
        }
        if (Test-Path $skillsDir) {
            $skillDirs = @(Get-ChildItem -Path $skillsDir -Directory)
            $skillDirCount = $skillDirs.Count
            foreach ($d in $skillDirs) {
                $sf = Join-Path $d.FullName "SKILL.md"
                if (-not (Test-Path $sf)) { $skillIssues += "$($d.Name) 缺 SKILL.md"; continue }
                $head = Get-Content $sf -Raw -Encoding UTF8
                foreach ($key in @("name", "description", "stage", "version", "next")) {
                    if ($head -notmatch "(?m)^$key\s*:") { $skillIssues += "$($d.Name) 缺 $key 字段" }
                }
                $skillVer = [regex]::Match($head, '(?m)^version\s*:\s*"?([0-9]+\.[0-9]+)"?\s*$')
                $skillNext = [regex]::Match($head, '(?m)^next\s*:\s*"?([a-z0-9\-]+)"?\s*$')
                if ($indexSkillVersions.ContainsKey($d.Name)) {
                    if ($skillVer.Success -and $indexSkillVersions[$d.Name] -ne $skillVer.Groups[1].Value) {
                        $skillIssues += "$($d.Name) 版本不一致（INDEX 登记 $($indexSkillVersions[$d.Name])，SKILL.md 为 $($skillVer.Groups[1].Value)）"
                    }
                } else {
                    $skillIssues += "$($d.Name) 未登记在 INDEX.md 技能清单表中"
                }
                if ($skillNext.Success -and -not (Test-Path (Join-Path $skillsDir "$($skillNext.Groups[1].Value)\SKILL.md"))) {
                    $skillIssues += "$($d.Name) 的 next 指向不存在的技能 '$($skillNext.Groups[1].Value)'"
                }
            }
            if ($indexCount -ge 0 -and $indexCount -ne $skillDirCount) {
                $skillIssues += "索引登记 $indexCount 个，实际目录 $skillDirCount 个"
            }
        } else {
            $skillIssues += "缺少 .ai/skills 目录"
        }
        Report-Check ($skillIssues.Count -eq 0) "技能库索引与元数据一致（$skillDirCount 个技能）" ("问题: " + ($skillIssues -join "; "))

        # 第 9 项：CURRENT.md 版本号必须等于主干最高 vX.Y.Z tag（防压缩或交接后热状态过期）
        $versionOk = $false
        $versionName = ""
        $versionHint = ""
        $tagRaw = @(Invoke-QuietNative { git tag -l "v*" })
        $verTags = @($tagRaw | ForEach-Object { "$_".Trim() } | Where-Object { $_ -match '^v\d+\.\d+\.\d+$' })
        if ($verTags.Count -eq 0) {
            $versionOk = $true
            $versionName = "context/CURRENT.md 版本号与主干一致（尚无版本 tag，首次发布前跳过）"
        } else {
            $latestTag = ($verTags | Sort-Object { [version]$_.Substring(1) } | Select-Object -Last 1)
            $curText = if (Test-Path $curFile) { Get-Content $curFile -Raw -Encoding UTF8 } else { "" }
            $vm = [regex]::Match($curText, '当前版本\s*tag[^\r\n]*?(v\d+\.\d+\.\d+)')
            if (-not $vm.Success) {
                $versionName = "context/CURRENT.md 写明版本号且与主干 tag $latestTag 一致"
                $versionHint = "在 context/CURRENT.md 补一行「- **当前版本 tag**：$latestTag」；或提交改动后运行 orchestrate.ps1 tag 自动补齐"
            } elseif ($vm.Groups[1].Value -ne $latestTag) {
                $versionName = "context/CURRENT.md 版本号($($vm.Groups[1].Value))与主干 tag($latestTag) 一致"
                $versionHint = "提交改动后运行 orchestrate.ps1 tag 自动补写 CURRENT.md 并打新 tag；或手动改 CURRENT.md 为 $latestTag 后按规范打对应 tag"
            } else {
                # README 若声明当前版本，也必须与主干最高 tag 一致，防止门面文档版本漂移
                $readmeTagMis = ""
                $readmeVerFile = Join-Path $RepoRoot "README.md"
                if (Test-Path $readmeVerFile) {
                    $readmeVerRaw = Get-Content -LiteralPath $readmeVerFile -Raw -Encoding UTF8
                    $rm = [regex]::Match($readmeVerRaw, '当前版本[：:]\s*`(v\d+\.\d+\.\d+)`')
                    if ($rm.Success -and $rm.Groups[1].Value -ne $latestTag) { $readmeTagMis = $rm.Groups[1].Value }
                }
                if ($readmeTagMis -ne "") {
                    $versionName = 'README.md 当前版本(' + $readmeTagMis + ')与主干 tag(' + $latestTag + ') 一致'
                    $versionHint = '把 README.md 的「当前版本：`' + $readmeTagMis + '`」改为 `' + $latestTag + '`，或运行 orchestrate.ps1 tag 自动同步'
                } else {
                    $versionOk = $true
                    $versionName = "$($vm.Groups[1].Value) 与主干最高 tag 一致（context/CURRENT.md 与 README.md）"
                }
            }
        }
        Report-Check $versionOk $versionName $versionHint

        # 多端入口指针漂移提醒（只告警，不计入 9 项）：旧项目保留的原指针若未指向 AGENTS.md 与 context/CURRENT.md，Agent 会读不到本流程规则
        $pointerDrift = @()
        foreach ($pf in @("CLAUDE.md", "GEMINI.md", "WORKBUDDY.md", "CODEBUDDY.md", "QWEN.md", ".cursor\rules\00-context.mdc", ".trae\rules\project_rules.md", ".lingma\rules\project_rule.md", ".comate\rules\project_rules.md", ".dsh\rules\00-context.md")) {
            $pFull = Join-Path $RepoRoot $pf
            if (-not (Test-Path -LiteralPath $pFull)) { continue }
            $pRaw = Get-Content -LiteralPath $pFull -Raw -Encoding UTF8
            if (($pRaw -notmatch 'AGENTS\.md') -or ($pRaw -notmatch 'context/CURRENT\.md')) {
                $pointerDrift += ($pf -replace '\\', '/')
            }
        }
        $ocFile = Join-Path $RepoRoot "opencode.json"
        if (Test-Path -LiteralPath $ocFile) {
            $ocRaw = Get-Content -LiteralPath $ocFile -Raw -Encoding UTF8
            if ($ocRaw -notmatch 'context/CURRENT\.md') { $pointerDrift += "opencode.json" }
        }
        if ($pointerDrift.Count -gt 0) {
            Write-Host ("  [WARN] 多端入口指针漂移（只告警）：{0} 未指向 AGENTS.md 与 context/CURRENT.md。运行 init-project.ps1 -UpgradeRules 可统一升级（旧文件自动备份）。" -f ($pointerDrift -join ", ")) -ForegroundColor Yellow
        }

        $gcSummary = Invoke-GarbageCollection -SummaryOnly -Quiet
        if ($null -ne $gcSummary -and $gcSummary.Count -gt 0) {
            Write-Host ("  [WARN] 发现 {0} 项可回收的开发测试残留（约 {1:N2} MB），运行下方命令可立即清理；sync 与 dispatch 也会自动回收：" -f $gcSummary.Count, ($gcSummary.Size / 1MB)) -ForegroundColor Yellow
            Write-Host ("         {0} gc -Apply" -f $RunPrefix) -ForegroundColor Yellow
        }

        $gitUser = (Invoke-QuietNative { git config --get user.name })
        $gitMail = (Invoke-QuietNative { git config --get user.email })
        if ([string]::IsNullOrWhiteSpace($gitUser) -or [string]::IsNullOrWhiteSpace($gitMail)) {
            Write-Host "  [WARN] Git user.name 或 user.email 未配置，首次提交前请先配置。" -ForegroundColor Yellow
        } else {
            Write-Host "  [INFO] Git 提交身份: $gitUser <$gitMail>" -ForegroundColor DarkCyan
        }

        if ($failures -gt 0) {
            Write-Host "`n[DOCTOR FAILED] 发现 $failures 项异常，请按上方提示修复。`n" -ForegroundColor Red
            exit 1
        }
        Write-Host "`n[DOCTOR PASS] 全部 9 项工程健康检查通过！`n" -ForegroundColor Green
    }

    "dispatch" {
        if ((((Invoke-QuietNative { git rev-parse --abbrev-ref HEAD }) | Out-String).Trim()) -ne "main") {
            Write-Host "[BLOCKED] dispatch 必须在 main 分支执行，请先 git checkout main。" -ForegroundColor Red
            exit 1
        }
        # 新 Worktree 从 main 切出，未提交的 02_SPEC.md 与任务卡必须先落地
        $dirtyDocs = (Invoke-QuietNative { git status --porcelain -- docs/ } | Out-String)
        if (-not [string]::IsNullOrWhiteSpace($dirtyDocs)) {
            Write-Host "[BLOCKED] docs/ 存在未提交改动，请先提交 02_SPEC.md 与任务卡再派发：" -ForegroundColor Red
            Write-Host $dirtyDocs
            exit 1
        }
        if (-not (Test-Path $TasksDir)) {
            Write-Host "[ERROR] 任务目录不存在: $TasksDir" -ForegroundColor Red
            exit 1
        }
        New-Item -ItemType Directory -Force -Path $LogsDir | Out-Null

        # 调研门禁：非 fix/* 任务必须挂接 docs/03_RESEARCH.md 中已冻结的 RC 编号
        # 依据 AGENTS.md 红线 7：非业务能力必须复用，调研未冻结禁止派发
        $researchFile = Join-Path $RepoRoot "docs\03_RESEARCH.md"
        $researchRaw = ""
        if (Test-Path $researchFile) {
            $researchRaw = Get-Content $researchFile -Raw -Encoding UTF8
        }
        $specFile = Join-Path $RepoRoot "docs\02_SPEC.md"
        $specRaw = ""
        if (Test-Path $specFile) {
            $specRaw = Get-Content $specFile -Raw -Encoding UTF8
        }
        $archivedIds = @(Get-ArchivedTaskIds)
        $archivedSet = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($aid in $archivedIds) { [void]$archivedSet.Add("$aid".ToUpper()) }

        $cardGaps = @()
        $researchGaps = @()
        $researchWarns = @()
        $seenIds = @{}

        # 收集全部 READY 任务卡，同时校验编号、分支、白名单、验收命令与依赖归档状态
        $readyDocs = @()
        Get-ChildItem -Path $TasksDir -Filter "T*.md" | Sort-Object Name | ForEach-Object {
            $doc = Parse-TaskDoc -FilePath $_.FullName
            $idKey = "$($doc.task_id)".Trim().ToUpper()
            if (-not [string]::IsNullOrWhiteSpace($idKey)) {
                if ($seenIds.ContainsKey($idKey)) {
                    $cardGaps += "[$idKey] 任务编号重复（$($seenIds[$idKey]) 与 $($_.Name)）"
                } else {
                    $seenIds[$idKey] = $_.Name
                }
            }
            if ($doc.status -ne "READY") { return }

            if ([string]::IsNullOrWhiteSpace($idKey) -or [string]::IsNullOrWhiteSpace($doc.branch)) {
                $cardGaps += "[$($_.Name)] READY 任务卡缺少 task_id 或 branch"
                return
            }
            if ($idKey -notmatch '^T\d+$') {
                $cardGaps += "[$idKey] task_id 格式应为 T<数字>"
            }
            $branch = "$($doc.branch)".Trim()
            if ($branch -notmatch ('^(feat|fix)/' + [regex]::Escape($idKey) + '(-|$)')) {
                $cardGaps += "[$idKey] branch '$branch' 与任务编号不匹配（应为 feat/$idKey-* 或 fix/$idKey-*）"
            }
            if (-not $doc.config) {
                $cardGaps += "[$idKey] 缺少 TASK-CONFIG JSON 配置块"
            } else {
                $wl = @()
                if ($doc.config.whitelist) { $wl = @($doc.config.whitelist) }
                if ($wl.Count -eq 0) {
                    $cardGaps += "[$idKey] whitelist 为空，至少列出本任务会改的文件"
                }
                foreach ($w in $wl) {
                    $ws = "$w".Trim()
                    if ($ws -match '\*' -or $ws.EndsWith('/') -or $ws.EndsWith('\')) {
                        $cardGaps += "[$idKey] whitelist 禁止通配或目录: '$ws'，必须写精确文件路径"
                    }
                    $wsNorm = ((($ws -replace '\\', '/') -replace '^\./', '')).ToLower()
                    if ($wsNorm -eq "readme.md" -or $wsNorm -eq "docs/小白操作手册.md") {
                        $cardGaps += "[$idKey] whitelist 禁止包含共享汇总文档 '$ws'；用户可见改动请改为在 docs/user-docs/ 新建功能分片，由 collect 自动汇总"
                    }
                }
                # user_doc 必填：用户可见改动填 docs/user-docs/<slug>.md 分片，纯内部改动填 N/A
                $udVal = Get-TaskUserDoc -Doc $doc
                if ([string]::IsNullOrWhiteSpace($udVal)) {
                    $cardGaps += "[$idKey] 缺少 user_doc 字段：用户可见改动填 docs/user-docs/<slug>.md，纯内部改动填 N/A"
                } elseif ($udVal -ne "N/A") {
                    if (-not (Test-UserDocPathValid -PathValue $udVal)) {
                        $cardGaps += "[$idKey] user_doc 路径不合规: '$udVal'（应为 docs/user-docs/ 下的小写字母、数字、连字符组成的 .md 文件）"
                    } else {
                        $wlNorm = @()
                        foreach ($w in $wl) {
                            $wlNorm += ((("$w".Trim()) -replace '\\', '/') -replace '^\./', '').ToLower()
                        }
                        if (-not ($wlNorm -contains $udVal.ToLower())) {
                            $cardGaps += "[$idKey] user_doc '$udVal' 未写入 whitelist，子会话将无法创建或修改该分片"
                        }
                    }
                }
                $vc = "$($doc.config.verify_cmd)".Trim()
                if ([string]::IsNullOrWhiteSpace($vc)) {
                    $cardGaps += "[$idKey] verify_cmd 为空，禁止派发无法自动验收的任务"
                }
                if ($doc.config.PSObject.Properties.Name -contains "review_required") {
                    $rvRaw = $doc.config.review_required
                    if (-not ($rvRaw -is [bool])) {
                        $cardGaps += "[$idKey] review_required 必须是布尔值 true 或 false（当前为 '$rvRaw'）"
                    }
                }
                $deps = @()
                if ($doc.config.depends_on) { $deps = @($doc.config.depends_on) }
                foreach ($dep in $deps) {
                    $dk = "$dep".Trim().ToUpper()
                    if (-not $archivedSet.Contains($dk)) {
                        $cardGaps += "[$idKey] 前置依赖 $dk 尚未归档（depends_on 未满足），请改为 status: WAITING 等待解锁，或先完成并归档前置任务"
                    }
                }
            }

            $isFixBranch = ("$($doc.branch)" -like "fix/*")
            # 契约门禁：fix/* 快速通道豁免，其余 READY 卡要求 docs/02_SPEC.md 已冻结
            if (-not $isFixBranch) {
                $specCheck = Test-SpecContent -Content $specRaw
                if (-not $specCheck.Ok) {
                    $cardGaps += "[$idKey] 契约未冻结：$($specCheck.Reason)"
                }
            }

            # 调研门禁校验：fix/* 快速通道与显式 N/A 豁免
            $rid = ""
            if ($doc.config) { $rid = "$($doc.config.research_id)".Trim() }
            if (-not $isFixBranch -and $rid -ne "N/A") {
                if ([string]::IsNullOrWhiteSpace($rid)) {
                    $researchGaps += "[$idKey] $($doc.file_name) 未填写 research_id"
                } elseif ($researchRaw -notmatch [regex]::Escape($rid)) {
                    $researchGaps += "[$idKey] $rid 未在 docs/03_RESEARCH.md 中找到"
                } else {
                    $check = Test-ResearchSection -Content $researchRaw -Rid $rid
                    if (-not $check.Ok) {
                        $researchGaps += "[$idKey] $rid 结构不合规：$($check.Reason)"
                    }
                    if ($check.Ok -and -not $check.HasPlanB) {
                        $researchWarns += "[$idKey] $rid 未写 Plan B，建议补齐（不阻断派发）"
                    }
                }
            }

            $readyDocs += $doc
        }

        if ($cardGaps.Count -gt 0) {
            Write-Host "`n[BLOCKED] 任务卡配置门禁未通过，以下任务禁止派发：" -ForegroundColor Red
            foreach ($g in $cardGaps) { Write-Host "  - $g" -ForegroundColor Red }
            Write-Host "`n 修复方式：" -ForegroundColor Yellow
            Write-Host "  1. 按上面的提示补全任务卡字段，前置依赖未归档的任务改为 status: WAITING；" -ForegroundColor Yellow
            Write-Host "  2. 契约未冻结：按 .ai/skills/freezing-spec/SKILL.md 填完 docs/02_SPEC.md 三节并提交；" -ForegroundColor Yellow
            Write-Host "  3. 只有 fix/* 小 Bug 快速通道豁免契约与调研门禁。" -ForegroundColor Yellow
            exit 1
        }

        if ($researchGaps.Count -gt 0) {
            Write-Host "`n[BLOCKED] 调研门禁未通过，以下任务禁止派发：" -ForegroundColor Red
            foreach ($g in $researchGaps) { Write-Host "  - $g" -ForegroundColor Red }
            Write-Host "`n 修复方式：" -ForegroundColor Yellow
            Write-Host "  1. 先在 docs/03_RESEARCH.md 补一节 RC 课题，含 2 到 3 个候选的 8 维对比与「选用」结论；" -ForegroundColor Yellow
            Write-Host "  2. 对比表必须「维度在行、候选在列」横排，候选 2 到 3 个；" -ForegroundColor Yellow
            Write-Host "  3. 再在任务卡 TASK-CONFIG JSON 中填 ""research_id"": ""RC-xx""；" -ForegroundColor Yellow
            Write-Host "  4. 纯业务逻辑任务填 ""N/A""，fix/* 快速通道可留空。" -ForegroundColor Yellow
            Write-Host "  5. 采集客观证据可直接运行: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\research-probe.ps1 <owner/repo> <owner/repo>" -ForegroundColor Yellow
            exit 1
        }

        if ($researchWarns.Count -gt 0) {
            foreach ($w in $researchWarns) { Write-Host "[WARN] $w" -ForegroundColor Yellow }
        }

        if ($readyDocs.Count -eq 0) {
            Write-Host "[INFO] 当前没有状态为 READY 的待派发任务。" -ForegroundColor Yellow
            exit 0
        }

        # 自动冲突分组：按白名单重叠与 depends_on 依赖算出可并行的波次
        $waveGroups = Get-ParallelGroups -Docs $readyDocs
        if ($null -eq $waveGroups) {
            Write-Host "[BLOCKED] 依赖分组失败，禁止派发。请先修正任务卡的 depends_on 依赖关系。" -ForegroundColor Red
            exit 1
        }
        Write-Host "[GROUP] 自动冲突分析完成，共 $($waveGroups.Count) 个波次（同波次内无文件重叠、无依赖，可并行）" -ForegroundColor Magenta
        Write-ParallelPlanReport -Groups $waveGroups
        Write-Host ""

        $dispatched = @()
        $waveNo = 0
        foreach ($group in $waveGroups) {
            $waveNo++
            $groupItems = @($group)
            Write-Host "---------- 第 $waveNo 波（并行 $($groupItems.Count) 个任务）----------" -ForegroundColor Magenta
            foreach ($doc in $groupItems) {
                $id     = $doc.task_id.ToUpper()
                $wtPath = Join-Path $ParentDir "$RepoName-wt-$id"
                $branch = $doc.branch

                if (-not (Test-Path $wtPath)) {
                    Invoke-QuietNative { git show-ref --verify --quiet "refs/heads/$branch" } | Out-Null
                    if ($LASTEXITCODE -eq 0) {
                        Write-Host "[BLOCKED] 分支 $branch 已存在但没有对应沙盒，可能是上次残留。请先执行 '$RunPrefix drop $id' 清理后再 dispatch（或手动 git branch -D $branch）。" -ForegroundColor Red
                        exit 1
                    }
                    Write-Host "[DISPATCH] 创建并发沙盒 $id -> $wtPath ($branch)" -ForegroundColor Cyan
                    Invoke-QuietNative { git worktree add -b $branch $wtPath main } | Out-Null
                    if ($LASTEXITCODE -ne 0) {
                        Write-Host "[ERROR] 创建 Worktree 失败，请检查 main 分支或重名分支。" -ForegroundColor Red
                        exit 1
                    }
                } else {
                    Write-Host "[SKIP] 沙盒已存在: $wtPath（上次可能已派发，直接复用即可，不要重复新建同一任务的会话；确需重来请先 drop $id）" -ForegroundColor Yellow
                }

                Init-WorktreeEnv -WtPath $wtPath

                $sessionName = "$id-$($doc.title)"
                $reviewHint = ""
                if ($doc.config -and ($doc.config.PSObject.Properties.Name -contains "review_required") -and $doc.config.review_required -eq $true) {
                    $reviewHint = " 本任务 TASK-CONFIG.review_required=true，HANDOVER 必须填写 review_spec、review_quality 均为 PASS，且 review_notes 按四要素写清（做什么 / 哪里错 / 怎么修 / 不修会怎样），否则 collect 会拦截。"
                }
                $prompt = "请严格遵循根目录 AGENTS.md 的【角色 B：子会话】协议，读取 docs/02_SPEC.md、docs/tasks/$($doc.file_name) 并只读参考 context/DECISIONS.md 与 context/ENV.md（严禁修改 context/），独立完成开发、测试与 MVE 实测，严格填写 HANDOVER JSON 块（如有坑点或跨会话交接建议请填在 context_notes）并提交到当前分支。" + $reviewHint
                $dispatched += [PSCustomObject]@{ Id = $id; Session = $sessionName; Wave = $waveNo; Title = $doc.title; WtPath = $wtPath; Prompt = $prompt }

                if (-not [string]::IsNullOrWhiteSpace($HeadlessAgentCmd)) {
                    $logFile = Join-Path $LogsDir "$id.log"
                    $escapedPrompt = $prompt -replace '"', '\"'
                    $runCmd = $HeadlessAgentCmd.Replace("{PROMPT}", $escapedPrompt)
                    Write-Host "  [AUTO] 后台拉起无头子会话 (日志: .ai/logs/$id.log)..." -ForegroundColor Green
                    Start-Process powershell -ArgumentList "-NoExit", "-Command", "Set-Location '$wtPath'; $runCmd 2>&1 | Tee-Object -FilePath '$logFile'"
                }
            }
        }

        Write-Host "`n==========================================================================" -ForegroundColor Green
        Write-Host " 已就绪 $($dispatched.Count) 个并发 Worktree 沙盒，分 $($waveGroups.Count) 波派发" -ForegroundColor Green
        Write-Host " 分发方式：在当前智能体项目下为每个任务新建任务对话，同波次可同时开多个对话并行执行" -ForegroundColor Green
        Write-Host "==========================================================================" -ForegroundColor Green
        foreach ($d in $dispatched) {
            Write-Host "`n>>> 第 $($d.Wave) 波 | 会话名: $($d.Session)" -ForegroundColor Cyan
            Write-Host "    任务    : [$($d.Id)] $($d.Title)"
            Write-Host "    工作目录 : $($d.WtPath)"
            Write-Host "    一键口令 : $($d.Prompt)" -ForegroundColor Yellow
        }
        Write-Host "`n提示：随时运行 '$RunPrefix sync' 自动巡检进度、卡死告警，并在任务完成后自动合并。`n"

        # 自动垃圾回收：派发完成后顺手清理过期开发测试残留（当前 READY 任务沙盒受活跃任务保护）
        if (-not $NoGC) {
            Invoke-GarbageCollection -Apply -Quiet
        }
    }

    "sync" {
        New-Item -ItemType Directory -Force -Path (Join-Path $RepoRoot "docs") | Out-Null
        $rows = @()
        $readyMerge = @()
        $readyDispatch = @()
        $alerts = @()

        Write-Host "`n正在跨 Worktree 自动巡检全局进度与客观探针...`n" -ForegroundColor Cyan
        if (Test-Path $TasksDir) {
            Get-ChildItem -Path $TasksDir -Filter "T*.md" | Sort-Object Name | ForEach-Object {
                $mainDoc = Parse-TaskDoc -FilePath $_.FullName
                $id = $mainDoc.task_id.ToUpper()
                $wtPath = Join-Path $ParentDir "$RepoName-wt-$id"
                $wtDocPath = Join-Path $wtPath "docs\tasks\$($_.Name)"

                $liveDoc = if (Test-Path $wtDocPath) { Parse-TaskDoc -FilePath $wtDocPath } else { $mainDoc }
                $status = $liveDoc.status
                if ($liveDoc.handover -and $liveDoc.handover.status -and $liveDoc.handover.status -ne "PENDING") {
                    $status = $liveDoc.handover.status
                }

                # 客观探针 1：分支相对 main 的提交次数（分支不存在直接记 0，避免 stderr 在 Stop 模式炸停）
                $commits = "0"
                if (-not [string]::IsNullOrWhiteSpace($liveDoc.branch)) {
                    Invoke-QuietNative { git show-ref --verify --quiet "refs/heads/$($liveDoc.branch)" } | Out-Null
                    if ($LASTEXITCODE -eq 0) {
                        $count = Invoke-QuietNative { git rev-list --count "main..$($liveDoc.branch)" }
                        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($count)) {
                            $commits = ($count | Select-Object -First 1)
                        }
                    }
                }

                # 客观探针 2：日志卡死检测
                $logFile = Join-Path $LogsDir "$id.log"
                if ($status -eq "RUNNING" -and (Test-Path $logFile)) {
                    $idleMins = ((Get-Date) - (Get-Item $logFile).LastWriteTime).TotalMinutes
                    if ($idleMins -gt $StallMinutes) {
                        $status = "STALLED"
                        $alerts += "$id(日志已停滞 $([math]::Round($idleMins,0)) 分钟)"
                    }
                }

                if ($status -eq "READY_FOR_MERGE") { $readyMerge += $id }
                elseif ($status -eq "READY")       { $readyDispatch += $id }
                elseif ($status -eq "BLOCKED")     { $alerts += "$id(已阻塞)" }

                $note = "待启动"
                if ($liveDoc.handover) {
                    if ($liveDoc.handover.blockers) { $note = "阻塞: $($liveDoc.handover.blockers)" }
                    elseif ($liveDoc.handover.next_action) { $note = $liveDoc.handover.next_action }
                }

                $titleCell = Format-MarkdownCell $liveDoc.title
                $noteCell  = Format-MarkdownCell $note
                $rows += "| ``$id`` | $titleCell | Wave $($liveDoc.wave) | **$status** | $commits | $noteCell |"
                Write-Host ("  [{0,-15}] {1} (Commits:{2}) -> {3}" -f $status, $id, $commits, $note)
            }
        }

        if ($rows.Count -eq 0) {
            $rows += "| - | 当前无活跃任务（均已归档） | - | **ALL_DONE** | - | 可运行全量回归测试并生成 docs/04_REVIEW.md |"
        }

        $nextCmd = "等待活跃子会话完成实现后再次执行 sync。"
        if ($alerts.Count -gt 0) {
            $nextCmd = "检测到异常任务 [$($alerts -join ', ')]，请主会话读取对应任务文档与 .ai/logs/ 介入排障。"
        } elseif ($readyMerge.Count -gt 0) {
            $nextCmd = "执行 '$RunPrefix collect $($readyMerge[0])' 进行硬核验合并与归档。"
        } elseif ($readyDispatch.Count -gt 0) {
            $nextCmd = "有已解锁的待派发任务 [$($readyDispatch -join ', ')]（共 $($readyDispatch.Count) 个），执行 '$RunPrefix dispatch' 一次性创建沙盒；按输出的 [PARALLEL]/[SERIAL] 校验结果同波次并行执行，避免一次只跑一个任务。"
        } elseif ((Test-Path $TasksDir) -and @(Get-ChildItem -Path $TasksDir -Filter "T*.md").Count -eq 0) {
            $nextCmd = "所有任务已清空归档！请回到主会话运行回归测试并生成 docs/04_REVIEW.md 收尾。"
        }

        $autoBlock = @"
<!-- AUTO-BOARD-START -->
- **最后自动巡检时间**: $(Get-Date -Format "yyyy-MM-dd HH:mm:ss")
- **主控下一步指令**: **$nextCmd**

| Task ID | 任务名称 | 波次 | 实时状态 | 分支提交数 | 交接指令 / 阻塞详情 |
| :--- | :--- | :---: | :---: | :---: | :--- |
$($rows -join "`n")
<!-- AUTO-BOARD-END -->
"@

        # 局部锚点刷新，绝对保留用户在 STATE.md 顶部或底部写的备忘内容
        if (Test-Path $StateFile) {
            $existing = Get-Content $StateFile -Raw -Encoding UTF8
            if ($existing -match '(?s)<!-- AUTO-BOARD-START -->.*?<!-- AUTO-BOARD-END -->') {
                $updated = [regex]::Replace($existing, '(?s)<!-- AUTO-BOARD-START -->.*?<!-- AUTO-BOARD-END -->', { param($m) $autoBlock })
                Set-Content -Path $StateFile -Value $updated -Encoding UTF8
            } else {
                Add-Content -Path $StateFile -Value "`n$autoBlock" -Encoding UTF8
            }
        } else {
            $initState = "# 项目全局状态总控台 (STATE)`n> 此区域外可自由记录你的全局备忘，sync 脚本仅局部更新下方自动看板。`n`n$autoBlock`n"
            Set-Content -Path $StateFile -Value $initState -Encoding UTF8
        }

        Write-Host "`n[SYNC DONE] 已局部刷新 docs/STATE.md" -ForegroundColor Green

        # 自动合并：非递归调用时，对已 READY_FOR_MERGE 的任务自动跑门禁并合回 main
        if (-not $NoAutoMerge -and $readyMerge.Count -gt 0) {
            $onMain = (((Invoke-QuietNative { git rev-parse --abbrev-ref HEAD }) | Out-String).Trim()) -eq "main"
            $isClean = [string]::IsNullOrWhiteSpace((Invoke-QuietNative { git status --porcelain } | Out-String))
            if ($onMain -and $isClean) {
                Write-Host "[AUTO] sync 巡检发现 $($readyMerge.Count) 个待合并任务，开始自动合并..." -ForegroundColor Magenta
                Invoke-AutoMergeReady -ReadyIds $readyMerge
            } else {
                Write-Host "[AUTO-SKIP] 主仓库不在 main 或存在未提交改动，跳过自动合并。请先处理干净后再运行 sync。" -ForegroundColor Yellow
            }
        }

        # 自动垃圾回收：仅在 main 与主仓库执行，保留期内的资源一律不动；-NoGC 可关闭
        if (-not $NoGC) {
            Invoke-GarbageCollection -Apply -Quiet
        }

        Write-Host "[NEXT] $nextCmd`n" -ForegroundColor Yellow
    }

    "gc" {
        Invoke-GarbageCollection -Apply:$Apply
    }

    "collect" {
        if ([string]::IsNullOrWhiteSpace($TargetTaskId)) {
            Write-Host "[ERROR] 请指定任务编号，例如: collect T01" -ForegroundColor Red
            exit 1
        }
        $id = $TargetTaskId.ToUpper()

        # 门禁 0：主仓库状态核验
        if ((((Invoke-QuietNative { git rev-parse --abbrev-ref HEAD }) | Out-String).Trim()) -ne "main") {
            Write-Host "[BLOCKED] 主仓库不在 main 分支，请先 git checkout main。" -ForegroundColor Red
            exit 1
        }
        if (-not [string]::IsNullOrWhiteSpace((Invoke-QuietNative { git status --porcelain } | Out-String))) {
            Write-Host "[BLOCKED] 主仓库 main 分支存在未提交改动，请先处理干净。" -ForegroundColor Red
            exit 1
        }

        # 精确匹配 T01-*.md 或 T01.md，防止 T1 误匹配 T10
        $mainTaskFile = Get-ChildItem -Path $TasksDir -Filter "T*.md" |
            Where-Object { $_.BaseName -match ("^" + [regex]::Escape($id) + "(-|$)") } |
            Select-Object -First 1
        if (-not $mainTaskFile) {
            Write-Host "[ERROR] 在 docs/tasks/ 中未找到任务 $id。" -ForegroundColor Red
            exit 1
        }

        $wtPath = Join-Path $ParentDir "$RepoName-wt-$id"
        $wtTaskFile = Join-Path $wtPath "docs\tasks\$($mainTaskFile.Name)"
        if (-not (Test-Path $wtPath)) {
            Write-Host "[ERROR] 未找到沙盒目录: $wtPath" -ForegroundColor Red
            exit 1
        }

        # 门禁 1：检查沙盒是否有漏提交的文件
        $wtDirty = (Invoke-QuietNative { git -C $wtPath status --porcelain } | Out-String)
        if (-not [string]::IsNullOrWhiteSpace($wtDirty)) {
            Write-Host "[BLOCKED] 沙盒 '$wtPath' 有未提交改动，拒绝合并以防丢代码：" -ForegroundColor Red
            Write-Host $wtDirty
            exit 1
        }

        # 信任边界：branch、whitelist、verify_cmd、title 一律以 main 上冻结的任务卡为准。
        # 沙盒任务卡由子会话持有写权限，只允许提供 handover 交接回执，防止配置被篡改绕过门禁。
        $mainTaskRaw = Get-Content $mainTaskFile.FullName -Raw -Encoding UTF8
        $wtTaskRaw   = Get-Content $wtTaskFile -Raw -Encoding UTF8
        $wtHandoverSection = $null
        if ($wtTaskRaw -match '(?s)(<!-- HANDOVER-START -->.*?<!-- HANDOVER-END -->)') {
            $wtHandoverSection = $Matches[1]
        }
        $mainDoc = Parse-TaskDoc -FilePath $mainTaskFile.FullName
        $wtDoc   = Parse-TaskDoc -FilePath $wtTaskFile
        $doc = $mainDoc
        $doc.handover = $wtDoc.handover
        $branch = $doc.branch

        # 门禁 2：核验 JSON 交接回执完整性
        if (-not $doc.handover -or $doc.handover.status -ne "READY_FOR_MERGE" -or $doc.handover.mve_passed -ne $true) {
            Write-Host "[BLOCKED] 任务 $id 的 HANDOVER JSON 缺失，或 status 不为 READY_FOR_MERGE，或 mve_passed 不为 true，拒绝合并！" -ForegroundColor Red
            exit 1
        }

        # 门禁 2.5：任务卡要求两阶段审查时，HANDOVER 必须给出审查结论与具体要点
        $needReview = $false
        if ($doc.config -and ($doc.config.PSObject.Properties.Name -contains "review_required")) {
            $needReview = ($doc.config.review_required -eq $true)
        }
        if ($needReview) {
            $rvSpec = ""
            $rvQuality = ""
            $rvNotes = ""
            if ($doc.handover.PSObject.Properties.Name -contains "review_spec") { $rvSpec = "$($doc.handover.review_spec)".Trim().ToUpper() }
            if ($doc.handover.PSObject.Properties.Name -contains "review_quality") { $rvQuality = "$($doc.handover.review_quality)".Trim().ToUpper() }
            if ($doc.handover.PSObject.Properties.Name -contains "review_notes") { $rvNotes = "$($doc.handover.review_notes)".Trim() }
            if ($rvSpec -ne "PASS" -or $rvQuality -ne "PASS" -or [string]::IsNullOrWhiteSpace($rvNotes)) {
                Write-Host "[BLOCKED] 任务 $id 的 review_required 为 true，但 HANDOVER 审查记录不完整（要求 review_spec=PASS、review_quality=PASS 且 review_notes 非空），拒绝合并！" -ForegroundColor Red
                Write-Host "  修复：按 .ai/skills/verification-before-done/SKILL.md 第 4 步完成两阶段审查，在沙盒任务卡 HANDOVER JSON 中补写三个字段并提交，再重跑 collect。" -ForegroundColor Yellow
                exit 1
            }
            $missingReviewKeys = @()
            foreach ($rk in @("做什么", "哪里错", "怎么修", "不修会怎样")) {
                if ($rvNotes -notmatch [regex]::Escape($rk)) { $missingReviewKeys += $rk }
            }
            if ($missingReviewKeys.Count -gt 0) {
                Write-Host "[WARN] 任务 $id 的 review_notes 缺少四要素中的: $($missingReviewKeys -join '、')；建议按「做什么 / 哪里错 / 怎么修 / 不修会怎样」书写，便于归档检索（不阻断合并）。" -ForegroundColor Yellow
            }
        }
        # 门禁 2.6：fix/* 修复任务必须留下复现命令与一句话根因，便于同类问题快速检索
        if ($branch -like "fix/*") {
            $fixRepro = ""
            $fixRoot = ""
            if ($doc.handover.PSObject.Properties.Name -contains "repro_cmd") { $fixRepro = "$($doc.handover.repro_cmd)".Trim() }
            if ($doc.handover.PSObject.Properties.Name -contains "root_cause") { $fixRoot = "$($doc.handover.root_cause)".Trim() }
            if ([string]::IsNullOrWhiteSpace($fixRepro) -or [string]::IsNullOrWhiteSpace($fixRoot)) {
                Write-Host "[BLOCKED] 任务 $id 是 fix/* 修复任务，但 HANDOVER 缺少 repro_cmd（复现命令或稳定失败的测试命令）或 root_cause（一句话根因），拒绝合并！" -ForegroundColor Red
                Write-Host "  修复：按 .ai/skills/diagnosing-flow/SKILL.md 先复现再修复，在沙盒任务卡 HANDOVER JSON 补写 repro_cmd 与 root_cause 并提交，再重跑 collect。" -ForegroundColor Yellow
                exit 1
            }
        }
        if ([string]::IsNullOrWhiteSpace($branch)) {
            Write-Host "[BLOCKED] 任务 $id 的 branch 字段为空，无法核验改动范围，拒绝合并！" -ForegroundColor Red
            exit 1
        }

        # 门禁 3：物理文件白名单硬核查（防越界重构）
        Write-Host "[1/6] 正在执行文件白名单物理核查..." -ForegroundColor Cyan
        $wtBranch = (((Invoke-QuietNative { git -C $wtPath rev-parse --abbrev-ref HEAD }) | Out-String).Trim())
        if ($wtBranch -ne $branch) {
            Write-Host "[BLOCKED] 沙盒当前分支为 '$wtBranch'，与任务卡声明的 '$branch' 不一致，拒绝合并！" -ForegroundColor Red
            exit 1
        }
        $allowed = New-Object System.Collections.Generic.HashSet[string]
        [void]$allowed.Add(("docs/tasks/$($mainTaskFile.Name)").ToLower())
        if ($doc.config -and $doc.config.whitelist) {
            foreach ($w in $doc.config.whitelist) {
                $norm = ($w.ToString() -replace '\\', '/') -replace '^\./', ''
                $norm = $norm.ToLower()
                if ($norm -eq "readme.md" -or $norm -eq "docs/小白操作手册.md") {
                    Write-Host "[BLOCKED] 任务白名单包含共享汇总文档 '$w'，collect 拒绝合并！请改用 docs/user-docs/ 下的功能分片，由 collect 自动汇总。" -ForegroundColor Red
                    exit 1
                }
                [void]$allowed.Add($norm)
            }
        }
        $diffOut = @(Invoke-QuietNative { git -c core.quotepath=false diff --name-only --no-renames "main...$branch" })
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[BLOCKED] 核验分支差异失败（git diff 退出码 $LASTEXITCODE），拒绝合并！" -ForegroundColor Red
            exit 1
        }
        $changedFiles = $diffOut | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        $violations = @()
        foreach ($cf in $changedFiles) {
            $normCf = ($cf.Trim() -replace '\\', '/').ToLower()
            if (-not $allowed.Contains($normCf)) { $violations += $cf }
        }
        if ($violations.Count -gt 0) {
            Write-Host "[BLOCKED] 检测到越界修改白名单之外的文件，已物理拦截合并！" -ForegroundColor Red
            $violations | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
            exit 1
        }
        Write-Host "  [PASS] 全部 $($changedFiles.Count) 个改动文件均在白名单内。" -ForegroundColor Green

        # 门禁 4：反幻觉实测，脚本亲自在沙盒重跑 verify_cmd
        if ($doc.config -and (-not [string]::IsNullOrWhiteSpace($doc.config.verify_cmd))) {
            Write-Host "[2/6] 正在沙盒内重跑验收命令以防 AI 幻觉: $($doc.config.verify_cmd)" -ForegroundColor Cyan
            Push-Location $wtPath
            try {
                Invoke-QuietNative { cmd /c $doc.config.verify_cmd }
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "[BLOCKED] 验收命令实测失败（退出码 $LASTEXITCODE），已拦截合并！请退回子会话修复。" -ForegroundColor Red
                    exit 1
                }
            } finally {
                Pop-Location
            }
            Write-Host "  [PASS] 验收命令实测 100% 通过！" -ForegroundColor Green
        }

        # 轻量化提醒：单任务改动面超过预算时提示复核范围与依赖，不阻断合并
        $numstatLines = @(Invoke-QuietNative { git -C $wtPath diff --numstat "main...$branch" })
        $budgetFiles = 0
        $budgetLines = 0
        foreach ($nl in $numstatLines) {
            $nt = "$nl".Trim()
            if ($nt -match '^(\d+|-)\s+(\d+|-)\s+.+$') {
                $budgetFiles++
                if ($Matches[1] -ne '-') { $budgetLines += [int]$Matches[1] }
                if ($Matches[2] -ne '-') { $budgetLines += [int]$Matches[2] }
            }
        }
        if ($budgetFiles -gt $BudgetDiffFiles -or $budgetLines -gt $BudgetDiffLines) {
            Write-Host ("  [BUDGET] 本任务改动 {0} 个文件、约 {1} 行，超过提醒线（{2} 文件 / {3} 行）：请主会话复核是否范围失控或引入多余依赖。" -f $budgetFiles, $budgetLines, $BudgetDiffFiles, $BudgetDiffLines) -ForegroundColor Yellow
        }

        # 用户文档分片预检：合并前校验路径、分片格式、现存分片与汇总标记，避免合并后失败留下脏现场
        $userDocRel = Get-TaskUserDoc -Doc $doc
        $hasUserDocFragment = ($userDocRel -ne "N/A" -and -not [string]::IsNullOrWhiteSpace($userDocRel))
        $wlNorm = @()
        if ($doc.config -and $doc.config.whitelist) {
            foreach ($w in @($doc.config.whitelist)) {
                $wlNorm += ((("$w".Trim()) -replace '\\', '/') -replace '^\./', '').ToLower()
            }
        }
        $wlHasUserDoc = (@($wlNorm | Where-Object { $_ -like "docs/user-docs/*" }).Count -gt 0)
        if (-not $hasUserDocFragment -and $wlHasUserDoc) {
            Write-Host "[BLOCKED] 白名单包含 docs/user-docs/ 分片但 TASK-CONFIG 未填写 user_doc，拒绝合并！" -ForegroundColor Red
            exit 1
        }
        if ($hasUserDocFragment) {
            if (-not (Test-UserDocPathValid -PathValue $userDocRel)) {
                Write-Host "[BLOCKED] user_doc 路径不合规: '$userDocRel'（应为 docs/user-docs/ 下的小写字母、数字、连字符组成的 .md 文件），拒绝合并！" -ForegroundColor Red
                exit 1
            }
            if (-not ($wlNorm -contains $userDocRel.ToLower())) {
                Write-Host "[BLOCKED] user_doc '$userDocRel' 未写入 whitelist，拒绝合并！" -ForegroundColor Red
                exit 1
            }
            $wtFragmentPath = Join-Path $wtPath ($userDocRel -replace '/', '\')
            $fragCheck = Test-UserDocFragment -Path $wtFragmentPath
            if (-not $fragCheck.Ok) {
                Write-Host "[BLOCKED] 用户文档分片不合格：$userDocRel（$($fragCheck.Reason)），拒绝合并！" -ForegroundColor Red
                exit 1
            }
            $mainUserDocsDir = Join-Path $RepoRoot "docs\user-docs"
            if (Test-Path -LiteralPath $mainUserDocsDir) {
                foreach ($ef in @(Get-ChildItem -LiteralPath $mainUserDocsDir -Filter "*.md" -File)) {
                    $existingCheck = Test-UserDocFragment -Path $ef.FullName
                    if (-not $existingCheck.Ok) {
                        Write-Host "[BLOCKED] 现存用户文档分片不合格：docs/user-docs/$($ef.Name)（$($existingCheck.Reason)），请先修复再合并。" -ForegroundColor Red
                        exit 1
                    }
                }
            }
            $readmePre = Join-Path $RepoRoot "README.md"
            $guidePre = Join-Path $RepoRoot "docs\小白操作手册.md"
            if (-not (Test-Path -LiteralPath $readmePre) -or -not (Test-Path -LiteralPath $guidePre)) {
                Write-Host "[BLOCKED] 缺少 README.md 或 docs/小白操作手册.md，无法自动汇总用户文档，拒绝合并！" -ForegroundColor Red
                exit 1
            }
            $readmePreRaw = Get-Content -LiteralPath $readmePre -Raw -Encoding UTF8
            $guidePreRaw = Get-Content -LiteralPath $guidePre -Raw -Encoding UTF8
            if ($readmePreRaw -notmatch '(?s)<!-- AUTO-USER-DOCS-README-START -->.*?<!-- AUTO-USER-DOCS-README-END -->') {
                Write-Host "[BLOCKED] README.md 缺少自动汇总标记区块（AUTO-USER-DOCS-README-START / END），拒绝合并！" -ForegroundColor Red
                exit 1
            }
            if ($guidePreRaw -notmatch '(?s)<!-- AUTO-USER-DOCS-GUIDE-START -->.*?<!-- AUTO-USER-DOCS-GUIDE-END -->') {
                Write-Host "[BLOCKED] docs/小白操作手册.md 缺少自动汇总标记区块（AUTO-USER-DOCS-GUIDE-START / END），拒绝合并！" -ForegroundColor Red
                exit 1
            }
            Write-Host "  [PASS] 用户文档分片预检通过：$userDocRel" -ForegroundColor Green
        }

        # 版本闭环预检：先算出下一个 tag 并确认 CURRENT.md 具备可更新的版本行，避免合并后再失败
        $nextTag = Get-NextVersionTag
        $curVersionFile = Join-Path $RepoRoot "context\CURRENT.md"
        if (-not (Test-Path $curVersionFile)) {
            Write-Host "[BLOCKED] 缺少 context/CURRENT.md，无法写入新版本号，拒绝合并！" -ForegroundColor Red
            exit 1
        }
        $curVersionRaw = Get-Content $curVersionFile -Raw -Encoding UTF8
        if ($curVersionRaw -notmatch '(\*\*当前版本\s*tag\*\*[：:]\s*)`v\d+\.\d+\.\d+`') {
            Write-Host "[BLOCKED] context/CURRENT.md 缺少「- **当前版本 tag**：``vX.Y.Z``」行，无法自动更新版本号，拒绝合并！" -ForegroundColor Red
            exit 1
        }

        # 步骤 5：Squash Merge 回 main + 二次集成冒烟预检
        Write-Host "[3/6] 正在将 '$branch' Squash Merge 回 main..." -ForegroundColor Cyan
        Invoke-QuietNative { git merge --squash $branch } | Out-Null
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[CONFLICT] 自动合并发生冲突！请手动解决冲突，或执行 git reset --hard HEAD 回退。" -ForegroundColor Red
            exit 1
        }

        if (-not [string]::IsNullOrWhiteSpace($SmokeTestCmd)) {
            Write-Host "[4/6] 正在 main 上执行集成冒烟防漂移检测: $SmokeTestCmd" -ForegroundColor Cyan
            Invoke-QuietNative { cmd /c $SmokeTestCmd }
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[SMOKE FAILED] 合并后主干冒烟失败！已中止提交，保留冲突现场供排查（若需撤回请运行 git reset --hard HEAD）。" -ForegroundColor Red
                exit 1
            }
            Write-Host "  [PASS] 主干集成冒烟通过！" -ForegroundColor Green
        }

        # 步骤 6：移动式归档（仅保留 main 冻结正文 + 沙盒 HANDOVER 回执，防止归档文档被篡改） + 自动更新 PROJECT_MAP + 解锁下一波次
        Write-Host "[5/6] 正在移动归档任务文档、更新 PROJECT_MAP 并解锁后续波次..." -ForegroundColor Cyan
        $mergedTaskFile = Join-Path $TasksDir $mainTaskFile.Name
        $archiveRelPath = ""
        if (Test-Path $mergedTaskFile) {
            $archivedRaw = $mainTaskRaw -replace '(?m)^status:\s*[A-Z_]+', 'status: ARCHIVED'
            if ($wtHandoverSection -and ($archivedRaw -match '(?s)<!-- HANDOVER-START -->.*?<!-- HANDOVER-END -->')) {
                $archivedRaw = [regex]::Replace($archivedRaw, '(?s)<!-- HANDOVER-START -->.*?<!-- HANDOVER-END -->', { param($m) $wtHandoverSection })
            }
            $archiveMonth = Get-Date -Format "yyyy-MM"
            $monthDir = Join-Path $ArchiveDir $archiveMonth
            New-Item -ItemType Directory -Force -Path $monthDir | Out-Null
            [IO.File]::WriteAllText((Join-Path $monthDir $mainTaskFile.Name), $archivedRaw, (New-Object Text.UTF8Encoding($false)))
            Remove-Item -Path $mergedTaskFile -Force
            $archiveRelPath = "archive/$archiveMonth/$($mainTaskFile.Name)"
        }

        if ($hasUserDocFragment) {
            $userDocUpdated = Update-UserDocs -Doc $doc
            if (-not $userDocUpdated) {
                Write-Host "[ERROR] 用户文档自动汇总失败，已中止提交，请修复后重试。" -ForegroundColor Red
                exit 1
            }
        }

        Update-ProjectMap -Doc $doc -ArchiveRelPath $archiveRelPath
        Update-SessionLog -Doc $doc
        $unlocked = Unlock-DependentTasks

        # 与合并同提交写入新版本号：tag 与 CURRENT.md 必须一步到位，避免 doctor 第 9 项互锁
        [void](Update-CurrentVersionFile -Tag $nextTag)

        # 授权来源必须是门禁 3 已核验的 Git 实际路径，与 pre-commit 的严格大小写匹配保持同一套标准
        # 绝不填写任务卡 whitelist 的原始写法，避免门禁 3 忽略大小写放行、钩子严格匹配拦截的半归档现场
        New-Item -ItemType Directory -Force -Path $LogsDir | Out-Null
        $allowlistFile = Join-Path $LogsDir ".squash_allowlist"
        $allowLines = @($changedFiles | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        # 强制纯 LF：WriteAllLines 在 Windows 下写 CRLF，会让 Git Bash 的 grep -Fxq 整行匹配失败
        $allowText = ($allowLines -join "`n") + "`n"
        [IO.File]::WriteAllText($allowlistFile, $allowText, (New-Object Text.UTF8Encoding($false)))

        Invoke-QuietNative { git add docs/ } | Out-Null
        if (Test-Path (Join-Path $RepoRoot "README.md")) { Invoke-QuietNative { git add README.md } | Out-Null }
        if (Test-Path $SessionLogFile) { Invoke-QuietNative { git add context/SESSION_LOG.md } | Out-Null }
        Invoke-QuietNative { git add context/CURRENT.md } | Out-Null
        $env:AI_SQUASH_MERGE = "1"
        try {
            Invoke-QuietNative { git commit -m "feat($id): $($doc.title) [门禁通过并已归档]" }
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[ERROR] 提交被 pre-commit 拦截，请检查输出。" -ForegroundColor Red
                exit 1
            }
        } finally {
            Remove-Item Env:\AI_SQUASH_MERGE -ErrorAction SilentlyContinue
            Remove-Item $allowlistFile -ErrorAction SilentlyContinue
        }

        # 提交成功后自动打版本 tag；失败必须阻断收尾，禁止继续打印 DONE
        $tagOk = New-VersionTag -Tag $nextTag -TaskId $id
        if (-not $tagOk) { exit 1 }

        Write-Host "[6/6] 正在安全卸载依赖联接并彻底清理沙盒与任务分支..." -ForegroundColor Cyan
        $cleanup = Remove-TaskBranchArtifacts -WtPath $wtPath -Branches @($branch) -ForceBranch
        $cleanParts = @()
        if ($cleanup.Worktree.Count -gt 0) { $cleanParts += "沙盒目录" }
        if ($cleanup.LocalBranches.Count -gt 0) { $cleanParts += "本地分支 $branch" }
        if ($cleanup.RemoteBranches.Count -gt 0) { $cleanParts += "远端分支 origin/$branch" }
        if ($cleanParts.Count -gt 0) {
            Write-Host ("  [CLEAN] 合并后已清理: " + ($cleanParts -join "、") + "，已刷新 worktree 元数据（git worktree prune）。") -ForegroundColor DarkCyan
        } else {
            Write-Host "  [CLEAN] 无遗留沙盒或分支需要清理，worktree 元数据已刷新。" -ForegroundColor DarkCyan
        }
        foreach ($w in $cleanup.Warnings) {
            Write-Host "  [WARN] $w（提交与 tag 已完成，不阻断收尾）" -ForegroundColor Yellow
        }

        & $PSCommandPath sync -NoAutoMerge
        Write-Host "[DONE] 任务 $id 全流程闭环交付完成！" -ForegroundColor Green
        if ($unlocked.Count -gt 0) {
            Write-Host "[AUTO-UNLOCK] 已自动解锁下一波次任务: $($unlocked -join ', ')，可直接运行 dispatch 继续！`n" -ForegroundColor Yellow
        }
    }

    "tag" {
        $tagBranch = ((Invoke-QuietNative { git rev-parse --abbrev-ref HEAD }) | Out-String).Trim()
        if ($tagBranch -ne "main") {
            Write-Host "[BLOCKED] tag 必须在 main 分支执行，请先 git checkout main。" -ForegroundColor Red
            exit 1
        }
        if (-not [string]::IsNullOrWhiteSpace((Invoke-QuietNative { git status --porcelain } | Out-String))) {
            Write-Host "[BLOCKED] 主仓库存在未提交改动，请先提交后再运行 tag。" -ForegroundColor Red
            exit 1
        }
        $headTags = @(Invoke-QuietNative { git tag --points-at HEAD } | ForEach-Object { "$_".Trim() } | Where-Object { $_ -match '^v\d+\.\d+\.\d+$' })
        if ($headTags.Count -gt 0) {
            Write-Host "[SKIP] 当前提交已带版本 tag: $($headTags -join ', ')" -ForegroundColor Yellow
            exit 0
        }
        $nextTag = Get-NextVersionTag
        $curFile = Join-Path $RepoRoot "context\CURRENT.md"
        if (-not (Test-Path $curFile)) {
            Write-Host "[ERROR] 缺少 context/CURRENT.md，无法同步版本号。" -ForegroundColor Red
            exit 1
        }
        $curText = Get-Content $curFile -Raw -Encoding UTF8
        $vm = [regex]::Match($curText, '当前版本\s*tag\*\*[：:]\s*`(v\d+\.\d+\.\d+)`')
        if (-not $vm.Success) {
            Write-Host "[BLOCKED] context/CURRENT.md 缺少「- **当前版本 tag**：``vX.Y.Z``」行，请先补上该行或重跑 collect。" -ForegroundColor Red
            exit 1
        }
        $readmeFile = Join-Path $RepoRoot "README.md"
        $readmeBefore = ""
        if (Test-Path $readmeFile) { $readmeBefore = Get-Content -LiteralPath $readmeFile -Raw -Encoding UTF8 }
        $curChanged = $false
        if ($vm.Groups[1].Value -ne $nextTag) {
            [void](Update-CurrentVersionFile -Tag $nextTag)
            $curChanged = $true
        }
        # CURRENT.md 已被手动改成新版本时也要单独核对 README，避免门面版本号残留旧值
        [void](Update-ReadmeVersion -Tag $nextTag)
        $readmeAfter = ""
        if (Test-Path $readmeFile) { $readmeAfter = Get-Content -LiteralPath $readmeFile -Raw -Encoding UTF8 }
        $readmeChanged = ($readmeAfter -ne $readmeBefore)
        if ($curChanged -or $readmeChanged) {
            if ($curChanged) { Invoke-QuietNative { git add context/CURRENT.md } | Out-Null }
            if ($readmeChanged) { Invoke-QuietNative { git add README.md } | Out-Null }
            Invoke-QuietNative { git commit -m "chore(release): 当前版本号更新至 $nextTag" }
            if ($LASTEXITCODE -ne 0) {
                Write-Host "[ERROR] 提交版本号更新失败，请检查 pre-commit 输出。" -ForegroundColor Red
                exit 1
            }
            $changedParts = @()
            if ($curChanged) { $changedParts += "context/CURRENT.md" }
            if ($readmeChanged) { $changedParts += "README.md" }
            Write-Host ("  [COMMIT] 已提交版本号更新: " + ($changedParts -join " + ") + " -> $nextTag") -ForegroundColor DarkCyan
        }
        $tagOk = New-VersionTag -Tag $nextTag -TaskId "主会话直接提交"
        if (-not $tagOk) { exit 1 }
        Write-Host "[DONE] 已为当前主干提交打版本 tag $nextTag，可重跑 doctor 复核。" -ForegroundColor Green
    }

    "drop" {
        if ([string]::IsNullOrWhiteSpace($TargetTaskId)) {
            Write-Host "[ERROR] 请指定任务编号，例如: drop T01" -ForegroundColor Red
            exit 1
        }
        $id = $TargetTaskId.ToUpper()
        $wtPath = Join-Path $ParentDir "$RepoName-wt-$id"
        $branches = @(
            foreach ($pat in @("feat/$id", "feat/$id-*", "fix/$id", "fix/$id-*")) {
                Invoke-QuietNative { git branch --list $pat }
            }
        ) | ForEach-Object { ("$_" -replace '^[\*\+\s]+', '').Trim() } | Where-Object { $_ -ne "" } | Select-Object -Unique

        # 销毁前先盘点风险：未提交改动 + 未合并到 main 的提交；有风险必须输入完整指令二次确认
        $dirtyLines = @()
        $unmergedLines = @()
        $unverifiable = $false
        if (Test-Path $wtPath) {
            $wtCheck = ((Invoke-QuietNative { git -C $wtPath rev-parse --is-inside-work-tree }) | Out-String).Trim()
            if ($LASTEXITCODE -ne 0 -or $wtCheck -ne "true") {
                $unverifiable = $true
            } else {
                $dirtyRaw = ((Invoke-QuietNative { git -C $wtPath status --porcelain }) | Out-String).Trim()
                if (-not [string]::IsNullOrWhiteSpace($dirtyRaw)) {
                    $dirtyLines = @($dirtyRaw -split '\r?\n' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                }
                $wtUnmerged = ((Invoke-QuietNative { git -C $wtPath log --oneline main..HEAD }) | Out-String).Trim()
                if (-not [string]::IsNullOrWhiteSpace($wtUnmerged)) {
                    $unmergedLines = @($wtUnmerged -split '\r?\n' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                }
            }
        }
        foreach ($b in $branches) {
            $bUnmerged = ((Invoke-QuietNative { git log --oneline main..$b }) | Out-String).Trim()
            if (-not [string]::IsNullOrWhiteSpace($bUnmerged)) {
                $unmergedLines += @($bUnmerged -split '\r?\n' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            }
        }
        if ($unmergedLines.Count -gt 0) { $unmergedLines = @($unmergedLines | Select-Object -Unique) }

        $hasRisk = ($dirtyLines.Count -gt 0) -or ($unmergedLines.Count -gt 0) -or $unverifiable
        if ($hasRisk) {
            Write-Host "[WARN] 任务 $id 的沙盒或分支包含以下未并入 main 的内容，销毁后无法恢复：" -ForegroundColor Yellow
            if ($dirtyLines.Count -gt 0) {
                Write-Host ("  未提交改动 {0} 项：" -f $dirtyLines.Count) -ForegroundColor Yellow
                $dirtyLines | Select-Object -First 20 | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkYellow }
                if ($dirtyLines.Count -gt 20) { Write-Host ("    ... 其余 {0} 项未列出" -f ($dirtyLines.Count - 20)) -ForegroundColor DarkYellow }
            }
            if ($unmergedLines.Count -gt 0) {
                Write-Host ("  未合并到 main 的提交 {0} 个：" -f $unmergedLines.Count) -ForegroundColor Yellow
                $unmergedLines | Select-Object -First 10 | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkYellow }
                if ($unmergedLines.Count -gt 10) { Write-Host ("    ... 其余 {0} 个未列出" -f ($unmergedLines.Count - 10)) -ForegroundColor DarkYellow }
            }
            if ($unverifiable) { Write-Host "  沙盒状态无法核验（目录不是有效 Git 工作树）" -ForegroundColor Yellow }
            Write-Host "  确认彻底销毁请输入完整指令: DROP $id" -ForegroundColor Yellow
            $confirm = Read-Host "请输入"
            if ($confirm -cne "DROP $id") {
                Write-Host "[CANCEL] 输入不匹配，已取消销毁，沙盒与分支保持原样。" -ForegroundColor DarkCyan
                exit 0
            }
        } else {
            $confirm = Read-Host "确认彻底销毁任务 $id 的 Worktree 沙盒与临时分支？(y/N)"
            if ($confirm -ne "y" -and $confirm -ne "Y") { exit 0 }
        }

        if ((Test-Path $wtPath) -and (-not (Test-Path (Join-Path $wtPath ".git")))) {
            Write-Host "[ERROR] 沙盒目录不是有效工作树，已中止删除，临时分支保持原样，请人工检查: $wtPath" -ForegroundColor Red
            exit 1
        }
        $dropClean = Remove-TaskBranchArtifacts -WtPath $wtPath -Branches $branches -ForceBranch
        if (Test-Path $wtPath) {
            Write-Host "[ERROR] 沙盒移除失败，临时分支保持原样，请检查后重试: $wtPath" -ForegroundColor Red
            exit 1
        }
        foreach ($w in $dropClean.Warnings) { Write-Host "[WARN] $w" -ForegroundColor Yellow }
        $dropParts = @()
        if ($dropClean.Worktree.Count -gt 0) { $dropParts += "1 个沙盒" }
        if ($dropClean.LocalBranches.Count -gt 0) { $dropParts += "$($dropClean.LocalBranches.Count) 个本地分支" }
        if ($dropClean.RemoteBranches.Count -gt 0) { $dropParts += "$($dropClean.RemoteBranches.Count) 个远端分支" }
        if ($dropParts.Count -gt 0) {
            Write-Host ("[DONE] 任务 $id 已安全清理: " + ($dropParts -join "、") + "，已刷新 worktree 元数据。`n") -ForegroundColor Green
        } else {
            Write-Host "[OK] 任务 $id 没有需要清理的沙盒或分支，已刷新 worktree 元数据。`n" -ForegroundColor DarkCyan
        }
        & $PSCommandPath sync -NoAutoMerge
    }
}
