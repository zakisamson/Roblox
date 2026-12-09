<#
.SYNOPSIS
  Compact, read-only Git snapshot for AI agents starting a task.

.DESCRIPTION
  Prints the current branch, upstream state, a short working-tree status,
  the last few commits, and a diff stat. Output is intentionally small so it
  costs few context tokens.

  Build artifacts (TrueOrFalse.rbxlx, Place1.rbxl, src/maps/*.rbxmx,
  __pycache__) are hidden from the status list by default because they change
  on every build. Use -All to show them.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File scripts/git-brief.ps1

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File scripts/git-brief.ps1 -All
#>
[CmdletBinding()]
param(
    [int]$LogCount = 3,
    [int]$MaxStatusLines = 20,
    [switch]$All
)

# Native git writes warnings to stderr; 'Stop' would abort the script in PS 5.1.
$ErrorActionPreference = 'Continue'

# Never take optional locks: other OpenCode sessions / Studio may share this repo.
$env:GIT_OPTIONAL_LOCKS = '0'
$env:GIT_PAGER = 'cat'

$gitArgs = @('-c', 'core.safecrlf=false', '-c', 'advice.detachedHead=false')

function Invoke-Git {
    param([Parameter(Mandatory)][string[]]$Arguments)
    $lines = @(& git @gitArgs @Arguments 2>$null)
    return [pscustomobject]@{
        Code  = $LASTEXITCODE
        Lines = $lines
    }
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Output 'git not found in PATH.'
    exit 1
}

$rootResult = Invoke-Git @('rev-parse', '--show-toplevel')
if ($rootResult.Code -ne 0 -or -not $rootResult.Lines) {
    Write-Output 'Not a git repository.'
    exit 1
}
$root = ($rootResult.Lines | Select-Object -First 1)

$branchResult = Invoke-Git @('rev-parse', '--abbrev-ref', 'HEAD')
$branch = ($branchResult.Lines | Select-Object -First 1)
$upstreamResult = Invoke-Git @('rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}')
$upstream = ($upstreamResult.Lines | Select-Object -First 1)

Write-Output '== Repo =='
Write-Output ("root    : {0}" -f $root)
if ($branch -eq 'HEAD') {
    Write-Output 'branch  : (detached HEAD - create a branch before editing)'
}
else {
    Write-Output ("branch  : {0}" -f $branch)
}

if ($upstreamResult.Code -eq 0 -and $upstream) {
    $countsResult = Invoke-Git @('rev-list', '--left-right', '--count', "HEAD...$upstream")
    if ($countsResult.Code -eq 0 -and $countsResult.Lines) {
        $parts = ($countsResult.Lines[0] -split '\s+')
        Write-Output ("upstream: {0} (ahead {1}, behind {2})" -f $upstream, $parts[0], $parts[1])
        if ([int]$parts[1] -gt 0) {
            Write-Output 'WARNING : remote has commits you do not have - fetch/merge before editing.'
        }
    }
}
else {
    Write-Output 'upstream: (none)'
}

# --- working tree -----------------------------------------------------------
$artifactPattern = 'TrueOrFalse\.rbxlx$|Place1\.rbxl$|__pycache__|(?:^|/)maps/[^/]*\.rbxmx$'
$statusResult = Invoke-Git @('status', '--short')
$visible = @()
$hiddenCount = 0
foreach ($line in $statusResult.Lines) {
    if (-not $All -and $line -match $artifactPattern) { $hiddenCount++; continue }
    $visible += $line
}

Write-Output ''
Write-Output '== Working tree =='
if ($visible.Count -eq 0) {
    Write-Output 'clean'
}
else {
    $visible | Select-Object -First $MaxStatusLines | ForEach-Object { Write-Output $_ }
    if ($visible.Count -gt $MaxStatusLines) {
        Write-Output ("... {0} more (raise -MaxStatusLines to see all)" -f ($visible.Count - $MaxStatusLines))
    }
}
if ($hiddenCount -gt 0) {
    Write-Output ("({0} build-artifact change(s) hidden - use -All to show)" -f $hiddenCount)
}

# --- recent commits ---------------------------------------------------------
Write-Output ''
Write-Output '== Recent commits =='
$logResult = Invoke-Git @('log', '--oneline', '--no-decorate', '-n', "$LogCount")
if ($logResult.Code -ne 0 -or $logResult.Lines.Count -eq 0) {
    Write-Output '(no commits yet)'
}
else {
    $logResult.Lines | ForEach-Object { Write-Output $_ }
}

# --- diff stat (staged + unstaged tracked files) ----------------------------
Write-Output ''
Write-Output '== Change stat =='
$statArgs = @('diff', 'HEAD', '--stat')
if (-not $All) {
    $statArgs += @(
        '--', ':(top)',
        ':(top,exclude)TrueOrFalse.rbxlx',
        ':(top,exclude)Place1.rbxl',
        ':(top,exclude)__pycache__',
        ':(top,exclude)src/maps'
    )
}
$statResult = Invoke-Git $statArgs
if ($statResult.Code -ne 0 -or $statResult.Lines.Count -eq 0) {
    Write-Output '(no tracked changes)'
}
else {
    $statResult.Lines | ForEach-Object { Write-Output $_ }
}

exit 0
