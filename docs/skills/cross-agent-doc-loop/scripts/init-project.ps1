<#
.SYNOPSIS
    一键将 Cross-Agent Doc Loop (V3 + context/) 骨架部署到新项目或现有项目。
.DESCRIPTION
    默认模式：只补齐缺失文件，已有的规则文件不改动，.gitignore / .gitattributes / README.md / docs/小白操作手册.md 做无损增量合并。
    -UpgradeRules：升级模式。把已存在且与最新模板不一致的流程约束文件（AGENTS.md、多端入口指针、.ai/ 下脚本/钩子/技能库、docs/WORKFLOW_REF.md）先备份到 .ai/logs/backup-* 再覆盖，业务文档与 context/ 保持不动。
    -Force：全量重置。覆盖所有模板文件（context/ 与 docs/ 覆盖前备份），优先级高于 -UpgradeRules。
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\init-project.ps1 -TargetDir "F:\workspace\my-app"
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\init-project.ps1 -TargetDir "F:\workspace\my-app" -UpgradeRules
#>

param(
    [Parameter(Mandatory = $true)]
    [string]$TargetDir,

    [switch]$Force,

    [switch]$UpgradeRules
)

$ErrorActionPreference = "Stop"

$SkillRoot = Split-Path $PSScriptRoot -Parent
$TemplatesDir = Join-Path $SkillRoot "templates"
if (-not (Test-Path $TemplatesDir)) {
    Write-Host "[ERROR] 未找到模板目录: $TemplatesDir" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $TargetDir)) {
    New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
}
$TargetPath = (Resolve-Path $TargetDir).Path
$Today = Get-Date -Format "yyyy-MM-dd"
$utf8NoBom = New-Object Text.UTF8Encoding($false)

function Merge-LinesIfMissing {
    param([string]$FilePath, [string[]]$RequiredLines, [string]$CommentHeader)
    $existing = Get-Content $FilePath -Raw -Encoding UTF8
    $lines = @($existing -split '\r?\n')
    $missing = @()
    foreach ($req in $RequiredLines) {
        if (-not ($lines -contains $req)) {
            $missing += $req
        }
    }
    if ($missing.Count -gt 0) {
        $appendBlock = "`n$CommentHeader`n" + ($missing -join "`n") + "`n"
        $updated = $existing.TrimEnd() + "`n" + $appendBlock
        [IO.File]::WriteAllText($FilePath, $updated, $utf8NoBom)
        return $missing.Count
    }
    return 0
}

function Merge-UserDocBlock {
    param([string]$FilePath, [string]$TagName, [string]$Title)
    $existing = Get-Content $FilePath -Raw -Encoding UTF8
    $pattern = "(?s)<!-- AUTO-USER-DOCS-$TagName-START -->.*?<!-- AUTO-USER-DOCS-$TagName-END -->"
    if ($existing -match $pattern) { return $false }
    $block = "`n## $Title`n`n> 以下内容由 ``collect`` 从 ``docs/user-docs/*.md`` 自动汇总，请勿手改标记区块内的文字。`n`n<!-- AUTO-USER-DOCS-$TagName-START -->`n（暂无用户功能）`n<!-- AUTO-USER-DOCS-$TagName-END -->`n"
    $updated = $existing.TrimEnd() + "`n" + $block
    [IO.File]::WriteAllText($FilePath, $updated, $utf8NoBom)
    return $true
}

function Test-UpgradeRuleFile {
    param([string]$RelPath)
    $p = ($RelPath -replace '\\', '/').TrimStart('/')
    if ($p -eq "AGENTS.md") { return $true }
    if ($p -match '^(CLAUDE|GEMINI|WORKBUDDY|CODEBUDDY|QWEN)\.md$') { return $true }
    if ($p -eq "opencode.json") { return $true }
    if ($p -match '^\.(cursor|trae|lingma|comate|dsh)/rules/') { return $true }
    if ($p -match '^\.ai/(scripts|hooks|skills)/') { return $true }
    if ($p -eq "docs/WORKFLOW_REF.md") { return $true }
    return $false
}

function Test-FileContentEqual {
    param([string]$PathA, [string]$PathB)
    $hashA = (Get-FileHash -LiteralPath $PathA -Algorithm SHA256).Hash
    $hashB = (Get-FileHash -LiteralPath $PathB -Algorithm SHA256).Hash
    return ($hashA -eq $hashB)
}

Write-Host "`n[1/5] 检查并初始化 Git 仓库: $TargetPath" -ForegroundColor Cyan
if (-not (Test-Path (Join-Path $TargetPath ".git"))) {
    git -C $TargetPath init -b main | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] git init -b main 失败。" -ForegroundColor Red
        exit 1
    }
    Write-Host "  [OK] 已初始化 Git 仓库 (默认分支 main)" -ForegroundColor Green
} else {
    Write-Host "  [SKIP] 已存在 Git 仓库" -ForegroundColor DarkCyan
}

Write-Host "`n[2/5] 部署模板骨架与增量融合配置 (Force=$Force)..." -ForegroundColor Cyan
$copied = 0
$skipped = 0
$upgraded = 0
$backupDir = $null

Get-ChildItem -Path $TemplatesDir -Recurse -Force -File | ForEach-Object {
    $rel = $_.FullName.Substring($TemplatesDir.Length).TrimStart('\', '/')
    $dst = Join-Path $TargetPath $rel
    $dstDir = Split-Path $dst -Parent
    if (-not (Test-Path $dstDir)) {
        New-Item -ItemType Directory -Force -Path $dstDir | Out-Null
    }

    # 对已存在项目的 .gitignore 与 .gitattributes 默认执行无损增量追加，避免跳过导致 STATE.md 死锁
    if ((Test-Path $dst) -and (-not $Force)) {
        if ($rel -eq ".gitignore") {
            $added = Merge-LinesIfMissing -FilePath $dst -RequiredLines @(".ai/logs/", "docs/STATE.md", ".workbuddy/", "/tmp/", "/temp/", "*.tmp", "*.temp", "*.bak", "*.orig", "*.rej", "*.log", "*.tsbuildinfo", ".eslintcache", ".stylelintcache", ".coverage", "htmlcov/", "test-results/", "playwright-report/", "node_modules/", "dist/", "build/", "coverage/", ".cache/") -CommentHeader "# Cross-Agent Doc Loop 自动忽略规则"
            Write-Host "  [MERGE] .gitignore 已存在，安全补齐 $added 条必须忽略项。" -ForegroundColor DarkCyan
            return
        }
        if ($rel -eq ".gitattributes") {
            $added = Merge-LinesIfMissing -FilePath $dst -RequiredLines @("* text=auto", ".ai/hooks/pre-commit text eol=lf") -CommentHeader "# Cross-Agent Doc Loop 文本换行约定"
            Write-Host "  [MERGE] .gitattributes 已存在，安全补齐 $added 条 LF 约束。" -ForegroundColor DarkCyan
            return
        }
        if ($rel -eq "README.md") {
            if (Merge-UserDocBlock -FilePath $dst -TagName "README" -Title "已实现的功能") {
                Write-Host "  [MERGE] README.md 已存在，已追加自动汇总标记区块（原有内容未改动）。" -ForegroundColor DarkCyan
            } else {
                Write-Host "  [SKIP] 已存在: $rel" -ForegroundColor Yellow
            }
            $skipped++
            return
        }
        if ($rel -eq "docs\小白操作手册.md") {
            if (Merge-UserDocBlock -FilePath $dst -TagName "GUIDE" -Title "功能分步指南（自动汇总）") {
                Write-Host "  [MERGE] docs/小白操作手册.md 已存在，已追加自动汇总标记区块（原有内容未改动）。" -ForegroundColor DarkCyan
            } else {
                Write-Host "  [SKIP] 已存在: $rel" -ForegroundColor Yellow
            }
            $skipped++
            return
        }
        if ($UpgradeRules -and (Test-UpgradeRuleFile -RelPath $rel)) {
            if (Test-FileContentEqual -PathA $_.FullName -PathB $dst) {
                Write-Host "  [LATEST] 已是最新: $rel" -ForegroundColor DarkCyan
                $skipped++
                return
            }
            if (-not $backupDir) {
                $backupDir = Join-Path $TargetPath (".ai\logs\backup-" + (Get-Date -Format "yyyyMMddHHmmss"))
            }
            $bkPath = Join-Path $backupDir $rel
            New-Item -ItemType Directory -Force -Path (Split-Path $bkPath -Parent) | Out-Null
            Copy-Item -LiteralPath $dst -Destination $bkPath -Force
            Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
            Write-Host "  [UPGRADE] 已更新规则文件（旧版已备份）: $rel" -ForegroundColor Cyan
            $upgraded++
            return
        }
        Write-Host "  [SKIP] 已存在: $rel" -ForegroundColor Yellow
        $skipped++
        return
    }

    if ((Test-Path $dst) -and $Force -and ($rel -like "context\*" -or $rel -like "docs\*")) {
        if (-not $backupDir) {
            $backupDir = Join-Path $TargetPath (".ai\logs\backup-" + (Get-Date -Format "yyyyMMddHHmmss"))
        }
        $bkPath = Join-Path $backupDir $rel
        New-Item -ItemType Directory -Force -Path (Split-Path $bkPath -Parent) | Out-Null
        Copy-Item -Path $dst -Destination $bkPath -Force
    }

    if ($rel -like "*.md") {
        # context/ 与 docs/ 下的 Markdown 需要填充路径与日期占位符，统一按文本写入（无 BOM）
        $text = [IO.File]::ReadAllText($_.FullName, [Text.Encoding]::UTF8)
        $text = $text.Replace("{{DATE}}", $Today).Replace("{{PROJECT_PATH}}", $TargetPath)
        [IO.File]::WriteAllText($dst, $text, $utf8NoBom)
    } else {
        # 逐字节复制以保留 orchestrate.ps1 的 UTF-8 BOM 与 pre-commit 的纯 LF
        Copy-Item -Path $_.FullName -Destination $dst -Force
    }
    $copied++
}
Write-Host "  [OK] 已写入 $copied 个文件，跳过 $skipped 个已存在文件，升级 $upgraded 个规则文件。" -ForegroundColor Green
if ($UpgradeRules -and $upgraded -eq 0) {
    Write-Host "  [OK] 升级模式未发现需要更新的规则文件，现有规则已是最新。" -ForegroundColor DarkCyan
}
if ($backupDir) {
    Write-Host "  [BACKUP] 已将覆盖前的旧文件备份至: $backupDir" -ForegroundColor Yellow
}

Write-Host "`n[3/5] 配置 Git 本地钩子路径 (.ai/hooks)..." -ForegroundColor Cyan
git -C $TargetPath config core.hooksPath .ai/hooks
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] 设置 core.hooksPath 失败。" -ForegroundColor Red
    exit 1
}

$trackedState = git -C $TargetPath ls-files docs/STATE.md
if (-not [string]::IsNullOrWhiteSpace($trackedState)) {
    git -C $TargetPath rm --cached docs/STATE.md | Out-Null
    Write-Host "  [OK] 已解除 docs/STATE.md 的 Git 跟踪 (保留本地文件)" -ForegroundColor DarkCyan
}

$prevPref = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$uName = (git -C $TargetPath config --get user.name 2>$null)
$uMail = (git -C $TargetPath config --get user.email 2>$null)
$ErrorActionPreference = $prevPref
if ([string]::IsNullOrWhiteSpace($uName) -or [string]::IsNullOrWhiteSpace($uMail)) {
    Write-Host "  [WARN] 当前未检测到 Git user.name 或 user.email，首次 commit 前请先设置（例如 git config user.name \"you\" && git config user.email \"you@local\"）。" -ForegroundColor Yellow
}

Write-Host "`n[4/5] 校验部署完整性、脚本语法并执行 doctor 体检..." -ForegroundColor Cyan
$requiredArtifacts = @(
    ".ai\skills\INDEX.md",
    ".ai\skills\grillme\SKILL.md",
    ".ai\skills\research-open-source\SKILL.md",
    ".ai\skills\freezing-spec\SKILL.md",
    ".ai\skills\writing-task-cards\SKILL.md",
    ".ai\skills\verification-before-done\SKILL.md",
    ".ai\skills\diagnosing-flow\SKILL.md",
    ".ai\scripts\orchestrate.ps1",
    ".ai\scripts\research-probe.ps1",
    "README.md",
    "docs\03_RESEARCH.md",
    "docs\04_REVIEW.md",
    "docs\references\INDEX.md",
    "docs\小白操作手册.md"
)
$missingArtifacts = @($requiredArtifacts | Where-Object { -not (Test-Path (Join-Path $TargetPath $_)) })
if ($missingArtifacts.Count -gt 0) {
    Write-Host "[ERROR] 部署不完整，缺少：" -ForegroundColor Red
    foreach ($m in $missingArtifacts) { Write-Host "  - $m" -ForegroundColor Red }
    exit 1
}

foreach ($scriptRel in @(".ai\scripts\orchestrate.ps1", ".ai\scripts\research-probe.ps1")) {
    $scriptPath = Join-Path $TargetPath $scriptRel
    $tokens = $null; $errs = $null
    [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$errs) | Out-Null
    if ($errs.Count -gt 0) {
        Write-Host "[ERROR] $scriptRel 语法校验发现 $($errs.Count) 处错误。" -ForegroundColor Red
        exit 1
    }
}
$orchPath = Join-Path $TargetPath ".ai\scripts\orchestrate.ps1"

Push-Location $TargetPath
try {
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File $orchPath doctor
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] doctor 体检未通过 (退出码 $LASTEXITCODE)。" -ForegroundColor Red
        exit 1
    }
    Write-Host "[5/5] 首次运行 sync 刷新全局看板..." -ForegroundColor Cyan
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File $orchPath sync
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] sync 执行失败 (退出码 $LASTEXITCODE)。" -ForegroundColor Red
        exit 1
    }
} finally {
    Pop-Location
}

Write-Host "`n[DONE] 项目 '$TargetPath' 已完成 Cross-Agent Doc Loop 初始化与体检！" -ForegroundColor Green
Write-Host "下一步：检查文件后可执行 git add . && git commit -m `"chore: 初始化跨 Agent 文档闭环骨架`"`n" -ForegroundColor Yellow
