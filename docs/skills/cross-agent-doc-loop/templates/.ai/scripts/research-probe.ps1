<#
.SYNOPSIS
    调研证据采集器：一次拉全候选仓库的客观指标，直接产出可粘贴的 Markdown 对比表。
.DESCRIPTION
    读取 GitHub 公开接口，采集每个候选的仓库地址、Star、License、最近提交日期、是否归档。
    输出「维度在行、候选在列」的横排对比表，依赖 / 集成成本 / 平台兼容 / 锁定风险 / 安全 五行留「待填」，
    由人按调研技能的人工判断补齐。表方向与 dispatch 的候选数量门禁保持一致，禁止改成竖排。
    网络策略：HTTP 请求默认走系统代理，部分环境会被本地代理拦截返回 403，因此先尝试绕过代理直连，失败后回退系统代理。
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\research-probe.ps1 obra/superpowers github/spec-kit multica-ai/andrej-karpathy-skills
#>

param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Repos
)

$ErrorActionPreference = "Stop"

# GitHub 要求 TLS 1.2；PowerShell 5.1 默认可能仍是 TLS 1.0
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch { }

# 输出被重定向时不加颜色，避免 ANSI 转义序列污染日志
$useColor = -not [Console]::IsOutputRedirected
function Write-Out {
    param([string]$Text, [string]$Color = "")
    if ($useColor -and -not [string]::IsNullOrEmpty($Color)) {
        Write-Host $Text -ForegroundColor $Color
    } else {
        Write-Host $Text
    }
}

if (-not $Repos -or $Repos.Count -eq 0) {
    Write-Out "用法: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\research-probe.ps1 <owner/repo> [<owner/repo> ...]" "Cyan"
    Write-Out "示例: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\.ai\scripts\research-probe.ps1 obra/superpowers github/spec-kit" "Cyan"
    exit 1
}

function Invoke-GitHubRepo {
    param([string]$Slug)
    $url = "https://api.github.com/repos/$Slug"

    # 方案一：绕过系统代理直连（本地代理常对未授权域名返回 403）
    $directMsg = ""
    try {
        $req = [Net.HttpWebRequest]::Create($url)
        $req.Proxy = $null
        $req.UserAgent = "research-probe"
        $req.Accept = "application/vnd.github+json"
        $req.Timeout = 20000
        $resp = $req.GetResponse()
        $reader = New-Object IO.StreamReader($resp.GetResponseStream())
        $body = $reader.ReadToEnd()
        $reader.Close()
        $resp.Close()
        return [PSCustomObject]@{ Ok = $true; Status = 200; Data = ($body | ConvertFrom-Json); Message = "" }
    } catch [Net.WebException] {
        $code = 0
        if ($_.Exception.Response) {
            try { $code = [int]$_.Exception.Response.StatusCode } catch { $code = 0 }
        }
        $directMsg = "直连失败（HTTP $code）"
        # 404 属于确定性结果，无需再走代理重试
        if ($code -eq 404) {
            return [PSCustomObject]@{ Ok = $false; Status = 404; Data = $null; Message = $directMsg }
        }
    } catch {
        $directMsg = "直连失败：$($_.Exception.Message)"
    }

    # 方案二：回退系统代理再试一次
    try {
        $data = Invoke-RestMethod -Uri $url `
            -Headers @{ "User-Agent" = "research-probe"; "Accept" = "application/vnd.github+json" } `
            -TimeoutSec 20
        return [PSCustomObject]@{ Ok = $true; Status = 200; Data = $data; Message = "" }
    } catch {
        $code = 0
        if ($_.Exception.Response) {
            try { $code = [int]$_.Exception.Response.StatusCode } catch { $code = 0 }
        }
        return [PSCustomObject]@{ Ok = $false; Status = $code; Data = $null; Message = "$directMsg；代理失败（HTTP $code）" }
    }
}

$items = @()
$index = 0

foreach ($raw in $Repos) {
    $index++
    $slug = ("$raw".Trim() -replace '^https?://github\.com/', '' -replace '^github\.com/', '' -replace '\.git$', '' -replace '/+$', '')
    Write-Out "[$index/$($Repos.Count)] 采集 $slug ..." "Cyan"

    $rec = [ordered]@{
        Slug     = $slug
        Url      = "https://github.com/$slug"
        Star     = "未验证"
        License  = "未验证"
        Pushed   = "未验证"
        Archived = "未验证"
        Note     = ""
        Ok       = $false
    }

    $result = Invoke-GitHubRepo -Slug $slug
    if ($result.Ok) {
        $resp = $result.Data
        $rec.Star = ('{0:N0}' -f [int64]$resp.stargazers_count)

        if ($resp.license -and $resp.license.spdx_id -and $resp.license.spdx_id -ne "NOASSERTION") {
            $rec.License = "$($resp.license.spdx_id)"
        } else {
            $rec.License = "无 License（落库阻断项）"
        }

        if ($resp.pushed_at) {
            $rec.Pushed = ([datetime]$resp.pushed_at).ToString("yyyy-MM-dd")
        }
        $rec.Archived = if ($resp.archived) { "已归档" } else { "否" }

        if ($resp.full_name -and "$($resp.full_name)".ToLower() -ne $slug.ToLower()) {
            $rec.Url = "https://github.com/$($resp.full_name)"
            $rec.Note = "仓库已迁移: $slug -> $($resp.full_name)"
        }
        $rec.Ok = $true
    } else {
        if ($result.Status -eq 404) {
            $rec.Note = "仓库不存在或已改名（404），请手工核实，禁止用猜测值补位"
        } elseif ($result.Status -eq 403) {
            $rec.Note = "接口限流或代理拦截（403），稍后重试或用浏览器核对"
        } else {
            $rec.Note = $result.Message
        }
    }

    Write-Out ("  地址    : " + $rec.Url)
    Write-Out ("  Star    : " + $rec.Star)
    Write-Out ("  License : " + $rec.License)
    Write-Out ("  最近提交: " + $rec.Pushed + " | 归档: " + $rec.Archived)
    if ($rec.Note) { Write-Out ("  备注    : " + $rec.Note) "Yellow" }

    $items += [PSCustomObject]$rec
}

$okCount = @($items | Where-Object { $_.Ok }).Count
$summaryColor = if ($okCount -eq $items.Count) { "Green" } else { "Yellow" }
Write-Out "`n采集完成：成功 $okCount 个，异常 $($items.Count - $okCount) 个。" $summaryColor

$header  = "| 维度"
$divider = "| :---"
foreach ($it in $items) {
    $header  += " | 候选：$($it.Slug)"
    $divider += " | :---"
}
$header  += " |"
$divider += " |"

Write-Out "`n===== 以下表格可直接粘进 docs/03_RESEARCH.md 对应 RC 课题 =====" "Green"
Write-Out $header
Write-Out $divider
Write-Out ("| 仓库地址 | " + (($items | ForEach-Object { $_.Url }) -join " | ") + " |")
Write-Out ("| 最近提交 / 发版 | " + (($items | ForEach-Object { $_.Pushed }) -join " | ") + " |")
Write-Out ("| 社区证据（Star / 下载量） | " + (($items | ForEach-Object { $_.Star }) -join " | ") + " |")
Write-Out ("| License | " + (($items | ForEach-Object { $_.License }) -join " | ") + " |")
Write-Out ("| 依赖与体积 | " + (($items | ForEach-Object { "待填" }) -join " | ") + " |")
Write-Out ("| 集成成本 | " + (($items | ForEach-Object { "待填" }) -join " | ") + " |")
Write-Out ("| 平台兼容（Windows + PowerShell 5.1） | " + (($items | ForEach-Object { "待填" }) -join " | ") + " |")
Write-Out ("| 锁定风险 / Plan B 难度 | " + (($items | ForEach-Object { "待填" }) -join " | ") + " |")
Write-Out ("| 安全与权限要求 | " + (($items | ForEach-Object { "待填" }) -join " | ") + " |")

Write-Out "`n后续动作：" "Cyan"
Write-Out "  1. 补齐 5 行「待填」的人工判断；"
Write-Out "  2. 在表格下方写「选用：<候选> <版本>」与三条理由，并写出被否方案的具体原因；"
Write-Out "  3. 补 Plan B 与落库记录，然后运行 dispatch 让调研门禁校验；"
Write-Out "  4. 候选至少 2 个，表必须横排，否则 dispatch 会以「候选不足 2 个」拦截。" "Yellow"

if ($okCount -eq 0) {
    Write-Out "`n[ERROR] 全部仓库采集失败，请检查网络或改用浏览器手工核对。" "Red"
    exit 1
}
exit 0
