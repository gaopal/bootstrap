#requires -Version 5.1
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateNotNullOrEmpty()]
    [string] $ScoopDirectory = 'C:\work\scoop'
)

$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') {
    throw 'Run this installer in native Windows PowerShell.'
}
if ($ScoopDirectory -notmatch '^[A-Za-z]:[\\/]') {
    throw 'Specify a drive-qualified Scoop directory, for example C:\work\scoop.'
}

$dotfilesUrl = 'https://github.com/gaopal/dotfiles.git'
$dotfiles = Join-Path $HOME 'git/dotfiles'
$packages = [ordered]@{
    'main/pwsh'               = 'pwsh'
    'extras/windows-terminal' = 'wt'
    'extras/vscode'           = 'code'
}

if (-not $PSCmdlet.ShouldProcess('Windows user environment',
        "Install Scoop at $ScoopDirectory if needed, install missing Git, PowerShell, Windows Terminal and VS Code, and apply $dotfilesUrl (main)")) {
    return
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run the installer in a regular PowerShell window for the target user.'
}

function Find-Scoop {
    $command = Get-Command scoop -ErrorAction SilentlyContinue
    if ($command) {
        return $command
    }
    foreach ($directory in @($env:SCOOP, $ScoopDirectory, (Join-Path $HOME 'scoop'))) {
        if ($directory) {
            $shims = Join-Path $directory 'shims'
            if (Test-Path -LiteralPath (Join-Path $shims 'scoop.ps1') -PathType Leaf) {
                $env:Path = "$shims;$env:Path"
                return Get-Command scoop -ErrorAction SilentlyContinue
            }
        }
    }
}

$scoop = Find-Scoop
if (-not $scoop) {
    $download = Join-Path ([IO.Path]::GetTempPath()) ("scoop-install-" + [Guid]::NewGuid().ToString('N') + '.ps1')
    try {
        Invoke-WebRequest -UseBasicParsing -Uri 'https://get.scoop.sh' -OutFile $download
        Unblock-File -LiteralPath $download
        & $download -ScoopDir $ScoopDirectory
    } finally {
        Remove-Item -LiteralPath $download -ErrorAction SilentlyContinue
    }
    $scoop = Find-Scoop
    if (-not $scoop) {
        throw "Scoop is unavailable after installation. Check access to $ScoopDirectory or specify -ScoopDirectory."
    }
}

function Invoke-Scoop {
    param([Parameter(Mandatory)] [string[]] $Arguments)
    $LASTEXITCODE = 0
    & $scoop @Arguments
    if (-not $? -or $LASTEXITCODE -ne 0) {
        throw "Scoop failed: $($Arguments -join ' ')"
    }
}

function Get-ScoopInventory {
    # Scoop writes diagnostics on its information stream and JSON on its output stream.
    (Invoke-Scoop -Arguments @('export') | Out-String) | ConvertFrom-Json
}

# Adding the extras bucket requires Git.
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Invoke-Scoop -Arguments @('install', 'main/git')
}
if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    throw 'Git is unavailable after the Scoop installation.'
}

$inventory = Get-ScoopInventory
$missing = @(
    foreach ($package in $packages.Keys) {
        $name = ($package -split '/', 2)[1]
        if ($name -notin @($inventory.apps.Name) -and
            -not (Get-Command $packages[$package] -ErrorAction SilentlyContinue)) {
            $package
        }
    }
)
if ($missing.Count) {
    if (($missing -like 'extras/*').Count -and 'extras' -notin @($inventory.buckets.Name)) {
        Invoke-Scoop -Arguments @('bucket', 'add', 'extras')
    }
    Invoke-Scoop -Arguments (@('install') + $missing)
    $installed = (Get-ScoopInventory).apps.Name
    foreach ($package in $missing) {
        if (($package -split '/', 2)[1] -notin @($installed)) {
            throw "Scoop did not install $package."
        }
    }
}

# Scoop's portable Git includes Git Credential Manager.
$gitOptions = @()
if ('git' -in @($inventory.apps.Name)) {
    $gitOptions = @('-c', 'credential.helper=manager')
}
function Invoke-DotfilesGit {
    param([Parameter(Mandatory)] [string[]] $Arguments)
    & git @gitOptions @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Git could not update $dotfilesUrl. Check GitHub access and the existing checkout at $dotfiles."
    }
}

if (Test-Path -LiteralPath $dotfiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $dotfiles '.git'))) {
        throw "Expected a Git checkout at $dotfiles."
    }
    $origin = Invoke-DotfilesGit -Arguments @('-C', $dotfiles, 'remote', 'get-url', 'origin')
    if ($origin -notmatch '^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)gaopal/dotfiles(\.git)?$') {
        throw "The checkout at $dotfiles has a different origin."
    }
    $branch = Invoke-DotfilesGit -Arguments @('-C', $dotfiles, 'branch', '--show-current')
    $changes = Invoke-DotfilesGit -Arguments @('-C', $dotfiles, 'status', '--porcelain')
    if ($branch -ne 'main' -or $changes) {
        throw "Use a clean main checkout at $dotfiles. Back up the existing checkout before replacing it."
    }
    Invoke-DotfilesGit -Arguments @('-C', $dotfiles, 'fetch', 'origin', 'main')
    Invoke-DotfilesGit -Arguments @('-C', $dotfiles, 'merge', '--ff-only', 'FETCH_HEAD')
    $localCommit = Invoke-DotfilesGit -Arguments @('-C', $dotfiles, 'rev-parse', 'HEAD')
    $remoteCommit = Invoke-DotfilesGit -Arguments @('-C', $dotfiles, 'rev-parse', 'FETCH_HEAD')
    if ($localCommit -ne $remoteCommit) {
        throw "The checkout at $dotfiles contains local commits. Use a clean checkout of origin/main."
    }
} else {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $dotfiles))
    Invoke-DotfilesGit -Arguments @('clone', '--branch', 'main', '--single-branch', $dotfilesUrl, $dotfiles)
}

$dotfilesInstaller = Join-Path $dotfiles 'install.ps1'
if (-not (Test-Path -LiteralPath $dotfilesInstaller -PathType Leaf)) {
    throw "The Windows dotfiles installer is missing at $dotfilesInstaller."
}
& $dotfilesInstaller
