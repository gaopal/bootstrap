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
$architecture = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
switch ($architecture) {
    'AMD64' {
        $rustArchitecture = 'x86_64'
        $sdkArchitecture = 'x64'
        $vcComponent = 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64'
    }
    'ARM64' {
        $rustArchitecture = 'aarch64'
        $sdkArchitecture = 'arm64'
        $vcComponent = 'Microsoft.VisualStudio.Component.VC.Tools.ARM64'
    }
    default { throw 'The Windows developer tool packages require x64 or ARM64 Windows.' }
}
$packages = [ordered]@{
    'main/pwsh'               = 'pwsh'
    'extras/windows-terminal' = 'wt'
    'extras/vscode'           = 'code'
    'main/python'             = 'python'
    'main/uv'                 = 'uv'
    'main/rustup'             = 'rustup'
    'main/go'                 = 'go'
    'main/nodejs-lts'         = 'node'
    'main/typescript'         = 'tsc'
    'java/temurin21-jdk'      = $null
    'main/maven'              = 'mvn'
    'main/gradle'             = 'gradle'
    'main/aria2'              = 'aria2c'
    'main/aws'                = 'aws'
    'main/codex'              = 'codex'
    'main/fd'                 = 'fd'
    'main/fzf'                = 'fzf'
    'main/jq'                 = 'jq'
    'main/yq'                 = 'yq'
    'main/kubectl'            = 'kubectl'
    'main/neovim'             = 'nvim'
    'main/oh-my-posh'         = 'oh-my-posh'
    'main/poetry'             = 'poetry'
    'main/ripgrep'            = 'rg'
    'main/ruff'               = 'ruff'
    'main/sd'                 = 'sd'
    'main/scoop-search'       = 'scoop-search'
    'main/which'              = 'which.exe'
    'extras/beyondcompare'    = 'BCompare.exe'
    'extras/obsidian'         = 'obsidian'
    'extras/idea'             = 'idea64'
    'extras/pycharm'          = 'pycharm64'
    'extras/scoop-completion' = $null # PowerShell module without a command shim.
}

if (-not $PSCmdlet.ShouldProcess('Windows user environment',
        "Install Scoop at $ScoopDirectory if needed, add missing development tools and MSVC Build Tools, and apply settings and fonts from $dotfilesUrl (main)")) {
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

function Test-MSVCBuildTools {
    $programFiles = [Environment]::GetFolderPath('ProgramFilesX86')
    $vswhere = Join-Path $programFiles 'Microsoft Visual Studio/Installer/vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere -PathType Leaf)) {
        return $false
    }
    $compiler = & $vswhere -latest -products '*' -requires $vcComponent -property installationPath
    if ($LASTEXITCODE -ne 0 -or -not $compiler) {
        return $false
    }
    $sdk = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -ErrorAction SilentlyContinue
    $kit = if ($sdk.KitsRoot10) { $sdk.KitsRoot10 } else { Join-Path $programFiles 'Windows Kits/10' }
    foreach ($version in Get-ChildItem -LiteralPath (Join-Path $kit 'Lib') -Directory -ErrorAction SilentlyContinue) {
        if (Test-Path -LiteralPath (Join-Path $version.FullName "um/$sdkArchitecture/kernel32.lib") -PathType Leaf) {
            return $true
        }
    }
    return $false
}

if (-not (Test-MSVCBuildTools)) {
    $installer = Join-Path ([IO.Path]::GetTempPath()) "vs-buildtools-$([Guid]::NewGuid().ToString('N')).exe"
    try {
        Invoke-WebRequest -UseBasicParsing -Uri 'https://aka.ms/vs/17/release/vs_BuildTools.exe' -OutFile $installer
        $signature = Get-AuthenticodeSignature -LiteralPath $installer
        if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'Microsoft Corporation') {
            throw 'Could not verify the Microsoft Build Tools installer signature.'
        }
        $process = Start-Process -FilePath $installer -ArgumentList @(
            '--passive', '--wait', '--norestart', '--add', 'Microsoft.VisualStudio.Workload.VCTools',
            '--includeRecommended', '--add', $vcComponent
        ) -Verb RunAs -Wait -PassThru
        if ($process.ExitCode -in @(1641, 3010)) {
            throw 'Restart Windows to finish installing MSVC Build Tools, then run bootstrap again.'
        }
        if ($process.ExitCode -ne 0 -or -not (Test-MSVCBuildTools)) {
            throw "MSVC Build Tools or the Windows SDK is unavailable after installation (exit $($process.ExitCode))."
        }
    } finally {
        Remove-Item -LiteralPath $installer -ErrorAction SilentlyContinue
    }
}

# Adding the extras or java bucket requires Git.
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
        if ($name -in @($inventory.apps.Name)) {
            continue
        }
        $command = if ($packages[$package]) {
            Get-Command $packages[$package] -ErrorAction SilentlyContinue
        }
        $available = [bool]$command
        if ($package -eq 'main/python' -and $command.Source -like '*\Microsoft\WindowsApps\python.exe') {
            $available = $false
        }
        if (-not $available) {
            $package
        }
    }
)
if ($missing.Count) {
    foreach ($bucket in @('extras', 'java')) {
        if (($missing -like "$bucket/*").Count -and $bucket -notin @($inventory.buckets.Name)) {
            Invoke-Scoop -Arguments @('bucket', 'add', $bucket)
        }
    }
    Invoke-Scoop -Arguments (@('install') + $missing)
    $installed = (Get-ScoopInventory).apps.Name
    foreach ($package in $missing) {
        if (($package -split '/', 2)[1] -notin @($installed)) {
            throw "Scoop did not install $package."
        }
    }
}

$jdkHome = Invoke-Scoop -Arguments @('prefix', 'temurin21-jdk')
$javacVersion = & (Join-Path $jdkHome 'bin/javac.exe') -version
if ($LASTEXITCODE -ne 0 -or $javacVersion -notmatch '^javac 21(?:\.|$)' -or
    (Get-Content -LiteralPath (Join-Path $jdkHome 'release')) -notcontains 'IMPLEMENTOR="Eclipse Adoptium"') {
    throw 'Expected Eclipse Temurin JDK 21 in the Scoop package directory.'
}

$toolchain = "stable-${rustArchitecture}-pc-windows-msvc"
$toolchains = @(rustup toolchain list)
if ($LASTEXITCODE -ne 0) {
    throw 'Rustup could not list installed toolchains.'
}
$components = @()
if ($toolchains -match "^$toolchain(?:\s|$)") {
    $components = @(rustup component list --toolchain $toolchain --installed)
    if ($LASTEXITCODE -ne 0) {
        throw "Rustup could not list components in $toolchain."
    }
}
if (-not ($components -match '^rustfmt-') -or -not ($components -match '^clippy-')) {
    rustup toolchain install $toolchain --profile minimal --component rustfmt --component clippy
    if ($LASTEXITCODE -ne 0) {
        throw "Rustup could not install $toolchain with rustfmt and Clippy."
    }
}
if (-not ($toolchains -match '\(default\)')) {
    rustup default $toolchain
    if ($LASTEXITCODE -ne 0) {
        throw "Rustup could not select $toolchain."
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
