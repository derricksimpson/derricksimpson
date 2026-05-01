[CmdletBinding()]
param(
    [string]$CursorPath,
    [switch]$Remove
)

$ErrorActionPreference = 'Stop'

$commandName = 'OpenWithCursor'
$menuText = 'Open with Cursor'
$itemPaths = @(
    @{ Scope = '*'; ScopeLabel = 'file'; Argument = '%1' },
    @{ Scope = 'Directory'; ScopeLabel = 'folder'; Argument = '%1' },
    @{ Scope = 'Directory\Background'; ScopeLabel = 'folder background'; Argument = '%V' }
)

function Resolve-CursorExecutable {
    param([string]$ExplicitPath)

    if ($ExplicitPath) {
        $explicit = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ExplicitPath)
        if (Test-Path -Path $explicit -PathType Leaf) {
            return $explicit
        }
        throw "CursorPath '$ExplicitPath' was provided but does not point to an executable."
    }

    $candidates = @()

    if ($env:LOCALAPPDATA) {
        $candidates += Join-Path -Path $env:LOCALAPPDATA -ChildPath 'Programs\Cursor\Cursor.exe'
    }
    if ($env:PROGRAMFILES) {
        $candidates += Join-Path -Path $env:PROGRAMFILES -ChildPath 'Cursor\Cursor.exe'
    }
    if (${env:ProgramFiles(x86)}) {
        $candidates += Join-Path -Path ${env:ProgramFiles(x86)} -ChildPath 'Cursor\Cursor.exe'
    }

    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -Path $candidate -PathType Leaf)) {
            return $candidate
        }
    }

    $command = Get-Command cursor -ErrorAction SilentlyContinue
    if ($command -and $command.Source -and (Test-Path -Path $command.Source -PathType Leaf)) {
        return $command.Source
    }

    throw 'Unable to locate Cursor.exe. Run the script with -CursorPath "C:\Path\To\Cursor.exe".'
}

function Set-MenuEntry {
    param(
        [string]$CursorExe,
        [string]$Scope,
        [string]$Argument,
        [string]$Label
    )

    $base = "Registry::HKEY_CURRENT_USER\Software\Classes\$Scope\shell\$commandName"

    $entry = New-Item -Path $base -Force
    if (-not $entry) {
        throw "Failed to create shell key at '$base'."
    }

    Set-ItemProperty -Path $base -Name '(default)' -Value $menuText -Type String
    Set-ItemProperty -Path $base -Name 'MUIVerb' -Value $menuText -Type String
    Set-ItemProperty -Path $base -Name 'Icon' -Value """$CursorExe"",0" -Type String
    Set-ItemProperty -Path $base -Name 'NoWorkingDirectory' -Value 1 -Type DWord

    $cmd = "Registry::HKEY_CURRENT_USER\Software\Classes\$Scope\shell\$commandName\command"
    $commandItem = New-Item -Path $cmd -Force
    if (-not $commandItem) {
        throw "Failed to create command key at '$cmd'."
    }

    $commandLine = "`"$CursorExe`" `"$Argument`""
    Set-ItemProperty -Path $cmd -Name '(default)' -Value $commandLine -Type String
    Write-Host "Added $Label context menu entry."
}

function Remove-MenuEntry {
    param([string]$Scope)

    $base = "Registry::HKEY_CURRENT_USER\Software\Classes\$Scope\shell\$commandName"
    if (Test-Path -Path $base) {
        Remove-Item -Path $base -Recurse -Force
        return $true
    }
    return $false
}

if ($Remove) {
    $removed = $false
    foreach ($item in $itemPaths) {
        $removed = (Remove-MenuEntry -Scope $item.Scope) -or $removed
    }

    if ($removed) {
        Write-Host "Removed 'Open with Cursor' from Windows context menu."
    } else {
        Write-Host "No existing 'Open with Cursor' context menu entry was found."
    }
    return
}

$cursorExe = Resolve-CursorExecutable -ExplicitPath $CursorPath

foreach ($item in $itemPaths) {
    Set-MenuEntry `
        -CursorExe $cursorExe `
        -Scope $item.Scope `
        -Argument $item.Argument `
        -Label $item.ScopeLabel
}

Write-Host 'Done. Restart Explorer or reopen Explorer windows to see changes.'
