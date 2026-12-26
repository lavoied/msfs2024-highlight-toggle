#Requires -Version 5.1
<#
.SYNOPSIS
    Manage cockpit blue highlights in Microsoft Flight Simulator 2024.
.NOTES
    Created with the help of OpenAI Codex. The highlight patches were tested
    on the author's local MSFS 2024 installation.
    SPDX-License-Identifier: MIT

    MIT License

    Copyright (c) the project contributors

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
#>

# Replace the example below with the full path to your MSFS 2024 Community
# folder. Keep the quotes and point to Community itself, not to an aircraft.
# If MSFS is installed elsewhere, update the Interactions.xml path as well.

$Community = 'C:\fs2024\Community'
$XmlPath = 'C:\XboxGames\Microsoft Flight Simulator 2024\Content\Packages\fs-base-aircraft-common\ModelBehaviorDefs\Asobo\Generic\Interactions.xml'
$HighlightOn  = '<HighlightNodeId>#HIGHLIGHT_NODE_ID#</HighlightNodeId>'
$HighlightOff = '<HighlightNodeId>__NO_HIGHLIGHT__</HighlightNodeId>'
$YokeOn  = '"name":"HANDLING_Yoke_1"'
$YokeOff = '"name":"HANDLING_Yoke_X"'

function Show-Error([string]$Message) {
    $script:notice = $Message
}
function Test-Msfs {
    return [bool](Get-Process -Name FlightSimulator2024 -ErrorAction SilentlyContinue)
}
function Get-State([string]$Path,[string]$Original,[string]$Patched) {
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return 'File not found' }
        $text = [IO.File]::ReadAllText($Path)
        $a = $text.Contains($Original); $b = $text.Contains($Patched)
        if ($a -and -not $b) { return 'Original' }
        if ($b -and -not $a) { return 'Patched' }
        if ($a -and $b) { return 'Mixed' }
        return 'Marker not found'
    } catch { return 'Read error' }
}
function Write-Spinner([string]$Label, [int]$Frame) {
    $glyph = @('|', '/', '-', '\')[$Frame % 4]
    Write-InlineStatus "Working $glyph" Cyan
}

function Complete-Spinner([string]$Label, [string]$State, [ConsoleColor]$Color) {
    Write-InlineStatus $State $Color
}

function Write-InlineStatus([string]$Text, [ConsoleColor]$Color) {
    [Console]::SetCursorPosition($script:statusColumn, $script:statusRow)
    $width = [Console]::BufferWidth - $script:statusColumn - 1
    if ($width -gt 0) {
        Write-Host $Text.Substring(0, [Math]::Min($Text.Length, $width)).PadRight($width) -NoNewline -ForegroundColor $Color
    }
}

function Replace-Ascii([string]$Path,[string]$Old,[string]$New,[string]$Label) {
    if ($Old.Length -ne $New.Length) { throw 'The two markers must have the same length.' }
    $bytes=[IO.File]::ReadAllBytes($Path); $o=[Text.Encoding]::ASCII.GetBytes($Old); $n=[Text.Encoding]::ASCII.GetBytes($New); $hits=0
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $frame = 1
    for($i=0;$i -le $bytes.Length-$o.Length;$i++) {
        if (($i -band 4095) -eq 0 -and $timer.ElapsedMilliseconds -ge 100) {
            Write-Spinner $Label $frame
            $frame++
            $timer.Restart()
        }
        $match=$true
        for($j=0;$j -lt $o.Length;$j++){ if($bytes[$i+$j] -ne $o[$j]){$match=$false;break} }
        if($match){[Array]::Copy($n,0,$bytes,$i,$n.Length);$hits++;$i+=$o.Length-1}
    }
    if($hits -ne 1){throw "Expected exactly one marker in $(Split-Path $Path -Leaf); found: $hits"}
    [IO.File]::WriteAllBytes($Path,$bytes)
}
function Find-Aircraft {
    $list=@()
    if(-not(Test-Path -LiteralPath $Community)){return $list}
    $packages=Get-ChildItem -LiteralPath $Community -Directory -Force -ErrorAction SilentlyContinue | Where-Object Name -match '^pmdg-aircraft-73[6-9]$' | Sort-Object Name
    foreach($pkg in $packages){
        $digit=[regex]::Match($pkg.Name,'73([6-9])$').Groups[1].Value
        $files=@(); $original=0; $patched=0; $bad=0
        $gltfs=@(Get-ChildItem -LiteralPath $pkg.FullName -Recurse -File -Filter '*VC_LOD*.gltf' -ErrorAction SilentlyContinue)
        foreach($gltf in $gltfs){
            $s=Get-State $gltf.FullName $YokeOn $YokeOff
            if($s -in @('Original','Patched','Mixed')){
                $files+=$gltf.FullName
                if($s -eq 'Original'){$original++}elseif($s -eq 'Patched'){$patched++}else{$bad++}
            }
        }
        if($bad){$status='ERROR / MIXED'}
        elseif(-not $files.Count){$status='MARKER NOT FOUND'}
        elseif($patched -eq $files.Count){$status='PATCH APPLIED'}
        elseif($original -eq $files.Count){$status='ORIGINAL'}
        else{$status='PARTIAL'}
        $place='Local folder'
        if($pkg.Attributes -band [IO.FileAttributes]::ReparsePoint){$place='Link -> '+(($pkg.Target)-join '; ')}
        $list+=[pscustomobject]@{Name="PMDG 737-$($digit)00";Package=$pkg.Name;Place=$place;Status=$status;Files=$files}
    }
    return $list
}
function Set-Global([bool]$Disable){
    if(Test-Msfs){Show-Error 'Close MSFS 2024 before changing files.';return}
    $state=Get-State $XmlPath $HighlightOn $HighlightOff
    $wanted=if($Disable){'Patched'}else{'Original'}
    if ($state -eq $wanted) { Write-Host 'Highlights are already in the requested state.'; return }
    if($state -notin @('Original','Patched')){Show-Error "Unrecognized state of Interactions.xml : $state";return}
    if($Disable){

        $old=$HighlightOn;$new=$HighlightOff
    }else{

        $old=$HighlightOff;$new=$HighlightOn
    }

    try{
        $text=[IO.File]::ReadAllText($XmlPath)
        Copy-Item -LiteralPath $XmlPath -Destination "$XmlPath.bak" -Force -ErrorAction Stop
        [IO.File]::WriteAllText($XmlPath,$text.Replace($old,$new),(New-Object Text.UTF8Encoding($false)))
        $script:notice = "Interactions.xml updated."
    }catch{Show-Error $_.Exception.Message}
}
function Set-Yokes([object[]]$Items,[bool]$Disable){
    if(Test-Msfs){Show-Error 'Close MSFS 2024 before changing PMDG models.';return}
    if(-not $Items.Count){Show-Error 'No compatible PMDG 737 selected.';return}
    if($Disable){

        $old=$YokeOn;$new=$YokeOff
    }else{

        $old=$YokeOff;$new=$YokeOn
    }

    $changed = 0
    $processed = 0
    $warnings = @()
    $total = 0
    foreach ($item in $Items) { $total += @($item.Files).Count }
    $action = if ($Disable) { 'Applying the PMDG patch' } else { 'Restoring PMDG yokes' }
    foreach ($item in $Items) {
        foreach ($file in $item.Files) {
            $processed++
            $label = "[$processed/$total] $($item.Name) / $(Split-Path -Leaf $file)"
            $finalState = if ($Disable) { 'BLUE HIGHLIGHT OFF' } else { 'BLUE HIGHLIGHT ON' }
            $finalColor = if ($Disable) { 'Green' } else { $Host.UI.RawUI.ForegroundColor }
            Write-Spinner $label 0
            try {
                $state = Get-State $file $old $new
                if ($state -eq 'Original') {
                    Replace-Ascii $file $old $new $label
                    $changed++
                    Complete-Spinner $label $finalState $finalColor
                } elseif ($state -eq 'Patched') {
                    Complete-Spinner $label $finalState $finalColor
                } else {
                    throw "Unknown state : $state"
                }
            } catch {
                $warnings += "${label}: $($_.Exception.Message)"
                Complete-Spinner $label 'FAILED' Red
            }
        }
    }
    if ($warnings.Count) {
        Show-Error ($warnings -join "`r`n")
    } else {
        $script:notice = "PMDG: $finalState | Files changed: $changed"
    }
}


function Write-HighlightStatus([string]$State) {
    switch ($State) {
        'Original'        { Write-Host 'BLUE HIGHLIGHT ON  | Original' }
        'PATCH APPLIED'  { Write-Host 'BLUE HIGHLIGHT OFF  | Patch active' -ForegroundColor Green }
        'Patched'         { Write-Host 'BLUE HIGHLIGHT OFF  | Patch active' -ForegroundColor Green }
        'PARTIAL'         { Write-Host 'PARTIAL  | Files have different states' -ForegroundColor Yellow }
        default           { Write-Host "UNKNOWN  | $State" -ForegroundColor Yellow }
    }
}

function Get-A350 {
    $root = Join-Path $Community 'inibuilds-aircraft-a350'
    $path = Join-Path $root 'SimObjects\Airplanes\A350\attachments\inibuilds\Function_Interior_A350\model\A350_Interior.behavior.xml'
    $result = [pscustomobject]@{Name='iniBuilds A350'; Status='Not installed'; Path=$path; Place=$root}
    if (-not (Test-Path -LiteralPath $root)) { return $result }
    try {
        $manifest = Get-Content -LiteralPath (Join-Path $root 'manifest.json') -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($manifest.package_version -cne '2.0.0') {
            $result.Status = "Unsupported version ($($manifest.package_version)); requires 2.0.0"
            return $result
        }
        $result.Name += ' v2.0.0 (Only)'
        # Latin-1 maps each byte to one character, preserving the source encoding.
        $encoding = [Text.Encoding]::GetEncoding(28591)
        $current = $encoding.GetString([IO.File]::ReadAllBytes($path))
        $marker = [regex]'(HighlightNodeId=")(?!__NO_HIGHLIGHT__")[^"]+(")'
        $backup = "$path.highlight-2.0.0-original"
        $original = $null
        foreach ($candidate in @($backup, "$path.ap1-backup")) {
            if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
            $saved = $encoding.GetString([IO.File]::ReadAllBytes($candidate))
            if ($marker.Matches($saved).Count -eq 786 -and
                ($current -ceq $saved -or $current -ceq $marker.Replace($saved, '$1__NO_HIGHLIGHT__$2'))) {
                $original = $saved
                break
            }
        }
        if ($null -eq $original -and $marker.Matches($current).Count -eq 786) { $original = $current }
        if ($null -eq $original) {
            $result.Status = 'Unexpected cockpit file or no matching original backup'
            return $result
        }
        $patched = $marker.Replace($original, '$1__NO_HIGHLIGHT__$2')
        $result.Status = if ($current -ceq $original) { 'Original' } else { 'Patched' }
        $result | Add-Member -NotePropertyMembers @{
            OriginalBytes = $encoding.GetBytes($original)
            NextBytes = $encoding.GetBytes($(if ($result.Status -eq 'Original') { $patched } else { $original }))
            Backup = $backup
        }
    } catch { $result.Status = $_.Exception.Message }
    return $result
}

function Switch-A350 {
    $label = 'iniBuilds A350 / A350_Interior.behavior.xml'
    Write-Spinner $label 0
    $aircraft = Get-A350
    if ($aircraft.Status -notin @('Original','Patched')) { Complete-Spinner $label 'SKIPPED' Yellow; Show-Error $aircraft.Status; return }
    if (Test-Msfs) { Complete-Spinner $label 'SKIPPED' Yellow; Show-Error 'Close MSFS before changing files.'; return }
    $staging = "$($aircraft.Path).$([guid]::NewGuid()).tmp"
    try {
        if (-not (Test-Path -LiteralPath $aircraft.Backup)) {
            [IO.File]::WriteAllBytes($aircraft.Backup, $aircraft.OriginalBytes)
        }
        $stream = [IO.FileStream]::new($staging, 'CreateNew', 'Write', 'None', 4096, $true)
        try {
            $pending = $stream.WriteAsync($aircraft.NextBytes, 0, $aircraft.NextBytes.Length)
            $frame = 1
            while (-not $pending.IsCompleted) {
                Write-Spinner $label $frame
                $frame++
                Start-Sleep -Milliseconds 80
            }
            $pending.GetAwaiter().GetResult()
        } finally { $stream.Dispose() }
        [IO.File]::Replace($staging, $aircraft.Path, [NullString]::Value)
        $finalState = if ($aircraft.Status -eq 'Original') { 'BLUE HIGHLIGHT OFF' } else { 'BLUE HIGHLIGHT ON' }
        $finalColor = if ($aircraft.Status -eq 'Original') { 'Green' } else { $Host.UI.RawUI.ForegroundColor }
        Complete-Spinner $label $finalState $finalColor
        $script:notice = "A350 cockpit: $finalState"
    } catch { Complete-Spinner $label 'FAILED' Red; Show-Error $_.Exception.Message }
}

function Show-Help {
    Clear-Host
    Write-Host '  MSFS 2024 / HELP' -ForegroundColor Cyan
    Write-Host ''
    Write-Host '  Standard MSFS controls: toggles the highlight marker in Interactions.xml.'
    Write-Host '  The script saves the previous XML state to Interactions.xml.bak.'
    Write-Host '  PMDG 737: toggles the blue highlight and VR grab for the captain''s yoke.'
    Write-Host '  iniBuilds A350 v2.0.0: toggles blue highlights on cockpit controls.'
    Write-Host '  The A350 patch keeps an original cockpit file for restoration.'
    Write-Host ''
    Write-Host '  Green: patch active, blue highlight off. Original: blue highlight on.'
    Write-Host '  Partial or unknown states are shown in yellow.'
    Write-Host '  Close MSFS before pressing Space. Changes apply immediately to disk.'
    Write-Host '  Restart MSFS to see the changes. Updates may restore the original files.'
    Write-Host '  Edit the paths at the top of the script to match your installation.'
    Write-Host ''
    Write-Host '  Press any key to return.' -ForegroundColor Cyan
    [void][Console]::ReadKey($true)
}

$selected = 0
$refresh = $true
$notice = ''
while ($true) {
    if ($refresh) {
        $globalState = Get-State $XmlPath $HighlightOn $HighlightOff
        $aircraft = @(Find-Aircraft)
        $a350 = Get-A350
        $rows = @([pscustomobject]@{ Name = 'Standard MSFS controls'; Status = $globalState }) + $aircraft + @($a350)
        $selected = [Math]::Min($selected, $rows.Count - 1)
        $refresh = $false
    }

    Clear-Host
    Write-Host '  MSFS 2024  /  COCKPIT HIGHLIGHTS' -ForegroundColor Cyan
    Write-Host '  -----------------------------------------------------------' -ForegroundColor DarkCyan
    Write-Host ''
    for ($i = 0; $i -lt $rows.Count; $i++) {
        $row = $rows[$i]
        if ($i -eq 0) { Write-Host '  MSFS' -ForegroundColor DarkCyan }
        if ($i -eq 1 -and $aircraft.Count) { Write-Host "`n  PMDG 737 / CAPTAIN'S YOKE" -ForegroundColor DarkCyan }
        if ($i -eq $rows.Count - 1) { Write-Host "`n  INIBUILDS / COCKPIT CONTROLS" -ForegroundColor DarkCyan }
        $marker = if ($i -eq $selected) { '   > ' } else { '     ' }
        Write-Host ("{0}- {1,-32}" -f $marker, $row.Name) -NoNewline -ForegroundColor Cyan
        if ($i -eq $selected) {
            $script:statusColumn = [Console]::CursorLeft
            $script:statusRow = [Console]::CursorTop
        }
        Write-HighlightStatus $row.Status
    }
    Write-Host ''
    if ($selected -gt 0 -and $selected -le $aircraft.Count) {
        Write-Host '  The PMDG patch also disables VR grabbing of the captain''s yoke.'
        if ($rows[$selected].Place) { Write-Host "  Location: $($rows[$selected].Place)" }
    }
    if (Test-Msfs) { Write-Host '  MSFS is running. Close it before changing files.' -ForegroundColor Yellow }
    if ($notice) { Write-Host "  $notice" -ForegroundColor Yellow }
    Write-Host ''
    Write-Host '  Up/Down: select   Space: toggle   R: refresh   H: help   Q: quit' -ForegroundColor Cyan

    $key = [Console]::ReadKey($true).Key
    if ($key -in @('Q', 'Escape')) { break }
    switch ($key) {
        UpArrow   { $selected = ($selected + $rows.Count - 1) % $rows.Count }
        DownArrow { $selected = ($selected + 1) % $rows.Count }
        H         { Show-Help }
        R         { $refresh = $true; $notice = '' }
        Spacebar  {
            $row = $rows[$selected]
            $notice = ''
            if (Test-Msfs) {
                $notice = 'Close MSFS before changing files.'
                continue
            }
            if ($selected -eq 0 -and $globalState -in @('Original','Patched')) {
                Set-Global ($globalState -eq 'Original')
            } elseif ($selected -eq $rows.Count - 1) {
                Switch-A350
            } elseif ($selected -gt 0 -and $row.Status -in @('Original','PATCH APPLIED','PARTIAL')) {
                Set-Yokes @($row) ($row.Status -ne 'PATCH APPLIED')
            } else {
                $notice = 'Cannot change an unrecognized state.'
            }
            $refresh = $true
        }
    }
}
