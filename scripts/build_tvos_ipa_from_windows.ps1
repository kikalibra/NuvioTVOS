param(
    [string]$Branch = "custom-tvos-build",
    [string]$OutputDir = "$PSScriptRoot\..\dist"
)

$ErrorActionPreference = "Stop"
if (Test-Path variable:PSNativeCommandUseErrorActionPreference) {
    $PSNativeCommandUseErrorActionPreference = $false
}

$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$outputPath = New-Item -ItemType Directory -Force -Path $OutputDir

function Run-Git {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Args)
    & git -C $repoRoot @Args
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Args -join ' ') failed with exit code $LASTEXITCODE"
    }
}

function Run-Gh {
    param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Args)
    & gh @Args
    if ($LASTEXITCODE -ne 0) {
        throw "gh $($Args -join ' ') failed with exit code $LASTEXITCODE"
    }
}

Write-Host "Checking GitHub CLI authentication..."
& gh auth status *> $null
if ($LASTEXITCODE -ne 0) {
    throw "GitHub CLI is not authenticated. Run: gh auth login"
}

$sourceRepo = (& gh repo view --json nameWithOwner --jq .nameWithOwner).Trim()
$viewer = (& gh api user --jq .login).Trim()
if (-not $sourceRepo -or -not $viewer) {
    throw "Could not resolve GitHub repository or authenticated user."
}

$targetRepo = $sourceRepo
$pushRemote = "origin"
if (-not $sourceRepo.StartsWith("$viewer/")) {
    $targetRepo = "$viewer/NuvioTVOS"
    Write-Host "Using fork $targetRepo..."
    & gh repo view $targetRepo *> $null
    if ($LASTEXITCODE -ne 0) {
        Run-Gh repo fork $sourceRepo --clone=false
    }

    $forkUrl = "https://github.com/$targetRepo.git"
    $remotes = & git -C $repoRoot remote
    if ($remotes -contains "fork") {
        Run-Git remote set-url fork $forkUrl
    } else {
        Run-Git remote add fork $forkUrl
    }
    $pushRemote = "fork"
}

Write-Host "Preparing branch $Branch..."
Run-Git checkout -B $Branch
Run-Git add .

$changes = & git -C $repoRoot status --porcelain
if ($changes) {
    Run-Git commit -m "Build custom tvOS IPA"
} else {
    Write-Host "No local changes to commit."
}

Write-Host "Pushing branch..."
Run-Git push -u $pushRemote $Branch --force-with-lease

Write-Host "Triggering GitHub Actions workflow..."
Run-Gh workflow run build-tvos-ipa.yml --repo $targetRepo --ref $Branch

Write-Host "Waiting for workflow run..."
Start-Sleep -Seconds 8
$runId = $null
for ($i = 0; $i -lt 90; $i++) {
    $runId = (& gh run list --repo $targetRepo --workflow build-tvos-ipa.yml --branch $Branch --limit 1 --json databaseId --jq '.[0].databaseId').Trim()
    if ($runId) { break }
    Start-Sleep -Seconds 5
}
if (-not $runId) {
    throw "No workflow run was found for $Branch."
}

Run-Gh run watch $runId --repo $targetRepo --exit-status

Write-Host "Downloading IPA artifact to $($outputPath.FullName)..."
Run-Gh run download $runId --repo $targetRepo --name NuvioTV-custom-tvOS-ipa --dir $outputPath.FullName

$ipa = Get-ChildItem -Path $outputPath.FullName -Recurse -Filter *.ipa | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $ipa) {
    throw "Workflow finished, but no IPA was downloaded."
}

Write-Host "IPA ready: $($ipa.FullName)"
