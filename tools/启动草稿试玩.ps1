param(
    [switch]$Windows,
    [ValidatePattern('^chapter_[0-9]{2}$')]
    [string]$Chapter = 'chapter_01'
)

$project = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$draftFolder = Join-Path $project '剧情重构/drafts'
Push-Location (Join-Path $project 'app')
try {
    $options = @('run', '-d', 'chrome', '--debug', '-t', 'lib/draft_main.dart')
    if ($Windows) {
        $options[2] = 'windows'
        $options += @("--dart-define=REVIEW_DRAFT_DIR=$draftFolder", "--dart-define=REVIEW_DRAFT_CHAPTER=$Chapter")
    } else {
        $options += '--no-web-resources-cdn'
    }
    & flutter @options
    if ($LASTEXITCODE -ne 0) { throw "Flutter 试玩启动失败（$LASTEXITCODE）" }
} finally {
    Pop-Location
}
