<#
.SYNOPSIS
文档状态总线 + Git Worktree 并发隔离 调度引擎 V3

.DESCRIPTION
所有状态以 docs/ 文档为唯一事实来源。本脚本提供四个动作：
  init      初始化 Git 仓库（仅首次），绑定 main 分支与钩子目录
  dispatch  扫描任务卡，自动解锁依赖已满足的 WAITING 任务，并为 READY 任务创建 worktree 与 feat 分支
  status    打印全局进度矩阵，不修改任何文件
  collect <Txx>  硬校验（状态、回执 JSON、白名单、重跑 verify_cmd）通过后合并到 main 并归档任务卡

.EXAMPLE
.\.ai\scripts\orchestrate.ps1 init
.\.ai\scripts\orchestrate.ps1 dispatch
.\.ai\scripts\orchestrate.ps1 status
.\.ai\scripts\orchestrate.ps1 collect T01
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0, Mandatory = $true)]
    [ValidateSet('init', 'dispatch', 'status', 'collect')]
    [string]$Action,

    [Parameter(Position = 1)]
    [string]$TaskId
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- 基础路径
$RepoRoot   = (git rev-parse --show-toplevel).Trim()
$TasksDir   = Join-Path $RepoRoot 'docs/tasks'
$ArchiveRoot = Join-Path $RepoRoot 'docs/archive'
$StateFile  = Join-Path $RepoRoot 'docs/STATE.md'
$LogsDir    = Join-Path $RepoRoot '.ai/logs'

# ---------------------------------------------------------------- 输出辅助
function Write-Step { param($msg) Write-Host "[orchestrate] $msg" -ForegroundColor Cyan }
function Write-Ok   { param($msg) Write-Host "[OK] $msg" -ForegroundColor Green }
function Write-Warn2 { param($msg) Write-Host "[WARN] $msg" -ForegroundColor Yellow }
function Fail {
    param($msg)
    Write-Host "[FAIL] $msg" -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------- 仓库校验
function Assert-Repo {
    if (-not (Test-Path (Join-Path $RepoRoot '.git'))) {
        Fail "当前目录不是 Git 仓库，请先执行: .\.ai\scripts\orchestrate.ps1 init"
    }
}

function Assert-MainBranch {
    $branch = (git rev-parse --abbrev-ref HEAD).Trim()
    if ($branch -ne 'main') {
        Fail "必须在 main 分支执行，当前分支是 $branch"
    }
}

# ---------------------------------------------------------------- 文档解析
function Get-TaskDocs {
    if (-not (Test-Path $TasksDir)) { return @() }
    return @(Get-ChildItem -LiteralPath $TasksDir -Filter 'T*.md' -File | Sort-Object Name)
}

function Get-ArchivedIds {
    if (-not (Test-Path $ArchiveRoot)) { return @() }
    return @(Get-ChildItem -LiteralPath $ArchiveRoot -Recurse -Filter 'T*.md' -File |
        ForEach-Object { ($_.BaseName -split '[-.]')[0] } | Sort-Object -Unique)
}

function Read-Frontmatter {
    param($path)
    $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    $match = [regex]::Match($content, '(?ms)^---\s*\r?\n(.*?)\r?\n---')
    $fm = @{}
    if ($match.Success) {
        foreach ($line in ($match.Groups[1].Value -split "\r?\n")) {
            if ($line -match '^([A-Za-z_][A-Za-z0-9_]*):\s*(.*?)\s*$') {
                $fm[$matches[1]] = $matches[2]
            }
        }
    }
    return $fm
}

function Get-JsonBlock {
    param($path, $marker)
    $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    $pattern = '(?s)<!--\s*' + $marker + '-START\s*-->.*?' + '```json\s*(.*?)\s*```' +
               '.*?<!--\s*' + $marker + '-END\s*-->'
    $match = [regex]::Match($content, $pattern)
    if (-not $match.Success) { return $null }
    try { return ($match.Groups[1].Value | ConvertFrom-Json) } catch { return $null }
}

function Set-FrontmatterStatus {
    param($path, $status)
    $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    $content = [regex]::Replace($content, '(?m)^status:\s*.*$', "status: $status", 1)
    [IO.File]::WriteAllText($path, $content, (New-Object Text.UTF8Encoding($false)))
}

function Rebuild-StateMatrix {
    $rows = @('| 任务 | 标题 | 状态 | 分支 |', '| --- | --- | --- | --- |')
    foreach ($doc in (Get-TaskDocs)) {
        $fm = Read-Frontmatter $doc.FullName
        $title = $fm['title']
        if (-not $title) { $title = '(无标题)' }
        $rows += "| $($fm['task_id']) | $title | $($fm['status']) | $($fm['branch']) |"
    }
    if (-not (Test-Path $StateFile)) {
        Write-Warn2 "STATE.md 不存在，跳过刷新"
        return
    }
    $matrix = $rows -join "`n"
    $content = Get-Content -LiteralPath $StateFile -Raw -Encoding UTF8
    $content = [regex]::Replace(
        $content,
        '(?ms)^<!-- MATRIX-START -->\r?$\r?\n.*?\r?\n^<!-- MATRIX-END -->\r?$',
        "<!-- MATRIX-START -->`n$matrix`n<!-- MATRIX-END -->"
    )
    [IO.File]::WriteAllText($StateFile, $content, (New-Object Text.UTF8Encoding($false)))
}

# ---------------------------------------------------------------- 动作实现
function Initialize-Repo {
    if (Test-Path (Join-Path $RepoRoot '.git')) {
        Write-Ok "Git 仓库已存在"
    } else {
        Write-Step "初始化 Git 仓库，主分支设为 main"
        git init -b main | Out-Host
        if ($LASTEXITCODE -ne 0) { Fail "git init 失败" }
    }
    git config core.hooksPath .ai/hooks
    Write-Ok "钩子目录已绑定为 .ai/hooks"
    $branch = (git rev-parse --abbrev-ref HEAD).Trim()
    if ($branch -ne 'main') { Write-Warn2 "当前分支是 $branch，建议切换到 main" }
}

function Invoke-Status {
    Assert-Repo
    Write-Host ''
    Write-Host '========== 全局进度矩阵 ==========' -ForegroundColor Cyan
    $docs = Get-TaskDocs
    if ($docs.Count -eq 0) {
        Write-Host '  docs/tasks/ 下没有活跃任务。'
    } else {
        '{0,-8} {1,-18} {2,-10} {3}' -f '任务', '标题', '状态', '分支'
        foreach ($doc in $docs) {
            $fm = Read-Frontmatter $doc.FullName
            '{0,-8} {1,-18} {2,-10} {3}' -f $fm['task_id'], $fm['title'], $fm['status'], $fm['branch']
        }
    }
    $archived = Get-ArchivedIds
    Write-Host ''
    Write-Host "已归档任务: $($archived.Count) 个" -ForegroundColor DarkGray
    Write-Host ''
}

function Invoke-Dispatch {
    Assert-Repo
    Assert-MainBranch

    $archivedIds = Get-ArchivedIds
    $docs = Get-TaskDocs
    $unlocked = 0

    # 第一步：自动解锁依赖已全部归档的 WAITING 任务
    foreach ($doc in $docs) {
        $fm = Read-Frontmatter $doc.FullName
        if ($fm['status'] -ne 'WAITING') { continue }
        $config = Get-JsonBlock $doc.FullName 'TASK-CONFIG'
        $deps = @()
        if ($config -and $config.depends_on) { $deps = @($config.depends_on) }
        if ($deps.Count -eq 0) {
            Write-Warn2 "$($doc.BaseName) 是 WAITING 但 depends_on 为空，跳过"
            continue
        }
        $unmet = @($deps | Where-Object { $archivedIds -notcontains $_ })
        if ($unmet.Count -eq 0) {
            Set-FrontmatterStatus $doc.FullName 'READY'
            Write-Ok "$($doc.BaseName) 依赖已满足，解锁为 READY"
            $unlocked++
        }
    }

    # 第二步：为 READY 任务创建 worktree 与 feat 分支
    $repoName = Split-Path -Leaf $RepoRoot
    $parent = Split-Path -Parent $RepoRoot
    $docs = Get-TaskDocs
    $dispatched = 0
    foreach ($doc in $docs) {
        $fm = Read-Frontmatter $doc.FullName
        if ($fm['status'] -ne 'READY') { continue }
        $branch = $fm['branch']
        if (-not $branch) { Write-Warn2 "$($doc.BaseName) 缺少 branch，跳过"; continue }
        $id = ($doc.BaseName -split '[-.]')[0]
        $wtPath = Join-Path $parent "$repoName-wt-$id"

        if (Test-Path $wtPath) {
            Write-Warn2 "$id 的 worktree 已存在: $wtPath，跳过"
            continue
        }
        $null = git show-ref --verify --quiet "refs/heads/$branch"
        if ($LASTEXITCODE -eq 0) {
            Write-Step "$id 使用已有分支 $branch 创建 worktree"
            git worktree add $wtPath $branch | Out-Host
        } else {
            Write-Step "$id 新建分支 $branch 并创建 worktree"
            git worktree add -b $branch $wtPath main | Out-Host
        }
        if ($LASTEXITCODE -ne 0) { Fail "$id 创建 worktree 失败" }
        Write-Ok "$id 已派发到 $wtPath"
        $dispatched++
    }

    Rebuild-StateMatrix
    if ($unlocked -gt 0 -or $dispatched -gt 0) {
        git add docs/tasks docs/STATE.md
        git commit -m 'chore: 派发就绪任务并刷新进度矩阵' --allow-empty | Out-Host
    }
    Write-Ok "本轮解锁 $unlocked 个任务，派发 $dispatched 个任务"
    Invoke-Status
}

function Invoke-Collect {
    param($id)
    Assert-Repo
    Assert-MainBranch
    if (-not $id) { Fail "collect 需要任务编号，例如: orchestrate.ps1 collect T01" }

    $doc = Get-TaskDocs | Where-Object { $_.BaseName -match "^$([regex]::Escape($id))([-.]|$)" } | Select-Object -First 1
    if (-not $doc) { Fail "找不到任务 $id 的活跃任务卡" }

    $fm = Read-Frontmatter $doc.FullName
    if ($fm['status'] -ne 'READY_FOR_MERGE') {
        Fail "任务 $id 状态为 $($fm['status'])，只有 READY_FOR_MERGE 才能合并"
    }

    $handover = Get-JsonBlock $doc.FullName 'HANDOVER'
    if (-not $handover) { Fail "任务 $id 的 HANDOVER JSON 解析失败" }
    if ($handover.mve_passed -ne $true) { Fail "任务 $id 的 mve_passed 不是 true" }

    $config = Get-JsonBlock $doc.FullName 'TASK-CONFIG'
    if (-not $config) { Fail "任务 $id 的 TASK-CONFIG JSON 解析失败" }
    $branch = $fm['branch']
    if (-not $branch) { Fail "任务 $id 的 frontmatter 缺少 branch" }

    $null = git show-ref --verify --quiet "refs/heads/$branch"
    if ($LASTEXITCODE -ne 0) { Fail "分支 $branch 不存在" }

    # 白名单硬校验
    $changed = @(git diff --name-only "main...$branch")
    $allowed = @()
    foreach ($w in $config.whitelist) { $allowed += $w }
    $allowed += "docs/tasks/$($doc.Name)"
    $violations = @($changed | Where-Object { $allowed -notcontains $_ })
    if ($violations.Count -gt 0) {
        Fail "任务 $id 越界修改以下文件: $($violations -join ', ')"
    }
    Write-Ok "白名单校验通过，共 $($changed.Count) 个文件变更"

    $repoName = Split-Path -Leaf $RepoRoot
    $wtPath = Join-Path (Split-Path -Parent $RepoRoot) "$repoName-wt-$id"
    if (-not (Test-Path $wtPath)) { Fail "worktree 不存在: $wtPath" }

    # 重跑校验命令
    $cmd = [string]$config.verify_cmd
    Write-Step "在 worktree 重跑校验命令: $cmd"
    Push-Location $wtPath
    try {
        $global:LASTEXITCODE = 0
        Invoke-Expression -Command $cmd
        if ($LASTEXITCODE -ne 0) { Fail "verify_cmd 失败，退出码 $LASTEXITCODE" }
    } finally {
        Pop-Location
    }
    Write-Ok "verify_cmd 校验通过"

    # 合并到 main
    Write-Step "合并 $branch 到 main"
    git merge --no-ff $branch -m "merge($id): 硬校验通过后合并" | Out-Host
    if ($LASTEXITCODE -ne 0) { Fail "合并失败，请人工处理冲突" }

    # 归档任务卡
    $ym = Get-Date -Format 'yyyy-MM'
    $archiveDir = Join-Path $ArchiveRoot $ym
    New-Item -ItemType Directory -Path $archiveDir -Force | Out-Null
    $srcRel = "docs/tasks/$($doc.Name)"
    $dstRel = "docs/archive/$ym/$($doc.Name)"
    git mv $srcRel $dstRel | Out-Null
    if ($LASTEXITCODE -ne 0) { Fail "任务卡归档失败" }
    Write-Ok "任务卡已归档到 docs/archive/$ym/"

    # 刷新状态矩阵并提交
    Rebuild-StateMatrix
    git add docs/STATE.md
    git commit -m "chore($id): 归档任务卡并刷新进度矩阵" | Out-Host

    # 清理 worktree 与分支
    git worktree remove $wtPath --force
    git branch -d $branch | Out-Null
    Write-Ok "worktree 与分支 $branch 已清理"

    # 解锁下游依赖任务
    $archivedIds = Get-ArchivedIds
    $unlocked = 0
    foreach ($candidate in (Get-TaskDocs)) {
        $cfm = Read-Frontmatter $candidate.FullName
        if ($cfm['status'] -ne 'WAITING') { continue }
        $cconfig = Get-JsonBlock $candidate.FullName 'TASK-CONFIG'
        $deps = @()
        if ($cconfig -and $cconfig.depends_on) { $deps = @($cconfig.depends_on) }
        if ($deps.Count -gt 0 -and @($deps | Where-Object { $archivedIds -notcontains $_ }).Count -eq 0) {
            Set-FrontmatterStatus $candidate.FullName 'READY'
            Write-Ok "$($candidate.BaseName) 依赖已满足，自动解锁为 READY"
            $unlocked++
        }
    }
    if ($unlocked -gt 0) {
        git add docs/tasks
        git commit -m "chore($id): 自动解锁下游任务" | Out-Host
    }

    Write-Ok "任务 $id 完成合并与归档"
    Invoke-Status
}

# ---------------------------------------------------------------- 入口
switch ($Action) {
    'init'    { Initialize-Repo }
    'status'  { Invoke-Status }
    'dispatch' { Invoke-Dispatch }
    'collect' { Invoke-Collect $TaskId }
    default   { Fail "未知动作: $Action" }
}
